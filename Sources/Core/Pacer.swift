import Foundation

/// Decides which picture goes on screen at each refresh. Pure arithmetic on times, so every case can be simulated.
///
/// A console at 30 fps sends 60 frames a second, each one twice. Only new pictures get here; `pictures(for:)` says how
/// many steps to show between the last one and this one, so 30 becomes 60 (or 120) and a dip to 20 is still filled evenly.
struct Pacer<Content> {
  struct Step { let content: Content, t: Double, due: Double, arrival: Double }
  /// Seconds between refreshes of the screen, and between frames of the incoming signal.
  var refresh = 1.0 / 60
  private(set) var signal = 1.0 / 60
  private(set) var skipped = 0
  private var queue: [Step] = [], lastFrame = 0.0, lastNew = 0.0, lastDue = 0.0, lastShown = 0.0, since = 0.0, least = Double.infinity, patience = 0.12, lastJump = -10.0, catchUp = false, gaps: [Double] = []

  /// Every captured frame, repeated or not: learns the signal's rate.
  mutating func heard(_ now: Double) {
    let d = now - lastFrame; lastFrame = now
    if d > 0.003, d < 0.07 { signal += (d - signal) * (abs(d - signal) > signal * 0.4 ? 0.02 : 0.05) }
  }
  /// Time since the last new picture, rounded to whole signal frames so USB jitter does not reach the screen.
  func gap(_ now: Double) -> Double { let g = now - lastNew; return max(1, (g / signal).rounded()) * signal }

  /// Steps to show for a new picture that came `gap` seconds after the last. 1 means just show it.
  func pictures(for gap: Double, upTo rate: Double) -> Int {
    guard rate > 0, gap < 0.11 else { return 1 } // a pause or a lost signal is not motion
    return max(1, min(5, Int((gap * min(rate, 1.04 / refresh)).rounded(.toNearestOrEven))))
  }
  /// The time to fill after a new picture. When the game skips one the gap is long, but the next picture comes at the usual
  /// pace: filling all of the long gap would still be under way then, and the motion would jump.
  mutating func span(_ gap: Double) -> Double {
    gaps.append(gap); if gaps.count > 4 { gaps.removeFirst() }
    return gaps.count < 4 ? gap : min(gap, gaps.sorted()[1])
  }
  mutating func add(_ c: Content, at now: Double, gap: Double, count n: Int) {
    lastNew = now
    for k in 1...n { queue.append(Step(content: c, t: Double(k) / Double(n), due: now + Double(k - 1) * gap / Double(n), arrival: now)) }
  }
  mutating func clear() { queue.removeAll(keepingCapacity: true) }

  /// The picture for this refresh, or nil to leave the last one up.
  ///
  /// Even spacing comes first: a picture that is ready early waits for its turn, because two short waits and a long one
  /// look worse than the same number of pictures spread evenly. But waiting must never become lasting delay. After a
  /// hiccup every picture arrives "comfortably early"; as soon as that is clear, jump once to the newest one.
  /// `refreshAt` is the screen's own time for this refresh. Spacing is measured on it, never on when the callback
  /// happened to run: a callback 4 ms late would otherwise cost the next picture a whole refresh.
  mutating func tick(_ now: Double, refreshAt vsync: Double) -> Step? {
    var ready = 0; while ready < queue.count, queue[ready].due <= now + 0.001 { ready += 1 }
    guard ready > 0 else { return nil }
    let slack = min(0.003, refresh * 0.3)
    if catchUp { // the newest picture that has some margin, so the next one is not late again
      catchUp = false; var i = ready - 1; while i > 0, now - queue[i].due < slack { i -= 1 }; return take(i, vsync)
    }
    // More pictures than refreshes (120 fps into a 60 Hz screen): the newest one, always.
    if ready > 1, queue[ready - 1].due - queue[ready - 2].due < refresh * 0.75 { return take(ready - 1, vsync) }
    if ready > 3 { return take(ready - 2, vsync) }
    let apart = queue[0].due - lastDue
    if apart < 0.11, vsync < lastShown + (max(1, (apart / refresh).rounded()) - 0.5) * refresh { return nil }
    let age = now - queue[0].due; least = min(least, age)
    if since == 0 { since = now }
    if now - since > patience {
      if least > refresh + slack { // jumping twice in short order means the source really is this uneven: be slower to jump
        patience = now - lastJump < 1 ? min(0.4, patience * 1.5) : 0.12; lastJump = now; catchUp = true }
      since = now; least = .infinity
    }
    return take(0, vsync)
  }
  /// On fast screens there is no need to wait for refreshes: each picture goes out at its own moment, and if two are due
  /// the older one is history. Delay cannot build up this way.
  var nextDue: Double? { queue.first?.due }
  mutating func due(_ now: Double) -> Step? {
    guard let i = queue.lastIndex(where: { $0.due <= now + 0.0002 }) else { return nil }; return take(i, now)
  }
  private mutating func take(_ i: Int, _ vsync: Double) -> Step { let s = queue[i]; skipped += i; queue.removeFirst(i + 1); lastDue = s.due; lastShown = vsync; return s }
}
