// Draws the menu bar icon and its panel into pictures, in every state, light and dark, without showing a window.
// Also checks what a picture can prove: sizes, that text stands out, and that the glass falls back as it should.
import AppKit
import AVFoundation
import SwiftUI
var bad = 0
func check(_ ok: Bool, _ s: String) { print(ok ? "  ok   \(s)" : "  FAIL \(s)"); if !ok { bad += 1 } }
/// Waits for something to be so, not for a time: a slow core is not a fault.
func wait(_ most: Double = 12, _ ok: () -> Bool) { let end = Date() + most; repeat { RunLoop.current.run(until: Date() + 0.03) } while !ok() && Date() < end }
final class NoCard: CardSource { var onFrame: ((CVPixelBuffer, Double, Int) -> Void)?, onSound: ((UnsafeMutableAudioBufferListPointer, AudioStreamBasicDescription, Int) -> Void)?, onCards: (() -> Void)?, onTrouble: ((String) -> Void)?
  var opened = 0
  func cards() -> [Card] { [] }; func modes(_ c: Card) -> [Mode] { [Mode(width: 1920, height: 1080, rate: 60, code: "yuvs")] }; func link(_ c: Card) -> Link { .fast }; func start(_ c: Card, _ m: Mode, run: Int, done: @escaping (String?) -> Void) { opened += 1 }; func stop() {}; func findSound() {} }
/// Stands in for the class macOS 26 brings, to walk the same path here. It proves the wiring, not the look.
class StandInGlass: NSView { @objc dynamic var cornerRadius: CGFloat = 0; @objc dynamic var contentView: NSView? { didSet { if let c = contentView { c.frame = bounds; addSubview(c) } } } }

@main struct Face { static func main() throws {
  setvbuf(stdout, nil, _IOLBF, 0); let app = NSApplication.shared; app.setActivationPolicy(.prohibited); UserDefaults.standard.set(true, forKey: "menuBarRate")
  let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "build/face"); try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
  Log.on = false
  let player = Player(engine: try Engine(shaders: String(contentsOfFile: "Sources/Core/Shaders.metal", encoding: .utf8))), source = NoCard(), model = Model(player: player, source: source, store: nil)
  let three = [Card(id: "pretend 0", name: "FaceTime HD Camera"), Card(id: "pretend 1", name: "Logitech StreamCam"), Card(id: "pretend 2", name: "iPhone 17 Pro Camera with a very long name")]
  let none = Cameras(store: nil, devices: { [] }), cams = Cameras(store: nil, devices: { three }, make: { PretendFeed(Int($0.suffix(1)) ?? 0, tell: $1) }); three.forEach(cams.add); cams.edit("pretend 1") { $0.locked = true }; cams.edit("pretend 2") { $0.hidden = true }; RunLoop.current.run(until: Date() + 0.5)
  let card = Card(id: "1", name: "V-Z632", vendor: 0x345f, product: 0x2130), mode = Mode(width: 1920, height: 1080, rate: 60, code: "yuvs"), smooth = (0..<60).map { Vitals(shown: [60, 60, 59, 60, 61][$0 % 5], new: 30, delay: 56, sound: 61) }
  let rough = (0..<60).map { $0 < 50 ? Vitals(shown: 60, new: 30, delay: 56, sound: 61) : Vitals(shown: 34 + $0 % 9, new: 30, uneven: 0.4, delay: 64, sound: 61) }
  let states: [(String, () -> Void)] = [
    ("good", { model.pose(.playing, card: card, mode: mode, seconds: smooth) }), ("airpods", { model.pose(.playing, card: card, mode: mode, seconds: smooth.map { var v = $0; v.sound = 172; return v }) }), ("gameslow", { model.pose(.playing, card: card, mode: mode, seconds: smooth + (0..<9).map { Vitals(shown: 53 + $0 % 3, new: 26 + $0 % 2, uneven: 0.12, delay: 50, sound: 61) }) }), ("rough", { model.pose(.playing, card: card, mode: mode, seconds: rough) }),
    ("heat", { model.pose(.playing, hint: .heat, card: card, mode: mode, seconds: smooth) }), ("nosound", { model.pose(.playing, hint: .noSound, card: card, mode: mode, seconds: smooth) }), ("black", { model.pose(.playing, hint: .black, card: card, mode: mode, seconds: smooth) }),
    ("still", { model.pose(.playing, card: card, mode: mode, seconds: smooth + [Vitals(), Vitals()]) }), ("waiting", { model.pose(.waiting) }), ("gone", { model.pose(.gone) }), ("starting", { model.pose(.starting, card: card, mode: mode) }), ("busy", { model.pose(.busy, card: card, mode: mode) }), ("blocked", { model.pose(.blocked) }),
    ("ask", { model.pose(.ask(Card(id: "2", name: "Mystery HDMI Device With A Long Name"))) }), ("nopicture", { model.pose(.noPicture, card: card, mode: mode) })]
  func picture(_ v: NSView, back: NSColor, dark: Bool, pad: CGFloat = 0) -> NSBitmapImageRep {
    let w = NSWindow(contentRect: v.frame.insetBy(dx: -pad, dy: -pad), styleMask: .borderless, backing: .buffered, defer: true); w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); w.isReleasedWhenClosed = false
    let base = NSView(frame: NSRect(origin: .zero, size: w.frame.size)); base.wantsLayer = true; w.contentView = base; v.setFrameOrigin(NSPoint(x: pad, y: pad)); base.addSubview(v); base.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date() + 0.05)
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(base.bounds.width * 2), pixelsHigh: Int(base.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; r.size = base.bounds.size
    let c = NSGraphicsContext(bitmapImageRep: r)!; NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = c; back.set(); NSRect(origin: .zero, size: r.size).fill(); NSGraphicsContext.restoreGraphicsState(); base.cacheDisplay(in: base.bounds, to: r); return r }
  func save(_ r: NSBitmapImageRep, _ n: String) { try! r.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n + ".png")) }
  print("Panel")
  var sizes: [String] = [], titles = Set<String>()
  for (n, set) in states { set(); cams.viewersOnly = n == "rough"; cams.streamSize = (1280, 720); titles.insert(model.pulse.health.title)
    for dark in [true, false] { let h = NSHostingView(rootView: Panel(model: model, pulse: model.pulse, cameras: ["good", "rough"].contains(n) ? cams : none, screenRate: 120, deeds: Deeds())); h.sizingOptions = .intrinsicContentSize; h.frame = NSRect(origin: .zero, size: h.fittingSize); if dark { sizes.append("\(n) \(Int(h.frame.height))") }
      if h.frame.width != Panel.width || h.frame.height > 1010 || h.frame.height < 120 { check(false, "\(n) fits: \(h.frame.size)") }
      save(picture(h, back: dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1), dark: dark), "panel-\(n)-\(dark ? "dark" : "light")") } }
  check(true, "heights: " + sizes.joined(separator: ", ")); check(titles.count == states.count - 1, "each state has words of its own (\(titles.count) titles; AirPods share the good one)")
  cams.viewersOnly = false; print("Icon")
  let lights: [Health.Light] = [.off, .working, .good, .notice, .problem], strip = NSView(frame: NSRect(x: 0, y: 0, width: 92 * 5, height: 24))
  for dark in [true, false] { strip.subviews.forEach { $0.removeFromSuperview() }
    for (i, l) in lights.enumerated() { let x = CGFloat(i) * 92 + 8, g = NSImageView(frame: NSRect(x: x, y: 3, width: Glyph.size.width, height: Glyph.size.height)); g.image = Glyph.image; g.contentTintColor = dark ? .white : .black; strip.addSubview(g)
      let p = Lamp(frame: Glyph.lamp.offsetBy(dx: x, dy: 3)); p.light = l; strip.addSubview(p); let t = NSTextField(labelWithAttributedString: MenuBar.title(["", "", "60 FPS", "41 FPS", "– FPS"][i])); t.textColor = dark ? .white : .black; t.frame = NSRect(x: x + 26, y: 4, width: 60, height: 16); strip.addSubview(t) }
    save(picture(strip, back: dark ? NSColor(red: 0.13, green: 0.14, blue: 0.20, alpha: 1) : NSColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 1), dark: dark), "icon-\(dark ? "dark" : "light")") }
  func bright(_ c: NSColor) -> Double { let s = c.usingColorSpace(.sRGB)!, f = { (v: CGFloat) -> Double in let x = Double(v); return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }; return 0.2126 * f(s.redComponent) + 0.7152 * f(s.greenComponent) + 0.0722 * f(s.blueComponent) }
  func contrast(_ a: NSColor, _ b: NSColor) -> Double { let x = bright(a), y = bright(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
  for dark in [true, false] { let bar = NSColor(srgbRed: dark ? 0.16 : 0.92, green: dark ? 0.16 : 0.92, blue: dark ? 0.18 : 0.94, alpha: 1), worst = lights.dropFirst().map { contrast($0.colour(dark: dark), bar) }.min()!; check(worst >= 3, String(format: "lights stand out on a %@ bar: at least %.1f to 1", dark ? "dark" : "light", worst)) }
  print("Glass")
  let real = NSClassFromString("NSGlassEffectView") != nil; let box = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100)); let plain = Backdrop.wrap(box)
  if !real, !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency { check(plain is NSVisualEffectView && box.superview === plain, "before macOS 26: the classic material")
    objc_registerClassPair(objc_allocateClassPair(StandInGlass.self, "NSGlassEffectView", 0)!); let b2 = NSView(frame: box.frame), g = Backdrop.wrap(b2, radius: 20); check(String(cString: object_getClassName(g)).contains("NSGlassEffectView") && (g as? StandInGlass)?.contentView === b2 && (g as? StandInGlass)?.cornerRadius == 20, "when the system has NSGlassEffectView: the panel sits in it, with its corners") }
  check(Backdrop.solid(NSView(frame: box.frame), 20) is Backdrop.Plate, "reduced transparency: a solid plate")
  print("Cameras")
  do { model.pose(.playing, card: card, mode: mode, seconds: smooth); let p = Panel(model: model, pulse: model.pulse, cameras: cams, screenRate: 120, deeds: Deeds(), tallest: 420), h = NSHostingView(rootView: p); h.frame = NSRect(x: 0, y: 0, width: Panel.width, height: h.fittingSize.height); check(h.frame.height <= 421, "on a low screen the panel scrolls instead of being cut off: \(Int(h.frame.height))") }
  check(cams.looks.count == 3 && cams.feeds.count == 2 && cams.states["pretend 0"] == .on && cams.states["pretend 2"] == .off, "three added, the hidden one is really off: \(cams.feeds.count) running")
  cams.shown = false; check(cams.feeds.isEmpty, "all hidden: none runs"); cams.shown = true; check(cams.feeds.count == 2, "shown again: only those that were")
  func press(_ m: NSMenu, _ path: String...) -> Bool { var m = m; for (i, t) in path.enumerated() { guard let x = m.items.first(where: { $0.title == t }), x.isEnabled else { return false }; if i == path.count - 1 { (x as? Cameras.Choice)?.run() } else if let s = x.submenu { m = s } }; return true }
  let id = "pretend 0"; var before = cams.look(id)!, dead: [String] = []
  for path in [["Position", "Top Left"], ["Size", "Large"], ["Size", "Whole Picture"], ["Size", "Small"], ["Shape", "Circle"], ["Shape", "Upright"], ["Corners", "Round"], ["Frame", "Amber"], ["Soft Edges", "Medium"], ["Closer", "2 ×"], ["See-Through", "50 %"], ["Mirror"], ["Shadow"], ["Lock in Place"], ["Lock in Place"], ["In Its Own Window"], ["In Its Own Window"], ["Show"], ["Show"], ["Reset Look"]] {
    let ok: Bool = path.count == 2 ? press(cams.menu(for: id), path[0], path[1]) : press(cams.menu(for: id), path[0]); let now = cams.look(id)!; if !ok || now == before { dead.append(path.joined(separator: " > ")) }; before = now }
  check(dead.isEmpty, "every choice in a camera's menu changes something" + dead.map { " NOT \($0)" }.joined())
  _ = press(cams.menu(), "Arrange Over the Game", Layout.Style.column.name); check(abs(cams.looks[0].x - cams.looks[1].x) < 1e-6, "arranging works from the menu")
  func alpha(_ i: CGImage, _ x: Int, _ y: Int) -> Int { let r = NSBitmapImageRep(cgImage: i); return Int((r.colorAt(x: x, y: y)?.alphaComponent ?? 0) * 255) }
  let stage = Stage(cams); stage.frame = NSRect(x: 0, y: 0, width: 1120, height: 630); stage.layoutSubtreeIfNeeded(); stage.refresh(); check(stage.count.over == 2, "two cameras lie over the game")
  var where_: [CGRect] = []; stage.area = { where_.append($0) }; var slips: [String] = []
  for s in Layout.Split.allCases { if !press(cams.menu(), "Layout", s.name) { slips.append("\(s): not in the menu"); continue }; stage.refresh(); let a = where_.last ?? .zero, live = cams.looks.filter { !$0.hidden }.compactMap { stage.place($0.id) }, g = CGRect(x: a.minX * 1120, y: a.minY * 630, width: a.width * 1120, height: a.height * 630)
    if s == .over ? a != CGRect(x: 0, y: 0, width: 1, height: 1) : live.count != 2 || live.contains(where: { $0.insetBy(dx: 0.5, dy: 0.5).intersects(g) }) { slips.append("\(s): \(a)") } }
  check(slips.isEmpty, "every fixed layout: from the menu, two cameras beside the game, the game's area handed on" + slips.map { " NOT \($0)" }.joined())
  cams.snap(.left); stage.refresh(); cams.edit("pretend 0") { $0.hidden = true }; cams.edit("pretend 1") { $0.hidden = true }; stage.refresh(); check(where_.last == CGRect(x: 0, y: 0, width: 1, height: 1), "all cameras hidden: the game grows back to the whole window"); cams.edit("pretend 0") { $0.hidden = false }; cams.edit("pretend 1") { $0.hidden = false }; cams.snap(.over); stage.refresh()
  do { cams.edit(id) { $0 = Layout.placed(Layout.fresh($0), .middle); $0.locked = false; $0.hidden = false }; cams.snap(.over); stage.refresh()
    // Real mouse events on a window that is never shown.
    let w = NSWindow(contentRect: stage.frame, styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = stage; stage.refresh()
    func at(_ p: CGPoint) -> NSPoint { stage.convert(p, to: nil) }
    func mouse(_ t: NSEvent.EventType, _ p: CGPoint, _ n: Int = 1) { let e = NSEvent.mouseEvent(with: t, location: at(p), modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: n, pressure: 1)!; switch t { case .leftMouseDown: stage.mouseDown(with: e); case .leftMouseDragged: stage.mouseDragged(with: e); default: stage.mouseUp(with: e) } }
    func drag(_ a: CGPoint, _ b: CGPoint) { mouse(.leftMouseDown, a); for k in 1...8 { mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * Double(k) / 8, y: a.y + (b.y - a.y) * Double(k) / 8)) }; mouse(.leftMouseUp, b) }
    var f = stage.place(id)!, h = f; drag(CGPoint(x: f.maxX, y: f.midY), CGPoint(x: f.minX + 90, y: f.midY)); h = stage.place(id)!; check(abs(h.width - 90) < 1 && abs(h.height - f.height) < 1 && cams.look(id)!.shape == .free, "pulling the side of a camera makes it a slim upright one: \(Int(h.width)) by \(Int(h.height))")
    stage.hover(at(CGPoint(x: h.midX, y: h.midY))); drag(CGPoint(x: h.midX, y: h.midY), CGPoint(x: h.midX + 30, y: h.midY)); check(cams.look(id)!.panX < -0.05 && stage.place(id)! == h, "the hand in the middle slides the picture and leaves the camera where it is")
    cams.snap(.left); stage.refresh(); f = stage.place(id)!; let before = cams.look(id)!.panX; drag(CGPoint(x: f.midX, y: f.midY - 60), CGPoint(x: f.midX - 40, y: f.midY - 60)); check(cams.look(id)!.panX > before && cams.split == .left, "in a fixed place a plain drag slides the picture"); drag(CGPoint(x: f.midX, y: f.midY - 60), CGPoint(x: 600, y: 300)); check(cams.split == .over, "taken well outside it comes loose")
    var asked = ""; cams.adjust = { asked = $0 }; f = stage.place(id)!; mouse(.leftMouseDown, CGPoint(x: f.midX, y: f.minY + 30), 2); check(asked == id, "a double click opens the sliders") }
  for dark in [true, false] { let h = NSHostingView(rootView: Adjust(cameras: cams, id: id) {}); h.sizingOptions = .intrinsicContentSize; h.frame = NSRect(origin: .zero, size: h.fittingSize); if h.frame.height > 760 { check(false, "the sliders fit: \(h.frame.height)") }; save(picture(h, back: dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1), dark: dark), "adjust-\(dark ? "dark" : "light")") }
  do { let m = Tile.fog(round: 30, fade: 40, circle: false, sides: 4).0, k = m.width / 2; check(alpha(m, 1, k) > 250 && alpha(m, m.width - 2, k) < 12, "only the chosen side fades") }
  _ = press(cams.menu(for: id), "Remove"); stage.refresh(); check(stage.count.over == 1 && cams.look(id) == nil && cams.free.map(\.id) == [id], "a removed camera is gone, stopped and free again")
  // Every mixture of cameras that show something and cameras that do not.
  do { let mix = Cameras(store: nil, devices: { three }, make: { PretendFeed(Int($0.suffix(1)) ?? 0, tell: $1) }), st = Stage(mix); st.frame = NSRect(x: 0, y: 0, width: 1120, height: 630); var a = CGRect.zero; st.area = { a = $0 }; three.forEach(mix.add); mix.snap(.left); wait { mix.states.count == 3 && mix.states.values.allSatisfy { $0 == .on } }; var bad: [String] = []
    func settle(_ n: Int = 5) { for _ in 0..<n { PretendFeed.act = PretendFeed.act.mapValues { ($0.count, $0.black) }; mix.watch(); RunLoop.current.run(until: Date() + 0.05) } }
    for code in 0..<27 { let how = [code % 3, code / 3 % 3, code / 9]; PretendFeed.act = [:]; for (i, h) in how.enumerated() { if h == 1 { PretendFeed.act[i] = (nil, true) } else if h == 2 { PretendFeed.act[i] = (7, false) } }; settle()
      let good = how.filter { $0 == 0 }.count, words = how.enumerated().allSatisfy { i, h in mix.states["pretend \(i)"] == [.on, .black, .trouble][h] }, full = a.width == 1
      if st.count.over != good || !words || full != (good == 0) { bad.append("\(how): \(st.count.over) shown, \(mix.states.values.map(\.word))") } }
    PretendFeed.act = [:]; settle(); check(bad.isEmpty && st.count.over == 3, "27 mixtures of good, black and silent cameras: each named rightly, only the good ones take a place, the game takes the rest" + bad.prefix(2).map { " NOT \($0)" }.joined()) }
  // The stream window opens at the size it had last time, so it lays the cameras out while it is still being made.
  do { UserDefaults.standard.set("100 100 480 270 0 0 1512 944 ", forKey: "NSWindow Frame stream"); defer { UserDefaults.standard.removeObject(forKey: "NSWindow Frame stream") }
    let few = Cameras(store: nil, devices: { three }, make: { PretendFeed(Int($0.suffix(1)) ?? 0, tell: $1) }), st = Stage(few), whole = CGRect(x: 0, y: 0, width: 1, height: 1); var mine = whole, bad: [String] = []; st.frame = NSRect(x: 0, y: 0, width: 1120, height: 630); three.forEach(few.add); wait { few.states.values.allSatisfy { $0 == .on } }
    for s in Layout.Split.allCases { few.snap(s); st.area = { mine = $0 }; st.removeFromSuperview(); mine = whole; let v = Viewers(st, closed: {}); v.contentView?.layoutSubtreeIfNeeded(); st.refresh(); few.snap(.over); few.snap(s); st.refresh()
      if mine != whole { bad.append("\(s): the player's game shrank to \(mine)") }; if (v.area == whole) != (s == .over) { bad.append("\(s): the viewers' game is \(v.area)") }; v.leave() }
    check(bad.isEmpty, "only for viewers: no layout ever takes room from the player's game" + bad.prefix(2).map { " NOT \($0)" }.joined()) }
  for (n, c) in [("box", false), ("circle", true)] { let m = Tile.fog(round: 30, fade: 40, circle: c).0, k = m.width / 2; let line = stride(from: 0, through: k, by: 4).map { alpha(m, $0, k) }; check(line.first! < 12 && line.last! > 250 && zip(line, line.dropFirst()).allSatisfy { $0 <= $1 + 1 } && alpha(m, 1, 1) < 6, "soft edges fade evenly to nothing: \(n)") }
  var plugged = three; let loose = Cameras(store: nil, devices: { plugged }, make: { PretendFeed(0, tell: $1) }); loose.add(three[0]); wait { loose.states[id] == .on }; plugged = []; loose.refresh(); let lost = loose.states[id]; plugged = three; loose.refresh(); wait(8) { loose.states[id] == .on || plugged.count < 3 }
  check(lost == .gone && loose.states[id] == .on && loose.look(id) != nil, "unplugged it says so, plugged back in it returns to its place")
  let d = UserDefaults(suiteName: "capturecade.face")!; d.removePersistentDomain(forName: "capturecade.face"); d.set(try! JSONEncoder().encode(cams.looks), forKey: "cameras"); check(Cameras(store: d, devices: { [] }, make: { PretendFeed(0, tell: $1) }).looks == cams.looks, "the layout is there again after a restart"); d.removePersistentDomain(forName: "capturecade.face")
  print("Deeds"); model.pose(.playing, card: card, mode: mode, seconds: smooth); model.reconnect(); check(source.opened == 1 && model.phase == .starting && model.pulse.health.light == .working, "reconnect opens the card again and the light says so")
  // For the README: the same panels with sensible names and numbers.
  do { let nice = [Card(id: "pretend 0", name: "FaceTime HD Camera"), Card(id: "pretend 1", name: "iPhone")], show = Cameras(store: nil, devices: { nice }, make: { PretendFeed(Int($0.suffix(1)) ?? 0, tell: $1) }); nice.forEach(show.add); wait { show.states.count == 2 && show.states.values.allSatisfy { $0 == .on } }
    show.viewersOnly = true; show.streamSize = (1920, 1080); show.edit("pretend 0") { $0.shape = .tall; $0.width = 0.2; $0.soft = 0.6; $0.sides = 1; $0.zoom = 1.4 }; model.pose(.playing, card: Card(id: "1", name: "USB3 Video", vendor: 0x345f, product: 0x2130), mode: mode, seconds: smooth)
    for (n, v) in [("menu-bar", AnyView(Panel(model: model, pulse: model.pulse, cameras: show, screenRate: 120, deeds: Deeds()))), ("adjust", AnyView(Adjust(cameras: show, id: "pretend 0", close: {})))] { let h = NSHostingView(rootView: v); h.frame = NSRect(origin: .zero, size: h.fittingSize); save(picture(h, back: NSColor(white: 0.16, alpha: 1), dark: true), "readme-\(n)") } }
  print(bad == 0 ? "FACE PASS" : "FACE FAIL: \(bad)"); exit(bad == 0 ? 0 : 1)
} }
