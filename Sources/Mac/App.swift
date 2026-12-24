import AppKit
import Combine
import SwiftUI

final class GameView: NSView {
  let player: Player; var moved: (() -> Void)?, doubleClick: (() -> Void)?
  init(_ p: Player) { player = p; super.init(frame: .zero); wantsLayer = true; layerContentsRedrawPolicy = .never }
  required init?(coder: NSCoder) { fatalError() }
  override func makeBackingLayer() -> CALayer { player.layer }
  override func layout() { super.layout(); fit() }
  override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); fit() }
  private func fit() { let s = window?.backingScaleFactor ?? 2, n = CGSize(width: max(1, (bounds.width * s).rounded()), height: max(1, (bounds.height * s).rounded())); player.layer.contentsScale = s; if player.layer.drawableSize != n { player.layer.drawableSize = n; player.redraw() } }
  override func updateTrackingAreas() { trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)); super.updateTrackingAreas() }
  override func mouseMoved(with e: NSEvent) { moved?() }
  override func mouseEntered(with e: NSEvent) { moved?() }
  override func mouseDown(with e: NSEvent) { if e.clickCount == 2 { doubleClick?() } else { window?.performDrag(with: e) } }
}
/// Lets clicks that hit no button reach the game view below.
final class ClearHost<V: View>: NSHostingView<V> { var solid: () -> Bool = { false }
  override func hitTest(_ p: NSPoint) -> NSView? { let h = super.hitTest(p); return h === self && !solid() ? nil : h } }

final class Shell: ObservableObject { @Published var controls = false; @Published var rate = 60 }
struct Root: View { @ObservedObject var shell: Shell; let model: Model, full: () -> Void, settings: () -> Void
  var body: some View { Overlay(model: model, controls: shell.controls, screenRate: shell.rate, fullScreen: full, openSettings: settings) } }

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
  let args = CommandLine.arguments, shell = Shell(); var window: NSWindow!, player: Player!, model: Model!, view: GameView!, host: ClearHost<Root>!, bag = Set<AnyCancellable>(), hide: DispatchWorkItem?, sim: SimCard?
  func value(_ k: String) -> String? { args.firstIndex(of: k).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

  func applicationDidFinishLaunching(_ n: Notification) {
    do { player = Player(engine: try Engine(shaders: String(contentsOf: Bundle.main.resourceURL!.appendingPathComponent("Shaders.metal"), encoding: .utf8))) }
    catch { let a = NSAlert(); a.messageText = "This Mac cannot show the picture"; a.informativeText = error.localizedDescription; a.runModal(); NSApp.terminate(nil); return }
    if let story = value("--sim") { Log.on = false; player.burden = value("--burden").flatMap(Int.init) ?? 0; sim = SimCard(device: player.engine.device, story: story, game: Double(value("--game") ?? "30")!) }
    let store: UserDefaults? = sim == nil ? .standard : nil
    model = Model(player: player, source: sim ?? Capture(), store: store)
    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 630), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.title = "Silicon Capture"; window.titleVisibility = .hidden; window.titlebarAppearsTransparent = true; window.backgroundColor = .black; window.minSize = NSSize(width: 640, height: 360); window.isReleasedWhenClosed = false; window.delegate = self
    window.collectionBehavior = .fullScreenPrimary; window.appearance = NSAppearance(named: .darkAqua)
    view = GameView(player); window.contentView = view; view.moved = { [weak self] in self?.wake() }; view.doubleClick = { [weak self] in self?.window.toggleFullScreen(nil) }
    host = ClearHost(rootView: Root(shell: shell, model: model, full: { [weak self] in self?.window.toggleFullScreen(nil) }, settings: { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!) }))
    host.solid = { [weak self] in self?.model.phase != .playing }; host.sizingOptions = []; host.frame = view.bounds; host.autoresizingMask = [.width, .height]; view.addSubview(host)
    player.onSize = { [weak self] w, h in DispatchQueue.main.async { self?.window.contentAspectRatio = NSSize(width: w, height: h) } }
    model.$phase.receive(on: RunLoop.main).sink { [weak self] _ in self?.tidy() }.store(in: &bag); model.$hint.receive(on: RunLoop.main).sink { [weak self] _ in self?.tidy() }.store(in: &bag); model.$showDetails.receive(on: RunLoop.main).sink { [weak self] _ in self?.tidy() }.store(in: &bag)
    buildMenu(); window.center(); player.attach(view.displayLink(target: player!, selector: #selector(Player.tick(_:)))); screen()
    NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in self?.screen() }
    if sim == nil { window.setFrameAutosaveName("game"); window.makeKeyAndOrderFront(nil); NSApp.activate(); if store!.bool(forKey: "full") { window.toggleFullScreen(nil) } } else { test() }
    model.look()
  }
  private func screen() { shell.rate = window.screen?.maximumFramesPerSecond ?? 60 }

  // Controls appear when the mouse moves and leave after two seconds, taking the pointer with them.
  private func wake() {
    guard model.phase == .playing else { return }; if !shell.controls { shell.controls = true; tidy() }
    hide?.cancel(); let w = DispatchWorkItem { [weak self] in guard let self else { return }; if NSEvent.pressedMouseButtons != 0 || RunLoop.current.currentMode == .eventTracking { self.wake(); return }; self.shell.controls = false; if self.window.isKeyWindow, self.view.frame.contains(self.window.mouseLocationOutsideOfEventStream) { NSCursor.setHiddenUntilMouseMoves(true) }; self.tidy() }
    hide = w; DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w)
  }
  /// While playing with nothing to say, the overlay leaves the screen completely, so the display can take the game's buffer directly.
  private func tidy() {
    let empty = model.phase == .playing && !shell.controls && model.hint == nil && !model.showDetails
    DispatchQueue.main.asyncAfter(deadline: .now() + (empty ? 0.3 : 0)) { [self] in host.isHidden = model.phase == .playing && !shell.controls && model.hint == nil && !model.showDetails
      for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { window.standardWindowButton(b)?.alphaValue = model.phase != .playing || shell.controls ? 1 : 0 } }
  }
  func windowDidChangeOcclusionState(_ n: Notification) { player.visible = window.occlusionState.contains(.visible) }
  func windowDidEnterFullScreen(_ n: Notification) { if sim == nil { UserDefaults.standard.set(true, forKey: "full") } }
  func windowDidExitFullScreen(_ n: Notification) { if sim == nil, !quitting { UserDefaults.standard.set(false, forKey: "full") } }
  private var quitting = false
  func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply { quitting = true; model?.quit(); return .terminateNow }

  @objc func mute() { model.muted.toggle() }
  @objc func details() { model.showDetails.toggle() }
  @objc func fill(_ m: NSMenuItem) { model.fill = Model.Fill(rawValue: m.tag) ?? .sixty }
  @objc func showLog() { NSWorkspace.shared.activateFileViewerSelecting([Log.file]) }
  func validateMenuItem(_ m: NSMenuItem) -> Bool { switch m.action { case #selector(mute): m.state = model.muted ? .on : .off; case #selector(details): m.state = model.showDetails ? .on : .off; case #selector(fill(_:)): m.state = model.fill.rawValue == m.tag ? .on : .off; default: break }; return true }
  private func buildMenu() {
    let bar = NSMenu(), app = NSMenu(), v = NSMenu(title: "Game"), h = NSMenu(title: "Help")
    app.addItem(withTitle: "About Silicon Capture", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""); app.addItem(.separator()); app.addItem(withTitle: "Hide Silicon Capture", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"); app.addItem(withTitle: "Quit Silicon Capture", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let f = v.addItem(withTitle: "Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f"); f.keyEquivalentModifierMask = []
    for (t, a, k) in [("Mute", #selector(mute), "m"), ("Show Details", #selector(details), "i")] { let i = v.addItem(withTitle: t, action: a, keyEquivalent: k); i.target = self; i.keyEquivalentModifierMask = [] }
    v.addItem(.separator()); for (i, t) in ["Smooth Motion Off", "Smooth Motion 60", "Smooth Motion Highest"].enumerated() { let m = v.addItem(withTitle: t, action: #selector(fill(_:)), keyEquivalent: "\(i)"); m.tag = i; m.target = self }
    let l = h.addItem(withTitle: "Show Log in Finder", action: #selector(showLog), keyEquivalent: ""); l.target = self
    for m in [app, v, h] { let i = NSMenuItem(); i.submenu = m; bar.addItem(i) }; NSApp.mainMenu = bar
  }

  // MARK: Tests: a floating window that takes no focus, with the simulated card and silent output.
  private func test() {
    model.sound.silentOutput = true; window.level = .floating; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; window.ignoresMouseEvents = true
    if let s = value("--size")?.split(separator: "x").compactMap({ Double($0) }), s.count == 2 { window.setContentSize(NSSize(width: s[0], height: s[1])); window.center() }
    if let f = value("--fill").flatMap(Int.init) { model.fill = .init(rawValue: f)! }; if args.contains("--metalfx") { model.metalFX = true }; if args.contains("--smooth") { model.lowDelay = false }; if args.contains("--details") { model.showDetails = true }
    if args.contains("--full") { window.level = .normal; window.collectionBehavior = .fullScreenPrimary; NSApp.setActivationPolicy(.regular); NSApp.activate(); window.makeKeyAndOrderFront(nil); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.window.toggleFullScreen(nil) } }
    window.orderFrontRegardless(); if args.contains("--controls") { Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.wake() } }
    if value("--sim") == "replug" { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.sim!.plug(false) }; DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.sim!.plug(true) } }
    DispatchQueue.main.asyncAfter(deadline: .now() + (value("--seconds").flatMap(Double.init) ?? 8)) { self.finish() }
  }
  private func finish() {
    var u = rusage(); getrusage(RUSAGE_SELF, &u); var i = task_vm_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &c) } }
    let use = Array(model.history.dropFirst(2)), n = Double(max(1, use.count)), shown = use.flatMap(\.shown).sorted(), gaps = zip(shown.dropFirst(), shown).map { ($0 - $1) * 1e3 }.sorted(), d = use.flatMap(\.delay).sorted()
    let at = { (v: [Double], p: Double) in v.isEmpty ? 0 : v[min(v.count - 1, Int(Double(v.count) * p))] }, sum = { (k: KeyPath<Player.Report, Int>) in Double(use.map { $0[keyPath: k] }.reduce(0, +)) }, (s, out) = model.sound.state
    print("metal memory \(player.engine.device.currentAllocatedSize / 1048576) MB", terminator: " | "); print(String(format: "phase %@ | in %.1f new %.1f shown %.1f filled %.1f /s dropped %.0f late %.0f | gap p50 %.2f p99 %.2f max %.1f ms | picture %.1f (p95 %.1f) sound %.1f ms, %d gaps | GPU %.1f%% CPU %.1f%% mem %.0f MB | %@", "\(model.phase)", sum(\.frames) / n, sum(\.new) / n, Double(shown.count) / n, sum(\.made) / n, sum(\.dropped), sum(\.late), at(gaps, 0.5), at(gaps, 0.99), gaps.last ?? 0, at(d, 0.5), at(d, 0.95), s.delayMs + out, Int(s.gaps), use.map(\.gpu).reduce(0, +) / n * 100,
      (Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6) / Double(max(1, model.history.count)) * 100, Double(i.phys_footprint) / 1048576, "\(player.level)"))
    model.quit(); fflush(stdout); exit(shown.isEmpty && model.phase == .playing ? 1 : 0)
  }
}
@main struct Main { static func main() { let a = NSApplication.shared, d = AppDelegate(); a.setActivationPolicy(CommandLine.arguments.contains("--sim") ? .accessory : .regular); a.delegate = d; withExtendedLifetime(d) { a.run() } } }
