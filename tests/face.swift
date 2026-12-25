// Draws the menu bar icon and its panel into pictures, in every state, light and dark, without showing a window.
// Also checks what a picture can prove: sizes, that text stands out, and that the glass falls back as it should.
import AppKit
import AVFoundation
import SwiftUI
var bad = 0
func check(_ ok: Bool, _ s: String) { print(ok ? "  ok   \(s)" : "  FAIL \(s)"); if !ok { bad += 1 } }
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
  for (n, set) in states { set(); titles.insert(model.pulse.health.title)
    for dark in [true, false] { let h = NSHostingView(rootView: Panel(model: model, pulse: model.pulse, screenRate: 120, deeds: Deeds())); h.sizingOptions = .intrinsicContentSize; h.frame = NSRect(origin: .zero, size: h.fittingSize); if dark { sizes.append("\(n) \(Int(h.frame.height))") }
      if h.frame.width != Panel.width || h.frame.height > 620 || h.frame.height < 120 { check(false, "\(n) fits: \(h.frame.size)") }
      save(picture(h, back: dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1), dark: dark), "panel-\(n)-\(dark ? "dark" : "light")") } }
  check(true, "heights: " + sizes.joined(separator: ", ")); check(titles.count == states.count - 1, "each state has words of its own (\(titles.count) titles; AirPods share the good one)")
  print("Icon")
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
  print("Deeds"); model.pose(.playing, card: card, mode: mode, seconds: smooth); model.reconnect(); check(source.opened == 1 && model.phase == .starting && model.pulse.health.light == .working, "reconnect opens the card again and the light says so")
  print(bad == 0 ? "FACE PASS" : "FACE FAIL: \(bad)"); exit(bad == 0 ? 0 : 1)
} }
