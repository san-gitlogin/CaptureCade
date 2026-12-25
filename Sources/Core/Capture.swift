import AudioToolbox
import AVFoundation
import CoreAudio
import QuartzCore
#if os(macOS)
import IOKit
#endif

/// Where pictures come from: a real card, or the simulated one used for tests.
protocol CardSource: AnyObject {
  var onFrame: ((CVPixelBuffer, Double, Int) -> Void)? { get set }
  var onSound: ((UnsafeMutableAudioBufferListPointer, AudioStreamBasicDescription, Int) -> Void)? { get set }
  var onCards: (() -> Void)? { get set }
  var onTrouble: ((String) -> Void)? { get set }
  func cards() -> [Card]
  func modes(_ c: Card) -> [Mode]
  func start(_ c: Card, _ m: Mode, run: Int, done: @escaping (String?) -> Void)
  func stop()
  /// Something was plugged in while this card plays: connect its sound if that is still missing.
  func findSound()
  func link(_ c: Card) -> Link
}

/// USB cards that follow the USB Video Class standard. macOS and iPadOS carry the driver, so there is nothing to install.
final class Capture: NSObject, CardSource, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
  var onFrame: ((CVPixelBuffer, Double, Int) -> Void)?, onSound: ((UnsafeMutableAudioBufferListPointer, AudioStreamBasicDescription, Int) -> Void)?, onCards: (() -> Void)?, onTrouble: ((String) -> Void)?
  private var live = 0 // capture thread
  /// Tests only: pretend the sound device has not appeared yet, as after a replug.
  static var deafUntil = 0.0
  private var session: AVCaptureSession?, playing: (card: Card, device: AVCaptureDevice)?, voice: (AVCaptureDeviceInput, AVCaptureAudioDataOutput)? // control queue
  private var locked: AVCaptureDevice?, tokens: [NSObjectProtocol] = []
  private let control = DispatchQueue(label: "card", qos: .userInitiated), pictures = DispatchQueue(label: "frames", qos: .userInteractive), sounds = DispatchQueue(label: "samples", qos: .userInteractive)

  override init() {
    super.init()
    for n in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
      tokens.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.onCards?() }) }
  }
  private func devices(_ t: AVMediaType) -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(deviceTypes: t == .video ? [.external] : [.microphone, .external], mediaType: t, position: .unspecified).devices }

  func cards() -> [Card] {
    devices(.video).map { d -> Card in
      let (v, p) = Card.ids(from: d.modelID); var c = Card(id: d.uniqueID, name: d.localizedName, vendor: v, product: p)
      c.isPhoneOrBuiltIn = d.isContinuityCamera || d.manufacturer == "Apple Inc." || d.modelID.hasPrefix("iPhone") || d.modelID.hasPrefix("iPad")
      #if os(macOS)
      c.isVirtual = d.transportType == 0x76697274 // 'virt'
      #endif
      return c }
  }
  func modes(_ c: Card) -> [Mode] {
    guard let d = devices(.video).first(where: { $0.uniqueID == c.id }) else { return [] }
    return d.formats.enumerated().flatMap { i, f in
      let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription), k = CMFormatDescriptionGetMediaSubType(f.formatDescription), code = String(bytes: [24, 16, 8, 0].map { UInt8((k >> $0) & 255) }, encoding: .ascii) ?? ""
      return f.videoSupportedFrameRateRanges.enumerated().flatMap { n, r in Mode.rates(from: r.minFrameRate, to: r.maxFrameRate).map { Mode(width: Int(s.width), height: Int(s.height), rate: $0, code: code, format: i, range: n) } } }
  }

  /// macOS says "Cannot Use V-Z632" for a card that another app holds, sometimes thrown and sometimes as a later notice.
  private func reason(_ e: Error, _ d: AVCaptureDevice) -> String {
    let c = (e as? AVError)?.code ?? AVError.Code(rawValue: (e as NSError).code)
    return c == .deviceLockedForConfigurationByAnotherProcess || c == .deviceInUseByAnotherApplication || c == .deviceAlreadyUsedByAnotherSession || (d.isConnected && d.isInUseByAnotherApplication) ? Model.inUse : "\(e.localizedDescription) (\((e as NSError).domain) \((e as NSError).code))" }
  func start(_ c: Card, _ m: Mode, run: Int, done: @escaping (String?) -> Void) { control.async { [self] in
    close(); pictures.sync { live = run }
    guard let d = devices(.video).first(where: { $0.uniqueID == c.id }), m.format < d.formats.count else { done("The card went away"); return }
    let s = AVCaptureSession(); s.beginConfiguration()
    do {
      let i = try AVCaptureDeviceInput(device: d); guard s.canAddInput(i) else { done("The system refused this card"); return }
      s.addInput(i)
      let o = AVCaptureVideoDataOutput(); o.alwaysDiscardsLateVideoFrames = true; o.setSampleBufferDelegate(self, queue: pictures)
      guard s.canAddOutput(o) else { done("The system refused this card"); return }; s.addOutput(o)
      // Keep the device locked while it runs: macOS may otherwise put its own idea of a format back when the session starts.
      try d.lockForConfiguration(); locked = d
      let f = d.formats[m.format], r = f.videoSupportedFrameRateRanges[min(m.range, f.videoSupportedFrameRateRanges.count - 1)]
      let pace = abs(m.rate - r.maxFrameRate) < 0.01 ? r.minFrameDuration : CMTime(value: 1000, timescale: CMTimeScale((m.rate * 1000).rounded()))
      d.activeFormat = f; d.activeVideoMinFrameDuration = pace; d.activeVideoMaxFrameDuration = pace
      // Ask for the card's own layout when the GPU can read it, so nothing is converted twice.
      let native = CMFormatDescriptionGetMediaSubType(f.formatDescription), offered = o.availableVideoPixelFormatTypes
      let pick = Engine.layouts.contains(native) && offered.contains(native) ? native : Engine.layouts.first(where: offered.contains) ?? kCVPixelFormatType_32BGRA
      o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: pick, kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]
      addSound(c, d, to: s)
    } catch {
      s.commitConfiguration(); unlock(); done(reason(error, d)); return }
    s.commitConfiguration(); session = s; playing = (c, d)
    for n in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
      tokens.append(NotificationCenter.default.addObserver(forName: n, object: s, queue: .main) { [weak self] x in
        guard let self else { return }; self.onTrouble?((x.userInfo?[AVCaptureSessionErrorKey] as? NSError).map { self.reason($0, d) } ?? Model.inUse) }) }
    s.startRunning()
    let now = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
    Log.write("asked for \(m.label) \(m.code); running \(now.width)x\(now.height) at \(String(format: "%.3f", 1 / max(0.001, d.activeVideoMinFrameDuration.seconds)))")
    done(s.isRunning ? nil : d.isInUseByAnotherApplication ? Model.inUse : "The card did not start")
    // Its sound may appear after its picture. That is announced, but an announcement can be early, so look again as well.
    for wait in [1.0, 3, 10] { control.asyncAfter(deadline: .now() + wait) { [weak self, weak s] in guard let self, let s, self.session === s else { return }; self.completeSound() } }
  } }
  func findSound() { control.async { self.completeSound() } }
  private func completeSound() {
    guard let s = session, let p = playing, s.isRunning else { return }
    if let v = voice { if v.0.device.isConnected { return }; s.beginConfiguration(); s.removeInput(v.0); s.removeOutput(v.1); s.commitConfiguration(); voice = nil; Log.write("sound device went away") }
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, sound(for: p.card, p.device) != nil else { return }
    s.beginConfiguration(); addSound(p.card, p.device, to: s); s.commitConfiguration()
  }
  /// Each reason for silence is written down on its own: they need different cures.
  private func addSound(_ c: Card, _ d: AVCaptureDevice, to s: AVCaptureSession) {
    voice = nil
    let allowed = AVCaptureDevice.authorizationStatus(for: .audio)
    guard allowed == .authorized else { Log.write("sound: microphone access is \(["not asked yet", "restricted", "denied"][min(2, allowed.rawValue)])"); return }
    guard let a = sound(for: c, d) else { Log.write("sound: no device belongs to this card; there are: \(devices(.audio).map { "\($0.localizedName) [\($0.modelID)]" }.joined(separator: ", "))"); return }
    do {
      let i = try AVCaptureDeviceInput(device: a); guard s.canAddInput(i) else { Log.write("sound: the session refused \(a.localizedName)"); return }
      s.addInput(i); let o = AVCaptureAudioDataOutput(); o.setSampleBufferDelegate(self, queue: sounds); guard s.canAddOutput(o) else { s.removeInput(i); Log.write("sound: the session refused an output"); return }
      s.addOutput(o); voice = (i, o); Log.write("sound from \(a.localizedName) [\(a.modelID)]")
    } catch { Log.write("sound: \(error.localizedDescription)") }
  }
  private func sound(for c: Card, _ d: AVCaptureDevice) -> AVCaptureDevice? {
    if CACurrentMediaTime() < Self.deafUntil { return nil }; let all = devices(.audio)
    #if os(macOS)
    if let l = d.linkedDevices.first(where: { $0.hasMediaType(.audio) }) { return l }
    return all.first { c.matches(soundModel: $0.modelID, name: $0.localizedName) } // never fall back to a microphone
    #else
    return all.first // iPadOS offers one input and routes it to the USB device itself
    #endif
  }
  private func unlock() { locked?.unlockForConfiguration(); locked = nil }
  private func close() { if tokens.count > 2 { tokens[2...].forEach(NotificationCenter.default.removeObserver); tokens.removeSubrange(2...) }; session?.stopRunning(); session = nil; playing = nil; voice = nil; unlock() }
  func stop() { control.async { self.close() } }

  private(set) static var lost = 0 // pictures the system threw away before we saw them
  func captureOutput(_ o: AVCaptureOutput, didDrop s: CMSampleBuffer, from c: AVCaptureConnection) { if CMSampleBufferGetFormatDescription(s).map(CMFormatDescriptionGetMediaType) == kCMMediaType_Video { Self.lost += 1 } }
  func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
    if let b = CMSampleBufferGetImageBuffer(s) { onFrame?(b, CACurrentMediaTime(), live); return }
    guard let f = CMSampleBufferGetFormatDescription(s), let d = CMAudioFormatDescriptionGetStreamBasicDescription(f)?.pointee else { return }
    try? s.withAudioBufferList { list, _ in onSound?(list, d, CMSampleBufferGetNumSamples(s)) }
  }

  func link(_ c: Card) -> Link {
    #if os(macOS)
    guard c.vendor != 0 else { return .fast }
    let q = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary; q["idVendor"] = c.vendor; q["idProduct"] = c.product
    let s = IOServiceGetMatchingService(kIOMainPortDefault, q); guard s != 0 else { return .fast }; defer { IOObjectRelease(s) }
    func number(_ k: String) -> Int? { IORegistryEntryCreateCFProperty(s, k as CFString, nil, 0)?.takeRetainedValue() as? Int }
    return Link.from(speed: number("Device Speed") ?? 9, location: UInt32(truncatingIfNeeded: number("locationID") ?? 0))
    #else
    return .fast
    #endif
  }
}

/// A small log that explains what happened with a card. It never holds pictures or sound.
enum Log {
  static let file: URL = { let d = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Logs/CaptureCade"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d.appendingPathComponent("log.txt") }()
  private static let q = DispatchQueue(label: "log", qos: .utility), stamp: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f }()
  static var on = true // tests stay out of the real log
  static func write(_ s: String) { guard on else { return }; q.async {
    if let n = try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int, n > 500_000 { try? FileManager.default.removeItem(at: file) }
    let line = Data("\(stamp.string(from: Date())) \(s)\n".utf8)
    if let h = try? FileHandle(forWritingTo: file) { h.seekToEndOfFile(); h.write(line); try? h.close() } else { try? line.write(to: file) } } }
}
