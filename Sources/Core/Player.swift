import CoreVideo
import Metal
import QuartzCore
#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
#endif

/// Takes captured frames on one thread and puts pictures on screen from another, driven by the display's own clock.
/// Nothing ever queues up behind a slow moment: the newest picture wins.
final class Player: NSObject {
  let engine: Engine, layer = CAMetalLayer()
  /// What the person or the system can change at any moment. Crosses threads only through `lock`.
  struct Settings: Equatable {
    /// Most pictures per second to show. 0 leaves the game's own rate alone.
    var rate = 60.0
    /// Apple's enlarger: a slightly different look for about five times the graphics work and 125 MB.
    var metalFX = false, colours = Engine.Colours.automatic
    /// Off while nobody can see the window: no GPU work at all.
    var visible = true
    /// Fast screen and lowest delay: send each picture at its own moment instead of at the screen's ticks.
    var prompt = false
    /// Plays at constant speed from a small reserve (`Pacer.glide`). Off: every picture goes out as soon as it can.
    var steady = false
    /// Tests only: repeats the GPU work this many extra times, to stand in for a slower chip.
    var burden = 0
  }
  /// What the capture thread learned about the signal.
  struct Signal { var width = 0, height = 0, ratio = 16.0 / 9, code = "", brightest = 0, fullRange = false }
  struct Report { // counted since the last `take()`
    var frames = 0, new = 0, repeats = 0, made = 0, drawn = 0, dropped = 0, shown: [Double] = [], delay: [Double] = [], waited: [Double] = [], gpu = 0.0, late = 0, arrivals: [Double] = []
    /// Share of pictures that were on the screen clearly longer or shorter than the usual one. The count per second hides this.
    var uneven: Double { let t = shown.sorted(), g = zip(t.dropFirst(), t).map { $0 - $1 }; guard g.count > 10 else { return 0 }; let m = g.sorted()[g.count / 2]; return Double(g.filter { abs($0 - m) > 0.002 }.count) / Double(g.count) }
  }
  private let lock = NSLock()
  private var _settings = Settings(), _signal = Signal(), report = Report(), pacer = Pacer<Engine.Motion>(), governor = Governor(), last: (Engine.Motion, Double)?, fit: (Int, Int)?
  var settings: Settings { get { lock.withLock { _settings } } set { let old: Settings = lock.withLock { let o = _settings; _settings = newValue; if o != newValue { pacer.clear() }; return o }; clock?.isPaused = !newValue.visible; bell.signal(); if old != newValue { redraw() } } }
  /// Where in the window the game goes, in parts of it. Apart from the settings, because dragging a divider must not restart the pacing.
  var area: CGRect { get { lock.withLock { _area } } set { let new = lock.withLock { let n = _area != newValue; _area = newValue; return n }; if new { redraw() } } }
  private var _area = CGRect(x: 0, y: 0, width: 1, height: 1)
  /// Tests only: hears when the first picture in a new area is on the glass, and when a sharper one for its size follows.
  var onArea: ((CGRect, Int) -> Void)?
  var signal: Signal { lock.withLock { _signal } }
  var level: Governor.Level { lock.withLock { governor.level } }
  func take() -> Report { lock.withLock { let r = report; report = Report(); return r } }
  func limit(_ l: Governor.Level) { lock.withLock { governor.floor = l } }
  private func note(_ f: (inout Report) -> Void) { lock.withLock { f(&report) } }

  /// Main thread: the first good frame of a run, and a change of picture size.
  var onFirst: ((Int) -> Void)?, onSize: ((Int, Int) -> Void)?
  private var clock: CADisplayLink? // main thread
  private let room = DispatchSemaphore(value: 2), bell = DispatchSemaphore(value: 0)
  private let stage = NSLock() // the two ways of showing never draw at the same time
  // Capture thread only
  private var run = 0, reference: [UInt8] = [], line = 0, seen = (0, 0, OSType(0)), repeats = Repeats(), lastNew = 0.0, darkFrames = 0, size = (0, 0)
  // Screen thread only
  private var fitWanted: (Int, Int)?, fitSince = 0.0, dynamic = Engine.Dynamic.standard, madeAt = -10.0 // `madeAt` under `stage`

  init(engine: Engine) {
    self.engine = engine; super.init()
    layer.device = engine.device; layer.pixelFormat = .bgra8Unorm; layer.framebufferOnly = false; layer.maximumDrawableCount = 2; layer.isOpaque = true
    layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB) // consoles are made for screens, not for the BT.709 camera curve
    #if os(macOS) || targetEnvironment(macCatalyst)
    layer.displaySyncEnabled = false // the moment is chosen here, not by a queue
    #endif
  }
  /// A new run (another card, mode, or a restart): nothing learned from the old one applies. On the capture thread.
  private func startOver(_ r: Int) {
    run = r; reference = []; lastNew = 0; repeats = Repeats(); darkFrames = 0; seen = (0, 0, 0); size = (0, 0); engine.fullRange = false; engine.forget()
    lock.withLock { pacer = Pacer(); last = nil; _signal = Signal() }
  }

  /// Compares about 130 lines with the last new picture. Repeats cost nothing further.
  private func look(_ b: CVPixelBuffer) -> (same: Bool, brightest: Int) {
    CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    let code = CVPixelBufferGetPixelFormatType(b), planar = CVPixelBufferIsPlanar(b), w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b)
    guard let base = planar ? CVPixelBufferGetBaseAddressOfPlane(b, 0) : CVPixelBufferGetBaseAddress(b) else { return (false, 0) }
    let row = planar ? CVPixelBufferGetBytesPerRowOfPlane(b, 0) : CVPixelBufferGetBytesPerRow(b)
    let wide = code == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange || code == kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange, rgb = code == kCVPixelFormatType_32BGRA
    let packed = !planar && !rgb, bytes = w * (rgb ? 4 : packed || wide ? 2 : 1), every = h > 1200 ? 16 : 8
    guard row >= bytes, h >= every else { return (false, 255) }
    if seen != (w, h, code) { seen = (w, h, code); reference = [] }
    let p = base.assumingMemoryBound(to: UInt8.self), step = packed ? 2 : rgb ? 4 : 1, at = code == kCVPixelFormatType_422YpCbCr8 || rgb ? 1 : 0
    let r = reference.withUnsafeBufferPointer { sc_look(p, row, bytes, Int32(h), Int32(every), Int32(line), Int32(step), Int32(at), wide, $0.baseAddress.flatMap { reference.isEmpty ? nil : $0 }) }
    if !rgb, !wide, !engine.fullRange { // black in TV range is 16; a picture that keeps going well below is computer range
      darkFrames = Double(r.outOfRange) > Double(r.luma) * 0.01 ? darkFrames + 1 : 0; if darkFrames > 20 { engine.fullRange = true }
    }
    let same = !reference.isEmpty && repeats.same(Double(r.changed))
    if !same {
      line = (line + 3) % every
      let n = ((h - line + every - 1) / every) * bytes; if reference.count != n { reference = [UInt8](repeating: 0, count: n) }
      reference.withUnsafeMutableBufferPointer { _ = sc_keep(p, row, bytes, Int32(h), Int32(every), Int32(line), $0.baseAddress!) }
    }
    return (same, Int(r.brightest))
  }

  /// Call from one serial queue. `now` is host time in seconds; `run` changes when the source starts again.
  func submit(_ b: CVPixelBuffer, at now: Double, run r: Int) { autoreleasepool { accept(b, now, r); let (c, k) = lock.withLock { (_copy, _settings.colours) }; if let c, Engine.readable(b) { Engine.label(b, k); c(b) } } }
  /// A second place that wants every captured picture, after the game has had it.
  var copy: ((CVPixelBuffer) -> Void)? { get { lock.withLock { _copy } } set { lock.withLock { _copy = newValue } } }
  private var _copy: ((CVPixelBuffer) -> Void)?
  private func accept(_ b: CVPixelBuffer, _ now: Double, _ r: Int) {
    let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b)
    guard w >= 64, h >= 64, Engine.readable(b) else { note { $0.frames += 1; $0.dropped += 1 }; return } // not a picture we can show: ignore it, keep the last one
    if r != run { startOver(r); DispatchQueue.main.async { self.onFirst?(r) } }
    let (same, bright) = look(b), code = b.fourCC, ratio = b.displayRatio
    let (gap, set, level, wanted, warm): (Double, Settings, Governor.Level, (Int, Int)?, Bool) = lock.withLock {
      report.frames += 1; report.arrivals.append(now); pacer.heard(now)
      _signal = Signal(width: w, height: h, ratio: ratio, code: code, brightest: bright, fullRange: engine.fullRange)
      return (pacer.gap(now), _settings, governor.level, fit, pacer.pictures(for: 0.034, upTo: _settings.rate) > 1 && (report.repeats > 0 || pacer.signal > 0.03)) }
    if same, now - lastNew < 0.5 { note { $0.repeats += 1 }; return }
    if size != (w, h) { size = (w, h); DispatchQueue.main.async { self.onSize?(w, h) } }
    lastNew = now; guard set.visible else { engine.forget(); return }
    guard room.wait(timeout: .now()) == .success else { note { $0.dropped += 1 }; engine.forget(); return }
    let (n, span) = lock.withLock { let s = pacer.span(gap); return (level == .plain ? 1 : pacer.pictures(for: s, upTo: Player.rate(set, level)), s) }
    // Keep the motion search warm while filling is likely, so the first pair after a repeat is ready.
    let motion = set.rate > 0 && level < .plain && (n > 1 || warm || set.steady)
    guard let work = engine.queue.makeCommandBuffer(), let m = engine.take(b, into: work, fit: wanted, motion: motion, search: level == .full ? 960 : 640, colours: set.colours) else { room.signal(); note { $0.dropped += 1 }; return }
    if set.burden > 0 { engine.burn(set.burden, m, in: work) }
    work.addCompletedHandler { [weak self] c in guard let self else { return }; self.room.signal(); self.note { $0.gpu += c.gpuEndTime - c.gpuStartTime } }
    if set.steady { // ready when the graphics chip really is, however fast that chip may be
      let n = lock.withLock { report.new += 1; return pacer.arrive(m, at: now) }
      work.addCompletedHandler { [weak self] _ in self?.lock.withLock { self?.pacer.ready(n) } }; work.commit(); return }
    work.commit()
    lock.withLock { report.new += 1; pacer.add(m, at: now, gap: span, count: m.flow == nil ? 1 : n) }
    bell.signal()
  }

  // MARK: Screen side

  func attach(_ c: CADisplayLink) {
    c.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120); clock = c; c.isPaused = !settings.visible
    let t = Thread { c.add(to: .current, forMode: .default); RunLoop.current.run() }; t.qualityOfService = .userInteractive; t.name = "display"; t.start()
    let p = Thread { [weak self] in self?.promptLoop() }; p.qualityOfService = .userInteractive; p.name = "prompt"; p.start()
  }
  #if canImport(AppKit) && !targetEnvironment(macCatalyst)
  func startForTests(_ v: NSView) { attach(v.displayLink(target: self, selector: #selector(tick(_:)))) }
  #endif
  func detach() { clock?.invalidate(); clock = nil; lock.withLock { over = true }; bell.signal() }
  private var over = false // under `lock`
  /// A chip that cannot keep 120 up gets a clean 60: far better than something between the two.
  private static func rate(_ s: Settings, _ l: Governor.Level) -> Double { l >= .lightScaling ? min(60, s.rate) : s.rate }

  private func promptLoop() {
    while true {
      let (set, next, stop) = lock.withLock { (_settings, pacer.nextDue, over) }; if stop { return }
      guard set.prompt, set.visible, let next else { bell.wait(); continue }
      let left = next - CACurrentMediaTime()
      if left > 0.002 { _ = bell.wait(timeout: .now() + left - 0.0012); continue }
      if left > 0 { Player.sleep(left) }
      autoreleasepool { let now = CACurrentMediaTime(); draw(now, deadline: now + 0.012) { p, _, _ in p.due(now) } }
    }
  }
  private static func sleep(_ s: Double) { mach_wait_until(mach_absolute_time() + UInt64(s * 1e9 * Double(base.denom) / Double(base.numer))) }
  /// Repaints the last picture, for a resized window or a changed setting while the game stands still.
  func redraw() { lock.withLock { if _settings.steady { pacer.repaint() } else if let last { pacer.add(last.0, at: CACurrentMediaTime(), gap: 0, count: 1) } }; bell.signal() }

  /// Waits until just before the refresh and only then chooses the picture, so the newest one still makes it. The time
  /// kept in hand follows how long the graphics work really takes.
  @objc func tick(_ c: CADisplayLink) {
    // In prompt mode this clock draws nothing, but it must run: without someone asking for 120, ProMotion drops the
    // screen to 60 and every picture waits twice as long.
    let d = c.targetTimestamp - c.timestamp, prompt: Bool = lock.withLock { if d > 0.004, d < 0.05 { pacer.refresh += (d - pacer.refresh) * 0.1 }; return _settings.prompt }
    if lock.withLock({ _settings.steady }) { steady(c); return }; if prompt { return }
    let need = 0.0035 + 1.5 * lock.withLock { drawTime }, spare = c.targetTimestamp - need - CACurrentMediaTime()
    if spare > 0.0004 { Player.sleep(spare) }
    autoreleasepool { refresh(c) }
  }
  /// Always the same moment within a refresh: what is even here is even on the glass. Late in it, because the way to the
  /// glass ends at a fixed point: measured on a real game, 17 ms from here against 25 from the start of the refresh.
  private var lastTick = 0.0 // display thread
  private func steady(_ c: CADisplayLink) {
    let wait = c.timestamp + 0.72 * lock.withLock { pacer.refresh } - CACurrentMediaTime(); if wait > 0.0002, wait < 0.02 { Player.sleep(wait) }
    // By the screen's clock, not by counting calls: waiting for a buffer can cost a call, and that must not add up.
    let passed = lastTick > 0 ? max(1, min(60, Int(((c.timestamp - lastTick) / lock.withLock { pacer.refresh }).rounded()))) : 1; lastTick = c.timestamp
    autoreleasepool { let now = CACurrentMediaTime(); draw(now, deadline: now + 0.012) { p, s, l in p.glide(now, passed: passed, upTo: l == .plain ? 0 : Player.rate(s, l)) } }
  }
  private static let base: mach_timebase_info = { var b = mach_timebase_info(); mach_timebase_info(&b); return b }()
  private var drawTime = 0.002 // under `lock`
  private func refresh(_ c: CADisplayLink) {
    let now = CACurrentMediaTime(); draw(now, deadline: c.targetTimestamp + 0.004) { p, _, _ in p.tick(now, refreshAt: c.targetTimestamp) }
  }
  private func draw(_ now: Double, deadline: Double, _ choose: (inout Pacer<Engine.Motion>, Settings, Governor.Level) -> Pacer<Engine.Motion>.Step?) { stage.lock(); defer { stage.unlock() }
    let size = layer.drawableSize
    let (step, set, ratio, best, level, area): (Pacer<Engine.Motion>.Step?, Settings, Double, Bool, Governor.Level, CGRect) = lock.withLock {
      let ratio = _signal.ratio
      // Follow the window size once it has stopped changing; every change restarts the motion history.
      let s = min(size.width * _area.width / ratio, size.height * _area.height), want = (Int(s * ratio), Int(s)); if fitWanted?.0 != want.0 { fitWanted = want; fitSince = now } else if now - fitSince > 0.3 { fit = want }
      return (choose(&pacer, _settings, governor.level), _settings, ratio, _settings.metalFX && governor.level < .lightScaling, governor.level, _area)
    }
    guard let step, size.width >= 16, size.height >= 16 else { return }
    use(step.content.dynamic)
    guard let d = layer.nextDrawable(), let cb = engine.queue.makeCommandBuffer() else { note { $0.dropped += 1 }; return }
    lock.withLock { last = (step.content, step.t); report.drawn += 1; report.waited.append((now - step.due) * 1e3) }
    let made = step.t < 0.999 && step.content.flow != nil, t = engine.picture(step.content, at: step.t, in: cb)
    if set.burden > 0 { for _ in 0..<set.burden { _ = engine.picture(step.content, at: step.t, in: cb); engine.show(t, on: d.texture, in: cb, shape: ratio, best: best, area: area) } }
    engine.show(t, on: d.texture, in: cb, shape: ratio, best: best, area: area)
    if let onArea { let wide = t.width; d.addPresentedHandler { _ in onArea(area, wide) } }
    d.addPresentedHandler { [weak self] x in guard x.presentedTime > 0 else { return }
      self?.note { $0.shown.append(x.presentedTime); if made { $0.made += 1 } else { $0.delay.append((x.presentedTime - step.arrival) * 1e3) } } }
    // Waiting for a free buffer is the screen's pace, not a slow chip: the clock for the governor starts after it.
    let began = CACurrentMediaTime()
    // Gliding, a picture has to be ready within the refresh it was started in, or the spacing suffers. Without it, any time before the next one will do.
    let deadline = set.steady ? began + 0.007 : max(deadline, began + max(0.012, 0.9 / max(60, Player.rate(set, level))))
    cb.addCompletedHandler { [weak self] c in guard let self else { return }; let g = c.gpuEndTime - c.gpuStartTime, missed = c.gpuEndTime > deadline
      self.lock.withLock { self.drawTime += (min(0.012, c.gpuEndTime - began) - self.drawTime) * 0.05; self.report.gpu += g; if missed { self.report.late += 1 }; self.governor.finished(at: c.gpuEndTime, gpu: g, missed: missed) } }
    // A made picture takes 3 to 5 ms of graphics work, a real one 1. Shown the moment each is ready, every refresh of a 120 Hz
    // screen filled, they alternate long, short, long. A show time that has just passed makes macOS place
    // them on whole refreshes instead: perfectly even. A game that needs no made pictures keeps the quickest way.
    if made { madeAt = now }; if set.steady || (set.prompt && now - madeAt < 1) { cb.present(d, atTime: now - 0.0125) } else { cb.present(d) }
    cb.commit()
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
