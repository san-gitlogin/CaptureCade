import CoreVideo
import Metal
import QuartzCore

/// Takes captured frames on one thread and puts pictures on screen from another, driven by the display's own clock.
/// Nothing ever queues up behind a slow moment: the newest picture wins.
final class Player: NSObject {
  let engine: Engine, layer = CAMetalLayer()
  /// Tests only: repeats the GPU work this many extra times, to stand in for a slower chip.
  var burden = 0
  /// Most pictures per second to show. 0 leaves the game's own rate alone.
  var rate = 60.0 { didSet { lock.withLock { pacer.clear() } } }
  var lowDelay = true { didSet { sync() } }
  /// Apple's enlarger: a slightly different look for about five times the graphics work and 125 MB.
  var metalFX = false { didSet { redraw() } }
  /// Off while nobody can see the window: no GPU work at all.
  var visible = true { didSet { lock.withLock { pacer.clear() }; clock?.isPaused = !visible } }
  var onSize: ((Int, Int) -> Void)?

  struct Report {
    var frames = 0, new = 0, repeats = 0, made = 0, dropped = 0, shown: [Double] = [], delay: [Double] = [], gpu = 0.0, late = 0, arrivals: [Double] = []
  }
  private(set) var brightest = 0, level = Governor.Level.full, picture = (0, 0), code = ""
  private var report = Report(), pacer = Pacer<Engine.Motion>(), governor = Governor(), lock = NSLock(), clock: CADisplayLink?
  private let room = DispatchSemaphore(value: 2)
  private var reference: [UInt8] = [], line = 0, seen = (0, 0, OSType(0)), typical = 0.0, lastNew = 0.0, darkFrames = 0, looked = 0
  private var fit: (Int, Int)?, fitWanted: (Int, Int)?, fitSince = 0.0, ratio = 16.0 / 9, dynamic = Engine.Dynamic.standard, last: (Engine.Motion, Double)?

  init(engine: Engine) {
    self.engine = engine; super.init()
    layer.device = engine.device; layer.pixelFormat = .bgra8Unorm; layer.framebufferOnly = false; layer.maximumDrawableCount = 2; layer.isOpaque = true
    layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB) // consoles are made for screens, not for the BT.709 camera curve
    sync()
  }
  private func sync() {
    #if os(macOS) || targetEnvironment(macCatalyst)
    layer.displaySyncEnabled = !lowDelay
    #endif
  }
  func take() -> Report { lock.withLock { let r = report; report = Report(); return r } }
  private func note(_ f: (inout Report) -> Void) { lock.withLock { f(&report) } }
  func limit(_ l: Governor.Level) { lock.withLock { governor.floor = l } }
  /// A different card or mode: nothing learned from the old one applies.
  func reset() { lock.withLock { pacer = Pacer(); last = nil }; reference = []; lastNew = 0; typical = 0; darkFrames = 0; looked = 0; engine.fullRange = false; engine.forget() }

  /// Compares about 130 lines with the last new picture. Repeats cost nothing further.
  private func look(_ b: CVPixelBuffer) -> Bool {
    CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    let code = CVPixelBufferGetPixelFormatType(b), planar = CVPixelBufferIsPlanar(b), w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b)
    guard let base = planar ? CVPixelBufferGetBaseAddressOfPlane(b, 0) : CVPixelBufferGetBaseAddress(b) else { return false }
    let row = planar ? CVPixelBufferGetBytesPerRowOfPlane(b, 0) : CVPixelBufferGetBytesPerRow(b)
    let wide = code == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange || code == kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange, rgb = code == kCVPixelFormatType_32BGRA
    let packed = !planar && !rgb, bytes = w * (rgb ? 4 : packed || wide ? 2 : 1), every = h > 1200 ? 16 : 8
    guard row >= bytes else { return false }
    if seen != (w, h, code) { seen = (w, h, code); reference = [] }
    let p = base.assumingMemoryBound(to: UInt8.self), step = packed ? 2 : rgb ? 4 : 1, at = code == kCVPixelFormatType_422YpCbCr8 || rgb ? 1 : 0
    let r = reference.withUnsafeBufferPointer { sc_look(p, row, bytes, Int32(h), Int32(every), Int32(line), Int32(step), Int32(at), wide, $0.baseAddress.flatMap { reference.isEmpty ? nil : $0 }) }
    brightest = Int(r.brightest); looked += 1
    if !rgb, !wide, !engine.fullRange { // black in TV range is 16; a picture that keeps going well below is computer range
      darkFrames = Double(r.outOfRange) > Double(r.luma) * 0.01 ? darkFrames + 1 : 0; if darkFrames > 20 { engine.fullRange = true }
    }
    let changed = Double(r.changed), noise = max(16, typical * 0.02), same = !reference.isEmpty && changed <= noise
    if !same {
      typical += (changed - typical) * 0.1; line = (line + 3) % every
      let n = ((h - line + every - 1) / every) * bytes; if reference.count != n { reference = [UInt8](repeating: 0, count: n) }
      reference.withUnsafeMutableBufferPointer { _ = sc_keep(p, row, bytes, Int32(h), Int32(every), Int32(line), $0.baseAddress!) }
    }
    return same
  }

  /// Call from one serial queue. `now` is host time in seconds.
  func submit(_ b: CVPixelBuffer, at now: Double) { autoreleasepool { accept(b, now) } }
  private func accept(_ b: CVPixelBuffer, _ now: Double) {
    let same = look(b); let gap: Double = lock.withLock { report.frames += 1; report.arrivals.append(now); pacer.heard(now); return pacer.gap(now) }
    if same, now - lastNew < 0.5 { note { $0.repeats += 1 }; return }
    let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b)
    if picture != (w, h) { picture = (w, h); code = b.fourCC; ratio = b.displayRatio; onSize?(w, h) }
    lastNew = now; guard visible else { return }
    guard room.wait(timeout: .now()) == .success else { note { $0.dropped += 1 }; engine.forget(); return }
    let (level, wanted) = lock.withLock { (governor.level, fit) }
    let n = level == .plain ? 1 : lock.withLock { pacer.pictures(for: gap, upTo: rate) }
    // Keep the motion search warm while filling is likely, so the first pair after a repeat is ready.
    let motion = rate > 0 && level < .plain && lock.withLock { pacer.pictures(for: 0.034, upTo: rate) > 1 && (n > 1 || report.repeats > 0 || pacer.signal > 0.03) }
    guard let work = engine.queue.makeCommandBuffer(), let m = engine.take(b, into: work, fit: wanted, motion: motion, search: level == .full ? 960 : 640) else { room.signal(); note { $0.dropped += 1 }; return }
    if burden > 0 { engine.burn(burden, m, in: work) }
    work.addCompletedHandler { [weak self] c in guard let self else { return }; self.room.signal(); self.note { $0.gpu += c.gpuEndTime - c.gpuStartTime } }
    work.commit()
    lock.withLock { report.new += 1; pacer.add(m, at: now, gap: gap, count: m.flow == nil ? 1 : n) }
  }

  // MARK: Screen side

  func attach(_ c: CADisplayLink) {
    c.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); clock = c; c.isPaused = !visible
    let t = Thread { c.add(to: .current, forMode: .default); RunLoop.current.run() }; t.qualityOfService = .userInteractive; t.name = "display"; t.start()
  }
  func detach() { clock?.invalidate(); clock = nil }
  /// Repaints the last picture, for a resized window or a changed setting while the game stands still.
  func redraw() { lock.withLock { if let last { pacer.add(last.0, at: CACurrentMediaTime(), gap: 0, count: 1) } } }

  @objc func tick(_ c: CADisplayLink) { autoreleasepool { refresh(c) } }
  private func refresh(_ c: CADisplayLink) {
    let now = CACurrentMediaTime(), size = layer.drawableSize
    let step: Pacer<Engine.Motion>.Step? = lock.withLock {
      let d = c.targetTimestamp - c.timestamp; if d > 0.004, d < 0.05 { pacer.refresh += (d - pacer.refresh) * 0.1 }
      // Follow the window size once it has stopped changing; every change restarts the motion history.
      let s = min(size.width / ratio, size.height), want = (Int(s * ratio), Int(s)); if fitWanted?.0 != want.0 { fitWanted = want; fitSince = now } else if now - fitSince > 0.3 { fit = want }
      return pacer.tick(now)
    }
    guard let step, size.width >= 16, size.height >= 16 else { return }
    use(step.content.dynamic)
    guard let d = layer.nextDrawable(), let cb = engine.queue.makeCommandBuffer() else { note { $0.dropped += 1 }; return }
    let best = lock.withLock { last = (step.content, step.t); level = governor.level; return metalFX && governor.level < .lightScaling }
    let made = step.t < 0.999 && step.content.flow != nil, t = engine.picture(step.content, at: step.t, in: cb)
    if burden > 0 { for _ in 0..<burden { _ = engine.picture(step.content, at: step.t, in: cb); engine.show(t, on: d.texture, in: cb, shape: ratio, best: best) } }
    engine.show(t, on: d.texture, in: cb, shape: ratio, best: best)
    d.addPresentedHandler { [weak self] x in guard x.presentedTime > 0 else { return }
      self?.note { $0.shown.append(x.presentedTime); if made { $0.made += 1 } else { $0.delay.append((x.presentedTime - step.arrival) * 1e3) } } }
    let deadline = c.targetTimestamp + 0.004
    cb.addCompletedHandler { [weak self] c in guard let self else { return }; let g = c.gpuEndTime - c.gpuStartTime, missed = c.gpuEndTime > deadline
      self.lock.withLock { self.report.gpu += g; if missed { self.report.late += 1 }; self.governor.finished(at: c.gpuEndTime, gpu: g, missed: missed) } }
    cb.present(d); cb.commit()
  }
  /// HDR signals go to the screen as HDR; the system fits them to what the display can do.
  private func use(_ d: Engine.Dynamic) {
    guard d != dynamic else { return }; dynamic = d
    layer.pixelFormat = d == .standard ? .bgra8Unorm : .bgr10a2Unorm
    layer.colorspace = CGColorSpace(name: d == .pq ? CGColorSpace.itur_2100_PQ : d == .hlg ? CGColorSpace.itur_2100_HLG : CGColorSpace.sRGB)
    layer.wantsExtendedDynamicRangeContent = d != .standard
    layer.edrMetadata = d == .pq ? .hdr10(minLuminance: 0.005, maxLuminance: 1000, opticalOutputScale: 100) : d == .hlg ? .hlg : nil
  }
}

extension CVPixelBuffer {
  var fourCC: String { let c = CVPixelBufferGetPixelFormatType(self); return String(bytes: [24, 16, 8, 0].map { UInt8((c >> $0) & 255) }, encoding: .ascii) ?? "\(c)" }
  /// Old consoles send 720 × 480 for a 4:3 screen.
  var displayRatio: Double { let w = Double(CVPixelBufferGetWidth(self)), h = Double(CVPixelBufferGetHeight(self)); return w == 720 && (h == 480 || h == 576) ? 4.0 / 3 : w / h }
}
