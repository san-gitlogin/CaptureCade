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
  private var queue: [Step] = [], lastFrame = 0.0, lastNew = 0.0, lastDue = 0.0, lastShown = 0.0, earlySince = 0.0, sooner = false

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
  mutating func add(_ c: Content, at now: Double, gap: Double, count n: Int) {
    lastNew = now
    for k in 1...n { queue.append(Step(content: c, t: Double(k) / Double(n), due: now + Double(k - 1) * gap / Double(n), arrival: now)) }
  }
  mutating func clear() { queue.removeAll(keepingCapacity: true) }

  /// The picture for this refresh, or nil to leave the last one up.
  ///
  /// Even spacing comes first: a picture that is ready early waits for its turn, because two short waits and a long one
  /// look worse than the same number of pictures spread evenly. When pictures have been comfortably early for a second,
  /// the whole schedule moves one refresh sooner, once, so waiting never turns into lasting delay.
  mutating func tick(_ now: Double) -> Step? {
    var ready = 0; while ready < queue.count, queue[ready].due <= now + 0.001 { ready += 1 }
    guard ready > 0 else { return nil }
    // More pictures than refreshes (120 fps into a 60 Hz screen): the newest one, always.
    if ready > 1, queue[ready - 1].due - queue[ready - 2].due < refresh * 0.75 { return take(ready - 1, now) }
    if ready > 2 { return take(ready - 2, now) }
    if sooner, ready == 2 { sooner = false; return take(1, now) }
    let apart = queue[0].due - lastDue
    if apart < 0.11, now < lastShown + (max(1, (apart / refresh).rounded()) - 0.5) * refresh { if sooner { sooner = false } else { return nil } }
    let slack = min(0.003, refresh * 0.3)
    if now - queue[0].due > refresh + slack { if earlySince == 0 { earlySince = now } else if now - earlySince > 1 { earlySince = 0; sooner = true } } else { earlySince = 0 }
    return take(0, now)
  }
  private mutating func take(_ i: Int, _ now: Double) -> Step { let s = queue[i]; skipped += i; queue.removeFirst(i + 1); lastDue = s.due; lastShown = now; return s }
}
