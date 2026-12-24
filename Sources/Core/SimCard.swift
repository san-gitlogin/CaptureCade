import AudioToolbox
import AVFoundation
import CoreAudio
import QuartzCore

/// A pretend card for tests and for looking at every screen: same interface as the real one, including its bad days.
final class SimCard: CardSource {
  var onFrame: ((CVPixelBuffer, Double) -> Void)?, onSound: ((UnsafeMutableAudioBufferListPointer, AudioStreamBasicDescription, Int) -> Void)?, onCards: (() -> Void)?, onTrouble: ((String) -> Void)?
  let device: MTLDevice, story: String; var connected: Bool, game: Double
  private let q = DispatchQueue(label: "sim", qos: .userInteractive), sq = DispatchQueue(label: "sim.sound", qos: .userInteractive); private var timer: DispatchSourceTimer?, tone: DispatchSourceTimer?, scene: Scene!, count = 0, phase = 0.0
  init(device: MTLDevice, story: String, game: Double) { self.device = device; self.story = story; self.game = game; connected = story != "none" }
  func cards() -> [Card] {
    var phone = Card(id: "phone", name: "iPhone Camera"); phone.isPhoneOrBuiltIn = true
    return [phone] + (connected ? [Card(id: "sim", name: story == "unsure" ? "Mystery Device" : "Demo Card", vendor: story == "unsure" ? 1 : 0x345f, product: 0x2130)] : []) }
  func modes(_ c: Card) -> [Mode] {
    let hd = [Mode(width: 1920, height: 1080, rate: 60, code: "yuvs"), Mode(width: 1280, height: 720, rate: 60, code: "420v"), Mode(width: 1920, height: 1080, rate: 30, code: "yuvs")]
    switch story { case "4k": return [Mode(width: 3840, height: 2160, rate: 60, code: "420v")] + hd; case "hdr": return [Mode(width: 1920, height: 1080, rate: 60, code: "x420")]; case "usb2": return Array(hd.dropFirst()); default: return hd } }
  func slowLink(_ c: Card) -> Bool { story == "usb2" }
  func start(_ c: Card, _ m: Mode, done: @escaping (String?) -> Void) { q.async { [self] in
    halt(); let codes = ["yuvs": kCVPixelFormatType_422YpCbCr8_yuvs, "x420": kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange]; scene = try! Scene(device: device, width: m.width, height: m.height, code: codes[m.code] ?? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    done(nil); if story == "silent" { return }
    // A dozen pictures drawn once, then replayed, so the test signal itself costs almost nothing.
    let black = story == "black", loop = black ? [scene.frame(0, black: true)] : (0..<8).map { i in autoreleasepool { scene.frame(40 + Double(i < 5 ? i : 8 - i) * 60 / game, hdr: story == "hdr") } }
    let t = DispatchSource.makeTimerSource(flags: .strict, queue: q), t0 = CACurrentMediaTime(); t.schedule(deadline: .now(), repeating: 1 / m.rate, leeway: .nanoseconds(0))
    t.setEventHandler { [self] in let now = CACurrentMediaTime(), k = Int((now - t0) * min(game, m.rate) + 0.02); onFrame?(loop[k % loop.count], now) }; t.resume(); timer = t
    let d = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: 12, mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
    let s = DispatchSource.makeTimerSource(flags: .strict, queue: sq); s.schedule(deadline: .now(), repeating: 480.0 / 48000, leeway: .nanoseconds(0)); var pcm = [Int16](repeating: 0, count: 960)
    s.setEventHandler { [self] in for i in 0..<480 { let v = black ? 0 : Int16(3000 * sin(phase)); phase += 2 * .pi * 440 / 48000; pcm[2 * i] = v; pcm[2 * i + 1] = v }
      pcm.withUnsafeMutableBytes { var l = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: 1920, mData: $0.baseAddress)); withUnsafeMutablePointer(to: &l) { onSound?(UnsafeMutableAudioBufferListPointer($0), d, 480) } } }
    s.resume(); tone = s } }
  private func halt() { timer?.cancel(); tone?.cancel(); timer = nil; tone = nil }
  func stop() { q.async { self.halt() } }
  func plug(_ on: Bool) { connected = on; if !on { stop() }; DispatchQueue.main.async { self.onCards?() } }
}
