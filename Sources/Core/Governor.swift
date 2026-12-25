import Foundation

/// Keeps the app a light guest on any chip. It never asks which chip this is: it watches whether pictures are ready in
/// time, and gives work up in the order you would miss it least.
struct Governor {
  enum Level: Int, Comparable { case full, lightMotion, lightScaling, plain
    static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue } }
  private(set) var level = Level.full
  /// Never better than this: heat and Low Power Mode decide it.
  var floor = Level.full { didSet { if level < floor { level = floor; restart() } } }
  private var late = 0, total = 0, busy = 0.0, start = -1.0, goodSince = -1.0, patience = 10.0

  private mutating func restart() { late = 0; total = 0; busy = 0; start = -1; goodSince = -1 }

  /// One finished picture: GPU seconds used, and whether it missed its refresh.
  mutating func finished(at now: Double, gpu: Double, missed: Bool) {
    if start < 0 { start = now; if goodSince < 0 { goodSince = now } }
    total += 1; busy += gpu; if missed { late += 1 }
    let span = now - start; guard span >= 1.5, total >= 20 else { return }
    let lateShare = Double(late) / Double(total), load = busy / span
    late = 0; total = 0; busy = 0; start = now
    // Late while the graphics chip is mostly idle is not a slow chip, and doing less would not help.
    if (lateShare > 0.05 && load > 0.25 && level < .lightScaling) || load > 0.8, level < .plain { // a slightly uneven 60 beats a clean 30: only a full chip gives the made pictures up
      if now - goodSince < 20 { patience = min(300, patience * 2) } // stepping up just failed: wait longer next time
      level = Level(rawValue: level.rawValue + 1)!; goodSince = now
    } else if (lateShare > 0.01 && load > 0.25) || load > 0.5 { goodSince = now }
    else if now - goodSince > patience, level > floor { level = Level(rawValue: level.rawValue - 1)!; goodSince = now }
  }
}
