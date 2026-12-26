// Lives of streamers: thousands of random actions, in any order and combination, through the same menus, mouse events and
// windows a person uses, but off the screen. After every single action everything in `wrong()` must hold. Single features were
// always tested; what broke for a person was two of them together.
// life [seed] [lives] [actions]   A failure prints the shortest list of actions that still shows it.
import AppKit
import AVFoundation
import SwiftUI

struct Dice { var s: UInt64; init(_ n: UInt64) { s = n &* 0x9E3779B97F4A7C15 ^ 0xD1B54A32D192ED03; if s == 0 { s = 1 }; _ = next() }
  mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
  mutating func roll(_ k: Int) -> Int { Int(next() >> 11) % max(1, k) }
  mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
  mutating func any<T>(_ a: [T]) -> T? { a.isEmpty ? nil : a[roll(a.count)] } }

/// A camera made of nothing. What it says arrives later, also after it was stopped, as from a real one.
final class FakeFeed: Feed { static var alive = 0, starts: [String: Int] = [:], lit: [String: Int] = [:], mail: [() -> Void] = [], black = Set<String>(), silent = Set<String>()
  let id: String, layer = CALayer(), tell: (Cameras.State) -> Void; var ratio = 16.0 / 9, n = 0, on = false
  init(_ i: String, _ t: @escaping (Cameras.State) -> Void) { id = i; tell = t; FakeFeed.alive += 1 }
  deinit { FakeFeed.alive -= 1; if on { FakeFeed.lit[id, default: 0] -= 1 } }
  var delivered: (count: Int, black: Bool) { if on, !FakeFeed.silent.contains(id) { n += 30 }; return (n, FakeFeed.black.contains(id)) }
  func start() { guard !on else { return }; on = true; FakeFeed.starts[id, default: 0] += 1; FakeFeed.lit[id, default: 0] += 1; tell(.starting); if !FakeFeed.silent.contains(id) { let t = tell; FakeFeed.mail.append { t(.on) } } }
  func stop() { guard on else { return }; on = false; FakeFeed.lit[id, default: 0] -= 1; let t = tell; if n % 4 == 0 { FakeFeed.mail.append { t(.trouble) } } } }

final class Deaf: NSWindow { override func noResponder(for s: Selector) {} } // no beeps while someone plays

/// Settings that live in memory: nothing is written on the Mac, and two runs at once cannot meet.
final class Memory: UserDefaults { var d: [String: Any] = [:]
  override func object(forKey k: String) -> Any? { d[k] }; override func string(forKey k: String) -> String? { d[k] as? String }; override func data(forKey k: String) -> Data? { d[k] as? Data }; override func bool(forKey k: String) -> Bool { d[k] as? Bool ?? false }
  override func set(_ v: Any?, forKey k: String) { d[k] = v }; override func set(_ v: Bool, forKey k: String) { d[k] = v } }

final class World {
  static let names = ["Desk", "Phone", "Other phone", "Second card", "Spare"]
  let all = World.names.enumerated().map { i, n in var c = Card(id: "cam \(i)", name: n); c.isPhone = n.lowercased().contains("phone"); return c }; var paused = Set<String>(), ended = Set<String>(), endings = 0, pauses = 0; var plugged = Set(0..<5), size = NSSize(width: 1120, height: 630), ratio = 16.0 / 9
  var cameras: Cameras!, director: Director!, window: Deaf!, home: NSView!, front: NSView!, room = Director.whole, copying = false, reserved = Set<String>(), opened = 0, adjusted: String?, said = ""
  var gone: [() -> AnyObject?] = []
  let store = Memory(suiteName: nil)!
  init() { FakeFeed.mail = []; FakeFeed.black = []; FakeFeed.silent = []; FakeFeed.lit = [:]; FakeFeed.starts = [:]; launch() }
  func launch() {
    room = Director.whole; copying = false; window = Deaf(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable], backing: .buffered, defer: true); window.isReleasedWhenClosed = false; home = NSView(frame: NSRect(origin: .zero, size: size)); home.wantsLayer = true; window.contentView = home; front = NSView(frame: home.bounds); home.addSubview(front)
    cameras = Cameras(store: store, devices: { [unowned self] in all.enumerated().filter { plugged.contains($0.offset) }.map { var c = $0.element; c.isPaused = paused.contains(c.id); return c } }, make: { FakeFeed($0, $1) }); cameras.ratio = { [unowned self] in ratio }; cameras.reserve = { [unowned self] in reserved = $0 }; cameras.adjust = { [unowned self] in adjusted = $0 }
    director = Director(cameras, home: home, front: front, remember: false, room: { [unowned self] in room = $0 }, copy: { [unowned self] in copying = $0 != nil }, open: { [unowned self] v in opened += 1; gone.append { [weak v] in v } }); director.begin(); settle() }
  func quit() { for c in cameras.looks { cameras.set({ var n = c; n.hidden = true; return n }(), done: false) }; director.viewers?.leave(); window.contentView = nil; cameras.end(); director = nil; cameras = nil }
  func settle() { RunLoop.main.run(mode: .default, before: Date()); director.viewers?.contentView?.layoutSubtreeIfNeeded(); home.layoutSubtreeIfNeeded() }

  // MARK: What a person can do. `n` alone decides everything, so that a list of numbers is a whole life.
  static let elsewhere: Set = ["Open System Settings…", "Blur or Replace Background…"] // opens something outside the app
  func leaves(_ m: NSMenu, _ path: String = "") -> [(String, Cameras.Choice)] { m.items.flatMap { i -> [(String, Cameras.Choice)] in if let s = i.submenu { return leaves(s, path + i.title + " > ") }; guard i.isEnabled, let c = i as? Cameras.Choice, !World.elsewhere.contains(i.title) else { return [] }; return [(path + i.title, c)] } }
  func act(_ n: UInt64) {
    var d = Dice(n); let stage = director.stage, looks = cameras.looks
    let kind = d.roll(30), off = Set(looks.filter(\.hidden).map(\.id)); defer { settle(); // nothing but a click brings an iPhone back
      if kind > 5 { for c in cameras.looks where c.phone && !c.hidden && off.contains(c.id) { trouble = "\(c.name) switched itself on again after: \(said)" } }; for c in cameras.looks where !c.hidden { ended.remove(c.id) } }
    switch kind {
    case 0, 1, 2: if let (t, c) = d.any(leaves(cameras.menu())) { said = "menu: \(t)"; c.run() }
    case 3: if let l = d.any(looks), let (t, c) = d.any(leaves(cameras.menu(for: l.id))) { said = "\(l.name)'s menu: \(t)"; c.run() }
    case 4, 5: if let (t, c) = d.any(leaves(cameras.addMenu())) { said = "add \(t)"; c.run() }
    case 6, 7, 8, 9: drag(&d, stage)
    case 10: if let l = d.any(looks), let f = stage.place(l.id) { said = "double click on \(l.name)"; mouse(stage, .leftMouseDown, NSPoint(x: f.midX, y: f.midY), clicks: 2) }
    case 11: guard let id = stage.chosen, let l = cameras.look(id), !l.locked else { said = "-"; return }; let k = d.any([123, 124, 125, 126, 53])!; said = "key \(k) for \(l.name)"
      stage.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: d.roll(2) == 0 ? .shift : [], timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(k))!)
    case 12: size = d.any([NSSize(width: 640, height: 360), NSSize(width: 1120, height: 630), NSSize(width: 1512, height: 944), NSSize(width: 3440, height: 1440), NSSize(width: 640 + d.roll(900), height: 360 + d.roll(700))])!; said = "game window \(Int(size.width))x\(Int(size.height))"; window.setContentSize(size)
    case 13: guard let v = director.viewers else { said = "-"; return }; let k = [v.backingScaleFactor, v.backingScaleFactor, 1, 2][d.roll(4)]; v.enough(k); v.enough(v.backingScaleFactor); let w = max(640.0, Viewers.least(scale: v.backingScaleFactor).width) + Double(d.roll(1900)); said = "stream window \(Int(w)) wide"; v.setContentSize(NSSize(width: w, height: w * 9 / 16))
    case 14: ratio = d.any([16.0 / 9, 16.0 / 9, 4.0 / 3, 21.0 / 9, 1.0, 9.0 / 16])!; said = "the console sends \(String(format: "%.2f", ratio))"; stage.refresh()
    case 15: said = "C"; cameras.shown.toggle()
    case 16: said = "L"; cameras.nextSplit()
    case 17: said = "only for viewers \(!cameras.viewersOnly)"; cameras.viewersOnly.toggle()
    case 18: guard let v = director.viewers else { said = "-"; return }; said = "closes the stream window"; v.close()
    case 19: guard let l = d.any(looks), let w = stage.own(l.id) else { said = "-"; return }; said = "closes \(l.name)'s own window"; w.close()
    case 20: let i = d.roll(5); if plugged.contains(i) { plugged.remove(i); said = "unplugs \(World.names[i])" } else { plugged.insert(i); said = "plugs in \(World.names[i])" }; cameras.refresh()
    case 21: let id = "cam \(d.roll(5))", w = d.roll(3); said = "\(id) \(["works", "turns black", "falls silent"][w])"; FakeFeed.black.remove(id); FakeFeed.silent.remove(id); if w == 1 { FakeFeed.black.insert(id) } else if w == 2 { FakeFeed.silent.insert(id) }
    case 22: let s = 1 + d.roll(8); said = "\(s) s pass"; mail(); for _ in 0..<s { cameras.watch() }
    case 23: said = "news arrives"; mail()
    case 25, 28, 29: guard let c = looks.first(where: { $0.phone && !$0.hidden }), cameras.shown, FakeFeed.lit[c.id] == 1 else { said = "-"; return }; if d.roll(5) > 0 { paused.remove(c.id); FakeFeed.silent.remove(c.id); cameras.refresh(); mail(); for _ in 0..<5 { cameras.watch() } }; let sure = cameras.played(c.id) >= 3, noticed = d.roll(3); said = "taps Disconnect on \(c.name)\(sure ? "" : ", which had hardly started")"; paused.remove(c.id)
      vanish(noticed, c.id); if sure { ended.insert(c.id); endings += 1; for _ in 0..<(2 + d.roll(9)) { cameras.refresh(); cameras.watch(); mail() }; if cameras.look(c.id)?.hidden != true { trouble = "\(c.name) was disconnected and came back by itself" } }
    case 26: guard let c = looks.first(where: { $0.phone && !$0.hidden }), cameras.shown, FakeFeed.lit[c.id] == 1, plugged.contains(all.firstIndex { $0.id == c.id }!) else { said = "-"; return }; let was = FakeFeed.starts[c.id] ?? 0; pauses += 1
      if paused.contains(c.id) { paused.remove(c.id); said = "taps Resume on \(c.name)" } else { paused.insert(c.id); said = "taps Pause on \(c.name)" }; cameras.refresh(); let s = 1 + d.roll(40); for _ in 0..<s { cameras.watch() }
      if paused.contains(c.id), cameras.states[c.id] != .paused || FakeFeed.starts[c.id] != was { trouble = "\(c.name) is paused, and the app says \(String(describing: cameras.states[c.id])) or started it again" }
    case 27: said = "the Mac sleeps and wakes"; let on = cameras.shown ? looks.filter { $0.phone && !$0.hidden }.map(\.id) : []; cameras.doze(true); vanish(1, ""); cameras.doze(false); cameras.refresh(); mail(); for id in on where cameras.look(id)?.hidden != false { trouble = "an iPhone did not come back after sleep" }
    case 24: said = "quits and opens it again"; reopen()
    default: guard let l = d.any(looks) else { said = "-"; return }; let v = d.any([-1, 0, 0.5, 1, 4, .nan, .infinity, d.unit()])!, k = d.roll(7); said = "slider \(k) of \(l.name) to \(v)" // the Adjust panel
      if k == 6 { cameras.reshape(l.id, to: v) } else { cameras.edit(l.id) { switch k { case 0: $0.panX = v; case 1: $0.panY = v; case 2: $0.zoom = v; case 3: $0.width = v; case 4: $0.soft = v; default: $0.corner = v; $0.sides ^= 1 << d.roll(4) } } } }
    settle() }
  /// macOS drops every iPhone from its list for a moment when one is ended, and then lists them all again.
  func vanish(_ how: Int, _ id: String) { let was = plugged; if how > 0 { plugged.subtract([1, 2]); cameras.refresh() }; if how != 1, !id.isEmpty { cameras.left(id) }; plugged = was; cameras.refresh() }
  func mail() { let m = FakeFeed.mail; FakeFeed.mail = []; m.forEach { $0() } }
  private var before: [CameraLook] = []
  func reopen() { let l = cameras.looks, s = cameras.split, sh = cameras.share, v = cameras.viewersOnly; quit(); launch(); before = l
    if cameras.looks != l { trouble = "after opening again the cameras look different: \(l) \(cameras.looks)" }; if cameras.split != s || abs(cameras.share - sh) > 1e-9 || cameras.viewersOnly != v { trouble = "after opening again the layout is \(cameras.split) \(cameras.share) \(cameras.viewersOnly), it was \(s) \(sh) \(v)" } }
  var trouble: String?
  func mouse(_ s: Stage, _ t: NSEvent.EventType, _ p: NSPoint, clicks: Int = 1, flags: NSEvent.ModifierFlags = []) {
    let e = NSEvent.mouseEvent(with: t, location: s.convert(p, to: nil), modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    switch t { case .leftMouseDown: s.mouseDown(with: e); case .leftMouseDragged: s.mouseDragged(with: e); default: s.mouseUp(with: e) } }
  func drag(_ d: inout Dice, _ s: Stage) {
    let b = s.bounds; func spot(_ d: inout Dice) -> NSPoint { switch d.roll(4) { case 0: return NSPoint(x: d.any([-20.0, 1, b.width / 2, b.width - 1, b.width + 30])!, y: d.any([-20.0, 1, b.height / 2, b.height - 1, b.height + 30])!); default: return NSPoint(x: d.unit() * b.width, y: d.unit() * b.height) } }
    var p = spot(&d), what = "the game"; let bars = s.placed.bars
    if let l = d.any(cameras.looks), let f = s.place(l.id), d.roll(8) > 0 { what = l.name; p = d.any([NSPoint(x: f.midX, y: f.midY), NSPoint(x: f.minX + f.width * 0.3, y: f.minY + f.height * 0.3), NSPoint(x: f.minX, y: f.minY), NSPoint(x: f.maxX, y: f.maxY), NSPoint(x: f.maxX, y: f.midY), NSPoint(x: f.midX, y: f.minY)])! }
    if let r = d.any(bars), d.roll(4) == 0 { what = "the divider"; p = NSPoint(x: r.midX, y: r.midY) }
    let flags: NSEvent.ModifierFlags = d.any([[], [], .option, .command])!, held = cameras.looks; guard s.hitTest(s.superview!.convert(p, from: s)) === s else { said = "a click on \(what) goes to the game"; return }
    let steps = 1 + d.roll(4); var to = p; mouse(s, .leftMouseDown, p, flags: flags); for _ in 0..<steps { to = spot(&d); mouse(s, .leftMouseDragged, to, flags: flags); if let w = wrong(resting: false) { trouble = "while dragging: " + w } }
    if d.roll(6) == 0 { cameras.refresh(); cameras.watch() }; mouse(s, .leftMouseUp, to, flags: flags); said = "drags \(what) from \(Int(p.x)),\(Int(p.y)) to \(Int(to.x)),\(Int(to.y))"
    for c in held where c.locked { if let n = cameras.look(c.id), n.x != c.x || n.y != c.y || n.width != c.width { trouble = "a locked camera was moved" } } }

  // MARK: What must hold at every moment, whatever was done.
  func wrong(resting: Bool = true) -> String? {
    let s = director.stage, looks = cameras.looks, on = cameras.viewersOnly, whole = Director.whole
    // Who sees what
    if on != (director.viewers != nil) { return "only for viewers is \(on), but its window \(director.viewers == nil ? "is missing" : "is there")" }
    if on != copying { return on ? "the stream window gets no pictures" : "pictures are still copied for a stream that ended" }
    if on, room != whole { return "the player's own game shrank to \(room) although the cameras are only for viewers" }
    if (s.window === director.viewers) != on || (s.superview === home) == on { return "the cameras are in the wrong window" }
    if !on, let a = home.subviews.firstIndex(of: s), let b = home.subviews.firstIndex(of: front), a > b { return "the cameras cover the buttons" }
    if let v = director.viewers { if v.canHide || v.styleMask.contains(.miniaturizable) { return "the stream window can be hidden or minimised, which freezes the stream" }; let l = Viewers.least(scale: v.backingScaleFactor); if v.contentView!.bounds.width < l.width - 1 { return "the stream has only \(v.pixels) pixels" }; if v.contentView!.bounds != s.frame { return "the cameras do not fill the stream window" } }
    else if s.frame != home.bounds { return "the cameras' layer is \(s.frame), the window \(home.bounds)" }
    // Everyone has a place, nobody covers the game in a fixed layout, nothing is lost off the edge
    let area = director.viewers?.area ?? room, b = s.bounds, plan = s.placed
    let wanted = cameras.shown ? looks.filter { !$0.hidden && !$0.apart && (cameras.states[$0.id] ?? .starting).showable } : [], apart = cameras.shown ? looks.filter { !$0.hidden && $0.apart } : []
    if s.count.over != wanted.count { return "\(wanted.count) cameras should be in the picture, \(s.count.over) are" }; if s.count.apart != apart.count { return "\(apart.count) cameras should have their own window, \(s.count.apart) do" }
    let fixed = cameras.split != .over && !wanted.isEmpty; if fixed != !plan.cells.isEmpty { return "layout \(cameras.split) with \(wanted.count) cameras has \(plan.cells.count) places" }; if !fixed, area != whole { return "the game has only \(area) of its window and nobody needs the rest" }
    let g = CGRect(x: area.minX * b.width, y: area.minY * b.height, width: area.width * b.width, height: area.height * b.height)
    if !b.insetBy(dx: -1, dy: -1).contains(g) || area.width < 0.4 || area.height < 0.4 { return "the game is left with \(area)" }
    if let v = director.viewers { let f = v.gameFrame; if abs(f.width - g.width) > 1.5 || abs(f.minX - g.minX) > 1.5 { return "the stream's game is drawn at \(f), its place is \(g)" } }
    var taken: [CGRect] = []; let pic = Layout.picture(in: b, ratio: ratio)
    for c in wanted { guard let f = s.place(c.id) else { return "\(c.name) has no place" }
      if !(fixed ? b : pic).insetBy(dx: -1, dy: -1).contains(f) { return "\(c.name) sticks out: \(f) in \(fixed ? b : pic)" }; if f.width < 12 || f.height < 8 { return "\(c.name) is too small to find: \(f)" }
      if fixed { if f.insetBy(dx: 0.5, dy: 0.5).intersects(g) { return "\(c.name) covers the game" }; if taken.contains(where: { $0.insetBy(dx: 0.5, dy: 0.5).intersects(f) }) { return "two cameras in one place" }; taken.append(f) } }
    // A camera's light is on exactly when it is used
    for c in all { let l = cameras.look(c.id), use = cameras.shown && l != nil && !l!.hidden, lit = FakeFeed.lit[c.id] ?? 0; if lit > 1 { return "\(c.name) was started \(lit) times" }; if lit > 0, !use { return "\(c.name) still runs although it is \(l == nil ? "removed" : "hidden")" }; if use, lit == 0, plugged.contains(all.firstIndex { $0.id == c.id }!), cameras.states[c.id] != .gone { return "\(c.name) should run and does not (\(String(describing: cameras.states[c.id])))" } }
    if all.filter({ $0.isPhone && (FakeFeed.lit[$0.id] ?? 0) > 0 }).count > 1 { return "two iPhones run at once: one of them would only be black" }; if let e = ended.first(where: { (FakeFeed.lit[$0] ?? 0) > 0 }) { return "\(e) runs although it was disconnected on the iPhone" }
    if reserved != Set(looks.map(\.id)) { return "a camera could be opened as the game" }
    // Values a person can live with, and always a way back
    if looks.count > Layout.most || Set(looks.map(\.id)).count != looks.count { return "\(looks.count) cameras, \(Set(looks.map(\.id)).count) different" }
    for c in looks { if ![c.x, c.y, c.width, c.zoom, c.panX, c.panY, c.soft, c.corner, c.opacity, c.aspect].allSatisfy(\.isFinite) || c.width < Layout.least - 1e-9 || c.width > 1 || c.opacity < 0.2 || c.zoom < 1 || abs(c.panX) > 1 || abs(c.panY) > 1 { return "impossible look \(c)" } }
    if resting { if !s.resting { return "a guide line or a half finished drag stayed behind" }
      let m = cameras.menu(), t = m.items.map(\.title); if !t.contains("Only for Viewers") { return "no way in the menu to switch only for viewers off" }; if !looks.isEmpty, !t.contains("Show Cameras") || !looks.allSatisfy({ c in t.contains(c.name) }) { return "the menu does not list every camera" } }
    if FakeFeed.alive > looks.count + FakeFeed.mail.count + 8 { return "\(FakeFeed.alive) cameras are still in memory" }
    return nil }
}

@main struct Life { static func main() {
  setvbuf(stdout, nil, _IOLBF, 0); NSApplication.shared.setActivationPolicy(.prohibited); Log.on = false; Stage.open = { _ in }
  let a = CommandLine.arguments, seed = a.count > 1 ? UInt64(a[1])! : 1, lives = a.count > 2 ? Int(a[2])! : 40, long = a.count > 3 ? Int(a[3])! : 250
  /// Plays a life. Returns the action it broke at and why.
  func play(_ life: [UInt64], tell: Bool = false) -> (Int, String)? { autoreleasepool { let w = World(); defer { w.quit() }
    for (i, n) in life.enumerated() { let bad: String? = autoreleasepool { w.said = "-"; w.trouble = nil; w.act(n); return w.trouble ?? w.wrong() }; if tell, w.said != "-" { print("         \(w.said)") }; if let bad { return (i, bad) } }; return nil } }
  // Every shape at every size, marked and not, in the smallest and an ordinary window: drawing must never end the app.
  do { let w = World(); w.cameras.add(w.all[0]); w.cameras.add(w.all[1]); w.mail(); var n = 0; for (sz, split) in [(NSSize(width: 640, height: 360), Layout.Split.over), (NSSize(width: 1120, height: 630), .over), (NSSize(width: 640, height: 360), .top), (NSSize(width: 640, height: 360), .left)] { w.window.setContentSize(sz); w.cameras.snap(split); w.settle()
      for a in stride(from: -2.0, through: 2, by: 0.25) { for wide in [0.0, 0.08, 0.15, 0.4, 1] { for (shape, corner, soft) in [(CameraLook.Shape.free, 0.5, 0.0), (.free, 0.12, 1), (.circle, 0, 0.5)] { autoreleasepool { w.cameras.edit("cam 0") { $0.shape = shape; $0.aspect = pow(2, a); $0.width = wide; $0.corner = corner; $0.soft = soft; $0.x = 0.5; $0.y = 0.5 }; w.settle() // only now is it really drawn
        if let f = w.director.stage.place("cam 0") { w.mouse(w.director.stage, .leftMouseDown, NSPoint(x: f.midX, y: f.midY)); w.mouse(w.director.stage, .leftMouseUp, NSPoint(x: f.midX, y: f.midY)) }; n += 1; if let bad = w.wrong() { print("  FAIL shape \(shape) \(pow(2, a)) size \(wide) in \(sz): \(bad)\nLIFE FAIL"); exit(1) } } } } } }
    w.quit(); print("  ok   \(n) shapes and sizes of a camera can be drawn, marked and held") }
  // Every combination, one by one: each shape, frame, handle, window and game shape pulled out and in with the mouse; then each layout with one to four cameras.
  if seed == 1 { let w = World(); w.cameras.add(w.all[0]); w.mail(); var n = 0, bad: [String: Int] = [:], first: [String: String] = [:]; let sizes = [NSSize(width: 640, height: 360), NSSize(width: 1120, height: 630), NSSize(width: 1512, height: 944), NSSize(width: 3440, height: 1440), NSSize(width: 700, height: 1100)], games = [16.0 / 9, 4.0 / 3, 21.0 / 9, 1, 9.0 / 16]
    func slip(_ k: String, _ s: String) { bad[k, default: 0] += 1; if first[k] == nil { first[k] = s } }
    func borders(_ l: CALayer) -> [CALayer] { (l.borderWidth > 0 && !l.isHidden ? [l] : []) + (l.sublayers ?? []).flatMap(borders) }
    for size in sizes { w.window.setContentSize(size); w.size = size; for game in games { w.ratio = game; w.settle(); let s = w.director.stage, pic = Layout.picture(in: s.bounds, ratio: game)
      for shape in CameraLook.Shape.allCases { for edge in CameraLook.Edge.allCases { for soft in [0.0, 0.6] { for k in Layout.Handle.allCases where k.corner || shape != .circle { for out in [true, false] { autoreleasepool {
        w.cameras.edit("cam 0") { $0.shape = shape; $0.aspect = 1.4; $0.edge = edge; $0.soft = soft; $0.x = 0.5; $0.y = 0.5; $0.width = 1 }; w.cameras.edit("cam 0") { $0.width *= 0.55 }; s.refresh(); guard let f = s.place("cam 0") else { slip("no place", "\(size) \(shape)"); return }; n += 1
        let what = "\(shape) \(edge) soft \(soft) \(k) \(out ? "out" : "in"), window \(Int(size.width))x\(Int(size.height)), game \(String(format: "%.2f", game))", l = k == .left || k == .topLeft || k == .bottomLeft, r = k == .right || k == .topRight || k == .bottomRight, t = k == .top || k == .topLeft || k == .topRight, b = k == .bottom || k == .bottomLeft || k == .bottomRight
        let p = NSPoint(x: l ? f.minX : r ? f.maxX : f.midX, y: t ? f.minY : b ? f.maxY : f.midY), g = (out ? 1.0 : -1.0) * 0.15, q = NSPoint(x: p.x + (l ? -1 : r ? 1 : 0) * f.width * g, y: p.y + (t ? -1 : b ? 1 : 0) * f.height * g)
        w.mouse(s, .leftMouseDown, p); w.mouse(s, .leftMouseDragged, NSPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)); w.mouse(s, .leftMouseDragged, q); w.mouse(s, .leftMouseUp, q); guard let h = s.place("cam 0"), let c = w.cameras.look("cam 0") else { slip("lost", what); return }
        let e = 0.6; if !pic.insetBy(dx: -e, dy: -e).contains(h) { slip("sticks out of the game", "\(what): \(h) in \(pic)") }
        if !l && !r ? abs(h.minX - f.minX) > e || abs(h.maxX - f.maxX) > e : abs(l ? h.maxX - f.maxX : h.minX - f.minX) > e { slip("the other side moved sideways", "\(what): \(f) -> \(h)") }
        if !t && !b ? abs(h.minY - f.minY) > e || abs(h.maxY - f.maxY) > e : abs(t ? h.maxY - f.maxY : h.minY - f.minY) > e { slip("the other side moved up or down", "\(what): \(f) -> \(h)") }
        if (l || r) && abs((l ? h.minX : h.maxX) - q.x) > e || (t || b) && abs((t ? h.minY : h.maxY) - q.y) > e { slip("does not follow the mouse", "\(what): mouse \(q), \(f) -> \(h)") }
        if k.corner ? c.shape != shape || abs(h.width / h.height - f.width / f.height) > 0.02 : c.shape != .free { slip("wrong shape afterwards", "\(what): \(c.shape) \(h)") }; if c.edge != edge || c.soft != soft { slip("frame or soft edge forgotten", what) }
        if let v = s.subviews.first(where: { $0.frame == h }), let y = v.layer { let rims = borders(y); if (edge != .none && soft == 0) != !rims.isEmpty { slip("frame drawn wrongly", "\(what): \(rims.count)") }; if rims.contains(where: { abs($0.frame.width - h.width) > e || abs($0.frame.height - h.height) > e || $0.cornerRadius > min(h.width, h.height) / 2 + e }) { slip("the frame does not fit the camera", what) } } else { slip("the picture is not where its place is", what) }
        if let y = w.wrong(resting: false) { slip("wrong", "\(what): \(y)") } } } } } } } } }
    print("  \(bad.isEmpty ? "ok  " : "FAIL") every shape, frame, handle, window and game shape: \(n) pulls follow the mouse and move nothing else\(bad.map { "\n       NOT \($0.value) x \($0.key): \(first[$0.key]!)" }.joined())"); let one = bad.isEmpty; bad = [:]; first = [:]; n = 0
    let shapes = CameraLook.Shape.allCases, edges = CameraLook.Edge.allCases
    for many in 1...4 { if many > 1, case let i = [3, 4, 1][many - 2] { w.cameras.add(w.all[i]); w.mail() }; let ids = w.cameras.looks.map(\.id); if ids.count != many { slip("camera not added", "\(many)") }
      for viewers in [false, true] { w.cameras.viewersOnly = viewers; for split in Layout.Split.allCases { for game in games { w.ratio = game; for turn in shapes.indices { autoreleasepool {
        w.cameras.snap(.over); for (i, id) in ids.enumerated() { w.cameras.edit(id) { $0.shape = shapes[(turn + i) % shapes.count]; $0.edge = edges[(turn + i) % edges.count]; $0.soft = turn % 3 == 0 ? 0.5 : 0; $0.width = 0.2; $0.x = 0.2 + 0.2 * Double(i); $0.y = 0.5 } }; let held = w.cameras.looks; w.cameras.snap(split)
        for size in sizes + [sizes[0]] { let what = "\(split), \(many) cameras, from \(shapes[turn]), viewers only \(viewers), \(Int(size.width))x\(Int(size.height)), game \(String(format: "%.2f", game))"; n += 1
          if viewers, let v = w.director.viewers { v.setContentSize(NSSize(width: max(size.width, v.contentMinSize.width), height: max(size.height, v.contentMinSize.height))) } else { w.window.setContentSize(size) }; w.settle(); let s = w.director.stage; s.refresh(); if let y = w.wrong() { slip(String(y.prefix(20)), "\(what): \(y)") }
          if split != .over { let was = w.cameras.share; for bar in s.placed.bars.indices { for far in [0.02, 0.3, 0.98] { guard s.placed.bars.indices.contains(bar) else { continue }; let r = s.placed.bars[bar], p = NSPoint(x: r.midX, y: r.midY), q = split.level ? NSPoint(x: p.x, y: s.bounds.height * far) : NSPoint(x: s.bounds.width * far, y: p.y); w.mouse(s, .leftMouseDown, p); w.mouse(s, .leftMouseDragged, q); w.mouse(s, .leftMouseUp, q); if let y = w.wrong() { slip("divider: " + y.prefix(20), "\(what), divider to \(far): \(y)") } } }; w.cameras.divide(was, done: true) } }
        if w.cameras.looks != held { slip("a layout changed a camera's own look", "\(split), \(many) cameras, from \(shapes[turn])") } } } } } } }
    w.quit(); print("  \(bad.isEmpty ? "ok  " : "FAIL") every layout with one to four cameras, all shapes and frames, resized through all windows, divider to both ends: \(n) situations\(bad.map { "\n       NOT \($0.value) x \($0.key): \(first[$0.key]!)" }.joined())"); if !one || !bad.isEmpty { print("LIFE FAIL"); exit(1) } }
  // The owner's evening of 2026-12-25: two iPhones saved by a version that did not know what an iPhone is.
  do { let w = World(); var bad: [String] = []; func must(_ ok: Bool, _ s: String) { if !ok { bad.append(s) }; if let b = w.wrong() { bad.append(b) } }; func pass(_ s: Int) { for _ in 0..<s { w.cameras.refresh(); w.cameras.watch(); w.mail(); w.settle() } }
    let a = "cam 1", b = "cam 2", lit = { (i: String) in (FakeFeed.lit[i] ?? 0) > 0 }; w.quit(); var l = [CameraLook(id: "cam 0", name: "Desk"), CameraLook(id: b, name: "Other phone"), CameraLook(id: a, name: "Phone")]; l[0].x = 0.2; w.store.set(try! JSONEncoder().encode(l), forKey: "cameras"); w.launch(); pass(5)
    must(lit(a) && !lit(b) && w.cameras.word(w.cameras.look(b)!) == "Off: one iPhone at a time", "opened with two saved iPhones, one runs and the other says why not"); w.cameras.snap(.left); pass(5); let two = w.room.width
    w.vanish(2, a); pass(120); must(!lit(a) && !lit(b) && w.director.stage.count.over == 1 && w.room.width == two && w.director.stage.placed.cells.count == 1, "Disconnect on the iPhone: it stays off, the other does not jump in, its place closes"); must(w.cameras.word(w.cameras.look(a)!) == "Disconnected", "the list says so")
    must(w.cameras.addMenu().items.contains { $0.title == "Phone" } && w.cameras.addMenu().items.contains { $0.title == "Other phone" }, "both can be added again")
    (w.cameras.addMenu().items.first { $0.title == "Other phone" } as? Cameras.Choice)?.run(); pass(5); must(lit(b) && !lit(a) && w.director.stage.count.over == 2, "added again by hand, it runs"); must(w.cameras.addMenu().items.contains { $0.title == "Phone, instead of Other phone" }, "the menu says that one replaces the other")
    w.cameras.edit(a) { $0.hidden = false }; w.vanish(1, ""); pass(5); must(lit(a) && !lit(b) && !w.cameras.look(a)!.hidden, "switching over survives the moment in which macOS drops both"); let n = FakeFeed.starts[a]
    w.paused = [a]; pass(300); must(w.cameras.states[a] == .paused && FakeFeed.starts[a] == n && w.director.stage.count.over == 1, "Pause: waits as long as it takes, gives up its place, is never started again"); w.paused = []; pass(3); must(w.cameras.states[a] == .on && w.director.stage.count.over == 2 && FakeFeed.starts[a] == n, "Resume: back in its place")
    w.plugged.remove(1); pass(2); w.plugged.insert(1); pass(30); must(!lit(a), "carried out of reach and back, it does not turn itself on"); w.reopen(); pass(5); must(!lit(a) && !lit(b), "nor when the app is opened again"); if let t = w.trouble { bad.append(t) }
    w.quit(); print("  \(bad.isEmpty ? "ok  " : "FAIL") two iPhones: Disconnect means off, one at a time, Pause waits, nothing turns itself on\(bad.map { "\n       NOT: \($0)" }.joined())"); if !bad.isEmpty { print("LIFE FAIL"); exit(1) } }
  // The stream window dragged from a Retina display to an ordinary one.
  do { let w = World(); w.cameras.viewersOnly = true; w.settle(); let v = w.director.viewers!; v.enough(2); v.setContentSize(NSSize(width: 640, height: 360)); v.enough(1); let ok = v.contentView!.bounds.width >= 1280 && v.contentMinSize.width == 1280; w.quit(); print("  \(ok ? "ok  " : "FAIL") moved to a display without Retina, the stream keeps 720 lines"); if !ok { print("LIFE FAIL"); exit(1) } }
  // One damaged camera in the settings must not cost the others, and one listed twice comes once.
  do { let w = World(); w.cameras.add(w.all[0]); w.cameras.add(w.all[1]); var l = try! JSONSerialization.jsonObject(with: w.store.data(forKey: "cameras")!) as! [Any]; l.insert(["name": 5], at: 1); l.append(l[0]); w.store.set(try! JSONSerialization.data(withJSONObject: l), forKey: "cameras"); w.quit(); w.launch(); let ok = w.cameras.looks.map(\.id) == ["cam 0", "cam 1"] && w.wrong() == nil; w.quit(); print("  \(ok ? "ok  " : "FAIL") a damaged camera in the settings costs only itself"); if !ok { print("LIFE FAIL"); exit(1) } }
  var counts: [String: Int] = [:], actions = 0, worst = 0.0
  for l in 0..<lives { var d = Dice(seed &+ UInt64(l) &* 7919); let life = (0..<long).map { _ in d.next() }; let t = CACurrentMediaTime(); if let (at, why) = play(life) {
      var short = Array(life[...at]), k = max(1, short.count / 2); let kind = why.prefix(24) // leave out what is not needed
      while true { var i = 0, cut = false; while i < short.count { var t = short; t.removeSubrange(i..<min(short.count, i + k)); if let r = play(t), r.1.prefix(24) == kind { short = Array(t[...r.0]); cut = true } else { i += k } }; if k == 1, !cut { break }; k = max(1, k / 2) }
      print("  FAIL life \(l) of seed \(seed): \(why)\n       the shortest way there:"); _ = play(short, tell: true); print("LIFE FAIL"); exit(1) }
    actions += long; worst = max(worst, CACurrentMediaTime() - t) }
  // What was really exercised: a test that never reaches the hard places proves nothing.
  do { let w = World(); var d = Dice(seed); var phones = 0, both = 0, fixedViewers = 0, three = 0, blackFixed = 0; for k in 0..<9000 { if k >= 1500, [w.endings, w.pauses, both, fixedViewers, three, blackFixed].allSatisfy({ $0 >= 10 }) { break }; autoreleasepool { w.act(d.next()) }; if w.cameras.viewersOnly { both += 1; if w.cameras.split != .over, !w.director.stage.placed.cells.isEmpty { fixedViewers += 1 } }; phones = w.endings; if w.director.stage.count.over >= 3 { three += 1 }; if w.cameras.states.values.contains(.black), w.cameras.split != .over { blackFixed += 1 } }; autoreleasepool { w.quit() }
    counts = ["an iPhone disconnected by its owner": phones, "paused or resumed": w.pauses, "only for viewers": both, "with a fixed layout": fixedViewers, "three or more cameras": three, "a black camera in a fixed layout": blackFixed]; let thin = counts.filter { $0.value < 10 }; print("  \(thin.isEmpty ? "ok  " : "FAIL") the random lives reach the hard places: \(counts.map { "\($0.key) \($0.value)" }.sorted().joined(separator: ", "))"); if !thin.isEmpty { print("LIFE FAIL"); exit(1) }
    for _ in 0..<5 { autoreleasepool { _ = RunLoop.main.run(mode: .default, before: Date() + 0.02) } }; let left = w.gone.filter { $0() != nil }.count; print("  \(left <= 2 ? "ok  " : "FAIL") \(w.gone.count) stream windows opened and closed, none stays in memory: \(left) left"); if left > 2 { print("LIFE FAIL"); exit(1) } }
  print("  ok   \(lives) random lives of a streamer, \(actions) actions, everything holds after each (seed \(seed))"); print("LIFE PASS") } }
