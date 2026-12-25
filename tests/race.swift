// How long from a frame's arrival until it is on screen? The same frames go through this app and through Apple's own
// video layer; ScreenCaptureKit, which knows neither, says when each flash appeared.
import AVFoundation
import AppKit
import ScreenCaptureKit

final class Watch: NSObject, SCStreamOutput { let lock = NSLock(); var seen: [(Double, Bool)] = []
  func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
    guard let i = CMSampleBufferGetImageBuffer(b), let a = (CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first, let d = a[.displayTime] as? UInt64 else { return }
    CVPixelBufferLockBaseAddress(i, .readOnly); let p = CVPixelBufferGetBaseAddress(i)!.assumingMemoryBound(to: UInt8.self), v = p[CVPixelBufferGetHeight(i) / 2 * CVPixelBufferGetBytesPerRow(i) + CVPixelBufferGetWidth(i) / 2 * 4 + 1]; CVPixelBufferUnlockBaseAddress(i, .readOnly)
    let t = CMClockMakeHostTimeFromSystemUnits(d).seconds; lock.withLock { if seen.last?.1 != (v > 128) { seen.append((t, v > 128)) } } } }
final class LayerView: NSView { let l: CALayer; init(_ l: CALayer) { self.l = l; super.init(frame: .zero); wantsLayer = true }; required init?(coder: NSCoder) { fatalError() }; override func makeBackingLayer() -> CALayer { l } }
func cpu() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }

@main struct Race { static func main() { let a = NSApplication.shared; a.setActivationPolicy(.accessory); Task { @MainActor in do { try await go() } catch { print("race: \(error.localizedDescription)"); exit(2) } }; a.run() }
  @MainActor static func go() async throws {
    setvbuf(stdout, nil, _IOLBF, 0); let who = CommandLine.arguments[1], seconds = 10.0
    let e = try Engine(shaders: String(contentsOfFile: "Sources/Core/Shaders.metal", encoding: .utf8)), player = Player(engine: e), apple = AVSampleBufferDisplayLayer()
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540), styleMask: CommandLine.arguments.contains("titled") ? [.titled, .closable, .resizable, .fullSizeContentView] : .borderless, backing: .buffered, defer: false); w.level = .floating; w.titlebarAppearsTransparent = true; if CommandLine.arguments.contains("square") { w.hasShadow = false }; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; w.ignoresMouseEvents = true; w.isReleasedWhenClosed = false
    let v = LayerView(who == "apple" ? apple : player.layer); w.contentView = v; w.center(); w.orderFrontRegardless()
    if who != "apple" { player.settings.rate = who == "gta" ? 60 : 0; player.settings.steady = who == "smooth"; player.settings.prompt = who == "ours"; player.layer.drawableSize = CGSize(width: 1920, height: 1080); if CommandLine.arguments.contains("two") { player.layer.maximumDrawableCount = 2 }; player.startForTests(v) }
    func flat(_ y: UInt8, _ n: Int) -> CVPixelBuffer { var b: CVPixelBuffer!; CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &b); CVPixelBufferLockBaseAddress(b, [])
      let p = CVPixelBufferGetBaseAddressOfPlane(b, 0)!, r = CVPixelBufferGetBytesPerRowOfPlane(b, 0); memset(p, Int32(y), r * 1080); for j in 0..<1080 { memset(p + j * r, Int32(60 + (n * 40 + j) % 120), 200) }; memset(CVPixelBufferGetBaseAddressOfPlane(b, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(b, 1) * 540); CVPixelBufferUnlockBaseAddress(b, []); return b }
    let dark = (0..<6).map { flat(30, $0) }, light = (0..<6).map { flat(225, $0) } // a moving strip at the edge, so every frame is new
    let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true); guard let mine = all.windows.first(where: { $0.windowID == CGWindowID(w.windowNumber) }) else { print("race: window not found"); exit(2) }
    let c = SCStreamConfiguration(); c.width = 96; c.height = 54; c.pixelFormat = kCVPixelFormatType_32BGRA; c.minimumFrameInterval = CMTime(value: 1, timescale: 240); c.queueDepth = 6; c.showsCursor = false
    let watch = Watch(), s = SCStream(filter: SCContentFilter(desktopIndependentWindow: mine), configuration: c, delegate: nil); try s.addStreamOutput(watch, type: .screen, sampleHandlerQueue: DispatchQueue(label: "watch")); try await s.startCapture()
    var sent: [(Double, Bool)] = [], n = 0, on = false, next = 30; let q = DispatchQueue(label: "feed", qos: .userInteractive), t = DispatchSource.makeTimerSource(flags: .strict, queue: q), c0 = cpu(), t0 = CACurrentMediaTime()
    // 59.94 against a 60 or 120 Hz screen, so every possible phase is met
    t.schedule(deadline: .now(), repeating: 1 / 59.94, leeway: .nanoseconds(0)); t.setEventHandler { let now = CACurrentMediaTime(); if n == next { on.toggle(); next += 13 + n % 5; sent.append((now, on)) }; let b = (on ? light : dark)[n % 6]; n += 1
      if who == "apple" { var f: CMVideoFormatDescription!; CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: b, formatDescriptionOut: &f); var i = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMTime(seconds: now, preferredTimescale: 1_000_000), decodeTimeStamp: .invalid), sb: CMSampleBuffer!; CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: b, formatDescription: f, sampleTiming: &i, sampleBufferOut: &sb)
        let at = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true)!, d = unsafeBitCast(CFArrayGetValueAtIndex(at, 0), to: CFMutableDictionary.self); CFDictionarySetValue(d, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()); apple.sampleBufferRenderer.enqueue(sb) }
      else { player.submit(b, at: now, run: 1) } }; t.resume()
    try await Task.sleep(for: .seconds(seconds)); t.cancel(); let used = (cpu() - c0) / (CACurrentMediaTime() - t0) * 100; try await Task.sleep(for: .seconds(0.3)); try await s.stopCapture(); w.close()
    let seen = watch.lock.withLock { watch.seen }; var d: [Double] = []; for (at, v) in q.sync(execute: { sent }) { if let hit = seen.first(where: { $0.0 > at && $0.1 == v }), hit.0 - at < 0.2 { d.append((hit.0 - at) * 1e3) } }; d.sort()
    guard d.count > 15 else { print("race \(who): only \(d.count) flashes seen"); exit(2) }
    print(String(format: "%@ delay p50 %.1f p95 %.1f max %.1f ms, %d of %d flashes, cpu %.1f%%", who, d[d.count / 2], d[d.count * 95 / 100], d.last!, d.count, sent.count, used)); if who != "apple" { let r = player.take(), g = zip(r.shown.dropFirst(61), r.shown.dropFirst(60)).map { ($0 - $1) * 1e3 }.sorted(), y = r.delay.sorted(), w = r.waited.sorted(); print(String(format: "   system says: delay p50 %.1f p95 %.1f, gap p50 %.2f p99 %.2f, dropped %d, late %d, waited for its turn p50 %.1f p95 %.1f max %.1f", y[y.count/2], y[y.count*95/100], g[g.count/2], g[g.count*99/100], r.dropped, r.late, w[w.count/2], w[w.count*95/100], w.last!)); if let o = ProcessInfo.processInfo.environment["TRACE"] { try? r.waited.map { String(format: "%.1f", $0) }.joined(separator: "\n").write(toFile: o, atomically: true, encoding: .utf8) } }; exit(0)
  }
}
