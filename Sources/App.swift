import AVFoundation
import AppKit

final class VideoView: NSView {
  let player: Player
  init(_ p: Player) { player = p; super.init(frame: .zero); wantsLayer = true; layerContentsRedrawPolicy = .never }
  required init?(coder: NSCoder) { fatalError() }
  override func makeBackingLayer() -> CALayer { player.layer }
  override func layout() { super.layout(); let s = window?.backingScaleFactor ?? 2; player.layer.contentsScale = s
    player.layer.drawableSize = CGSize(width: max(1, bounds.width * s), height: max(1, bounds.height * s)) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  var window: NSWindow!, player: Player!, view: VideoView!, note = NSTextField(labelWithString: ""), capture = Capture(), demo: Scene?, timer: DispatchSourceTimer?
  let args = CommandLine.arguments; var log: [Player.Stats] = [], showStats = true, current: AVCaptureDevice?
  func value(_ k: String) -> String? { args.firstIndex(of: k).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

  func applicationDidFinishLaunching(_ n: Notification) {
    let root = Bundle.main.resourceURL!.appendingPathComponent("Shaders.metal")
    player = Player(engine: try! Engine(shaders: String(contentsOf: root, encoding: .utf8)))
    player.generate = !args.contains("--no-fg")
    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    window.title = "Silicon Capture"; window.backgroundColor = .black; window.collectionBehavior = .fullScreenPrimary; window.isReleasedWhenClosed = false
    view = VideoView(player); window.contentView = view
    note.font = .monospacedSystemFont(ofSize: 12, weight: .medium); note.textColor = .white; note.drawsBackground = true; note.backgroundColor = NSColor.black.withAlphaComponent(0.6)
    note.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(note)
    NSLayoutConstraint.activate([note.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12), note.topAnchor.constraint(equalTo: view.topAnchor, constant: 12)])
    window.center(); buildMenu(); player.lowDelay = !args.contains("--smooth"); player.startDisplay(view)
    if args.contains("--demo") { window.level = .floating; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; window.orderFrontRegardless(); startDemo() } else { window.makeKeyAndOrderFront(nil); NSApp.activate(); connect() }
    capture.onFrame = { [player] b, t in player!.submit(b, arrival: t) }
    for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in guard let self, self.demo == nil else { return }; self.connect() } }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    if let s = value("--seconds").flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { self.finish() } }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }

  func connect() {
    guard let d = Capture.devices().first(where: { $0.uniqueID == current?.uniqueID }) ?? Capture.devices().first else { current = nil; capture.stop(); note.stringValue = " No capture card found. Plug one in; it starts by itself. "; note.isHidden = false; return }
    if current?.uniqueID == d.uniqueID { return }
    AVCaptureDevice.requestAccess(for: .video) { ok in AVCaptureDevice.requestAccess(for: .audio) { _ in DispatchQueue.main.async {
      guard ok else { self.note.stringValue = " macOS is blocking video. Allow Silicon Capture in System Settings, Privacy & Security, Camera. "; return }
      do { try self.capture.start(d); self.current = d; self.window.title = self.capture.modeName; self.capture.run() } catch { self.note.stringValue = " \(d.localizedName): \(error.localizedDescription) " }
    } } }
  }
  func startDemo() {
    let size = (value("--size") ?? "1920x1080").split(separator: "x").compactMap { Int($0) }, game = Double(value("--game-fps") ?? "60")!
    demo = try! Scene(device: player.engine.device, width: size[0], height: size[1]); window.title = "Demo signal"
    let s = demo!, p = player!, t0 = CACurrentMediaTime(); var last = -1.0, b: CVPixelBuffer!
    let t = DispatchSource.makeTimerSource(flags: .strict, queue: capture.queue); t.schedule(deadline: .now(), repeating: 1.0 / 60, leeway: .nanoseconds(0))
    t.setEventHandler { let k = floor((CACurrentMediaTime() - t0) * game + 0.01); if k != last { b = s.frame(k * 60 / game); last = k }; p.submit(b, arrival: CACurrentMediaTime()) }
    t.resume(); timer = t
  }
  func tick() {
    let s = player.takeStats(); log.append(s); guard s.frames > 0 else { return }
    let mid = { (v: [Double]) in v.isEmpty ? 0 : v.sorted()[v.count / 2] }
    note.isHidden = !showStats
    note.stringValue = String(format: " in %d (%d repeats)  shown %d  made %d  dropped %d   GPU %.1f ms   to screen %.1f ms ", s.frames, s.repeats, s.shown.count, s.made, s.dropped, mid(s.gpu), mid(s.delay))
  }
  func finish() {
    var u = rusage(); getrusage(RUSAGE_SELF, &u); var i = task_vm_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &c) } }
    let use = log.dropFirst(2), n = Double(max(1, use.count)), shown = use.flatMap(\.shown).sorted(), gaps = zip(shown.dropFirst(), shown).map { ($0 - $1) * 1e3 }.sorted()
    let d = use.flatMap(\.delay).sorted(), g = use.flatMap(\.gpu).sorted(), at = { (v: [Double], p: Double) in v.isEmpty ? 0 : v[min(v.count - 1, Int(Double(v.count) * p))] }
    print(String(format: "in %.1f/s  repeats %.1f/s  shown %.1f/s  made %.1f/s  dropped %d | gap p50 %.2f p99 %.2f max %.2f ms | to screen p50 %.1f p95 %.1f ms | GPU process %.2f scale %.2f ms | cpu %.1f%% mem %.0f MB",
      Double(use.map(\.frames).reduce(0, +)) / n, Double(use.map(\.repeats).reduce(0, +)) / n, Double(shown.count) / n, Double(use.map(\.made).reduce(0, +)) / n, use.map(\.dropped).reduce(0, +),
      at(gaps, 0.5), at(gaps, 0.99), gaps.last ?? 0, at(d, 0.5), at(d, 0.95), at(g, 0.5), at(use.flatMap(\.scale).sorted(), 0.5),
      (Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6) / Double(log.count) * 100, Double(i.phys_footprint) / 1048576))
    if shown.isEmpty { print("FAIL: macOS showed no frame (window visible: \(window.occlusionState.contains(.visible)))"); exit(1) }
    exit(0)
  }
  @objc func toggleFG(_ m: NSMenuItem) { player.generate.toggle(); m.state = player.generate ? .on : .off }
  @objc func toggleUp(_ m: NSMenuItem) { player.upscale.toggle(); m.state = player.upscale ? .on : .off }
  @objc func toggleLow(_ m: NSMenuItem) { player.lowDelay.toggle(); m.state = player.lowDelay ? .on : .off }
  @objc func toggleStats(_ m: NSMenuItem) { showStats.toggle(); note.isHidden = !showStats; m.state = showStats ? .on : .off }
  func buildMenu() {
    let bar = NSMenu(), app = NSMenu(), v = NSMenu(title: "Picture")
    app.addItem(withTitle: "Quit Silicon Capture", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    for (t, a, k) in [("Frame Generation", #selector(toggleFG), "g"), ("MetalFX Upscaling", #selector(toggleUp), "u"), ("Low Delay", #selector(toggleLow), "l"), ("Statistics", #selector(toggleStats), "i")] { let m = v.addItem(withTitle: t, action: a, keyEquivalent: k); m.target = self; m.state = .on }
    v.items[0].state = player.generate ? .on : .off
    v.addItem(withTitle: "Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
    for m in [app, v] { let i = NSMenuItem(); i.submenu = m; bar.addItem(i) }; NSApp.mainMenu = bar
  }
}
@main struct Main { static func main() { let a = NSApplication.shared, d = AppDelegate(); a.setActivationPolicy(CommandLine.arguments.contains("--demo") ? .accessory : .regular); a.delegate = d; withExtendedLifetime(d) { a.run() } } }
