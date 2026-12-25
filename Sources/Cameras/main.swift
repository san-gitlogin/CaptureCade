import AVFoundation
import Foundation

// The camera helper. macOS holds up every capture of an app for about a second while one of them starts. Cameras live in a
// process of their own, so that the game never notices. It ends with the app, and then every camera is off.

final class Eye: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
  let id: String, news: CameraNews; private let session = AVCaptureSession(), control: DispatchQueue, frames: DispatchQueue; private var wanted = true, waiting = 0, tokens: [NSObjectProtocol] = []; private let lock = NSLock()
  init(_ id: String, _ n: CameraNews) { self.id = id; news = n; control = DispatchQueue(label: "camera \(id)"); frames = DispatchQueue(label: "pictures \(id)", qos: .userInitiated); super.init()
    for e in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] { tokens.append(NotificationCenter.default.addObserver(forName: e, object: session, queue: nil) { [weak self] _ in self?.stumble() }) }
    tokens.append(NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: nil) { [weak self] x in guard let self, (x.object as? AVCaptureDevice)?.uniqueID == self.id else { return }; self.phone = self.phone || (x.object as? AVCaptureDevice)?.isContinuityCamera == true; self.news.state(self.id, "gone") }) }
  /// An iPhone is only ever started because someone asked for it. Trying again by itself would undo a Pause or a Disconnect on the phone.
  private var phone = false
  private func stumble() { news.state(id, "trouble"); if phone { return }; control.asyncAfter(deadline: .now() + 2) { [weak self] in guard let self, self.wanted else { return }; self.run() } }
  func start() { control.async { self.run() } }
  private func run() {
    guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { news.state(id, "denied"); return } // never asks: only the app itself does
    guard let d = AVCaptureDevice(uniqueID: id) else { news.state(id, "gone"); return }
    phone = d.isContinuityCamera; session.beginConfiguration(); session.inputs.forEach(session.removeInput); session.outputs.forEach(session.removeOutput); let o = AVCaptureVideoDataOutput()
    guard let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) else { session.commitConfiguration(); stumble(); return }
    session.addInput(i); session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high // a camera beside a game needs no more; the device is not locked, so other apps can use it too
    guard session.canAddOutput(o) else { session.commitConfiguration(); stumble(); return }; session.addOutput(o); o.alwaysDiscardsLateVideoFrames = true
    o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]; o.setSampleBufferDelegate(self, queue: frames)
    if let c = o.connection(with: .video), c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = false }
    session.commitConfiguration(); session.startRunning(); news.state(id, session.isRunning ? "on" : "trouble") }
  func stop() { wanted = false; tokens.forEach(NotificationCenter.default.removeObserver); control.async { self.session.stopRunning() } }
  func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
    guard let b = CMSampleBufferGetImageBuffer(s), let u = CVPixelBufferGetIOSurface(b)?.takeUnretainedValue() else { return }
    guard lock.withLock({ if waiting >= 2 { return false }; waiting += 1; return true }) else { return } // the app is busy: this picture is history
    news.picture(id, unsafeBitCast(u, to: IOSurface.self)) { [self] in withExtendedLifetime(b) {}; lock.withLock { waiting -= 1 } } }
}

final class Helper: NSObject, NSXPCListenerDelegate, CameraWork {
  private var eyes: [String: Eye] = [:], news: CameraNews?; private let q = DispatchQueue(label: "helper")
  func listener(_ l: NSXPCListener, shouldAcceptNewConnection c: NSXPCConnection) -> Bool {
    c.exportedInterface = NSXPCInterface(with: CameraWork.self); c.exportedObject = self; c.remoteObjectInterface = NSXPCInterface(with: CameraNews.self); c.invalidationHandler = { exit(0) }; c.interruptionHandler = { exit(0) }; c.resume()
    news = c.remoteObjectProxyWithErrorHandler { _ in } as? CameraNews; return true }
  func begin(_ id: String) { q.async { guard let n = self.news else { return }; self.eyes[id]?.stop(); let e = Eye(id, n); self.eyes[id] = e; e.start() } }
  func end(_ id: String) { q.async { self.eyes.removeValue(forKey: id)?.stop() } }
  func effects() { DispatchQueue.main.async { AVCaptureDevice.showSystemUserInterface(.videoEffects) } }
}
let helper = Helper(), listener = NSXPCListener.service(); listener.delegate = helper; listener.resume()
