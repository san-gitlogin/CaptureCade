import AppKit
import AVFoundation
import Combine
import SwiftUI

/// A running camera and the layer that shows it. The system draws that layer over the game: no picture of a camera ever
/// passes through this app's own code, so nothing here can hold up a frame of the game.
protocol Feed: AnyObject { var layer: CALayer { get }; var ratio: Double { get }; func start(); func stop(); func mirror(_ on: Bool) }

final class LiveFeed: Feed {
  private let session = AVCaptureSession(), preview: AVCaptureVideoPreviewLayer, id: String, tell: (Cameras.State) -> Void
  /// Each camera on its own: one that hangs keeps neither the game nor another camera waiting.
  private let control: DispatchQueue; private var tokens: [NSObjectProtocol] = [], flipped = false, wanted = false
  private(set) var ratio = 16.0 / 9
  var layer: CALayer { preview }
  init(id: String, tell: @escaping (Cameras.State) -> Void) {
    self.id = id; self.tell = tell; control = DispatchQueue(label: "camera", qos: .userInitiated); preview = AVCaptureVideoPreviewLayer(session: session); preview.videoGravity = .resizeAspectFill
    for n in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] { tokens.append(NotificationCenter.default.addObserver(forName: n, object: session, queue: .main) { [weak self] _ in self?.stumble() }) }
  }
  deinit { tokens.forEach(NotificationCenter.default.removeObserver); let s = session; control.async { s.stopRunning() } }
  private func stumble() { guard wanted else { return }; tell(.trouble); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in guard let self, self.wanted else { return }; self.start() } }
  func mirror(_ on: Bool) { flipped = on; if let c = preview.connection, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = on } }
  func start() { wanted = true; tell(.starting); control.async { [weak self] in guard let self else { return }
    let s = self.session; guard let d = AVCaptureDevice(uniqueID: self.id) else { DispatchQueue.main.async { self.tell(.gone) }; return }
    s.beginConfiguration(); s.inputs.forEach(s.removeInput)
    guard let i = try? AVCaptureDeviceInput(device: d), s.canAddInput(i) else { s.commitConfiguration(); DispatchQueue.main.async { self.tell(.trouble) }; return }
    s.addInput(i); s.sessionPreset = s.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high // a camera in a corner needs no more, and the Mac stays cool. The device itself is not locked, so other apps can use it too
    s.commitConfiguration(); let z = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription), r = z.height > 0 ? Double(z.width) / Double(z.height) : 16.0 / 9; s.startRunning(); let ok = s.isRunning
    DispatchQueue.main.async { self.ratio = r; self.mirror(self.flipped); self.tell(ok ? .on : .trouble) } } }
  func stop() { wanted = false; control.async { [session] in session.stopRunning() } }
}

/// For tests: thirty pictures a second through the same kind of system layer, and no real camera is ever touched.
final class PretendFeed: Feed {
  private let show = AVSampleBufferDisplayLayer(), q = DispatchQueue(label: "pretend camera"); private var timer: DispatchSourceTimer?, frames: [CVPixelBuffer] = [], hue: Int; private let tell: (Cameras.State) -> Void
  let ratio = 16.0 / 9; var layer: CALayer { show }
  init(_ n: Int, tell: @escaping (Cameras.State) -> Void) { hue = n; self.tell = tell; show.videoGravity = .resizeAspectFill }
  func mirror(_ on: Bool) {}
  /// A head and shoulders swaying a little.
  private static func draw(_ k: Int, _ hue: Int) -> CVPixelBuffer {
    var made: CVPixelBuffer?; let o: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()]
    CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, o as CFDictionary, &made); let b = made!; CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
    let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!, row = CVPixelBufferGetBytesPerRowOfPlane(b, 0), c = CVPixelBufferGetBaseAddressOfPlane(b, 1)!, crow = CVPixelBufferGetBytesPerRowOfPlane(b, 1), at: Int = 12 * abs(k - 7)
    for l in 0..<720 { let p = y + l * row; memset(p, Int32(70 + l / 12), 1280); let e: Int = l - 250
      if e * e < 16900 { let w = Int(Double(16900 - e * e).squareRoot()); memset(p + 640 + at - w, 200, w * 2) } else if l > 420 { memset(p + 420 + at, 170, 440) } }
    let u: UInt8 = [150, 110, 90][hue % 3], v: UInt8 = [100, 150, 120][hue % 3]
    for l in 0..<360 { let p = (c + l * crow).assumingMemoryBound(to: UInt8.self); for x in 0..<640 { p[2 * x] = u; p[2 * x + 1] = v } }
    return b }
  func start() { tell(.starting); q.async { [self] in
    if frames.isEmpty { for k in 0..<15 { frames.append(PretendFeed.draw(k, hue)) } }
    let t = DispatchSource.makeTimerSource(queue: q); var k = 0; t.schedule(deadline: .now(), repeating: 1.0 / 30, leeway: .milliseconds(2))
    t.setEventHandler { [self] in var f: CMVideoFormatDescription?, s: CMSampleBuffer?; let b = frames[k % 15]; k += 1; CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: b, formatDescriptionOut: &f)
      var time = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid); CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: b, formatDescription: f!, sampleTiming: &time, sampleBufferOut: &s)
      if let s { if let a = CMSampleBufferGetSampleAttachmentsArray(s, createIfNecessary: true) as? [NSMutableDictionary] { a.first?[kCMSampleAttachmentKey_DisplayImmediately] = true }; if show.status == .failed { show.flush() }; show.enqueue(s) } }
    t.resume(); timer = t; DispatchQueue.main.async { self.tell(.on) } } }
  func stop() { q.async { [self] in timer?.cancel(); timer = nil } }
}

/// The streamer's cameras: which there are, how each looks, and what can be done to them. Nothing opens before it is added.
final class Cameras: ObservableObject {
  enum State: Equatable { case off, starting, on, gone, trouble, denied
    var word: String { switch self { case .off: "Off"; case .starting: "Starting…"; case .on: "On"; case .gone: "Not connected"; case .trouble: "Not answering, trying again"; case .denied: "Camera access is off" } } }
  @Published private(set) var looks: [CameraLook] = [] // the last is in front
  @Published private(set) var states: [String: State] = [:]
  @Published private(set) var free: [Card] = []
  @Published var shown = true { didSet { if shown != oldValue { sync() } } }
  private(set) var feeds: [String: Feed] = [:]
  private let store: UserDefaults?, devices: () -> [Card], make: (String, @escaping (State) -> Void) -> Feed
  var game: () -> String? = { nil }, ratio: () -> Double = { 16.0 / 9 }
  /// Devices given to a camera must not be opened as the game.
  var reserve: (Set<String>) -> Void = { _ in }
  var changed: () -> Void = {}

  init(store: UserDefaults?, devices: @escaping () -> [Card], make: ((String, @escaping (State) -> Void) -> Feed)? = nil) {
    self.store = store; self.devices = devices; self.make = make ?? { LiveFeed(id: $0, tell: $1) }
    if let d = store?.data(forKey: "cameras"), let l = try? JSONDecoder().decode([CameraLook].self, from: d) { looks = Array(l.prefix(Layout.most)) }
  }
  /// Every camera this Mac knows: built in, an iPhone, a webcam, a capture card. Only lists them; none is opened.
  static func connected() -> [Card] {
    AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .continuityCamera, .external], mediaType: .video, position: .unspecified).devices.filter { !$0.isSuspended }.map { d in
      let (v, p) = Card.ids(from: d.modelID); var c = Card(id: d.uniqueID, name: d.localizedName, vendor: v, product: p); c.isPhoneOrBuiltIn = d.isContinuityCamera || d.manufacturer == "Apple Inc." || d.deviceType == .builtInWideAngleCamera; c.isVirtual = d.transportType == 0x76697274; return c } }
  func begin() { reserve(Set(looks.map(\.id))); refresh(); sync() }
  /// Something was plugged in or out.
  func refresh() {
    let all = devices(), here = Set(all.map(\.id)); let f = Layout.offered(all, game: game(), used: Set(looks.map(\.id))); if f != free { free = f }
    for c in looks where !c.hidden { let s = states[c.id]; if !here.contains(c.id), s != .gone, s != .denied { feeds.removeValue(forKey: c.id)?.stop(); states[c.id] = .gone; changed() } else if here.contains(c.id), s == .gone { states[c.id] = nil; sync() } }
  }
  /// Starts what should run and stops what should not. A hidden camera is off, its light too.
  private func sync() {
    for c in looks { let want = shown && !c.hidden
      if want, feeds[c.id] == nil, states[c.id] != .gone, states[c.id] != .denied {
        let f = make(c.id) { [weak self] s in guard let self, self.feeds[c.id] != nil || s != .on else { return }; if self.states[c.id] != s { self.states[c.id] = s; self.changed() } }; feeds[c.id] = f; f.mirror(c.mirror); f.start()
      } else if !want { feeds.removeValue(forKey: c.id)?.stop(); if states[c.id] != .off { states[c.id] = .off } } }
    for id in feeds.keys where !looks.contains(where: { $0.id == id }) { feeds.removeValue(forKey: id)?.stop(); states[id] = nil }
    changed() }
  private func keep() { if let store, let d = try? JSONEncoder().encode(looks) { store.set(d, forKey: "cameras") } }

  func add(_ d: Card) {
    guard looks.count < Layout.most, !looks.contains(where: { $0.id == d.id }) else { return }
    func go() { shown = true; looks.append(Layout.welcome(CameraLook(id: d.id, name: d.name), among: looks, ratio: ratio())); reserve(Set(looks.map(\.id))); states[d.id] = nil; keep(); refresh(); sync(); Log.write("camera added, \(looks.count) now") }
    if store == nil { go(); return } // tests
    switch AVCaptureDevice.authorizationStatus(for: .video) { case .authorized: go()
      case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { if ok { go() } } }
      default: go(); states[d.id] = .denied; changed() } }
  func remove(_ id: String) { looks.removeAll { $0.id == id }; reserve(Set(looks.map(\.id))); keep(); sync(); refresh() }
  func look(_ id: String) -> CameraLook? { looks.first { $0.id == id } }
  /// `done` is false while the mouse is still dragging: nothing is saved then.
  func set(_ c: CameraLook, done: Bool = true) { guard let i = looks.firstIndex(where: { $0.id == c.id }) else { return }; let old = looks[i]; if old != c { looks[i] = c; if old.mirror != c.mirror { feeds[c.id]?.mirror(c.mirror) }; if old.hidden != c.hidden { if !c.hidden, !shown { shown = true }; sync() } else { changed() } }; if done { keep() } }
  func edit(_ id: String, _ f: (inout CameraLook) -> Void) { guard var c = look(id) else { return }; f(&c); set(Layout.kept(c, ratio: ratio())) }
  func front(_ id: String) { guard let i = looks.firstIndex(where: { $0.id == id }), i != looks.count - 1 else { return }; looks.append(looks.remove(at: i)); keep(); changed() }
  func arrange(_ s: Layout.Style) { looks = Layout.arranged(looks, s, ratio: ratio()); keep(); changed() }

  // MARK: Menus. One place for every option, whichever button opened it.

  final class Choice: NSMenuItem { let run: () -> Void
    init(_ t: String, on: Bool = false, enabled: Bool = true, key: String = "", _ r: @escaping () -> Void) { run = r; super.init(title: t, action: #selector(go), keyEquivalent: key); target = self; state = on ? .on : .off; isEnabled = enabled; keyEquivalentModifierMask = [] }
    required init(coder: NSCoder) { fatalError() }; @objc private func go() { run() } }
  private func sub(_ t: String, _ items: [NSMenuItem]) -> NSMenuItem { let i = NSMenuItem(title: t, action: nil, keyEquivalent: ""), m = NSMenu(); m.autoenablesItems = false; items.forEach(m.addItem); i.submenu = m; i.isEnabled = !items.isEmpty; return i }
  func menu(for id: String) -> NSMenu {
    let m = NSMenu(); m.autoenablesItems = false; guard let c = look(id) else { return m }; let r = ratio()
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.005 }
    m.addItem(Choice("Show", on: !c.hidden) { [self] in edit(id) { $0.hidden.toggle() } }); m.addItem(Choice("Lock in Place", on: c.locked) { [self] in edit(id) { $0.locked.toggle() } }); m.addItem(.separator())
    m.addItem(sub("Position", Layout.Spot.allCases.map { s in Choice(s.name, on: { let p = Layout.placed(c, s, ratio: r); return near(p.x, c.x) && near(p.y, c.y) }()) { [self] in edit(id) { $0 = Layout.placed($0, s, ratio: r) } } }))
    m.addItem(sub("Size", [("Small", 0.16), ("Medium", 0.24), ("Large", 0.36), ("Half", 0.5), ("Whole Picture", 1.0)].map { n, w in Choice(n, on: near(c.width, w)) { [self] in edit(id) { $0.width = w; if w == 1 { $0.shape = .wide; $0.x = 0.5; $0.y = 0.5 } } } }))
    m.addItem(sub("Shape", CameraLook.Shape.allCases.map { s in Choice(s.name, on: c.shape == s) { [self] in edit(id) { let h = Layout.height($0, r); $0.shape = s; $0.width = h * s.ratio / r } } }))
    m.addItem(sub("Corners", [("Sharp", 0.0), ("Soft", 0.12), ("Round", 0.28)].map { n, v in Choice(n, on: near(c.corner, v), enabled: c.shape != .circle) { [self] in edit(id) { $0.corner = v } } }))
    m.addItem(sub("Frame", CameraLook.Edge.allCases.map { e in Choice(e.name, on: c.edge == e) { [self] in edit(id) { $0.edge = e } } }))
    m.addItem(sub("Closer", [1.0, 1.25, 1.5, 2, 3].map { z in Choice(z == 1 ? "As the Camera Sees It" : "\(z.formatted()) ×", on: near(c.zoom, z)) { [self] in edit(id) { $0.zoom = z; if z == 1 { $0.panX = 0; $0.panY = 0 } } } }))
    m.addItem(sub("See-Through", [1.0, 0.85, 0.7, 0.5].map { o in Choice(o == 1 ? "Solid" : "\(Int(o * 100)) %", on: near(c.opacity, o)) { [self] in edit(id) { $0.opacity = o } } }))
    m.addItem(Choice("Mirror", on: c.mirror) { [self] in edit(id) { $0.mirror.toggle() } }); m.addItem(Choice("Shadow", on: c.shadow) { [self] in edit(id) { $0.shadow.toggle() } }); m.addItem(.separator())
    m.addItem(Choice("Bring to Front", enabled: looks.last?.id != id && !c.apart) { [self] in front(id) }); m.addItem(Choice("In Its Own Window", on: c.apart) { [self] in edit(id) { $0.apart.toggle(); $0.hidden = false } })
    m.addItem(Choice("Blur or Replace Background…") { AVCaptureDevice.showSystemUserInterface(.videoEffects) }); m.addItem(.separator())
    m.addItem(Choice("Reset Look") { [self] in edit(id) { let n = CameraLook(id: $0.id, name: $0.name); $0 = Layout.placed(n, .bottomRight, ratio: r) } }); m.addItem(Choice("Remove") { [self] in remove(id) }); return m }
  func addMenu() -> NSMenu { let m = NSMenu(); m.autoenablesItems = false
    if looks.count >= Layout.most { m.addItem(Choice("\(Layout.most) cameras is the most", enabled: false) {}) } else if free.isEmpty { m.addItem(Choice("No other camera is connected", enabled: false) {}) } else { for d in free { m.addItem(Choice(d.name) { [self] in add(d) }) } }; return m }
  func menu() -> NSMenu {
    let m = NSMenu(); m.autoenablesItems = false; refresh(); let a = NSMenuItem(title: "Add Camera", action: nil, keyEquivalent: ""); a.submenu = addMenu(); m.addItem(a)
    if !looks.isEmpty { m.addItem(.separator()); for c in looks.reversed() { let i = NSMenuItem(title: c.name, action: nil, keyEquivalent: ""); i.submenu = menu(for: c.id); i.state = c.hidden ? .off : .on; m.addItem(i) }; m.addItem(.separator())
      m.addItem(sub("Arrange", Layout.Style.allCases.map { s in Choice(s.name) { [self] in arrange(s) } })); m.addItem(Choice("Show Cameras", on: shown, key: "c") { [self] in shown.toggle() }) }
    return m }
}

/// One camera on the screen: the picture in its shape, a frame, a shadow, and words when there is no picture.
final class Tile: NSView {
  let id: String; private let cameras: Cameras, clip = CALayer(), rim = CALayer(), word = CATextLayer(), handles = CAShapeLayer(); private weak var shownFeed: CALayer?
  var look: CameraLook, whole = false; var active = false { didSet { if active != oldValue { arrange() } } }
  init(_ c: CameraLook, _ s: Cameras) { id = c.id; look = c; cameras = s; super.init(frame: .zero); wantsLayer = true; layer = CALayer(); layer!.masksToBounds = false
    clip.masksToBounds = true; clip.backgroundColor = NSColor(white: 0.10, alpha: 1).cgColor; clip.cornerCurve = .continuous; rim.cornerCurve = .continuous; word.alignmentMode = .center; word.isWrapped = true; word.foregroundColor = NSColor(white: 1, alpha: 0.75).cgColor
    handles.fillColor = NSColor.white.cgColor; handles.strokeColor = NSColor.black.withAlphaComponent(0.55).cgColor; handles.lineWidth = 1; [clip, rim, handles].forEach(layer!.addSublayer); clip.addSublayer(word) }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override func layout() { super.layout(); arrange() }
  override func viewDidChangeBackingProperties() { word.contentsScale = window?.backingScaleFactor ?? 2 }
  func arrange() {
    CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
    let b = bounds, side = min(b.width, b.height), round = whole ? 0 : look.shape == .circle ? side / 2 : side * look.corner; clip.frame = b; clip.cornerRadius = round; clip.opacity = Float(whole ? 1 : look.opacity)
    let feed = cameras.feeds[id]; if shownFeed !== feed?.layer { shownFeed?.removeFromSuperlayer(); shownFeed = feed?.layer; if let l = feed?.layer { clip.insertSublayer(l, at: 0) } }
    if let l = feed?.layer { let z = look.zoom, w = b.width * z, h = b.height * z; l.frame = CGRect(x: (b.width - w) / 2 * (1 + look.panX), y: (b.height - h) / 2 * (1 + look.panY), width: w, height: h); l.isHidden = cameras.states[id] != .on }
    let s = cameras.states[id] ?? .starting; word.isHidden = s == .on; if s != .on { word.string = "\(look.name)\n\(s.word)"; word.fontSize = max(9, min(15, side * 0.09)); let h = word.fontSize * 3.2; word.frame = CGRect(x: 6, y: (b.height - h) / 2, width: max(0, b.width - 12), height: h) }
    rim.frame = b; rim.cornerRadius = round; rim.borderWidth = whole || look.edge == .none ? 0 : max(1.5, side * 0.018); rim.borderColor = [.white: NSColor.white, .black: .black, .amber: NSColor(srgbRed: 1, green: 0.72, blue: 0.30, alpha: 1)][look.edge]?.cgColor
    layer!.shadowOpacity = look.shadow && !whole && look.width < 0.99 ? 0.45 : 0; layer!.shadowRadius = max(4, side * 0.05); layer!.shadowOffset = CGSize(width: 0, height: side * 0.02); layer!.shadowPath = CGPath(roundedRect: b, cornerWidth: min(round, side / 2), cornerHeight: min(round, side / 2), transform: nil)
    handles.isHidden = !active || whole || look.locked; let p = CGMutablePath(); for q in Tile.corners(b) { p.addEllipse(in: CGRect(x: q.1.x - 5, y: q.1.y - 5, width: 10, height: 10)) }; handles.path = p }
  static func corners(_ b: CGRect) -> [(Layout.Handle, CGPoint)] { [(.topLeft, CGPoint(x: b.minX, y: b.minY)), (.topRight, CGPoint(x: b.maxX, y: b.minY)), (.bottomLeft, CGPoint(x: b.minX, y: b.maxY)), (.bottomRight, CGPoint(x: b.maxX, y: b.maxY))] }
}

/// The layer of cameras between the game and the controls. Clicks beside a camera go on to the game.
final class Stage: NSView {
  let cameras: Cameras; var ratio: () -> Double = { 16.0 / 9 }, moved: () -> Void = {}
  private var tiles: [String: Tile] = [:], windows: [String: Apart] = [:], guides = CAShapeLayer(), selected: String?, quiet: DispatchWorkItem?
  private enum Pull { case move, size(Layout.Handle), pan }; private var pull: (Pull, CameraLook, NSPoint)?
  init(_ c: Cameras) { cameras = c; super.init(frame: .zero); wantsLayer = true; layer = CALayer(); guides.strokeColor = NSColor(srgbRed: 1, green: 0.72, blue: 0.30, alpha: 0.9).cgColor; guides.lineWidth = 1; guides.zPosition = 50; layer!.addSublayer(guides); c.changed = { [weak self] in self?.refresh() }; setAccessibilityElement(false) }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func layout() { super.layout(); refresh() }
  private var picture: CGRect { Layout.picture(in: bounds, ratio: ratio()) }

  func refresh() {
    let live = cameras.shown ? cameras.looks.filter { !$0.hidden } : [], here = live.filter { !$0.apart }
    for (id, t) in tiles where !here.contains(where: { $0.id == id }) { t.removeFromSuperview(); tiles[id] = nil; if selected == id { selected = nil } }
    for (id, w) in windows where !live.contains(where: { $0.id == id && $0.apart }) { windows[id] = nil; w.leave() }
    for (i, c) in here.enumerated() { let t = tiles[c.id] ?? { let t = Tile(c, cameras); t.setAccessibilityElement(true); t.setAccessibilityRole(.image); addSubview(t); tiles[c.id] = t; return t }(); t.look = c; t.frame = Layout.frame(c, in: picture); t.layer?.zPosition = CGFloat(i); t.active = selected == c.id; t.setAccessibilityLabel("Camera \(c.name)"); t.arrange() }
    for c in live where c.apart { if let w = windows[c.id] { w.tile.look = c; w.tile.arrange() } else { let w = Apart(c, cameras); windows[c.id] = w; w.orderFront(nil) } }
  }
  private func tile(at p: NSPoint) -> (Tile, Pull)? {
    for c in cameras.looks.reversed() { guard let t = tiles[c.id] else { continue }
      if !c.locked, let k = Tile.corners(t.frame).first(where: { hypot($0.1.x - p.x, $0.1.y - p.y) < 13 }) { return (t, .size(k.0)) }
      if t.frame.contains(p), c.shape != .circle || hypot(p.x - t.frame.midX, p.y - t.frame.midY) <= t.frame.width / 2 { return (t, .move) } }
    return nil }
  /// A locked camera lets a plain click through to the game, but its menu still opens.
  override func hitTest(_ p: NSPoint) -> NSView? { guard let (t, _) = tile(at: convert(p, from: superview)) else { return nil }; let e = NSApp.currentEvent; if t.look.locked, e?.type != .rightMouseDown, e?.modifierFlags.contains(.control) != true { return nil }; return self }
  override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
  private func select(_ id: String?) { selected = id; for (k, t) in tiles { t.active = k == id }; quiet?.cancel(); guard id != nil else { return } // the marks leave by themselves: a stream shows this window
    let w = DispatchWorkItem { [weak self] in guard let self, self.pull == nil else { return }; self.select(nil) }; quiet = w; DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w) }
  /// The mouse moved somewhere over the game.
  func hover(_ inWindow: NSPoint) { guard pull == nil, !tiles.isEmpty else { return }; let h = tile(at: convert(inWindow, from: nil)); if let (t, k) = h, !t.look.locked { select(t.id); switch k { case .size(let c): (c == .topLeft || c == .bottomRight ? Stage.nwse : Stage.nesw).set(); default: NSCursor.openHand.set() } } else if selected != nil { select(nil); NSCursor.arrow.set() } }
  private static let nwse = arrow("arrow.up.left.and.arrow.down.right"), nesw = arrow("arrow.up.right.and.arrow.down.left")
  private static func arrow(_ n: String) -> NSCursor { NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 13, weight: .bold).applying(.init(paletteColors: [.white]))).map { i in let s = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { r in let g = NSShadow(); g.shadowColor = .black; g.shadowBlurRadius = 2; g.set(); i.draw(in: r.insetBy(dx: 3, dy: 3)); return true }; return NSCursor(image: s, hotSpot: NSPoint(x: 10, y: 10)) } ?? .crosshair }

  override func mouseDown(with e: NSEvent) { if e.modifierFlags.contains(.control) { rightMouseDown(with: e); return }
    let p = convert(e.locationInWindow, from: nil); guard let (t, k) = tile(at: p), let c = cameras.look(t.id) else { return }; window?.makeFirstResponder(self); select(t.id); var how = k; if case .move = k, e.modifierFlags.contains(.option), c.zoom > 1 { how = .pan }; pull = (how, c, p); if case .move = how { NSCursor.closedHand.set() } }
  override func mouseDragged(with e: NSEvent) {
    guard let (how, c, from) = pull else { return }; let p = convert(e.locationInWindow, from: nil), pic = picture
    switch how {
    case .move: let (n, g) = Layout.moved(c, by: CGSize(width: p.x - from.x, height: p.y - from.y), in: pic, others: cameras.looks, reach: e.modifierFlags.contains(.command) ? 0 : 9); cameras.set(n, done: false); draw(g, pic)
    case .size(let k): cameras.set(Layout.resized(c, k, to: p, in: pic), done: false)
    case .pan: var n = c; let f = Layout.frame(c, in: pic); n.panX -= 2 * (p.x - from.x) / (f.width * (c.zoom - 1)) ; n.panY -= 2 * (p.y - from.y) / (f.height * (c.zoom - 1)); cameras.set(Layout.kept(n, ratio: ratio()), done: false) } }
  override func mouseUp(with e: NSEvent) { guard let id = pull?.1.id else { return }; pull = nil; draw([], picture); if let c = cameras.look(id) { cameras.set(c) }; select(id); NSCursor.openHand.set() }
  override func rightMouseDown(with e: NSEvent) { guard let (t, _) = tile(at: convert(e.locationInWindow, from: nil)) else { return }; NSMenu.popUpContextMenu(cameras.menu(for: t.id), with: e, for: self) }
  private func grow(_ e: NSEvent, _ f: Double) { guard let (t, _) = tile(at: convert(e.locationInWindow, from: nil)), let c = cameras.look(t.id), !c.locked else { return }; select(c.id)
    if e.modifierFlags.contains(.option) { cameras.edit(c.id) { $0.zoom *= f } } else { cameras.set(Layout.scaled(c, by: f, ratio: ratio())) } }
  override func scrollWheel(with e: NSEvent) { let d = e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.004 : 0.04); if abs(d) > 0.0005, e.momentumPhase == [] { grow(e, 1 + min(0.2, max(-0.2, d))) } }
  override func magnify(with e: NSEvent) { grow(e, 1 + e.magnification) }
  override func keyDown(with e: NSEvent) {
    guard let id = selected, let c = cameras.look(id), !c.locked else { super.keyDown(with: e); return }; let s = e.modifierFlags.contains(.shift) ? 10.0 : 1.0
    let d: CGSize; switch e.keyCode { case 123: d = CGSize(width: -s, height: 0); case 124: d = CGSize(width: s, height: 0); case 125: d = CGSize(width: 0, height: s); case 126: d = CGSize(width: 0, height: -s); case 53: select(nil); return; default: super.keyDown(with: e); return }
    cameras.set(Layout.moved(c, by: d, in: picture, reach: 0).0); select(id) }
  private func draw(_ g: [Layout.Guide], _ p: CGRect) { CATransaction.begin(); CATransaction.setDisableActions(true); let l = CGMutablePath(); for x in g { if x.upright { let v = p.minX + x.at * p.width; l.move(to: CGPoint(x: v, y: p.minY)); l.addLine(to: CGPoint(x: v, y: p.maxY)) } else { let v = p.minY + x.at * p.height; l.move(to: CGPoint(x: p.minX, y: v)); l.addLine(to: CGPoint(x: p.maxX, y: v)) } }; guides.path = l; CATransaction.commit() }
  /// For tests: where a camera is on the screen now.
  func place(_ id: String) -> CGRect? { tiles[id]?.frame }
  var count: (over: Int, apart: Int) { (tiles.count, windows.count) }
}

/// A camera in a window of its own: for another display, or for a streaming app that wants it as a separate source.
final class Apart: NSWindow, NSWindowDelegate {
  let tile: Tile; private let cameras: Cameras, id: String; private var leaving = false
  init(_ c: CameraLook, _ s: Cameras) { tile = Tile(c, s); cameras = s; id = c.id; super.init(contentRect: NSRect(x: 0, y: 0, width: 480, height: 270), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    title = c.name; titlebarAppearsTransparent = true; titleVisibility = .hidden; isReleasedWhenClosed = false; backgroundColor = .black; isMovableByWindowBackground = true; contentAspectRatio = NSSize(width: 16, height: 9); minSize = NSSize(width: 200, height: 112); collectionBehavior = .fullScreenPrimary; tile.whole = true; contentView = tile; delegate = self; center(); setFrameAutosaveName("camera \(c.id)") }
  override func rightMouseDown(with e: NSEvent) { NSMenu.popUpContextMenu(cameras.menu(for: id), with: e, for: tile) }
  func leave() { leaving = true; close() }
  func windowWillClose(_ n: Notification) { if !leaving { leaving = true; let c = cameras, i = id; DispatchQueue.main.async { c.edit(i) { $0.hidden = true } } } }
}
