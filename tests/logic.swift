// Everything that is pure logic: which card, which mode, which picture at which refresh, and the sound clock.
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok  " : "  FAIL", what); if !ok { failures += 1 } }
struct Rand { var s: UInt64 = 7; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } ; mutating func gauss() -> Double { (0..<6).map { _ in next() }.reduce(0, +) / 3 - 1 } }

func cards() {
  print("Cards")
  func m(_ w: Int, _ h: Int, _ c: String, _ r: [Double]) -> [Mode] { r.map { Mode(width: w, height: h, rate: $0, code: c) } }
  // Read from the owner's V-Z632 (MS2130) on a USB 2 hub, 2026-12-24.
  let vz = m(640,480,"yuvs",[60,30,20,10]) + m(640,480,"420v",[60,50,30,20,10]) + m(720,480,"yuvs",[60,30,20,10]) + m(720,576,"yuvs",[50,25,20,10]) + m(720,576,"420v",[60,50,30,20,10]) + m(1280,720,"420v",[60,50,30,20,10]) + m(1280,720,"yuvs",[20,10])
    + m(1280,960,"420v",[60,50,30,20,10]) + m(1360,768,"420v",[60,50,30,20,10]) + m(1600,1200,"420v",[50,30,25,20,10]) + m(1920,1080,"420v",[50,30,25,20,10]) + m(1920,1080,"yuvs",[10,5])
  check(Mode.ranked(vz)[0].label == "1080p  30 fps", "V-Z632 on USB 2: 1080p30, not the 1080p50 that stutters with a 60 Hz console")
  check(Mode.ranked(vz + m(1920,1080,"yuvs",[60]) + m(1920,1080,"420v",[60]))[0] == Mode(width: 1920, height: 1080, rate: 60, code: "yuvs"), "1080p60 uncompressed wins as soon as a card offers it")
  // MS2109 as macOS and Windows listed it (rickmakes.com).
  let ms = m(1920,1080,"yuvs",[5]) + m(1920,1080,"420v",[30.00003,25,20,10,5]) + m(1600,1200,"420v",[30.00003]) + m(1280,960,"420v",[50,30]) + m(1280,720,"420v",[60.00024,50,30]) + m(1280,720,"yuvs",[10]) + m(720,480,"420v",[60.00024])
  check(Mode.ranked(ms)[0] == Mode(width: 1920, height: 1080, rate: 30.00003, code: "420v"), "MS2109: 1080p30, not the raw 1080p that runs at 5 fps")
  // Magewell USB Capture HDMI as macOS listed it (ffmpeg ticket 9505).
  let mw = [(640,360),(720,480),(1280,720),(1280,1024),(1600,1200),(1680,1050),(1920,1080),(1920,1200),(2048,1080)].flatMap { m($0.0,$0.1,"yuvs",[59.99988]) }
  check(Mode.ranked(mw)[0].label == "1080p  60 fps", "Magewell: 1920x1080, not 1920x1200 or 2048x1080")
  let big = m(3840,2160,"420v",[60,30]) + m(2560,1440,"yuvs",[120,60]) + m(1920,1080,"yuvs",[240,120,60])
  check(Mode.ranked(big)[0].label == "4K  60 fps", "4K60 card: 4K60")
  // The owner's V-Z632 on USB 3, 2026-12-25, and what makers and testers publish (docs/CARDS.md names the sources).
  let list: [(String, [Mode], String)] = [
    ("V-Z632 (MS2130) on USB 3", m(2560,1440,"yuvs",[30,20]) + m(1920,1080,"yuvs",[60,50,30,20]) + m(1920,1080,"420v",[60,50,30]) + m(1280,1024,"yuvs",[60]) + m(1280,720,"yuvs",[60]), "1080p  60 fps yuvs"),
    ("Magewell 4K Pro at 10 Gbit/s", m(4096,2160,"420v",[60,30]) + m(4096,2160,"yuvs",[30]) + m(3840,2160,"yuvs",[50,30]) + m(3840,2160,"420v",[60,30]) + m(2560,1440,"yuvs",[100,60]) + m(1920,1080,"yuvs",[200,120,60]), "4K  60 fps 420v"),
    ("Magewell 4K Pro at 5 Gbit/s", m(4096,2160,"420v",[30]) + m(3840,2160,"yuvs",[25]) + m(3840,2160,"420v",[30]) + m(2560,1440,"yuvs",[50]) + m(2560,1440,"420v",[60,50]) + m(1920,1080,"yuvs",[100,60]) + m(1920,1080,"420v",[120,60]), "1440p  60 fps 420v"),
    ("AVerMedia GC553G2", m(3840,2160,"420v",[60,30]) + m(2560,1440,"420v",[60]) + m(1920,1080,"420v",[120,60]), "4K  60 fps 420v"),
    ("ShadowCast 2", m(1920,1080,"yuvs",[60,30]) + m(1920,1080,"420v",[60,30]) + m(1280,720,"yuvs",[60]), "1080p  60 fps yuvs"),
    ("1e4e:7016, one mode only", m(1920,1080,"yuvs",[60]), "1080p  60 fps yuvs")]
  for (name, modes, want) in list { let b = Mode.ranked(modes)[0]; check(b.label + " " + b.code == want, "\(name) opens at \(b.label) \(b.code)") }
  check(Mode.rates(from: 15, to: 70) == [60, 50, 30, 25] && Mode.rates(from: 1, to: 150).first == 120 && Mode.rates(from: 60.00024, to: 60.00024) == [60.00024] && Mode.rates(from: 5, to: 5) == [5], "a card with sliding rates runs at the console's 60, not at its own 70")
  check(Mode.ranked(m(3840,2160,"420v",[30]) + m(2560,1440,"420v",[60]) + m(1920,1080,"yuvs",[60]))[0].label == "1440p  60 fps", "4K30/1440p60 card: 1440p60")
  check(Mode.choices(vz).filter { $0.label == "720p  60 fps" }.count == 1, "menu lists each size and rate once")
  func k(_ n: String, _ v: Int = 0, phone: Bool = false, virt: Bool = false) -> Card.Kind { var c = Card(id: "1", name: n, vendor: v); c.isPhoneOrBuiltIn = phone; c.isVirtual = virt; return c.kind }
  check(k("V-Z632", 0x345f) == .card && k("USB Video", 0x534d) == .card && k("Cam Link 4K", 0x0fd9) == .card && k("Live Gamer Ultra 2.1-Video") == .card, "real cards are recognised")
  check(k("iPhone 2020 Camera", phone: true) == .never && k("OBS Virtual Camera", virt: true) == .never && k("Elgato Facecam", 0x0fd9) == .never && k("Logitech BRIO") == .never, "iPhones, webcams and virtual cameras never are")
  check(k("Mystery Device") == .unsure, "an unknown device is asked about, not opened")
  let c = Card(id: "1", name: "V-Z632", vendor: 13407, product: 8496)
  check(c.matches(soundModel: "V-Z632:345F:2130", name: "x") && !c.matches(soundModel: "Digital Mic", name: "MacBook Pro Microphone"), "sound is matched by hardware, never the Mac's microphone")
  check(Link.from(speed: 2, location: 0x0210_0000) == .slowDirect && Link.from(speed: 2, location: 0x0112_3000) == .slowHub && Link.from(speed: 3, location: 0x0112_0000) == .fast, "a slow link is blamed on the hub or on the cable, whichever it is")
  check(Access.next(camera: .open, microphone: .open) == .askCamera && Access.next(camera: .yes, microphone: .open) == .askMicrophone && Access.next(camera: .yes, microphone: .no) == .go && Access.next(camera: .no, microphone: .yes) == .blocked, "the microphone is asked for even when the camera was allowed long ago")
  check(Card.ids(from: "UVC Camera VendorID_13407 ProductID_8496") == (13407, 8496), "USB identity is read")
}

struct Result { var shown = 0, repeats = 0, skips = 0, worst = 0.0, delay = 0.0, evenness = 0.0 }
/// Plays a game through the pacer against a screen. `game` = new pictures per second inside a `signal` Hz stream.
func play(signal: Double, game: Double, screen: Double, rate: Double, seconds: Double = 60, jitter: Double = 0.0012, dips: Bool = false, hiccups: Double = 0, wobble: Double = 0, stretch: Double = 0, prompt: Bool = false) -> Result {
  var p = Pacer<Int>(), r = Rand(), res = Result(); p.refresh = 1 / screen
  var arrivals: [(Double, Int)] = [], t = 0.0031, id = -1, content = 0.0
  while t < seconds { let pace = dips && Int(t) % 5 == 4 ? game * 0.67 : game; content += pace / signal; arrivals.append((t + abs(r.gauss()) * jitter * 1.5, Int(content + 1e-6))); t += 1 / signal }
  if hiccups > 0 { var h = 3.0; while h < seconds { for i in arrivals.indices where arrivals[i].0 >= h && arrivals[i].0 < h + 0.05 { arrivals[i].0 = h + 0.05 + Double(i % 4) * 0.0004 }; h += hiccups }; arrivals.sort { $0.0 < $1.0 } } // the computer is busy for 50 ms, then everything arrives at once
  var a = 0, now = 0.0, last = -1.0, lastSeen = 0.0, positions: [Double] = [], delays: [Double] = []; id = -1
  var screenTime = 0.0, w = Rand(s: 99)
  while screenTime < seconds {
    now = screenTime + (wobble > 0 && w.next() < 0.2 ? w.next() * wobble : 0) // the callback comes late now and then; the screen does not
    while a < arrivals.count, arrivals[a].0 <= now { let (x, c) = arrivals[a]; p.heard(x); if c != id { let g = p.gap(x), n = id < 0 ? 1 : p.pictures(for: g, upTo: rate); id = c; p.add(c, at: x, gap: g, count: n) }; a += 1 }
    let step: Pacer<Int>.Step?
    if prompt { step = p.due(now - 0.003) } else { step = p.tick(now, refreshAt: screenTime) } // prompt: drawn at its due time, on glass at the first refresh 3 ms or more later
    if let s = step { let pos = Double(s.content) - 1 + s.t; if now > 2 { res.shown += 1; if last >= 0, pos <= last { res.repeats += 1 }; positions.append(screenTime - lastSeen); if s.t > 0.999 { delays.append(now - s.arrival) } }; last = pos; lastSeen = screenTime }
    screenTime += stretch > 0 && w.next() < stretch ? 2.5 / screen : 1 / screen // ProMotion holds a refresh for 20.8 ms now and then
  }
  res.skips = p.skipped; let usual = positions.sorted()[positions.count / 2]; res.worst = positions.max()! * 1000
  res.evenness = Double(positions.filter { abs($0 - usual) < 0.0005 }.count) / Double(positions.count); res.delay = delays.reduce(0, +) / Double(delays.count) * 1000; return res
}
/// A real or modelled card's frames through the glide. Stutter: the share of pictures where the motion runs at less than a fifth or more than 1.8 times its speed.
func glide(_ frames: [(Double, Bool)], truth: [Double]?, fps: Double, screen: Double, rate: Double, lossy: Bool = false) -> (stutter: Double, delay: Double, shown: Double, worst: Double) {
  var p = Pacer<Int>(), a = 0, k = -1, now = 0.0037, last: (Double, Double)?, off = 0, n = 0, delays: [Double] = [], worst = 0.0, queue: [(Double, Int)] = []; p.refresh = 1 / screen
  func at(_ i: Int) -> Double { i < 0 ? 0 : truth.map { $0[min(i, $0.count - 1)] } ?? Double(i) / fps }
  var gone = 0, since = 9, dice = Rand(s: 5)
  while a < frames.count { now += 1 / screen; gone += 1; since += 1; let blocked = lossy && ((since == 1 && rate < screen) || dice.next() < 0.004) // the app is held up and misses a refresh
    while a < frames.count, frames[a].0 <= now { let f = frames[a]; p.heard(f.0); if !f.1 { k += 1; queue.append((f.0 + 0.005, p.arrive(k, at: f.0))) }; a += 1 }
    while let q = queue.first, q.0 <= now { p.ready(q.1); queue.removeFirst() }
    if blocked { continue }; let passed = gone; gone = 0
    if let s = p.glide(now, passed: passed, upTo: rate) { since = 0; let here = at(s.content - 1) + (at(s.content) - at(s.content - 1)) * s.t
      if let l = last, now > 6 { let v = (here - l.1) / (now - l.0); n += 1; if abs(v - 1) > 0.8 { off += 1 }; worst = max(worst, v); if s.t > 0.999 { delays.append((now - s.arrival) * 1e3) } }
      last = (now, here) } }
  return (100 * Double(off) / Double(max(1, n)), delays.sorted()[delays.count / 2], Double(n) / (now - 6), worst)
}
func gliding() {
  print("Gliding: cards that repeat one picture a second and lose another")
  let words = try! String(contentsOfFile: "tests/gta6.txt", encoding: .utf8).split(separator: "\n")[1].split(separator: " "); var t = 0.0
  let gta = words.map { w -> (Double, Bool) in t += Double(w.filter(\.isNumber))! / 1e4; return (t, w.hasSuffix("r")) }
  /// A console at exactly 60, a card at 60.83, one frame in 73 thrown away.
  func card(_ fps: Int, _ speed: Double) -> ([(Double, Bool)], [Double]) { var out: [(Double, Bool)] = [], truth: [Double] = [], spare = 0.4, last = -1, r = Rand()
    for i in 0..<Int(40 * speed) { spare += (speed - 60) / speed; if spare >= 1 { spare -= 1; continue }; let c = Int(Double(i) / speed * 60 + 1e-9) * fps / 60; out.append((Double(i) / speed + 0.01 + abs(r.gauss()) * 0.0002, c == last)); if c != last { truth.append(Double(c) / Double(fps)) }; last = c }
    return (out, truth) }
  for (screen, rate, stutter, delay) in [(120.0, 60.0, 1.0, 46.0), (120, 120, 0.3, 54), (60, 60, 0.3, 48)] { let g = glide(gta, truth: nil, fps: 30, screen: screen, rate: rate)
    check(g.stutter < stutter && g.delay < delay, String(format: "real GTA 6 at %.0f on a %.0f Hz screen: %.2f%% stutters, %.1f shown/s, delay %.0f ms", rate, screen, g.stutter, g.shown, g.delay)) }
  do { let g = glide(gta, truth: nil, fps: 30, screen: 120, rate: 60, lossy: true); check(g.stutter < 1 && g.delay < 46, String(format: "real GTA 6 while the app keeps missing refreshes: %.2f%% stutters, delay does not add up: %.0f ms", g.stutter, g.delay)) }
  for rate in [60.0, 120] { // a heavy scene: about three times a second a picture takes 50 ms instead of 33
    var out: [(Double, Bool)] = [], truth: [Double] = [], r = Rand(s: 3), left = 0, f = 0
    for i in 0..<2400 { let t = Double(i) / 60 + 0.01 + abs(r.gauss()) * 0.0002; if left == 0 { left = r.next() < 0.11 ? 3 : 2; f += 1; truth.append(Double(i) / 60); out.append((t, false)) } else { out.append((t, true)) }; left -= 1 }
    let g = glide(out, truth: truth, fps: 30, screen: 120, rate: rate); check(g.stutter < 1.5, String(format: "game that dips to 27 at %.0f: %.2f%% stutters, %.1f shown/s, delay %.0f ms", rate, g.stutter, g.shown, g.delay)) }
  for (fps, speed) in [(60, 60.83), (30, 60.83), (60, 60.0001), (30, 60.0001)] { let (f, truth) = card(fps, speed); for (screen, rate) in [(120.0, 60.0), (120, 120), (60, 60)] { let g = glide(f, truth: truth, fps: Double(fps), screen: screen, rate: rate)
    check(g.stutter < 0.45 && g.shown > rate * 0.985 && g.delay < (speed > 60.1 ? 50 : 40), String(format: "%d fps game, card at %.2f, shown at %.0f on %.0f Hz: %.2f%% stutters, %.1f shown/s, delay %.0f ms", fps, speed, rate, screen, g.stutter, g.shown, g.delay)) } }
  do { let (f, truth) = card(30, 60.0001), g = glide(f, truth: truth, fps: 30, screen: 120, rate: 0); check(g.stutter < 0.1 && abs(g.shown - 30) < 0.6, String(format: "no made pictures: %.1f shown/s, %.2f%% stutters, delay %.0f ms", g.shown, g.stutter, g.delay)) }
}
/// The streamer's cameras: whatever is done to them, they stay whole, in shape and inside the picture.
func layout() {
  print("Cameras over the game")
  let ratio = 16.0 / 9, pics = [CGRect(x: 0, y: 0, width: 1120, height: 630), CGRect(x: 0, y: 66, width: 1512, height: 850.5), CGRect(x: 0, y: 0, width: 640, height: 360), CGRect(x: 100, y: 0, width: 3840, height: 2160)]
  func inside(_ c: CameraLook, _ p: CGRect) -> Bool { p.insetBy(dx: -0.01, dy: -0.01).contains(Layout.frame(c, in: p)) }
  func shaped(_ c: CameraLook, _ p: CGRect) -> Bool { let f = Layout.frame(c, in: p); return abs(f.width / f.height - c.ratio) < 0.001 }
  var d = Rand(s: 21), bad = 0, steps = 0
  for p in pics { var all = (0..<3).map { CameraLook(id: "\($0)", name: "C\($0)") }
    for _ in 0..<5000 { let k = Int(d.next() * 3) % 3, o = all; steps += 1
      switch Int(d.next() * 7) { case 0, 1: all[k] = Layout.moved(all[k], by: CGSize(width: (d.next() - 0.5) * 900, height: (d.next() - 0.5) * 900), in: p, others: o).0
      case 2: all[k] = Layout.resized(all[k], Layout.Handle.allCases[Int(d.next() * 8) % 8], to: CGPoint(x: d.next() * 5000 - 500, y: d.next() * 3000 - 400), in: p)
      case 3: all[k] = Layout.scaled(all[k], by: 0.3 + d.next() * 3); case 4: all[k] = Layout.placed(all[k], Layout.Spot.allCases[Int(d.next() * 9) % 9]); case 5: all[k].shape = CameraLook.Shape.allCases[Int(d.next() * 6) % 6]; all[k] = Layout.kept(all[k])
      default: all = Layout.arranged(all, Layout.Style.allCases[Int(d.next() * 4) % 4]) }
      if all.contains(where: { !inside($0, p) || !shaped($0, p) || $0.width < Layout.least - 1e-9 }) || Set(all.map(\.id)).count != 3 { bad += 1 } } }
  check(bad == 0, "\(steps) random moves, pulls, shapes and arrangements: never outside, never out of shape, none lost")
  let p = pics[0]; var c = Layout.placed(CameraLook(id: "a", name: "A"), .middle), worst = 0.0
  for k in Layout.Handle.allCases where k.corner { let f = Layout.frame(c, in: p), n = Layout.resized(c, k, to: CGPoint(x: k == .topLeft || k == .bottomLeft ? f.minX - 60 : f.maxX + 60, y: f.midY), in: p), g = Layout.frame(n, in: p); worst = max(worst, abs((k == .topLeft || k == .bottomLeft ? g.maxX - f.maxX : g.minX - f.minX)), abs((k == .topLeft || k == .topRight ? g.maxY - f.maxY : g.minY - f.minY))) }
  check(worst < 0.01, "pulling a corner leaves the opposite one where it is")
  do { let c0 = Layout.placed(CameraLook(id: "s", name: "S"), .middle), f = Layout.frame(c0, in: p), n = Layout.resized(c0, .right, to: CGPoint(x: f.minX + 90, y: 0), in: p), g = Layout.frame(n, in: p), m = Layout.resized(n, .bottom, to: CGPoint(x: 0, y: g.maxY + 80), in: p), h = Layout.frame(m, in: p)
    check(n.shape == .free && abs(g.minX - f.minX) < 0.01 && abs(g.width - 90) < 0.01 && abs(g.height - f.height) < 0.01 && abs(h.height - g.height - 80) < 0.01 && abs(h.width - 90) < 0.01, "pulling one side makes it slim or tall and moves nothing else") }
  c = Layout.placed(c, .topLeft); let (s, g) = Layout.moved(c, by: CGSize(width: 5, height: -4), in: p); check(abs(s.x - c.x) < 1e-9 && abs(s.y - c.y) < 1e-9 && g.count == 2, "near the margin it settles there and shows both lines")
  let free = Layout.moved(c, by: CGSize(width: 5, height: 4), in: p, reach: 0).0; check(abs((free.x - c.x) * p.width - 5) < 1e-6, "with the key held it goes exactly where it is put")
  var b = CameraLook(id: "b", name: "B"); b = Layout.placed(b, .middle); let lined = Layout.moved(b, by: CGSize(width: 0, height: (c.y - b.y) * p.height + 6), in: p, others: [c]).0; check(abs(lined.y - c.y) < 1e-9, "two cameras line up")
  var some: [CameraLook] = []; for i in 0..<4 { some.append(Layout.welcome(CameraLook(id: "\(i)", name: "\(i)"), among: some)) }; let unit = CGRect(x: 0, y: 0, width: ratio, height: 1)
  func apart(_ a: [CameraLook]) -> Bool { let f = a.map { Layout.frame($0, in: unit).insetBy(dx: 1e-6, dy: 1e-6) }; return !f.indices.contains { i in f.indices.contains { $0 > i && f[$0].intersects(f[i]) } } }
  check(apart(some), "four new cameras each get a free place"); some[1].shape = .circle; some[2].shape = .tall
  check([Layout.Style.corners, .row, .column].allSatisfy { apart(Layout.arranged(some, $0)) }, "arranged in corners, a row or a column none covers another, in mixed shapes")
  some = some.map { Layout.kept($0) }; let whole = Layout.arranged(some, .whole); check(abs(whole[0].width - 1) < 1e-9 && whole[0].id == "0", "one camera can take the whole picture, behind the others")
  let kept = try! JSONDecoder().decode([CameraLook].self, from: JSONEncoder().encode(whole)), old = try! JSONDecoder().decode(CameraLook.self, from: Data(#"{"id":"x","name":"Old","width":99,"later":true}"#.utf8)); check(kept == whole && old.width <= 1 && old.opacity == 1, "a saved layout comes back the same, and one from another version still opens")
  let small = Layout.frame(some[0], in: pics[2]), large = Layout.frame(some[0], in: pics[3]); check(abs(small.width / 640 - large.width / 3840) < 1e-9, "the same layout in a small window and on a 4K display")
  let laptop = CGRect(x: 0, y: 0, width: 1512, height: 945), tv = CGRect(x: 1512, y: -200, width: 1920, height: 1055), w = CGRect(x: 100, y: 100, width: 1800, height: 1012); check(tv.contains(Layout.window(w, on: tv)) && laptop.contains(Layout.window(w, on: laptop)) && Layout.window(w, on: tv).width == 1800, "a window sent to another display fits there")
  var plans = 0, wrong: [String] = []
  for b in pics + [CGRect(x: 0, y: 0, width: 1512, height: 945), CGRect(x: 0, y: 0, width: 900, height: 1400)] { for s in Layout.Split.allCases { for n in 0...4 { for share in [0.0, 0.12, 0.28, 0.5, 9] { plans += 1
    let q = Layout.plan(s, cameras: n, share: share, in: b), g = Layout.picture(in: q.game, ratio: ratio), room = b.insetBy(dx: -0.01, dy: -0.01), all = q.cells + (q.cells.isEmpty ? [] : [g])
    let clash = all.indices.contains { i in all.indices.contains { $0 > i && all[$0].insetBy(dx: 0.01, dy: 0.01).intersects(all[i].insetBy(dx: 0.01, dy: 0.01)) } }
    if q.cells.count != (s == .over ? 0 : n) || clash || !room.contains(g) || abs(g.width / g.height - ratio) > 0.001 || q.cells.contains(where: { !room.contains($0) || $0.width < 20 || $0.height < 20 }) || g.width < b.width * 0.3 && b.width > b.height { wrong.append("\(s) \(n) \(share) \(b.size)") } } } } }
  check(wrong.isEmpty, "\(plans) divided windows: the game whole and in shape, nothing covers anything" + wrong.prefix(3).map { " NOT \($0)" }.joined())
  let tall = Layout.cover(CGSize(width: 300, height: 600), ratio: ratio), wide = Layout.cover(CGSize(width: 900, height: 200), ratio: ratio, zoom: 2); check(abs(tall.height - 600) < 0.01 && tall.width > 1000 && wide.width == 1800 && abs(wide.width / wide.height - ratio) < 1e-9, "a camera fills a narrow or a flat place without being squashed")
  check(Layout.plan(.left, cameras: 0, share: 0.3, in: pics[0]).game == pics[0], "no camera left: the game has the whole window again")
  for s in [Layout.Split.left, .right, .top, .bottom] { let k = Layout.share(s, at: CGPoint(x: s == .right ? 1120 - 400 : 400, y: s == .bottom ? 630 - 200 : 200), in: pics[0]); if abs(k - (s.level ? 200.0 / 630 : 400.0 / 1120)) > 0.001 { check(false, "the divider follows the mouse: \(s)") } }
  check(Layout.edge(CGPoint(x: 5, y: 300), in: pics[0]) == .left && Layout.edge(CGPoint(x: 1118, y: 300), in: pics[0]) == .right && Layout.edge(CGPoint(x: 500, y: 628), in: pics[0]) == .bottom && Layout.edge(CGPoint(x: 40, y: 300), in: pics[0]) == nil, "let go at an edge it snaps to that side, a little away it does not")
  do { var w = CameraWatch(), n = 0, said: [CameraWatch.Verdict] = [], anew = 0; func go(_ s: Int, _ per: Int, _ black: Bool) { for _ in 0..<s { n += per; if w.second(pictures: n, black: black) { anew += 1 }; said.append(w.verdict) } }
    go(5, 30, false); let good = said.allSatisfy { $0 == .fine }; go(2, 30, true); let blink = w.verdict; go(3, 30, true); let covered = w.verdict; go(1, 30, false); let back = w.verdict
    check(good && blink == .fine && covered == .black && back == .fine && anew == 0, "a covered lens is named after three seconds, a dark blink is not, and light clears it at once")
    go(120, 0, false); let tries = anew; check(w.verdict == .silent && tries >= 4 && tries <= 9, "a camera that says it runs but sends nothing is found out and started anew, \(tries) times in two minutes"); go(1, 30, false); check(w.verdict == .fine, "its first picture makes it good again") }
  let game = Card(id: "g", name: "V-Z632", vendor: 0x345f), link = Card(id: "l", name: "Cam Link 4K", vendor: 0x0fd9); var face = Card(id: "f", name: "FaceTime HD Camera"); face.isPhoneOrBuiltIn = true
  check(Layout.offered([game, face], game: "g", used: []).map(\.id) == ["f"] && Layout.offered([game, face], game: nil, used: []).map(\.id) == ["f"] && Layout.offered([game, link, face], game: "g", used: ["f"]).map(\.id) == ["l"], "the game's own card is never offered as a camera; a second card is")
}
/// The light in the menu bar: right for every state, calm about single bad seconds.
func health() {
  print("Menu bar light")
  func h(_ p: GamePhase, _ i: GameHint? = nil, _ v: Vitals = Vitals(shown: 60, new: 30, delay: 56, sound: 61), rough: Bool = false) -> Health { Health.of(p, hint: i, card: "V-Z632", now: v, rough: rough) }
  let want: [(String, Health, Health.Light, Health.Action?)] = [("no card", h(.waiting), .off, nil), ("unplugged", h(.gone), .off, nil), ("starting", h(.starting), .working, nil), ("permission asked", h(.permission), .working, nil), ("permission refused", h(.blocked), .problem, .settings), ("unknown device", h(.ask(Card(id: "1", name: "X"))), .notice, .useCard),
    ("in use elsewhere", h(.busy), .problem, nil), ("no picture", h(.noPicture), .problem, .reconnect), ("playing", h(.playing), .good, nil), ("black", h(.playing, .black), .problem, nil), ("frozen sound", h(.playing, .noSound), .problem, nil), ("microphone off", h(.playing, .silent), .problem, .settings),
    ("slow port", h(.playing, .slowPort), .notice, nil), ("slow cable", h(.playing, .slowCable), .notice, nil), ("hot", h(.playing, .heat), .notice, nil), ("rough", h(.playing, rough: true), .notice, .reconnect), ("eased", h(.playing, nil, Vitals(shown: 60, new: 30, eased: true)), .notice, nil), ("still picture", h(.playing, nil, Vitals()), .good, nil)]
  let wrong = want.filter { $0.1.light != $0.2 || $0.1.action != $0.3 || $0.1.title.isEmpty }; check(wrong.isEmpty, "\(want.count) states: light, words and remedy fit" + wrong.map { " NOT \($0.0)" }.joined())
  let mute = want.filter { [.problem, .notice].contains($0.1.light) && $0.1.text.count < 20 }; check(mute.isEmpty, "every warning says what to do" + mute.map { " NOT \($0.0)" }.joined())
  check(h(.playing, nil, Vitals(shown: 60, new: 30, delay: 56, sound: 172)).note.contains("120 ms") && h(.playing).note.isEmpty, "wireless headphones are a note, not a warning")
  var s = Steadiness(); func feed(_ bad: Bool, _ n: Int) { for _ in 0..<n { s.add(Vitals(shown: bad ? 40 : 60, new: 30, uneven: bad ? 0.4 : 0.02)) } }
  feed(false, 8); feed(true, 1); let one = s.rough; feed(false, 5); feed(true, 4); let four = s.rough; feed(false, 2); let soon = s.rough; feed(false, 3); check(!one && four && soon && !s.rough, "one bad second is ignored, four are not, and five good ones clear it")
  // Seen on the real GTA 6, 25 December: the game fell to 26 and 27, and the light blamed the Mac.
  s.reset(); for k in 0..<8 { s.add(Vitals(shown: 53, new: 26 + k % 2, uneven: 0.12 + Double(k % 2) * 0.06)) }
  let slow = Health.of(.playing, hint: nil, card: "x", now: Vitals(shown: 53, new: 26, uneven: 0.18, delay: 50, sound: 60), rough: s.rough, gameSlow: s.gameSlow); check(!s.rough && s.gameSlow && slow.light == .good && slow.note.contains("console") && slow.action == nil, "a game that slows down by itself is named, not blamed on the Mac")
  s.reset(); for _ in 0..<20 { s.add(Vitals(shown: 0, new: 0, uneven: 0)) }; check(!s.rough, "a menu that stands still is not trouble")
}
/// Any card's clock against any console's, with rough delivery: no combination may stutter for good, creep in delay or stall.
func everyCard() {
  print("Glide: every pairing of console, card clock, delivery and screen")
  var worst: [(Double, String)] = [], slowest: [(Double, String)] = [], thin: [(Double, String)] = [], runs = 0
  for console in [59.94, 60.0] { for clock in [59.0, 59.8, 59.94, 60.0, 60.2, 60.83, 61.5] { for rough in [0.0002, 0.0015, 0.003] { for fps in [30, 60] { for (screen, rate) in [(60.0, 60.0), (120.0, 60.0), (120, 120)] {
    var out: [(Double, Bool)] = [], truth: [Double] = [], spare = 0.4, last = -1, r = Rand(s: 3), previous = 0.0
    for i in 0..<Int(24 * clock) { if clock > 60 { spare += (clock - 60) / clock; if spare >= 1 { spare -= 1; continue } } // the system keeps to 60
      let c = Int(Double(i) / clock * console + 1e-9) * fps / 60, t = max(previous + 0.002, Double(i) / clock + 0.01 + abs(r.gauss()) * rough); previous = t
      out.append((t, c == last)); if c != last { truth.append(Double(c) * 60 / Double(fps) / console) }; last = c }
    let g = glide(out, truth: truth, fps: Double(fps), screen: screen, rate: rate), name = "console \(console), card \(clock), rough \(rough * 1000) ms, game \(fps), \(Int(rate)) on \(Int(screen)) Hz"
    let gone = fps == 60 && clock < console ? 100 * (console - clock) / rate : 0 // a slower card cannot carry every picture: that jump is in its signal
    runs += 1; worst.append((g.stutter - gone, name)); slowest.append((g.delay, name)); thin.append((g.shown / rate, name)) } } } } }
  let w = worst.max { $0.0 < $1.0 }!, s = slowest.max { $0.0 < $1.0 }!, l = thin.min { $0.0 < $1.0 }!
  check(w.0 < 2, String(format: "%d pairings, most stutters %.2f%%: %@", runs, w.0, w.1)); check(s.0 < 75, String(format: "longest delay %.0f ms: %@", s.0, s.1)); check(l.0 > 0.97, String(format: "fewest shown %.1f%%: %@", l.0 * 100, l.1))
}
/// Which frames count as new, for cards that repeat exactly and for cards that compress.
func repeating() {
  func run(_ name: String, _ seq: [(Double, Bool)], lost: Int = 0, missed: Int) { var r = Repeats(), wrong = 0, kept = 0
    for (i, x) in seq.enumerated() { let s = r.same(x.0); if i >= 12 { if s && !x.1 { wrong += 1 }; if !s && x.1 { kept += 1 } } }
    check(wrong <= lost && kept <= missed, "\(name): \(wrong) real pictures lost, \(kept) repeats not noticed, of \(seq.count)") }
  var d = Rand(s: 11); func about(_ v: Double, _ by: Double = 0.4) -> Double { v * (1 - by + 2 * by * d.next()) }
  run("raw card, 30 fps game", (0..<600).map { $0 % 2 == 0 ? (about(40000), false) : (0, true) }, missed: 0)
  run("raw card, fast then slow then almost still, 60 fps", (0..<900).map { (about($0 < 300 ? 200000 : $0 < 600 ? 900 : 25), false) }, missed: 0)
  run("compressing card, 30 fps game", (0..<600).map { $0 % 2 == 0 ? (about(40000), false) : (about(500, 0.3), true) }, missed: 6)
  run("compressing card, 60 fps game of changing speed", (0..<900).map { (about(8000 + 7000 * sin(Double($0) / 25), 0.5), false) }, lost: 4, missed: 0)
  run("compressing card, fast then slow, 60 fps", (0..<600).map { (about(($0 / 100) % 2 == 0 ? 200000 : 2000), false) }, missed: 0)
}
/// A 60 fps game that now and then holds one picture twice, filled to 120. How far may the motion jump from one refresh to the next?
func hitches() {
  var p = Pacer<Int>(), arrival = 1.0, moments: [Double] = [0], shown: [(Double, Double)] = []; p.refresh = 1.0 / 120
  for k in 0..<600 { for _ in 0..<(k % 37 == 20 ? 2 : 1) { arrival += 1.0 / 60; p.heard(arrival) }
    let g = p.gap(arrival), s = p.span(g), n = p.pictures(for: s, upTo: 120); moments.append(arrival); p.add(k + 1, at: arrival, gap: s, count: n)
    while let d = p.nextDue, d < arrival + (k % 37 == 19 ? 2 : 1) / 60 - 0.0005 { if let s = p.due(d) { shown.append((d, moments[s.content - 1] + (moments[s.content] - moments[s.content - 1]) * s.t)) } } }
  let use = shown.dropFirst(20), jump = zip(use.dropFirst(), use).map { $0.1 - $1.1 }.max()! * 1000, back = zip(use.dropFirst(), use).map { $0.1 - $1.1 }.min()!
  check(jump < 18 && back > -0.0001, String(format: "a game that skips a picture: motion jumps at most %.1f ms in one refresh", jump))
}
func pacing() {
  hitches(); repeating(); gliding(); everyCard(); health(); layout()
  print("Pacing, one minute each, with USB timing jitter")
  func t(_ name: String, _ r: Result, fps: Double, even: Double, delay: Double, skips: Int = 6) {
    let got = Double(r.shown) / 58
    check(abs(got - fps) < fps * 0.01 && r.evenness >= even && r.delay < delay && r.skips <= skips && r.repeats == 0, String(format: "%@: %.1f shown/s, %.2f%% evenly spaced, worst wait %.1f ms, delay %.1f ms, %d skipped", name, got, r.evenness * 100, r.worst, r.delay, r.skips)) }
  t("GTA 6 (30 in 60) on a 60 Hz Mac", play(signal: 59.94, game: 29.97, screen: 60, rate: 60), fps: 59.9, even: 0.99, delay: 36)
  t("GTA 6 on a 120 Hz screen, 60", play(signal: 59.94, game: 29.97, screen: 120, rate: 60), fps: 59.9, even: 0.98, delay: 26)
  t("GTA 6 on a 120 Hz screen, 120", play(signal: 59.94, game: 29.97, screen: 120, rate: 120), fps: 119.8, even: 0.97, delay: 38)
  t("GTA 6 through a 1080p30 card, 60 Hz", play(signal: 29.97, game: 29.97, screen: 60, rate: 60), fps: 59.9, even: 0.99, delay: 36)
  t("60 fps game, 60 Hz", play(signal: 59.94, game: 59.94, screen: 60, rate: 60), fps: 59.9, even: 0.99, delay: 19)
  t("60 fps game, card runs fast, 60 Hz", play(signal: 60.06, game: 60.06, screen: 60, rate: 60), fps: 59.9, even: 0.99, delay: 21)
  t("60 fps game, 120 Hz", play(signal: 59.94, game: 59.94, screen: 120, rate: 60), fps: 59.9, even: 0.98, delay: 10)
  t("60 fps game made 120", play(signal: 59.94, game: 59.94, screen: 120, rate: 120), fps: 119.8, even: 0.97, delay: 21)
  t("120 fps signal, 60 Hz", play(signal: 119.88, game: 119.88, screen: 60, rate: 60), fps: 59.9, even: 0.98, delay: 10, skips: 99999)
  t("motion filling off", play(signal: 59.94, game: 29.97, screen: 60, rate: 0), fps: 29.97, even: 0.98, delay: 19)
  // Delay must never stay after a hiccup. Without one these run at 4.5, 8.6, 25 and 21 ms.
  for (n, g, sc, limit) in [("60 fps game, 120 Hz", 59.94, 120.0, 7.0), ("60 fps game, 60 Hz", 59.94, 60, 13), ("GTA 6, 60 Hz", 29.97, 60, 30), ("GTA 6, 120 Hz", 29.97, 120, 26)] { let r = play(signal: 59.94, game: g, screen: sc, rate: 60, hiccups: 4); check(r.delay < limit, String(format: "busy computer, 50 ms hiccup every 4 s, %@: delay %.1f ms on average, %.1f shown/s", n, r.delay, Double(r.shown) / 58)) }
  for (n, g, sc, limit) in [("60 fps game, 120 Hz", 59.94, 120.0, 7.0), ("GTA 6, 120 Hz", 29.97, 120, 24), ("GTA 6, 60 Hz", 29.97, 60, 28)] { let r = play(signal: 59.94, game: g, screen: sc, rate: 60, wobble: 0.006); check(r.delay < limit && r.evenness > 0.97, String(format: "screen callbacks up to 6 ms late, %@: delay %.1f ms, %.2f%% evenly spaced", n, r.delay, r.evenness * 100)) }
  for (n, g, limit) in [("60 fps game", 59.94, 15.0), ("GTA 6", 29.97, 31.0)] { let r = play(signal: 59.94, game: g, screen: 120, rate: 60, stretch: 0.02); check(r.delay < limit, String(format: "ProMotion stretching refreshes, %@: delay %.1f ms, %.1f shown/s", n, r.delay, Double(r.shown) / 58)) }
  print("Prompt mode, 120 Hz screens") // a stretched refresh is the screen's own 20.8 ms: nothing can appear during it
  func q(_ n: String, _ limit: Double, _ r: Result) { check(r.delay < limit && r.evenness > (n.contains("stretched") ? 0.90 : 0.93) && r.worst < 34 + (n.contains("hiccup") ? 34 : n.contains("stretched") ? 8 : 0), String(format: "%@: %.1f shown/s, %.2f%% evenly spaced, worst wait %.1f ms, delay %.1f ms", n, Double(r.shown) / 58, r.evenness * 100, r.worst, r.delay)) }
  q("60 fps game", 9, play(signal: 59.94, game: 59.94, screen: 120, rate: 60, prompt: true)); q("GTA 6", 26, play(signal: 59.94, game: 29.97, screen: 120, rate: 60, prompt: true)); q("GTA 6 at 120", 34, play(signal: 59.94, game: 29.97, screen: 120, rate: 120, prompt: true))
  q("60 fps game, hiccup every 4 s", 10, play(signal: 59.94, game: 59.94, screen: 120, rate: 60, hiccups: 4, prompt: true)); q("GTA 6, stretched refreshes", 27, play(signal: 59.94, game: 29.97, screen: 120, rate: 60, stretch: 0.02, prompt: true))
  let d = play(signal: 59.94, game: 29.97, screen: 60, rate: 60, dips: true); check(d.worst < 51 && Double(d.shown) / 58 > 56, String(format: "game dips to 20 fps: still %.1f shown/s, worst wait %.1f ms", Double(d.shown) / 58, d.worst))
}

func governor() {
  print("Slow graphics chips")
  // Cost per picture at each level, relative; `power` 1 = this Mac at its lowest clock.
  func run(_ costMs: [Double], seconds: Double, heat: ClosedRange<Double>? = nil) -> (Governor, late: Int, changes: Int) {
    var g = Governor(), t = 0.0, late = 0, changes = 0, l = g.level
    while t < seconds { let c = costMs[g.level.rawValue] * (heat?.contains(t) == true ? 4 : 1); let miss = c > 12; if miss, t > 6 { late += 1 }; g.finished(at: t, gpu: c / 1000, missed: miss); if g.level != l { l = g.level; changes += 1 }; t += 1.0 / 60 }
    return (g, late, changes) }
  let fine = run([4, 3, 1.5, 1], seconds: 120); check(fine.0.level == .full && fine.changes == 0, "enough power: full quality, never touched")
  let weak = run([14, 13, 5, 1], seconds: 600); check(weak.0.level != .full && weak.changes < 12, "too little: settles at \(weak.0.level) with \(weak.changes) changes in ten minutes")
  let hot = run([4, 3.5, 2, 1], seconds: 200, heat: 30...60); check(hot.0.level == .full, "another app hogs the GPU for 30 s: gives way, then comes back")
  var f = Governor(); f.floor = .lightScaling; check(f.level == .lightScaling, "heat or Low Power Mode lowers it at once")
}

func sound() {
  print("Sound, ten minutes each")
  func run(_ name: String, inRate: Double, outRate: Double, ppm: Double, chunk: Int, pull: Int, jitter: Double, maxDelay: Double, floor: Double = 80, stall: Bool = false, hold: Double = 0, minutes: Double = 10) {
    let s = sc_sound_new(inRate, outRate)!; sc_sound_hold(s, hold); var r = Rand(), t = 0.0, next = 0.0, phase = 0.0, l = [Float](repeating: 0, count: chunk), o = [Float](repeating: 0, count: pull), q = o, tail: [Float] = [], gapsAt10 = UInt64(0), delay = 0.0, dn = 0.0
    let real = inRate * (1 + ppm / 1e6), f = 997.0, end = minutes * 60, take = 65536; var due = 0.0
    while t < end {
      while due <= t { if !(stall && next > 120 && next < 120.4) { for i in 0..<chunk { l[i] = Float(0.5 * sin(phase)); phase += 2 * .pi * f / inRate; if phase > 2 * .pi { phase -= 2 * .pi } }; sc_sound_write(s, l, l, 1, Int32(chunk)) }; next += Double(chunk) / real; due = next + r.next() * jitter }
      sc_sound_read(s, &o, &q, Int32(pull)); if t > end - Double(take + pull) / outRate, tail.count < take { tail += o.prefix(take - tail.count) }
      if t < 10 { gapsAt10 = sc_sound_state(s).gaps } else { delay += sc_sound_state(s).delayMs; dn += 1 }
      t += Double(pull) / outRate
    }
    // Fit a sine to each 40 ms and measure everything that is not the sine. Short windows, because speed is allowed to drift slowly.
    let st = sc_sound_state(s); sc_sound_free(s); let n = 1920; var each: [Double] = []
    for at in stride(from: 0, to: tail.count - n, by: n) {
      var w = 2 * .pi * f / outRate, a = 0.0, b = 0.0, d = 0.0, rest = 0.0
      for pass in 0..<6 { // unknowns: cos, sin, offset, frequency change
        var m = [[Double]](repeating: [Double](repeating: 0, count: 5), count: 4); rest = 0
        for i in 0..<n { let x = Double(i) - Double(n) / 2, c = cos(w * x), sn = sin(w * x), y = Double(tail[at + i]), g = [c, sn, 1, x * (-a * sn + b * c)], e = y - a * c - b * sn - d; rest += e * e
          for j in 0..<4 { for k in 0..<4 { m[j][k] += g[j] * g[k] }; m[j][4] += g[j] * y } }
        let size = pass == 0 ? 3 : 4
        for j in 0..<size { let v = m[j][j]; for k in j..<5 { m[j][k] /= v }; for o in 0..<size where o != j { let q = m[o][j]; for k in j..<5 { m[o][k] -= q * m[j][k] } } }
        if pass < 5 { a = m[0][4]; b = m[1][4]; d = m[2][4]; if pass > 0 { w += m[3][4] } }
      }
      each.append(10 * log10((a * a + b * b) / 2 / max(1e-20, rest / Double(n))))
    }
    let best = each.min()!
    let extra = st.gaps - gapsAt10; delay /= dn
    check(extra <= (stall ? 2 : 0) && delay < maxDelay && delay >= hold * 0.9 && best > floor, String(format: "%@: %d gaps, delay %.1f ms, noise and distortion %.0f dB below the tone, speed %+.0f ppm", name, extra, delay, best, st.ratePpm))
  }
  /// The speakers stop asking for a moment (a busy Mac, a new output), so sound piles up. It must be back on time within three seconds, without a click.
  /// The level is reported once a second, so it is read after four. Gaps count from ten seconds on, as in every sound test: before that the size of the reserve is still being learned.
  // Real card, 25 December: starts late, the picture then gets faster, and the sound ran dry on its way down.
  func settle(_ ppm: Double, from hold: Double) {
    let s = sc_sound_new(48000, 48000)!; sc_sound_hold(s, hold); var t = 0.0, next = 0.0, l = [Float](repeating: 0.1, count: 512), o = l, q = l, low = 1e9, early = UInt64(0)
    while t < 150 {
      while next <= t { sc_sound_write(s, l, l, 1, 512); next += 512 / (48000 * (1 + ppm / 1e6)) }
      sc_sound_read(s, &o, &q, 512); if t > 6 { sc_sound_hold(s, 0); low = min(low, sc_sound_state(s).delayMs) } else { early = sc_sound_state(s).gaps }; t += 512 / 48000.0 }
    let gaps = sc_sound_state(s).gaps - early, end = sc_sound_state(s).delayMs; l = []; sc_sound_free(s)
    check(gaps == 0 && end < 22, String(format: "sound %.0f ms late settles without running dry, clocks %.0f ppm apart: %d gaps, lowest %.1f ms, ends at %.1f", hold, ppm, gaps, low, end))
  }
  func pause(_ ms: Double, hold: Double) {
    let s = sc_sound_new(48000, 48000)!; sc_sound_hold(s, hold); var t = 0.0, next = 0.0, phase = 0.0, l = [Float](repeating: 0, count: 480), o = [Float](repeating: 0, count: 512), q = o, before = 0.0, late = 0.0, step: Float = 0, last: Float = 0, k = 0, early = UInt64(0)
    while t < 60 {
      while next <= t { for i in 0..<480 { l[i] = Float(0.5 * sin(phase)); phase += 2 * .pi * 997 / 48000 }; sc_sound_write(s, l, l, 1, 480); next += 0.01 }
      sc_sound_read(s, &o, &q, 512); let since = (t - 20).truncatingRemainder(dividingBy: 10)
      if t < 10 { early = sc_sound_state(s).gaps }
      if t > 15, t < 20 { before = max(before, sc_sound_state(s).delayMs) }
      if t > 24, since > 4 { late = max(late, sc_sound_state(s).delayMs) }
      for v in o { if t > 5 { step = max(step, abs(v - last)) }; last = v }
      t += 512.0 / 48000; if t > 20 + Double(k) * 10 { t += ms / 1000; k += 1 }
    }
    let gaps = sc_sound_state(s).gaps - early; sc_sound_free(s)
    check(late < before + 26 && step < 0.09 && gaps == 0, String(format: "speakers pause %.0f ms again and again: sound is %.0f ms, was %.0f before, %d gaps, largest step %.3f", ms, late, before, gaps, step))
  }
  let jobs: [() -> Void] = [
    { settle(0, from: 24) }, { settle(300, from: 24) }, { settle(-300, from: 24) }, { settle(-900, from: 24) }, { pause(40, hold: 0) }, { pause(90, hold: 15) }, { pause(200, hold: 0) },
    { run("same clocks, 48 kHz", inRate: 48000, outRate: 48000, ppm: 0, chunk: 512, pull: 512, jitter: 0.001, maxDelay: 25) },
    { run("card 150 ppm fast", inRate: 48000, outRate: 48000, ppm: 150, chunk: 512, pull: 512, jitter: 0.001, maxDelay: 25) },
    { run("card 300 ppm slow", inRate: 48000, outRate: 48000, ppm: -300, chunk: 480, pull: 512, jitter: 0.002, maxDelay: 28) },
    { run("44.1 kHz output", inRate: 48000, outRate: 44100, ppm: 50, chunk: 512, pull: 512, jitter: 0.001, maxDelay: 25) },
    { run("96 kHz card", inRate: 96000, outRate: 48000, ppm: 50, chunk: 1024, pull: 512, jitter: 0.001, maxDelay: 25) },
    { run("rough USB timing, big chunks", inRate: 48000, outRate: 48000, ppm: 80, chunk: 1024, pull: 512, jitter: 0.008, maxDelay: 55) },
    { run("card stops for 0.4 s", inRate: 48000, outRate: 48000, ppm: 20, chunk: 512, pull: 512, jitter: 0.001, maxDelay: 30, stall: true) },
    { run("held back 40 ms to match the picture", inRate: 48000, outRate: 48000, ppm: 60, chunk: 512, pull: 512, jitter: 0.001, maxDelay: 58, hold: 40) } ]
  DispatchQueue.concurrentPerform(iterations: jobs.count) { jobs[$0]() }
}
@main struct Main { static func main() { setvbuf(stdout, nil, _IOLBF, 0); cards(); pacing(); governor(); sound(); print(failures == 0 ? "LOGIC PASS" : "LOGIC FAIL: \(failures)"); exit(failures == 0 ? 0 : 1) } }
