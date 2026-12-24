import AVFoundation

/// Capture cards that follow the USB video standard appear to macOS as cameras; no vendor driver is involved.
final class Capture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
  let session = AVCaptureSession(), queue = DispatchQueue(label: "capture", qos: .userInteractive)
  var onFrame: ((CVPixelBuffer, Double) -> Void)?
  private(set) var modeName = ""

  static func devices() -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified).devices
  }
  func start(_ d: AVCaptureDevice) throws {
    session.beginConfiguration(); defer { session.commitConfiguration() }
    session.inputs.forEach(session.removeInput); session.outputs.forEach(session.removeOutput)
    let i = try AVCaptureDeviceInput(device: d); guard session.canAddInput(i) else { throw NSError(domain: "Capture", code: 1, userInfo: [NSLocalizedDescriptionKey: "macOS refused this device"]) }
    session.addInput(i)
    // Highest rate up to 60, then most pixels, then an uncompressed format over a compressed one.
    func rate(_ f: AVCaptureDevice.Format) -> Double { min(60, f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0).rounded() }
    func area(_ f: AVCaptureDevice.Format) -> Int { let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription); return Int(s.width) * Int(s.height) }
    func raw(_ f: AVCaptureDevice.Format) -> Int { [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr8, kCVPixelFormatType_422YpCbCr8_yuvs].contains(CMFormatDescriptionGetMediaSubType(f.formatDescription)) ? 1 : 0 }
    if let f = d.formats.max(by: { (rate($0), area($0), raw($0)) < (rate($1), area($1), raw($1)) }), let r = f.videoSupportedFrameRateRanges.max(by: { $0.maxFrameRate < $1.maxFrameRate }) {
      try d.lockForConfiguration(); d.activeFormat = f; d.activeVideoMinFrameDuration = r.minFrameDuration; d.unlockForConfiguration()
      let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription); modeName = "\(d.localizedName)  \(s.width)×\(s.height) @ \(Int(r.maxFrameRate.rounded()))"
    }
    let o = AVCaptureVideoDataOutput(); o.alwaysDiscardsLateVideoFrames = true
    o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferMetalCompatibilityKey as String: true]
    o.setSampleBufferDelegate(self, queue: queue); guard session.canAddOutput(o) else { return }; session.addOutput(o)
    // The card's sound is a separate device with the same name.
    if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, let a = AVCaptureDevice.DiscoverySession(deviceTypes: [.external, .microphone], mediaType: .audio, position: .unspecified).devices.first(where: { $0.localizedName == d.localizedName || $0.modelID == d.modelID }),
       let ai = try? AVCaptureDeviceInput(device: a), session.canAddInput(ai) {
      session.addInput(ai); let p = AVCaptureAudioPreviewOutput(); p.volume = 1; if session.canAddOutput(p) { session.addOutput(p) }
    }
  }
  func run() { queue.async { self.session.startRunning() } }
  func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }
  func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
    if let b = CMSampleBufferGetImageBuffer(s) { onFrame?(b, CACurrentMediaTime()) }
  }
}
