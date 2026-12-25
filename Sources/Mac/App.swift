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
/// Lets clicks beside the controls reach the game view below.
final class ClearHost<V: View>: NSHostingView<V> { var solid: () -> Bool = { false }
  override func hitTest(_ p: NSPoint) -> NSView? { let h = super.hitTest(p); return h === self && !solid() && !Touch.wants(convert(p, from: superview)) ? nil : h } }

final class Shell: ObservableObject { @Published var controls = false; @Published var rate = 60 }
struct Root: View { @ObservedObject var shell: Shell; let model: Model, full: () -> Void, settings: () -> Void, cameras: () -> Void
  var body: some View { Overlay(model: model, controls: shell.controls, screenRate: shell.rate, fullScreen: full, openSettings: settings, cameras: cameras) } }

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, NSMenuDelegate {
  let args = CommandLine.arguments, shell = Shell(); var window: NSWindow!, player: Player!, model: Model!, view: GameView!, host: ClearHost<Root>!, bag = Set<AnyCancellable>(), hide: DispatchWorkItem?, sim: SimCard?
  func value(_ k: String) -> String? { args.firstIndex(of: k).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

  func applicationDidFinishLaunching(_ n: Notification) {
    do { player = Player(engine: try Engine(shaders: String(contentsOf: Bundle.main.resourceURL!.appendingPathComponent("Shaders.metal"), encoding: .utf8))) }
    catch { let a = NSAlert(); a.messageText = "This Mac cannot show the picture"; a.informativeText = error.localizedDescription; a.runModal(); NSApp.terminate(nil); return }
    if value("--sim") == nil, let t = ["--away", "--demo", "--unseen", "--cameras", "--viewers", "--viewers-after", "--close"].first(where: args.contains) { print("\(t) needs --sim: a test never becomes a second real app over someone's game"); exit(2) }
    Pane.away = args.contains("--away"); SimCard.demo = value("--demo")
    if let story = value("--sim") { Log.on = false; sim = SimCard(device: player.engine.device, story: story, game: Double(value("--game") ?? "30")!) }
    let store: UserDefaults? = sim == nil ? .standard : nil
    model = Model(player: player, source: sim ?? Capture(), store: store)
    window = Pane(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 630), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.title = "CaptureCade"; window.titleVisibility = .hidden; window.titlebarAppearsTransparent = true; window.backgroundColor = .black; window.minSize = NSSize(width: 640, height: 360); window.isReleasedWhenClosed = false; window.delegate = self
    window.collectionBehavior = .fullScreenPrimary; window.appearance = NSAppearance(named: .darkAqua)
    view = GameView(player); window.contentView = view; view.moved = { [weak self] in self?.wake(); if let self, self.stage.window === self.window { self.stage.hover(self.window.mouseLocationOutsideOfEventStream) } }; view.doubleClick = { [weak self] in self?.window.toggleFullScreen(nil) }
    host = ClearHost(rootView: Root(shell: shell, model: model, full: { [weak self] in guard let self else { return }; if let f = self.fullPressed { f() } else { self.window.toggleFullScreen(nil) } }, settings: { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!) }, cameras: { [weak self] in guard let self, let e = NSApp.currentEvent else { return }; NSMenu.popUpContextMenu(self.cameras.menu(), with: e, for: self.view) }))
    cameras = Cameras(store: pretend == nil && sim == nil ? store : nil, devices: { [weak self] in self?.pretend.map { n in (0..<n).map { Card(id: "pretend \($0)", name: "Demo Camera \($0 + 1)") } } ?? (self?.sim == nil || self?.args.contains("--live-camera") == true ? Cameras.connected() : []) }, make: pretend == nil ? nil : { id, tell in PretendFeed(Int(id.suffix(1)) ?? 0, tell: tell) })
    cameras.game = { [weak self] in self?.model.card?.id }; cameras.ratio = { [weak self] in let r = self?.player.signal.ratio ?? 0; return r > 0.2 ? r : 16.0 / 9 }; cameras.reserve = { [weak self] in self?.model.reserved = $0 }; model.onLook = { [weak self] in DispatchQueue.main.async { self?.cameras.refresh() } }
    adjust = AdjustPanel(cameras); cameras.adjust = { [weak self] in self?.adjust.open($0) }; adjust.place = { [weak self] id in guard let self, let f = self.stage.place(id) else { return self?.window.frame }; return self.stage.window?.convertToScreen(self.stage.convert(f, to: nil)) }
    host.solid = { [weak self] in self?.model.phase != .playing }; host.sizingOptions = []; host.frame = view.bounds; host.autoresizingMask = [.width, .height]; view.addSubview(host)
    director = Director(cameras, home: view, front: host, remember: sim == nil, room: { [weak self] in self?.player.area = $0 }, copy: { [weak self] in self?.player.copy = $0 }, open: { [weak self] v in guard let self, self.sim == nil || self.args.contains("--stream-shown") || Pane.away else { return }; v.order(.below, relativeTo: self.window.windowNumber) })
    player.onSize = { [weak self] w, h in DispatchQueue.main.async { self?.window.contentAspectRatio = NSSize(width: w, height: h); self?.stage.refresh() } }
    model.$phase.receive(on: RunLoop.main).sink { [weak self] _ in self?.tidy() }.store(in: &bag); model.$hint.receive(on: RunLoop.main).sink { [weak self] _ in self?.tidy() }.store(in: &bag); model.$showDetails.receive(on: RunLoop.main).sink { [weak self] _ in self?.tidy() }.store(in: &bag)
    buildMenu(); window.center(); player.attach(Pane.away ? NSScreen.main!.displayLink(target: player!, selector: #selector(Player.tick(_:))) : view.displayLink(target: player!, selector: #selector(Player.tick(_:)))); screen()
    NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in self?.screen() }
    if (sim == nil && !args.contains("--card-test")) || args.contains("--menubar") { menuBar = MenuBar(model: model, cameras: cameras, deeds: Deeds(show: { [weak self] in self?.comeForward() }, full: { [weak self] in self?.comeForward(); self?.window.toggleFullScreen(nil) }, settings: { [weak self] in self?.privacy() }, log: { [weak self] in self?.showLog() }, quit: { NSApp.terminate(nil) }), screenRate: { [weak self] in self?.shell.rate ?? 60 }) }
    if args.contains("--card-test") { cardTest() } else if sim == nil { window.setFrameAutosaveName("game"); window.makeKeyAndOrderFront(nil); NSApp.activate(); if store!.bool(forKey: "full") { window.toggleFullScreen(nil) } } else { test() }
    model.look(); director.begin(); if args.contains("--viewers") { cameras.viewersOnly = true }; if let n = value("--live-camera"), let d = Cameras.connected().first(where: { $0.name == n && $0.kind == .card }) { cameras.add(d) } // tests: a capture card stands in, never a person's camera
    if args.contains("--list-cameras") { Log.on = true; Log.write("cameras: " + Cameras.connected().map { "\($0.name) (\($0.kind))" }.joined(separator: ", ") + " | offered: " + Layout.offered(Cameras.connected(), game: model.card?.id, used: []).map(\.name).joined(separator: ", ")) }
    if let s = value("--split").flatMap(Layout.Split.init) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.cameras.snap(s) } }
    if let v = value("--soft-beat").flatMap(Double.init) { var on = false; let was = cameras.looks; Timer.scheduledTimer(withTimeInterval: v, repeats: true) { [weak self] _ in on.toggle(); for c in was { var n = c; n.soft = on ? 0.6 : 0; self?.cameras.set(n, done: false) }; Log.write("test: soft edges \(on ? "on" : "off")") } }
    if args.contains("--snap-test") { // the owner's own cameras and game: every layout in turn, timed to the glass
      var began = 0.0, want = CGRect.zero, seen = false, k = 0; let order: [Layout.Split] = [.left, .right, .top, .bottom, .sides, .over, .left, .over], was = cameras.split
      player.onArea = { a, w in DispatchQueue.main.async { if !seen, a == want { seen = true; Log.write(String(format: "SNAP on the glass after %.0f ms, picture %d wide", (CACurrentMediaTime() - began) * 1e3, w)) } } }
      window.level = .floating; window.orderFrontRegardless(); Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { [weak self] t in guard let self else { return }; if k == order.count { t.invalidate(); self.cameras.snap(was); self.player.onArea = nil; self.window.level = .normal; Log.write("SNAP done"); return }
        seen = false; began = CACurrentMediaTime(); self.cameras.snap(order[k]); want = self.player.area; Log.write(String(format: "SNAP %@: %.1f ms of the main thread", order[k].rawValue, (CACurrentMediaTime() - began) * 1e3)); k += 1 } }
    if args.contains("--chatty") { Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in self?.reportCameras() } }
    model.chatty = args.contains("--chatty"); if let b = value("--camera-beat").flatMap(Double.init) { Timer.scheduledTimer(withTimeInterval: b, repeats: true) { [weak self] _ in self?.cameras.shown.toggle(); Log.write("test: cameras \(self?.cameras.shown == true ? "on" : "off")") } }; if let n = pretend { for i in 0..<n { cameras.add(Card(id: "pretend \(i)", name: "Demo Camera \(i + 1)")) } }
    if let l = value("--looks")?.data(using: .utf8), let c = try? JSONDecoder().decode([CameraLook].self, from: l) { c.forEach { cameras.set($0) } }
  }
  private var menuBar: MenuBar?, cameras: Cameras!, director: Director!, adjust: AdjustPanel!; private var stage: Stage { director.stage }
  private var pretend: Int? { value("--cameras").flatMap(Int.init) }
  /// The game on another display, still full screen if it was.
  private func send(to s: NSScreen) { let f = window.styleMask.contains(.fullScreen); func go() { window.setFrame(Layout.window(window.frame, on: s.visibleFrame), display: true, animate: false); window.makeKeyAndOrderFront(nil); if f { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.window.toggleFullScreen(nil) } } }
    if f { window.toggleFullScreen(nil); DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { go() } } else { go() } }
  func menuNeedsUpdate(_ m: NSMenu) {
    if m.title == "Cameras" { m.removeAllItems(); let n = cameras.menu(); for i in n.items { n.removeItem(i); m.addItem(i) }; m.autoenablesItems = false }
    if m.title == "Show Game On" { m.removeAllItems(); for s in NSScreen.screens { m.addItem(Cameras.Choice(s.localizedName, on: s == window.screen) { [weak self] in self?.send(to: s) }) } } }
  private func comeForward() { window.deminiaturize(nil); window.makeKeyAndOrderFront(nil); NSApp.activate() }
  private func privacy() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + (model.hint == .silent ? "Microphone" : "Camera"))!) }
  private func screen() { shell.rate = window.screen?.maximumFramesPerSecond ?? 60; model.screenRate = args.contains("--slowscreen") ? 60 : shell.rate }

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
  func windowDidChangeOcclusionState(_ n: Notification) { if Pane.away { return }; player.settings.visible = window.occlusionState.contains(.visible) }
  func windowDidFailToEnterFullScreen(_ w: NSWindow) { Log.write("macOS refused full screen: size \(w.frame), aspect \(w.contentAspectRatio), style \(w.styleMask.rawValue), screen \(w.screen?.frame ?? .zero)") }
  func windowDidEnterFullScreen(_ n: Notification) { if sim == nil { UserDefaults.standard.set(true, forKey: "full") } }
  func windowDidExitFullScreen(_ n: Notification) { if sim == nil, !quitting { UserDefaults.standard.set(false, forKey: "full") } }
  private var panelWalk: [String] = [], quitting = false, ended = false, sawBusy = false, fullPressed: (() -> Void)?, pressed: [String] = []
  func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
  /// The red button on the game means "I am done", also when a stream or camera window is still open. Otherwise sound, card and cameras would run on.
  func windowWillClose(_ n: Notification) { if !quitting { NSApp.terminate(nil) } }
  func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply { quitting = true; if sim != nil { ended = true; finish() }; model?.quit(); return .terminateNow }

  /// Tests only. Numbers, never pictures.
  private func reportCameras() { for (i, c) in cameras.looks.enumerated() {
    let place = stage.place(c.id).map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height))" } ?? "none"
    Log.write("test: camera \(i + 1) \(cameras.states[c.id]?.word ?? "-"): \((cameras.feeds[c.id] as? LiveFeed)?.health ?? "no feed"), tile \(place)") } }
  /// Always the game, whichever window was clicked last.
  @objc func full() { if let f = fullPressed { f(); return }; comeForward(); window.toggleFullScreen(nil) }
  @objc func nextLayout() { cameras.nextSplit() }
  @objc func toggleCameras() { cameras.shown.toggle() }
  @objc func mute() { model.muted.toggle() }
  @objc func details() { model.showDetails.toggle() }
  @objc func fill(_ m: NSMenuItem) { model.fill = Model.Fill(rawValue: m.tag) ?? .sixty }
  @objc func showLog() { NSWorkspace.shared.activateFileViewerSelecting([Log.file]) }
  func validateMenuItem(_ m: NSMenuItem) -> Bool { switch m.action { case #selector(mute): m.state = model.muted ? .on : .off; case #selector(details): m.state = model.showDetails ? .on : .off; case #selector(fill(_:)): m.state = model.fill.rawValue == m.tag ? .on : .off; default: break }; return true }
  private func buildMenu() {
    let bar = NSMenu(), app = NSMenu(), v = NSMenu(title: "Game"), h = NSMenu(title: "Help")
    app.addItem(withTitle: "About CaptureCade", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""); app.addItem(.separator()); app.addItem(withTitle: "Hide CaptureCade", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"); app.addItem(withTitle: "Quit CaptureCade", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let f = v.addItem(withTitle: "Full Screen", action: #selector(full), keyEquivalent: "f"); f.target = self; f.keyEquivalentModifierMask = []
    for (t, a, k) in [("Mute", #selector(mute), "m"), ("Show Details", #selector(details), "i")] { let i = v.addItem(withTitle: t, action: a, keyEquivalent: k); i.target = self; i.keyEquivalentModifierMask = [] }
    v.addItem(.separator()); for (i, t) in ["Smooth Motion Off", "Smooth Motion 60", "Smooth Motion Highest"].enumerated() { let m = v.addItem(withTitle: t, action: #selector(fill(_:)), keyEquivalent: "\(i)"); m.tag = i; m.target = self; m.keyEquivalentModifierMask = [] }
    v.addItem(.separator()); for t in ["Cameras", "Show Game On"] { let i = v.addItem(withTitle: t, action: nil, keyEquivalent: ""), m = NSMenu(title: t); m.delegate = self; i.submenu = m }
    let sc = v.addItem(withTitle: "Show or Hide Cameras", action: #selector(toggleCameras), keyEquivalent: "c"); sc.target = self; sc.keyEquivalentModifierMask = []
    let nx = v.addItem(withTitle: "Next Camera Layout", action: #selector(nextLayout), keyEquivalent: "l"); nx.target = self; nx.keyEquivalentModifierMask = []
    let l = h.addItem(withTitle: "Show Log in Finder", action: #selector(showLog), keyEquivalent: ""); l.target = self
    for m in [app, v, h] { let i = NSMenuItem(); i.submenu = m; bar.addItem(i) }; NSApp.mainMenu = bar
  }

  /// The real card, measured without anyone touching anything. Started by tests/run.py --card.
  private func cardTest() {
    Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [self] _ in let s = model.sound.state, u = usage(); series.append([u.cpu, u.mem, s.core.delayMs + s.outputMs, Double(s.core.gaps), Double(model.history.suffix(10).map(\.frames).reduce(0, +))]) }
    if let s = value("--late-sound").flatMap(Double.init) { Capture.deafUntil = CACurrentMediaTime() + s }
    model.$phase.sink { [weak self] p in if p == .busy { self?.sawBusy = true } }.store(in: &bag)
    model.measuring = true; model.sound.change { $0.silentOutput = true }; let seconds = value("--seconds").flatMap(Double.init) ?? 12
    // Short tests float above everything and ignore the mouse. A long one is an ordinary window that can be moved, covered and closed.
    if seconds <= 60 { window.level = .floating; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; window.ignoresMouseEvents = true; window.orderFrontRegardless() } else { window.title = "CaptureCade: long test, close it any time"; window.titleVisibility = .visible; window.orderBack(nil) }
    measureFrom(); DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.finish() }
  }
  /// Every ten seconds: processor seconds so far, memory, sound delay, sound gaps, pictures in.
  private var series: [[Double]] = []
  private func usage() -> (cpu: Double, mem: Double) {
    var u = rusage(); getrusage(RUSAGE_SELF, &u); var i = task_vm_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &c) } }
    return (Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6, Double(i.phys_footprint) / 1048576) }
  private var events = 0, cpu0 = 0.0, memEarly = 0.0
  private func measureFrom() { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { var i = task_vm_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4); _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &c) } }; self.memEarly = Double(i.phys_footprint) / 1048576 } }

  private func pressEverything() {
    fullPressed = { [self] in pressed.append("full") }
    NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { [self] n in pressed.append("options"); (n.object as? NSMenu)?.cancelTracking() }
    func click(_ name: String) {
      guard let a = Touch.areas[name] else { pressed.append("no \(name)"); return }; let p = host.convert(NSPoint(x: a.midX, y: a.midY), to: nil)
      for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: t == .leftMouseDown ? 1 : 0)!; if t == .leftMouseDown, name == "Options" { NSApp.postEvent(NSEvent.mouseEvent(with: .leftMouseUp, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 0)!, atStart: false) }; if t == .leftMouseDown || name != "Options" { NSApp.sendEvent(e) } } }
    func key(_ c: String) { _ = NSApp.mainMenu!.performKeyEquivalent(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: ["m": 46, "f": 3, "i": 34, "0": 29, "1": 18, "2": 19][c] ?? 0)!) }
    let steps: [(String, () -> Void, () -> Bool)] = [
      ("full", { click("Full screen") }, { true }), ("mute", { click("Mute") }, { [self] in model.muted }), ("sound on", { click("Mute") }, { [self] in !model.muted }),
      ("motion off", { click("Motion 0") }, { [self] in model.fill == .off }), ("motion 60", { click("Motion 1") }, { [self] in model.fill == .sixty }), ("motion most", { click("Motion 2") }, { [self] in model.fill == .most }),
      ("options", { click("Options") }, { true }), ("key m", { key("m") }, { [self] in model.muted }), ("full", { key("f") }, { true }), ("key i", { key("i") }, { [self] in model.showDetails }), ("key 1", { key("1") }, { [self] in model.fill == .sixty }),
      ("close", { [self] in if model.hint != nil { click("Close") } }, { [self] in model.hint == nil })]
    for (i, s) in steps.enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.45) { [self] in
      wake(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { s.1(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in if !["full", "options"].contains(s.0), s.2() { pressed.append(s.0) } } } } }
  }

  // MARK: Tests: a floating window that takes no focus, with the simulated card and silent output.
  private func test() {
    model.measuring = true; measureFrom()
    model.sound.change { $0.silentOutput = true }; player.settings.burden = value("--burden").flatMap(Int.init) ?? 0; window.level = .floating; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; window.ignoresMouseEvents = true
    if let s = value("--size")?.split(separator: "x").compactMap({ Double($0) }), s.count == 2 { window.setContentSize(NSSize(width: s[0], height: s[1])); window.center() }
    if let f = value("--fill").flatMap(Int.init) { model.fill = .init(rawValue: f)! }; if args.contains("--metalfx") { model.metalFX = true }; if args.contains("--quick") { model.lowDelay = true }; if args.contains("--details") { model.showDetails = true }
    if args.contains("--full") { window.level = .normal; window.collectionBehavior = .fullScreenPrimary; NSApp.setActivationPolicy(.regular); NSApp.activate(); window.makeKeyAndOrderFront(nil); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.window.toggleFullScreen(nil) } }
    if let b = value("--buffers").flatMap(Int.init) { player.layer.maximumDrawableCount = b }
    if Pane.away { window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1); window.setFrameOrigin(NSPoint(x: -6000, y: -6000)); player.settings.visible = true; window.orderBack(nil) } else if args.contains("--unseen") { player.settings.visible = true; Stage.open = { _ in } } else { window.orderFrontRegardless() } // everything but the glass, while someone else uses the screen
    if let s = value("--viewers-after").flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { self.cameras.viewersOnly = true } }
    if let s = value("--close").flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { self.window.close() } }
    if args.contains("--controls") { Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.wake() } }
    if let seed = value("--chaos").flatMap(UInt64.init) { chaos(seed) }
    // Real mouse and key events, at the places where a person sees the controls. Each must do its job, not just light up.
    if args.contains("--press") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in pressEverything() } }
    if args.contains("--panel") { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [self] in menuBar?.open(); if menuBar?.panel?.isVisible == true, menuBar!.panel!.frame.height > 200 { panelWalk.append("opened") }
      DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in let f = menuBar!.face; panelWalk.append("lit \(f.light)"); panelWalk.append(f.title); menuBar?.close(); if menuBar?.panel == nil { panelWalk.append("closed") } } } }
    if let k = value("--strange").flatMap(Int.init) { Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [self] _ in sim!.strange(k); sim!.oddSound(k) } }
    if args.contains("--stalls") { Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [self] _ in sim!.stall(0.06) } }
    if args.contains("--resize") { var k = 0; Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [self] t in k += 1; if k > 60 { t.invalidate() }; window.setContentSize(NSSize(width: 700 + (k * 37) % 500, height: 400 + (k * 23) % 280)) } }
    if value("--sim") == "replug" { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.sim!.plug(false) }; DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.sim!.plug(true) } }
    DispatchQueue.main.asyncAfter(deadline: .now() + (value("--seconds").flatMap(Double.init) ?? 8)) { self.finish() }
  }
  /// Everything that can go wrong, in random order, several times a second. Same seed, same story. Stops three seconds
  /// before the end: the game must be back by itself.
  private func chaos(_ seed: UInt64) {
    var s = seed &* 0x9E3779B97F4A7C15 | 1, n = 0; let until = Date().addingTimeInterval((value("--seconds").flatMap(Double.init) ?? 8) - 6)
    func roll(_ k: Int) -> Int { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Int(s % UInt64(k)) }
    Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [self] t in
      if Date() > until { t.invalidate(); player.settings.visible = true; if !sim!.connected { sim!.plug(true) }; model.look(); events = n; return }
      n += 1
      switch roll(pretend == nil ? 14 : 20) {
      case 14: cameras.viewersOnly.toggle()
      case 15: cameras.nextSplit()
      case 16: cameras.shown.toggle()
      case 17: if let c = cameras.looks.randomElement() { cameras.edit(c.id) { $0.hidden.toggle() } }
      case 18: if let c = cameras.looks.randomElement() { cameras.edit(c.id) { $0.apart.toggle() } }
      case 19: director.viewers?.close()
      case 0: sim!.plug(!sim!.connected)
      case 1: if let m = model.choices.randomElement() { model.choose(m) }
      case 2: model.choose(nil)
      case 3: source().onTrouble?("simulated error")
      case 4: window.setContentSize(NSSize(width: 640 + roll(900), height: 360 + roll(500)))
      case 5: player.settings.visible.toggle()
      case 6, 7: sim!.strange(roll(7))
      case 8: sim!.stall(Double(roll(5)) / 10)
      case 9: sim!.oddSound(roll(6))
      case 10: model.fill = Model.Fill(rawValue: roll(3))!
      case 11: model.lowDelay.toggle(); model.metalFX.toggle()
      case 12: model.colours = .init(rawValue: roll(3))!; model.swapSides.toggle(); model.muted.toggle()
      default: player.limit(Governor.Level(rawValue: roll(4))!) } }
  }
  private func source() -> CardSource { model.source }
  private func finish() {
    var u = rusage(); getrusage(RUSAGE_SELF, &u); var i = task_vm_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &c) } }
    let use = Array(model.history.dropFirst(2)), n = Double(max(1, use.count)), shown = use.flatMap(\.shown).sorted(), gaps = zip(shown.dropFirst(), shown).map { ($0 - $1) * 1e3 }.sorted(), d = use.flatMap(\.delay).sorted(), w = use.flatMap(\.waited).sorted(), arrivals = use.flatMap(\.arrivals), between = zip(arrivals.dropFirst(), arrivals).map { ($0 - $1) * 1e3 }.sorted()
    let at = { (v: [Double], p: Double) in v.isEmpty ? 0 : v[min(v.count - 1, Int(Double(v.count) * p))] }, sum = { (k: KeyPath<Player.Report, Int>) in Double(use.map { $0[keyPath: k] }.reduce(0, +)) }, snd = model.sound.state, sig = player.signal
    let phase: String; switch model.phase { case .waiting: phase = "waiting"; case .ask: phase = "ask"; case .permission: phase = "permission"; case .blocked: phase = "blocked"; case .starting: phase = "starting"; case .busy: phase = "busy"; case .playing: phase = "playing"; case .noPicture: phase = "noPicture"; case .gone: phase = "gone" }
    var r: [String: Any] = [:]
    r["phase"] = phase; r["ended"] = ended; r["viewers"] = director.viewers != nil; r["inFront"] = window.isOnActiveSpace && window.occlusionState.contains(.visible) && NSApp.keyWindow === window; r["sawBusy"] = sawBusy; r["full"] = window.styleMask.contains(.fullScreen); r["area"] = [player.area.minX, player.area.minY, player.area.width, player.area.height]; r["cameras"] = "\(stage.count.over) over, \(cameras.states.values.filter { $0 == .on }.count) on"; r["cameraWords"] = cameras.looks.map { cameras.word($0) }; r["panel"] = panelWalk.joined(separator: ", "); r["pressed"] = pressed.joined(separator: ", "); r["hint"] = model.hint.map { "\($0)" } ?? ""; r["card"] = model.card?.name ?? ""; r["mode"] = model.mode?.label ?? ""
    r["layout"] = sig.code; r["width"] = sig.width; r["height"] = sig.height; r["brightest"] = sig.brightest; r["seconds"] = use.count
    r["events"] = events; r["in"] = sum(\.frames) / n; r["new"] = sum(\.new) / n; r["drawn"] = sum(\.drawn) / n; r["shown"] = Double(shown.count) / n
    r["filled"] = sum(\.made) / n; r["dropped"] = sum(\.dropped); r["late"] = sum(\.late); let usual = at(gaps, 0.5); r["uneven"] = 100 * Double(gaps.filter { abs($0 - usual) > 2 }.count) / Double(max(1, gaps.count)); r["gap50"] = usual; r["gap99"] = at(gaps, 0.99)
    r["gapMax"] = gaps.last ?? 0; r["delay50"] = at(d, 0.5); r["delay95"] = at(d, 0.95); r["wait50"] = at(w, 0.5); r["wait95"] = at(w, 0.95)
    r["arrival50"] = at(between, 0.5); r["arrival99"] = at(between, 0.99); r["arrivalMax"] = between.last ?? 0
    r["soundDelay"] = snd.core.delayMs + snd.outputMs; r["soundGaps"] = Int(snd.core.gaps); r["sound"] = snd.format; r["heard"] = snd.heard
    r["gpu"] = use.map(\.gpu).reduce(0, +) / n * 100
    r["cpu"] = (Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 - cpu0) / Double(max(1, model.history.count)) * 100
    r["mem"] = Double(i.phys_footprint) / 1048576; r["memEarly"] = memEarly; r["level"] = player.level.rawValue; r["screen"] = shell.rate
    r["series"] = series
    let line = "RESULT " + String(data: try! JSONSerialization.data(withJSONObject: r, options: .sortedKeys), encoding: .utf8)!; print(line); if let f = value("--out") { try? line.write(toFile: f, atomically: true, encoding: .utf8) }
    model.quit(); fflush(stdout); exit(0)
  }
}
@main struct Main { static func main() { let a = NSApplication.shared, d = AppDelegate(); a.setActivationPolicy(CommandLine.arguments.contains("--sim") ? .accessory : .regular); a.delegate = d; withExtendedLifetime(d) { a.run() } } }
