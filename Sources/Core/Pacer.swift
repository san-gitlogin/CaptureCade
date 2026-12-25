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
    let d = now - lastFrame; lastFrame = now; heardSince += 1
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
  mutating func clear() { queue.removeAll(keepingCapacity: true); pictures = pictures.suffix(1); history = []; rest = 0; again = true }

  // MARK: Gliding
  //
  // The way sound is played: at one constant speed, from a reserve kept as small as it can be. A capture card runs on its
  // own clock. Beside a console's exact 60 it repeats a picture about once a second, and to get back to 60 another one is
  // thrown away. Shown as they arrive, both are stutters. So every picture first gets its place on the console's own
  // timeline, and every refresh then shows what belongs at that moment, made from the two pictures around it if need be.

  private struct Picture { let content: Content, place: Double, before: Double, arrival: Double, id: Int; var ready = false }
  private var pictures: [Picture] = [], heardSince = 0, id = 0, place = 0.0, steps: [Int] = [], line = 0.0, shownAt = -1.0, rest = 0.0, wait = 0, history: [Int] = [], stride = 0.0, again = false, starving = false
  /// The rate the console means: 60, not the 60.8 a card may make of it.
  private var beats: Double { let r = 1 / signal; return [24, 25, 30, 50, 60, 100, 120, 144, 240].first { abs($0 - r) < $0 * 0.03 } ?? r }

  mutating func repaint() { again = true }
  /// A new picture. Returns its number, for `ready` once the graphics chip has prepared it.
  mutating func arrive(_ c: Content, at now: Double) -> Int {
    let raw = lastNew == 0 ? 60 : max(1, Int(((now - lastNew) * beats).rounded())), hole = raw > heardSince; lastNew = now; heardSince = 0
    steps.append(raw); if steps.count > 9 { steps.removeFirst() }
    // A game at 30 brings a new picture every second frame. One that seems to come after three or after one is the card's
    // doing: a repeated or a lost frame. Only at one picture per frame does a hole mean that a picture is really gone.
    let usual = steps.sorted()[steps.count / 2], steady = steps.count >= 5 && steps.filter { abs($0 - usual) <= 1 }.count * 4 >= steps.count * 3
    let before = place; place += Double(steady && abs(raw - usual) <= 1 && !(usual == 1 && hole) ? usual : raw); id += 1
    pictures.append(Picture(content: c, place: place, before: before, arrival: now, id: id)); if pictures.count > 12 { pictures.removeFirst() }
    return id
  }
  mutating func ready(_ n: Int) { if let i = pictures.firstIndex(where: { $0.id == n }) { pictures[i].ready = true } }

  /// Called for every refresh. `passed` is how many there really were since the last call: one that was missed must not
  /// become lasting delay. `rate` 0 makes no pictures, it only evens out the real ones.
  mutating func glide(_ now: Double, passed: Int = 1, upTo rate: Double) -> Step? {
    let hz = (1 / refresh).rounded(), out = min(hz, rate > 0 ? rate : beats), every = max(1, Int((hz / out).rounded()))
    var step = beats * Double(every) / hz; let quarter = (step * 4).rounded() / 4; if quarter > 0, abs(step - quarter) < step * 0.01 { step = quarter }
    guard let newest = pictures.last(where: { $0.ready }) else { return nil }
    if step != stride { stride = step; line = (line / step).rounded(.down) * step; history = []; rest = 0 }
    wait -= passed; guard wait <= 0 || again else { return nil }
    let late = starving || again ? 0 : min(-wait, every * 6)
    let ahead = pictures.filter { $0.ready && $0.place > line }.count
    if newest.place - line > 8 || ahead > 4 { line = newest.place - step; history = []; rest = 0 } // a pause, a restart, or far behind: join the present
    if newest.place < line + step - 1e-6 { // not there yet: this refresh keeps the old picture, the next one looks again
      history = []; starving = true; if again, let p = pictures.first(where: { $0.place >= shownAt - 1e-9 }) ?? pictures.last { again = false; return make(p, shownAt, now) }
      return nil }
    if starving, let last = pictures.last(where: { $0.ready }) { line = max(line, min(last.place, line + last.place - last.before) - max(step, Double(steps.sorted()[steps.count / 2]))) } // the game itself paused: join it, do not play the pause
    line = min(line + step * Double(1 + late / every), max(line + step, newest.place)); wait = every - late % every; again = false; starving = false
    // How long the picture had been waiting, in refreshes. If even the shortest wait of the last second or so was a whole one, the reserve is too big.
    if let p = pictures.first(where: { $0.place >= line - 1e-9 }) { history.append(Int((now - p.arrival) / refresh - 0.6)) }
    let enough = Int(hz / Double(every) * 1.4); if history.count > enough { history.removeFirst() }
    if history.count == enough, rest == 0, let least = history.min(), least >= 1 {
      if every > 1 { wait -= 1; history = history.map { $0 - 1 }; history.removeFirst(min(8, history.count)) } else { let n = Double(min(least, 2)); line += step * n; rest = -step * n; history = [] } }
    rest -= rest.sign == .minus ? max(rest, -0.08 * step) : min(rest, 0.08 * step)
    var y = max(shownAt, min(line + rest, newest.place))
    if y - shownAt > 8 || shownAt < 0 { y = line }
    if rate == 0 { // only real pictures, each at its place
      guard let p = pictures.last(where: { $0.ready && $0.place <= y + 1e-6 }), p.place > shownAt + 1e-6 else { return nil }
      shownAt = p.place; pictures.removeAll { $0.place < p.place }; return make(p, p.place, now) }
    guard let p = pictures.first(where: { $0.place >= y - 1e-9 }) else { return nil }
    shownAt = y; pictures.removeAll { $0.place < y - 1e-9 }
    return make(p, y, now)
  }
  private func make(_ p: Picture, _ y: Double, _ now: Double) -> Step {
    let t = p.place > p.before ? (y - p.before) / (p.place - p.before) : 1
    return Step(content: p.content, t: t > 0.97 ? 1 : max(0.03, t), due: now, arrival: p.arrival)
  }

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

/// Tells a picture the card sent twice from one that merely changed little. It only sees how many bytes differ.
struct Repeats {
  private var exact = 0, recent: [Double] = []
  /// Raw cards repeat to the last bit: once that has been seen, any change is a new picture. A card that compresses may
  /// add a little noise to a repeat. Then the changes fall into two heaps, taking turns: only the low one repeats. A fast
  /// scene that turns slow makes two heaps as well, but one after the other.
  mutating func same(_ changed: Double) -> Bool {
    if changed == 0 { exact += 1; return true }; if exact > 1 { return false }
    recent.append(changed); if recent.count > 12 { recent.removeFirst() }
    guard changed > 4, recent.count >= 6 else { return changed <= 4 }
    let s = recent.sorted(); var gap = 0, widest = 0.0; for i in 1..<s.count where s[i] > s[i - 1] * widest { widest = s[i] / s[i - 1]; gap = i }
    let low = s[gap - 1], turns = zip(recent, recent.dropFirst()).filter { ($0 <= low) != ($1 <= low) }.count
    return widest > 4 && low < s[0] * 4 && turns >= 4 && changed <= low
  }
}
