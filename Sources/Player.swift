import AppKit
import CoreVideo
import Metal
import QuartzCore

/// Takes frames from any source and puts them on screen. Newest frame wins; nothing queues up behind a slow GPU.
final class Player: NSObject {
  let engine: Engine, layer = CAMetalLayer()
  var generate = true, upscale = true
  private let slots = DispatchSemaphore(value: 2)
  private var lastSample: [UInt8] = [], lastNew = 0.0, lock = NSLock()
  struct Stats { var frames = 0, made = 0, repeats = 0, dropped = 0; var gpu: [Double] = [], scale: [Double] = [], shown: [Double] = [], delay: [Double] = [] }
  private var stats = Stats()

  init(engine: Engine) {
    self.engine = engine; super.init()
    layer.device = engine.device; layer.pixelFormat = .bgra8Unorm; layer.framebufferOnly = false; layer.maximumDrawableCount = 2
    layer.colorspace = CGColorSpace(name: CGColorSpace.itur_709); layer.allowsNextDrawableTimeout = true; layer.isOpaque = true
  }
  func takeStats() -> Stats { lock.withLock { let s = stats; stats = Stats(); return s } }
  private func note(_ f: (inout Stats) -> Void) { lock.withLock { f(&stats) } }

  /// A 30 fps game inside a 60 Hz signal sends each picture twice. Compares about 2000 luma points, a few microseconds.
  private func isRepeat(_ b: CVPixelBuffer) -> Bool {
    CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddressOfPlane(b, 0) else { return false }
    let w = CVPixelBufferGetWidthOfPlane(b, 0), h = CVPixelBufferGetHeightOfPlane(b, 0), r = CVPixelBufferGetBytesPerRowOfPlane(b, 0)
    let p = base.assumingMemoryBound(to: UInt8.self); var s = [UInt8](); s.reserveCapacity(2048)
    for j in 0..<36 { let row = p + (h * (2 * j + 1) / 72) * r; for i in 0..<56 { s.append(row[w * (2 * i + 1) / 112]) } }
    defer { lastSample = s }
    guard s.count == lastSample.count else { return false }
    var changed = 0; for i in 0..<s.count where abs(Int(s[i]) - Int(lastSample[i])) > 3 { changed += 1 }
    return changed < 4
  }

  /// Call from one serial queue. `arrival` is host time in seconds.
  func submit(_ b: CVPixelBuffer, arrival: Double) {
    note { $0.frames += 1 }
    let gap = arrival - lastNew
    if isRepeat(b), gap < 0.5 { note { $0.repeats += 1 }; return }
    guard slots.wait(timeout: .now()) == .success else { note { $0.dropped += 1 }; return }
    lastNew = arrival
    if gap > 0.06 { engine.reset() } // a pause or a lost signal: never invent a frame across it
    let make = generate && refresh < gap * 0.75 // a 60 Hz screen cannot show the extra frames, so do not make them
    guard let work = engine.queue.makeCommandBuffer(), let r = engine.process(b, into: work, generate: make) else { slots.signal(); note { $0.dropped += 1 }; return }
    let mid = gap > 0.012 ? r.mid : nil
    work.addCompletedHandler { [weak self] c in guard let self else { return }
      self.slots.signal(); self.note { $0.gpu.append((c.gpuEndTime - c.gpuStartTime) * 1e3); if mid != nil { $0.made += 1 } } }
    work.commit()
    lock.withLock {
      if let mid { waiting.append(Picture(texture: mid, due: arrival, arrival: nil)) }
      waiting.append(Picture(texture: r.frame, due: arrival + (mid == nil ? 0 : gap / 2), arrival: arrival))
      if waiting.count > 3 { waiting.removeFirst(waiting.count - 3) }
    }
  }

  // MARK: Screen side: one picture per refresh, driven by the display's own clock.
  private struct Picture { let texture: MTLTexture, due: Double, arrival: Double? }
  private var waiting: [Picture] = [], refresh = 1.0 / 120, lastTarget = 0.0

  private var clock: CADisplayLink?
  /// On: shows each picture as soon as it can, about 25 ms sooner. Off: perfectly even spacing.
  var lowDelay = true { didSet { layer.displaySyncEnabled = !lowDelay } }

  /// The view's own link, so the clock follows the window to another screen.
  func startDisplay(_ view: NSView) {
    layer.displaySyncEnabled = !lowDelay
    let c = view.displayLink(target: self, selector: #selector(tick(_:))); c.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); clock = c
    let t = Thread { c.add(to: .current, forMode: .default); RunLoop.current.run() }
    t.qualityOfService = .userInteractive; t.name = "display"; t.start()
  }
  @objc private func tick(_ c: CADisplayLink) { show(target: c.targetTimestamp) { self.layer.nextDrawable() } }
  private func show(target: Double, _ drawable: () -> CAMetalDrawable?) {
    let now = CACurrentMediaTime()
    let p: Picture? = lock.withLock {
      let step = target - lastTarget; lastTarget = target; if step > 0.004, step < 0.05 { refresh += (step - refresh) * 0.1 }
      while waiting.count > 1, waiting[1].due < now - refresh * 0.75 { waiting.removeFirst() } // fell behind: skip to the current one
      guard let f = waiting.first, f.due <= now + 0.001 else { return nil }
      return waiting.removeFirst()
    }
    guard let p, let d = drawable(), let cb = engine.queue.makeCommandBuffer() else { return }
    engine.present(p.texture, to: d.texture, in: cb, upscale: upscale)
    d.addPresentedHandler { [weak self] d in guard d.presentedTime > 0 else { return }
      self?.note { $0.shown.append(d.presentedTime); if let a = p.arrival { $0.delay.append((d.presentedTime - a) * 1e3) } } }
    cb.addCompletedHandler { [weak self] c in self?.note { $0.scale.append((c.gpuEndTime - c.gpuStartTime) * 1e3) } }
    cb.present(d); cb.commit()
  }
}
