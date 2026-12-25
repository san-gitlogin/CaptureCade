import AppKit
import Combine
import SwiftUI

extension Health.Light {
  /// Neon on a dark bar. On a light one the same hues go deeper, or they would vanish.
  func colour(dark: Bool) -> NSColor {
    func c(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(displayP3Red: r, green: g, blue: b, alpha: 1) }
    switch self {
    case .off: return .secondaryLabelColor
    case .working: return dark ? c(0.25, 0.80, 1.00) : c(0.00, 0.46, 0.84)
    case .good: return dark ? c(0.20, 1.00, 0.46) : c(0.00, 0.56, 0.24)
    case .notice: return dark ? c(1.00, 0.76, 0.16) : c(0.76, 0.42, 0.00)
    case .problem: return dark ? c(1.00, 0.30, 0.34) : c(0.84, 0.08, 0.14) }
  }
  var word: String { switch self { case .off: "No card"; case .working: "Working"; case .good: "Good"; case .notice: "Worth a look"; case .problem: "Needs you" } }
}

/// The light itself: a ring, a half, a dot, a triangle or a dot with a mark, never just a colour. Nothing in it moves.
final class Lamp: NSView {
  var light = Health.Light.off { didSet { if light != oldValue { needsDisplay = true } } }
  var glow = 1.0
  override func hitTest(_ p: NSPoint) -> NSView? { nil }
  override func viewDidChangeEffectiveAppearance() { needsDisplay = true }
  override var allowsVibrancy: Bool { false }
  override func draw(_ r: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight]).map { $0 == .darkAqua || $0 == .vibrantDark } ?? false
    let c = light.colour(dark: dark), side = min(bounds.width, bounds.height), d = side * 0.56, box = NSRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
    NSGraphicsContext.saveGraphicsState()
    if light != .off { let s = NSShadow(); s.shadowColor = c.withAlphaComponent(dark ? 0.95 : 0.45); s.shadowBlurRadius = side * 0.24 * glow; s.set() }
    c.set()
    switch light {
    case .off: let p = NSBezierPath(ovalIn: box.insetBy(dx: d * 0.10, dy: d * 0.10)); p.lineWidth = d * 0.2; p.stroke()
    case .working: // half full
      let m = NSPoint(x: box.midX, y: box.midY), p = NSBezierPath(ovalIn: box.insetBy(dx: d * 0.09, dy: d * 0.09)); p.lineWidth = d * 0.18; p.stroke(); let h = NSBezierPath(); h.appendArc(withCenter: m, radius: d * 0.44, startAngle: 180, endAngle: 360); h.close(); h.fill()
    case .good: NSBezierPath(ovalIn: box).fill()
    case .notice: let t = box.insetBy(dx: -d * 0.10, dy: -d * 0.04), p = NSBezierPath(); p.move(to: NSPoint(x: t.midX, y: t.maxY)); p.line(to: NSPoint(x: t.maxX, y: t.minY)); p.line(to: NSPoint(x: t.minX, y: t.minY)); p.close(); p.lineJoinStyle = .round; p.lineWidth = d * 0.12; p.fill(); p.stroke()
    case .problem: NSBezierPath(ovalIn: box.insetBy(dx: -d * 0.10, dy: -d * 0.10)).fill() }
    NSGraphicsContext.restoreGraphicsState()
    if light == .problem { NSColor.white.set(); let w = d * 0.20; NSBezierPath(roundedRect: NSRect(x: box.midX - w / 2, y: box.midY - d * 0.06, width: w, height: d * 0.46), xRadius: w / 2, yRadius: w / 2).fill(); NSBezierPath(ovalIn: NSRect(x: box.midX - w / 2, y: box.midY - d * 0.36, width: w, height: w)).fill() }
  }
}

/// The console's HDMI port, as in the app icon, with a bay cut out where the light sits. A template: the system colours it.
enum Glyph {
  static let size = NSSize(width: 23, height: 18), lamp = NSRect(x: 12, y: -1, width: 12, height: 12)
  static let image: NSImage = {
    let i = NSImage(size: size, flipped: false) { _ in
      let r = NSRect(x: 1, y: 4.5, width: 18, height: 10.5), cut = 2.8, drop = 4.2, p = NSBezierPath()
      let q = [NSPoint(x: r.minX, y: r.maxY), NSPoint(x: r.maxX, y: r.maxY), NSPoint(x: r.maxX, y: r.minY + drop), NSPoint(x: r.maxX - cut, y: r.minY), NSPoint(x: r.minX + cut, y: r.minY), NSPoint(x: r.minX, y: r.minY + drop)]
      p.move(to: NSPoint(x: r.midX, y: r.maxY)); for k in 1...6 { p.appendArc(from: q[k % 6], to: q[(k + 1) % 6], radius: 1.6) }; p.close(); p.lineWidth = 1.5; NSColor.black.set(); p.stroke()
      NSBezierPath(roundedRect: NSRect(x: 5.5, y: 9.6, width: 9, height: 2), xRadius: 1, yRadius: 1).fill()
      let c = NSGraphicsContext.current!.cgContext; c.setBlendMode(.clear); c.fillEllipse(in: lamp.insetBy(dx: 1.3, dy: 1.3)); return true }
    i.isTemplate = true; i.accessibilityDescription = "CaptureCade"; return i }()
}

/// Liquid Glass where the system has it, the classic material before that, and no glass at all for people who switched it off.
enum Backdrop {
  static var glass: NSView.Type? { NSClassFromString("NSGlassEffectView") as? NSView.Type } // macOS 26; asked for by name, so one app serves every macOS from 14
  static func wrap(_ content: NSView, radius: CGFloat = 20) -> NSView {
    let f = content.frame; content.autoresizingMask = [.width, .height]
    if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency { return solid(content, radius) }
    if let g = glass, g.instancesRespond(to: NSSelectorFromString("setContentView:")), g.instancesRespond(to: NSSelectorFromString("setCornerRadius:")) {
      let v = g.init(frame: f); v.setValue(radius, forKey: "cornerRadius"); v.setValue(content, forKey: "contentView"); return v }
    let v = NSVisualEffectView(frame: f); v.material = .popover; v.blendingMode = .behindWindow; v.state = .active
    let m = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { NSColor.black.set(); NSBezierPath(roundedRect: $0, xRadius: radius, yRadius: radius).fill(); return true }
    m.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius); m.resizingMode = .stretch; v.maskImage = m; v.addSubview(content); return v
  }
  static func solid(_ content: NSView, _ radius: CGFloat) -> NSView { let v = Plate(frame: content.frame); v.radius = radius; v.addSubview(content); return v }
  final class Plate: NSView { var radius = 20.0
    override func draw(_ r: NSRect) { let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius); NSColor.windowBackgroundColor.set(); p.fill(); NSColor.separatorColor.set(); p.stroke() } }
}

/// What the panel can ask the window to do.
struct Deeds { var show: () -> Void = {}, full: () -> Void = {}, settings: () -> Void = {}, log: () -> Void = {}, quit: () -> Void = {} }

/// Every distance in the panel comes from here, so that all of it breathes alike.
private enum Room { static let edge = 20.0, group = 16.0, inner = 14.0, row = 34.0, round = 14.0 }
private extension View { func group() -> some View { background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: Room.round, style: .continuous)) } }

struct Panel: View {
  static let width = 348.0
  @ObservedObject var model: Model; @ObservedObject var pulse: Pulse; @ObservedObject var cameras: Cameras
  @AppStorage("menuBarRate") var showRate = true
  var screenRate: Int, deeds: Deeds, tallest = Double.infinity
  private var playing: Bool { model.phase == .playing }
  var body: some View { ViewThatFits(in: .vertical) { all; ScrollView(.vertical) { all }.scrollIndicators(.automatic) }.frame(width: Panel.width).frame(maxHeight: tallest) } // a small screen scrolls, nothing is cut off
  private var all: some View {
    VStack(alignment: .leading, spacing: Room.group) {
      head
      if playing { figures }
      if !pulse.health.text.isEmpty { advice }
      if !pulse.health.note.isEmpty { note }
      deedsRow
      if playing { settings }
      cameraList
      foot
    }.padding(Room.edge).frame(width: Panel.width).fixedSize(horizontal: false, vertical: true)
  }
  private var head: some View {
    HStack(spacing: 12) {
      LampView(light: pulse.health.light).frame(width: 30, height: 30).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(pulse.health.title).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
        if let c = model.card, let m = model.mode { Text("\(c.name)  ·  \(m.sizeName) at \(Int(m.rate.rounded()))").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
      }; Spacer(minLength: 0) }.accessibilityElement(children: .combine)
  }
  private var figures: some View {
    VStack(spacing: 14) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text(pulse.rate.map(String.init) ?? "–").font(.system(size: 38, weight: .semibold, design: .rounded)).monospacedDigit(); Text("FPS").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
        Spacer(minLength: 12); figure("Picture delay", pulse.now.delay); figure("Sound delay", pulse.now.sound).padding(.leading, 14) }
      Trend(past: pulse.past, colour: Color(nsColor: pulse.health.smooth ? .systemGreen : .systemOrange)).frame(height: 36).accessibilityLabel("Pictures a second over the last minute")
    }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16).group()
  }
  private func figure(_ n: String, _ ms: Double) -> some View {
    VStack(alignment: .trailing, spacing: 3) { Text(ms < 1 ? "–" : "\(Int(ms.rounded())) ms").font(.system(size: 14, weight: .semibold)).monospacedDigit(); Text(n).font(.system(size: 11)).foregroundStyle(.secondary) }.fixedSize() }
  private var note: some View { HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: pulse.health.noteIcon).font(.system(size: 13)); Text(pulse.health.note).font(.system(size: 12)).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }.foregroundStyle(.secondary).padding(.horizontal, 4) }
  private var advice: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(pulse.health.text).font(.system(size: 13)).lineSpacing(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
      if let a = pulse.health.action { switch a {
        case .settings: remedy("Open System Settings", deeds.settings)
        case .reconnect: remedy("Reconnect the card") { model.reconnect() }
        case .useCard: if case .ask(let c) = model.phase { remedy("Use “\(c.name)”") { model.open(c) } } } }
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).group()
  }
  private func remedy(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle).padding(.horizontal, 6).frame(height: 24) }.buttonStyle(.borderedProminent).controlSize(.large) }
  private var deedsRow: some View {
    HStack(spacing: 10) {
      Deed("macwindow", playing ? "Show game" : "Window", action: deeds.show)
      Deed("arrow.up.left.and.arrow.down.right", "Full screen", off: !playing, action: deeds.full)
      Deed(model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", model.muted ? "Sound on" : "Mute", on: model.muted, off: !playing) { model.muted.toggle() }
      Deed("arrow.clockwise", model.card == nil ? "Look again" : "Reconnect", off: model.phase == .starting) { model.reconnect() } }
  }
  private var settings: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) { Image(systemName: "speaker.fill").foregroundStyle(.secondary); Slider(value: $model.volume).controlSize(.small).accessibilityLabel("Volume"); Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary) }.font(.system(size: 12)).frame(height: Room.row); rule
      HStack { Text("Smooth motion"); Spacer(minLength: 12)
        Picker("Smooth motion", selection: $model.fill) { Text("Off").tag(Model.Fill.off); Text("60").tag(Model.Fill.sixty); if screenRate > 70 { Text("\(screenRate)").tag(Model.Fill.most) } }.pickerStyle(.segmented).labelsHidden().fixedSize() }.frame(height: Room.row + 4); rule
      line("Lowest delay", $model.lowDelay).help("Quicker, but with more small stutters"); rule
      line("FPS in the menu bar", $showRate)
    }.font(.system(size: 13)).padding(.horizontal, Room.inner).padding(.vertical, 5).group()
  }
  private var rule: some View { Divider().opacity(0.5) }
  private func line(_ t: String, _ b: Binding<Bool>) -> some View { HStack { Text(t); Spacer(minLength: 12); Toggle(t, isOn: b).toggleStyle(.switch).controlSize(.mini).labelsHidden() }.frame(height: Room.row) }
  /// The front camera is on top of the list, as it is on the picture.
  private var cameraList: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack { Text("Cameras").font(.system(size: 13, weight: .semibold)); Spacer(minLength: 12)
        if cameras.looks.count > 1 { Small("rectangle.3.group", "Arrange") { pop(cameras.menu()) } }
        Small("plus", "Add camera", off: cameras.looks.count >= Layout.most) { cameras.refresh(); pop(cameras.addMenu()) } }.frame(height: Room.row + 2)
      if cameras.looks.isEmpty { Text("Put yourself in the picture. Click + to add a camera.").font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.bottom, 11) }
      if !cameras.looks.isEmpty { rule; HStack(spacing: 6) { ForEach(Layout.Split.allCases, id: \.self) { s in let on = cameras.split == s, off = s == .sides && cameras.looks.filter { !$0.hidden && !$0.apart }.count < 2
        Button { cameras.snap(s) } label: { Image(nsImage: Cameras.sketch(s)).foregroundStyle(on ? Color.accentColor : .primary).frame(maxWidth: .infinity).frame(height: 34).background(on ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.primary.opacity(0.05)), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(off).opacity(off ? 0.3 : 1).help(s.name).accessibilityLabel(s.name) } }.padding(.vertical, 10) }
      if !cameras.looks.isEmpty || cameras.viewersOnly { rule; VStack(alignment: .leading, spacing: 4) { HStack { Text("Only for viewers").font(.system(size: 13)); Spacer(minLength: 12); Toggle("Only for viewers", isOn: $cameras.viewersOnly).toggleStyle(.switch).controlSize(.mini).labelsHidden() }
        Text(cameras.viewersOnly ? "Your game is clean. In OBS, capture the window “\(Viewers.name)”. It may lie behind the game." + (cameras.streamSize.map { " Viewers get \($0.0) × \($0.1)" + ($0.1 < 1080 ? "; make it larger for a sharper picture." : ".") } ?? "") : "Keeps your own game clean and shows the cameras in a second window for your stream.").font(.system(size: 11)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }.padding(.vertical, 9) }
      ForEach(cameras.looks.reversed()) { c in rule; HStack(spacing: 6) {
        VStack(alignment: .leading, spacing: 2) { Text(c.name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle); let s = c.hidden || !cameras.shown ? Cameras.State.off : cameras.states[c.id] ?? .starting; Text(s == .on && c.apart ? "In its own window" : s.word).font(.system(size: 11)).foregroundStyle([.gone, .trouble, .denied, .black].contains(s) ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary)).lineLimit(1) }
        Spacer(minLength: 8)
        Small(c.hidden ? "eye.slash" : "eye", c.hidden ? "Show" : "Hide", dim: c.hidden) { cameras.edit(c.id) { $0.hidden.toggle() } }
        Small(c.locked ? "lock.fill" : "lock.open", c.locked ? "Unlock" : "Lock in place", dim: !c.locked) { cameras.edit(c.id) { $0.locked.toggle() } }
        Small("slider.horizontal.3", "Adjust \(c.name)") { cameras.adjust(c.id) }
        Small("ellipsis", "Options for \(c.name)") { pop(cameras.menu(for: c.id)) } }.frame(height: 46) }
    }.padding(.horizontal, Room.inner).padding(.vertical, 5).group()
  }
  private func pop(_ m: NSMenu) { if let e = NSApp.currentEvent, let v = e.window?.contentView { NSMenu.popUpContextMenu(m, with: e, for: v) } }
  private var foot: some View { HStack { Button("Show log", action: deeds.log); Spacer(); Button("Quit CaptureCade", action: deeds.quit) }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 4) }
}

/// A small round button with room around its sign.
private struct Small: View { var icon: String, name: String, dim: Bool, off: Bool, action: () -> Void; @State private var over = false
  init(_ i: String, _ n: String, dim: Bool = false, off: Bool = false, action: @escaping () -> Void) { icon = i; name = n; self.dim = dim; self.off = off; self.action = action }
  var body: some View { Button(action: action) { Image(systemName: icon).font(.system(size: 12, weight: .medium)).frame(width: 28, height: 28).background(.primary.opacity(over && !off ? 0.12 : 0), in: Circle()).contentShape(Circle()) }.buttonStyle(.plain).foregroundStyle(dim ? .secondary : .primary).disabled(off).opacity(off ? 0.35 : 1).onHover { over = $0 }.help(name).accessibilityLabel(name) } }

private struct LampView: NSViewRepresentable { var light: Health.Light
  func makeNSView(context: Context) -> Lamp { let l = Lamp(); l.light = light; return l }
  func updateNSView(_ v: Lamp, context: Context) { v.light = light } }

private struct Deed: View {
  var icon: String, name: String, on: Bool, off: Bool, action: () -> Void; @State private var over = false
  init(_ i: String, _ n: String, on: Bool = false, off: Bool = false, action: @escaping () -> Void) { icon = i; name = n; self.on = on; self.off = off; self.action = action }
  var body: some View {
    Button(action: action) { VStack(spacing: 8) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(height: 20); Text(name).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85) }
      .padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 66).background(on ? AnyShapeStyle(Color.accentColor.opacity(0.28)) : AnyShapeStyle(.primary.opacity(over && !off ? 0.13 : 0.055)), in: RoundedRectangle(cornerRadius: Room.round, style: .continuous)).contentShape(RoundedRectangle(cornerRadius: Room.round)) }
      .buttonStyle(.plain).disabled(off).opacity(off ? 0.4 : 1).onHover { over = $0 }.accessibilityLabel(name)
  }
}

/// The last minute. The scale starts at nothing, so a dip looks as big as it was.
private struct Trend: View { var past: [Int], colour: Color
  var body: some View { GeometryReader { g in
    let top = Double(max(60, past.max() ?? 60)) * 1.08, w = g.size.width / 59, x0 = g.size.width - w * Double(max(0, past.count - 1)), at = { (i: Int) in CGPoint(x: x0 + w * Double(i), y: g.size.height * (1 - Double(past[i]) / top)) }
    if past.count > 1 {
      let l = Path { p in p.move(to: at(0)); for i in 1..<past.count { p.addLine(to: at(i)) } }
      Path { p in p.addPath(l); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height)); p.addLine(to: CGPoint(x: x0, y: g.size.height)); p.closeSubpath() }.fill(LinearGradient(colors: [colour.opacity(0.35), colour.opacity(0.03)], startPoint: .top, endPoint: .bottom))
      l.stroke(colour, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)) }
    Path { p in p.move(to: CGPoint(x: 0, y: g.size.height)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height)) }.stroke(.primary.opacity(0.15), lineWidth: 1) } }
}

/// The icon in the menu bar and the panel under it.
final class MenuBar: NSObject, NSWindowDelegate {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength), lamp = Lamp(frame: Glyph.lamp), model: Model, cameras: Cameras, deeds: Deeds, screenRate: () -> Int
  private var bag = Set<AnyCancellable>(); private(set) var panel: NSPanel?; private var closedAt = 0.0, growing: AnyCancellable?
  final class Sheet: NSPanel { override var canBecomeKey: Bool { true }; override func cancelOperation(_ s: Any?) { close() } }

  init(model: Model, cameras: Cameras, deeds: Deeds, screenRate: @escaping () -> Int) {
    self.model = model; self.cameras = cameras; self.deeds = deeds; self.screenRate = screenRate; super.init(); item.autosaveName = "status"
    guard let b = item.button else { return }
    b.image = Glyph.image; b.imagePosition = .imageLeading; b.target = self; b.action = #selector(press); b.sendAction(on: [.leftMouseUp, .rightMouseUp]) // on release: a menu opened on the way down swallows the release, and the next click with it
    b.addSubview(lamp)
    b.postsFrameChangedNotifications = true; NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: b, queue: .main) { [weak self] _ in self?.place() }
    model.pulse.objectWillChange.merge(with: NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in }.eraseToAnyPublisher()).receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &bag)
    refresh()
  }
  private func place() { guard let b = item.button, let c = b.cell as? NSButtonCell else { return }; let r = c.imageRect(forBounds: b.bounds); let y = b.isFlipped ? r.maxY - Glyph.lamp.maxY : r.minY + Glyph.lamp.minY; lamp.frame = NSRect(x: r.minX + Glyph.lamp.minX, y: y, width: Glyph.lamp.width, height: Glyph.lamp.height) }
  /// Touches the menu bar only when something there really changes.
  private func refresh() {
    guard let b = item.button else { return }; let p = model.pulse, h = p.health; lamp.light = h.light
    let want = model.phase == .playing && UserDefaults.standard.object(forKey: "menuBarRate") as? Bool ?? true ? (p.rate.map { "\($0) FPS" } ?? "– FPS") : ""
    if b.title != want { b.attributedTitle = MenuBar.title(want); b.title.isEmpty ? (b.imagePosition = .imageOnly) : (b.imagePosition = .imageLeading) }
    let say = "CaptureCade: \(h.title)" + (want.isEmpty ? "" : ", \(want)"); if b.toolTip != say { b.toolTip = say; b.setAccessibilityLabel(say); b.setAccessibilityValue(h.light.word) }
    let w = want.isEmpty ? NSStatusItem.squareLength + 8 : ceil(Glyph.size.width + 14 + MenuBar.title(want.count > 6 ? "000 FPS" : "00 FPS").size().width); if item.length != w { item.length = w }; place()
  }
  static func title(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium), .baselineOffset: 0.5]) }

  @objc private func press() {
    if panel != nil { close(); return }; if CACurrentMediaTime() - closedAt < 0.5 { return } // the click that closed it
    if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true { quickMenu() } else { open() }
  }
  private func quickMenu() {
    let m = NSMenu(); func add(_ t: String, _ a: Selector, _ on: Bool = true, tick: Bool = false) { let i = m.addItem(withTitle: t, action: a, keyEquivalent: ""); i.target = self; i.isEnabled = on; i.state = tick ? .on : .off }
    m.autoenablesItems = false; let playing = model.phase == .playing; m.addItem(withTitle: model.pulse.health.title, action: nil, keyEquivalent: "").isEnabled = false; m.addItem(.separator())
    add(playing ? "Show Game" : "Show Window", #selector(show)); add("Full Screen", #selector(full), playing); add("Mute", #selector(mute), playing, tick: model.muted); let k = m.addItem(withTitle: "Cameras", action: nil, keyEquivalent: ""); k.submenu = cameras.menu(); add(model.card == nil ? "Look Again" : "Reconnect Card", #selector(again)); m.addItem(.separator()); add("Quit CaptureCade", #selector(quit))
    item.menu = m; item.button?.performClick(nil); item.menu = nil // the system places it
  }
  @objc private func show() { deeds.show() }; @objc private func full() { deeds.full() }; @objc private func mute() { model.muted.toggle() }; @objc private func again() { model.reconnect() }; @objc private func quit() { deeds.quit() }

  static func sheet(_ v: some View) -> (NSPanel, NSHostingView<AnyView>) {
    let host = Clicky(rootView: AnyView(v)); host.sizingOptions = .intrinsicContentSize; host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let p = Sheet(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true; p.level = .statusBar; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]; p.isReleasedWhenClosed = false; p.animationBehavior = .utilityWindow; p.contentView = Backdrop.wrap(host); return (p, host)
  }
  final class Clicky: NSHostingView<AnyView> { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }
  func open() {
    guard panel == nil, let b = item.button, let w = b.window else { return }
    var d = deeds; let mine = deeds; d.show = { [weak self] in self?.close(); mine.show() }; d.full = { [weak self] in self?.close(); mine.full() }; d.settings = { [weak self] in self?.close(); mine.settings() }; d.log = { [weak self] in self?.close(); mine.log() }
    let (p, host) = MenuBar.sheet(Panel(model: model, pulse: model.pulse, cameras: cameras, screenRate: screenRate(), deeds: d, tallest: (w.screen?.visibleFrame.height ?? 800) - 16)); p.delegate = self; panel = p
    let at = w.convertToScreen(b.convert(b.bounds, to: nil)), s = w.screen?.visibleFrame ?? at
    func fit() { let n = host.fittingSize, x = min(max(at.midX - n.width / 2, s.minX + 8), s.maxX - n.width - 8); p.setFrame(NSRect(x: x, y: at.minY - n.height - 6, width: n.width, height: n.height), display: true); p.invalidateShadow() }
    fit(); growing = model.pulse.$health.removeDuplicates().dropFirst().map { _ in }.merge(with: model.$phase.removeDuplicates().dropFirst().map { _ in }).merge(with: cameras.$looks.map(\.count).removeDuplicates().dropFirst().map { _ in }).receive(on: RunLoop.main).sink { [weak p] _ in DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { if p?.isVisible == true { fit() } } }
    b.highlight(true); p.makeKeyAndOrderFront(nil)
  }
  func close() { panel?.close() }
  /// What a person sees up there right now.
  var face: (light: Health.Light, title: String) { (lamp.light, item.button?.title ?? "") }
  func windowDidResignKey(_ n: Notification) { close() }
  func windowWillClose(_ n: Notification) { panel = nil; growing = nil; closedAt = CACurrentMediaTime(); item.button?.highlight(false) }
}
