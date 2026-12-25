import AudioToolbox
import AVFoundation
import CoreAudio
import ImageIO
import QuartzCore
import VideoToolbox

/// A pretend card for tests and for looking at every screen: same interface as the real one, including its bad days.
final class SimCard: CardSource {
  var onFrame: ((CVPixelBuffer, Double, Int) -> Void)?, onSound: ((UnsafeMutableAudioBufferListPointer, AudioStreamBasicDescription, Int) -> Void)?, onCards: (() -> Void)?, onTrouble: ((String) -> Void)?
  let device: MTLDevice, story: String, game: Double; private(set) var connected: Bool // main thread
  private var live = 0 // sim queue
  private var soundThere = true, soundOpen = true // sq
  /// Like real cards after a replug: the picture is there first, the sound device appears this much later and is announced.
  private var soundAfter: Double { story == "replug" || story == "latesound" ? 1.5 : 0 }
  /// A folder with game.png and camera0.png, camera1.png...: the made-up game and streamers of the README.
  static var demo: String?
  /// A picture from that folder as a card or a camera would send it.
  static func still(_ name: String, _ code: OSType) -> CVPixelBuffer? {
    guard let demo, let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: demo + "/" + name) as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return nil }
    var a: CVPixelBuffer?, b: CVPixelBuffer?, t: VTPixelTransferSession?; let o = [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary
    CVPixelBufferCreate(nil, i.width, i.height, kCVPixelFormatType_32BGRA, o, &a); CVPixelBufferCreate(nil, i.width, i.height, code, o, &b); guard let a, let b else { return nil }; CVPixelBufferLockBaseAddress(a, [])
    CGContext(data: CVPixelBufferGetBaseAddress(a), width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(a), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); CVPixelBufferUnlockBaseAddress(a, [])
    CVBufferSetAttachment(b, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate); VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &t); guard let t, VTPixelTransferSessionTransferImage(t, from: a, to: b) == noErr else { return nil }; return b }
  private let q = DispatchQueue(label: "sim", qos: .userInteractive), sq = DispatchQueue(label: "sim.sound", qos: .userInteractive); private var timer: DispatchSourceTimer?, tone: DispatchSourceTimer?, scene: Scene!, refusals = 0
  init(device: MTLDevice, story: String, game: Double) { self.device = device; self.story = story; self.game = game; connected = story != "none" }
  func cards() -> [Card] {
    var phone = Card(id: "phone", name: "iPhone Camera"); phone.isPhoneOrBuiltIn = true
    return [phone] + (connected ? [Card(id: "sim", name: story == "unsure" ? "Mystery Device" : "Demo Card", vendor: story == "unsure" ? 1 : 0x345f, product: 0x2130)] : []) }
  func modes(_ c: Card) -> [Mode] {
    let hd = [Mode(width: 1920, height: 1080, rate: 60, code: "yuvs"), Mode(width: 1280, height: 720, rate: 60, code: "420v"), Mode(width: 1920, height: 1080, rate: 30, code: "yuvs")]
    switch story { case "4k": return [Mode(width: 3840, height: 2160, rate: 60, code: "420v")] + hd; case "hdr": return [Mode(width: 1920, height: 1080, rate: 60, code: "x420")]; case "usb2", "usb2direct": return Array(hd.dropFirst()); default: return hd } }
  func link(_ c: Card) -> Link { story == "usb2" ? .slowHub : story == "usb2direct" ? .slowDirect : .fast }
  func start(_ c: Card, _ m: Mode, run: Int, done: @escaping (String?) -> Void) { q.async { [self] in
    halt(); live = run; let codes = ["yuvs": kCVPixelFormatType_422YpCbCr8_yuvs, "x420": kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange]; scene = try! Scene(device: device, width: m.width, height: m.height, code: codes[m.code] ?? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    if story == "busy", refusals < 3 { refusals += 1; done(Model.inUse); return }
    done(nil); if story == "silent" { return }
    // A dozen pictures drawn once, then replayed, so the test signal itself costs almost nothing.
    let black = story == "black"; var loop: [CVPixelBuffer] = SimCard.still("game.png", kCVPixelFormatType_422YpCbCr8_yuvs).map { [$0] } ?? []
    if loop.isEmpty { loop = black ? [scene.frame(0, black: true)] : (0..<8).map { i in autoreleasepool { scene.frame(40 + Double(i < 5 ? i : 8 - i) * 60 / game, hdr: story == "hdr") } } }
    let pictures = loop
    // Fast driving for two seconds, then a scene where only something small moves: every one of those pictures counts.
    let crawl = story != "crawl" ? [] : (0..<8).map { i -> CVPixelBuffer in let b = scene.frame(40); CVPixelBufferLockBaseAddress(b, []); let p = CVPixelBufferGetBaseAddress(b)!, r = CVPixelBufferGetBytesPerRow(b); for y in 400..<424 { memset(p + y * r + 800 + i * 40, 200, 32) }; CVPixelBufferUnlockBaseAddress(b, []); return b }
    // Days that go wrong in the middle: the console loses power (for good, or for twelve seconds), the card's sound freezes.
    let tale = self.story, night = scene.frame(0, black: true), off = { (s: Double) in tale == "poweroff" ? s > 2 : tale == "powercut" && s > 2 && s < 14.5 }, frozen = { (s: Double) in tale == "nosound" || (tale == "freeze" && s > 2) || (tale == "thaw" && s < 12.5) }
    let t = DispatchSource.makeTimerSource(flags: .strict, queue: q), t0 = CACurrentMediaTime(); t.schedule(deadline: .now(), repeating: 1 / m.rate, leeway: .nanoseconds(0))
    t.setEventHandler { [self] in let now = CACurrentMediaTime(), k = Int((now - t0) * min(game, m.rate) + 0.02); onFrame?(!crawl.isEmpty && now - t0 > 2 ? crawl[k % 8] : off(now - t0) ? night : pictures[k % pictures.count], now, live) }; t.resume(); timer = t
    let d = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: 12, mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
    let s = DispatchSource.makeTimerSource(flags: .strict, queue: sq); s.schedule(deadline: .now(), repeating: 480.0 / 48000, leeway: .nanoseconds(0)); var pcm = [Int16](repeating: 0, count: 960), phase = 0.0
    s.setEventHandler { [self] in guard soundOpen else { return }; let age = CACurrentMediaTime() - t0; for i in 0..<480 { let v = black || off(age) ? 0 : frozen(age) ? -256 : // a real card sent this fixed number instead of zeros
        Int16(3000 * sin(phase)); phase += 2 * .pi * 440 / 48000; pcm[2 * i] = v; pcm[2 * i + 1] = v }
      pcm.withUnsafeMutableBytes { var l = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: 1920, mData: $0.baseAddress)); withUnsafeMutablePointer(to: &l) { onSound?(UnsafeMutableAudioBufferListPointer($0), d, 480) } } }
    let late = soundAfter; sq.async { self.soundThere = late == 0; self.soundOpen = late == 0 }; s.resume(); tone = s
    if late > 0 { sq.asyncAfter(deadline: .now() + late) { [self] in soundThere = true; DispatchQueue.main.async { self.onCards?() } } } } }
  func findSound() { sq.async { if self.soundThere { self.soundOpen = true } } }
  // MARK: Bad days, on purpose
  /// Frames no card should send, but some do: wrong layout, tiny, odd-sized, or a new size without warning.
  func strange(_ n: Int) { q.async { [self] in
    let kinds: [(Int, Int, OSType)] = [(2, 2, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange), (1919, 1079, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange), (640, 480, kCVPixelFormatType_422YpCbCr8), (320, 240, kCVPixelFormatType_32ARGB), (1280, 720, kCVPixelFormatType_422YpCbCr8_yuvs), (64, 4096, kCVPixelFormatType_32BGRA), (720, 576, kCVPixelFormatType_420YpCbCr8Planar)]
    let k = kinds[n % kinds.count]; var b: CVPixelBuffer?
    CVPixelBufferCreate(nil, k.0, k.1, k.2, [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &b); if let b { onFrame?(b, CACurrentMediaTime(), live) } } }
  /// The card goes quiet without saying so.
  func stall(_ seconds: Double) { q.async { Thread.sleep(forTimeInterval: seconds) } }
  func oddSound(_ n: Int) { sq.async { [self] in
    let kinds: [(Double, UInt32, UInt32, UInt32, UInt32)] = [(96000, 1, 16, 12, 2), (44100, 2, 32, 9, 8), (48000, 8, 24, 12, 24), (48000, 4, 16, 12, 8), (48000, 2, 32, 41, 4), (0, 0, 0, 0, 0)], k = kinds[n % kinds.count]
    let d = AudioStreamBasicDescription(mSampleRate: k.0, mFormatID: kAudioFormatLinearPCM, mFormatFlags: k.3, mBytesPerPacket: k.4, mFramesPerPacket: 1, mBytesPerFrame: k.4, mChannelsPerFrame: k.1, mBitsPerChannel: k.2, mReserved: 0)
    let raw = UnsafeMutableRawPointer.allocate(byteCount: 65536, alignment: 16); raw.initializeMemory(as: UInt8.self, repeating: 0, count: 65536); defer { raw.deallocate() }
    let planar = k.3 & 32 != 0, l = AudioBufferList.allocate(maximumBuffers: planar ? 2 : 1); defer { free(l.unsafeMutablePointer) }
    for i in 0..<l.count { l[i] = AudioBuffer(mNumberChannels: planar ? 1 : k.1, mDataByteSize: 480 * k.4, mData: raw + i * 32768) }; onSound?(l, d, 480) } }
  private func halt() { timer?.cancel(); tone?.cancel(); timer = nil; tone = nil }
  func stop() { q.async { self.halt() } }
  func plug(_ on: Bool) { connected = on; if !on { stop() }; DispatchQueue.main.async { self.onCards?() } }
}
