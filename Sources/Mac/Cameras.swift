import AppKit
import AVFoundation
import Combine
import SwiftUI

/// A running camera and the layer that shows it. The system draws that layer over the game: a camera never touches the
/// game's own way to the screen.
protocol Feed: AnyObject { var layer: CALayer { get }; var ratio: Double { get }; var delivered: (count: Int, black: Bool) { get }; func start(); func stop() }

/// Pictures that come from somewhere else, shown at once by a layer of the system.
final class Shower { let layer = AVSampleBufferDisplayLayer()
  init() { layer.videoGravity = .resizeAspectFill }
  func show(_ b: CVPixelBuffer) { // from any thread
    var f: CMVideoFormatDescription?, s: CMSampleBuffer?; CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: b, formatDescriptionOut: &f); guard let f else { return }
    var time = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid); CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: b, formatDescription: f, sampleTiming: &time, sampleBufferOut: &s); guard let s else { return }
    if let a = CMSampleBufferGetSampleAttachmentsArray(s, createIfNecessary: true) as? [NSMutableDictionary] { a.first?[kCMSampleAttachmentKey_DisplayImmediately] = true }; if layer.status == .failed { layer.flush() }; layer.enqueue(s) }
}

/// The app's end of the camera helper. Cameras run in a process of their own: starting one in here would hold up the game for a second.
final class Helper: NSObject, CameraNews {
  static let shared = Helper(); private var line: NSXPCConnection?, feeds: [String: LiveFeed] = [:]; private let lock = NSLock()
  private func work() -> CameraWork? {
    if line == nil { let c = NSXPCConnection(serviceName: cameraHelper); c.remoteObjectInterface = NSXPCInterface(with: CameraWork.self); c.exportedInterface = NSXPCInterface(with: CameraNews.self); c.exportedObject = self
      let lost = { [weak self, weak c] in DispatchQueue.main.async { guard let self, self.line === c else { return }; self.line?.invalidate(); self.line = nil; Log.write("camera helper ended"); let f = self.lock.withLock { Array(self.feeds.values) }; f.forEach { $0.lost() } } }
      c.interruptionHandler = lost; c.invalidationHandler = lost; c.resume(); line = c }
    return line?.remoteObjectProxyWithErrorHandler { e in Log.write("camera helper: \(e.localizedDescription)") } as? CameraWork }
  func begin(_ f: LiveFeed) { lock.withLock { feeds[f.id] = f }; work()?.begin(f.id) }
  func end(_ f: LiveFeed) { let mine = lock.withLock { () -> Bool in guard feeds[f.id] === f else { return false }; feeds[f.id] = nil; return true }; if mine { work()?.end(f.id) } }
  func effects() { work()?.effects() }
  func picture(_ id: String, _ s: IOSurface, shown: @escaping () -> Void) { lock.withLock { feeds[id] }?.picture(s); shown() }
  func state(_ id: String, _ s: String) { let f = lock.withLock { feeds[id] }; DispatchQueue.main.async { f?.said(s) } }
}

final class LiveFeed: Feed {
  let id: String; private let shower = Shower(), tell: (Cameras.State) -> Void; private(set) var ratio = 16.0 / 9; private var size = (0, 0), falls = 0, wanted = false // main thread, except `size`
  /// Written where the helper's pictures arrive, read by the main thread.
  private let lock = NSLock(); private var seen = (count: 0, bright: -1, black: false)
  var layer: CALayer { shower.layer }
  init(id: String, tell: @escaping (Cameras.State) -> Void) { self.id = id; self.tell = tell }
  private var begun = false
  func start() { wanted = true; if !begun { begun = true; tell(.starting) }; Helper.shared.begin(self) } // a later try is quiet: no empty box may flicker on a stream
  func stop() { wanted = false; Helper.shared.end(self) }
  func said(_ s: String) { guard wanted else { return }; if s == "on" { return } // only a picture proves that
    tell( s == "gone" ? .gone : s == "denied" ? .denied : .trouble) }
  var delivered: (count: Int, black: Bool) { lock.withLock { (seen.count, seen.black) } }
  /// The helper is gone. Once or twice it is simply started again.
  func lost() { guard wanted else { return }; tell(.trouble); falls += 1; guard falls < 4 else { return }; DispatchQueue.main.asyncAfter(deadline: .now() + Double(falls)) { [weak self] in guard let self, self.wanted else { return }; self.start() } }
  /// For the log, as numbers only: how bright the last picture was, and what the system layer says.
  var health: String { let l = shower.layer, n = lock.withLock { seen }; return "\(n.count) pictures, brightness \(n.bright), layer \(l.status == .failed ? "FAILED \(l.error?.localizedDescription ?? "")" : l.status == .rendering ? "rendering" : "unknown")\(l.isHidden ? " HIDDEN" : "")\(l.superlayer == nil ? " NOWHERE" : "") \(Int(l.frame.width))x\(Int(l.frame.height))" }
  func picture(_ s: IOSurface) {
    let count = lock.withLock { seen.count }; if count % 30 == 0 { s.lock(options: .readOnly, seed: nil); let p = s.baseAddressOfPlane(at: 0).assumingMemoryBound(to: UInt8.self), r = s.bytesPerRowOfPlane(at: 0); var t = 0, n = 0, lit = 0; for y in stride(from: 8, to: s.heightOfPlane(at: 0), by: 40) { for x in stride(from: 8, to: s.widthOfPlane(at: 0), by: 40) { let v = Int(p[y * r + x]); t += v; if v > 22 { lit += 1 }; n += 1 } }; lock.withLock { seen.bright = t / max(1, n); seen.black = lit * 40 < n } /* a paused iPhone may still write a word or two */; s.unlock(options: .readOnly, seed: nil) }
    var u: Unmanaged<CVPixelBuffer>?; CVPixelBufferCreateWithIOSurface(nil, unsafeBitCast(s, to: IOSurfaceRef.self), nil, &u); guard let b = u?.takeRetainedValue() else { return }
    CVBufferSetAttachment(b, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate); CVBufferSetAttachment(b, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate); CVBufferSetAttachment(b, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
    lock.withLock { seen.count += 1 }; if count % 300 == 299 { DispatchQueue.main.async { self.falls = 0 } }; shower.show(b); let z = (s.width, s.height); if z != size, z.1 > 0 { size = z; DispatchQueue.main.async { self.ratio = Double(z.0) / Double(z.1); self.tell(.on) } } } // an iPhone turned upright changes shape
}

/// For tests: thirty pictures a second through the same kind of system layer, and no real camera is ever touched.
final class PretendFeed: Feed {
  private let shower = Shower(), q = DispatchQueue(label: "pretend camera"); private var timer: DispatchSourceTimer?, frames: [CVPixelBuffer] = [], hue: Int; private let tell: (Cameras.State) -> Void
  let ratio = 16.0 / 9; var layer: CALayer { shower.layer }; private let lock = NSLock(); private var count_ = 0; private var shownCount: Int { lock.withLock { count_ } }
  /// Tests play a camera that goes black or falls silent.
  static var act: [Int: (count: Int?, black: Bool)] = [:]
  var delivered: (count: Int, black: Bool) { let a = PretendFeed.act[hue]; return (a?.count ?? shownCount, a?.black ?? false) }
  init(_ n: Int, tell: @escaping (Cameras.State) -> Void) { hue = n; self.tell = tell }
  /// A head and shoulders swaying a little.
  @inline(never) private static func draw(_ k: Int, _ hue: Int) -> CVPixelBuffer {
    var made: CVPixelBuffer?; let o: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()]
    CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, o as CFDictionary, &made); let b = made!; CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
    let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!, row = CVPixelBufferGetBytesPerRowOfPlane(b, 0), c = CVPixelBufferGetBaseAddressOfPlane(b, 1)!, crow = CVPixelBufferGetBytesPerRowOfPlane(b, 1), at: Int = 12 * abs(k - 7)
    for l in 0..<720 { let p = y + l * row; memset(p, Int32(70 + l / 12), 1280); let e: Int = l - 250
      if e * e < 16900 { let w = Int(Double(16900 - e * e).squareRoot()); memset(p + 640 + at - w, 200, w * 2) } else if l > 420 { memset(p + 420 + at, 170, 440) } }
    let u: UInt8 = [150, 110, 90][hue % 3], v: UInt8 = [100, 150, 120][hue % 3]
    for l in 0..<360 { let p = (c + l * crow).assumingMemoryBound(to: UInt8.self); for x in 0..<640 { p[2 * x] = u; p[2 * x + 1] = v } }
    return b }
  func start() { tell(.starting); q.async { [self] in
    if frames.isEmpty, let s = SimCard.still("camera\(hue).png", kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) { CVBufferSetAttachment(s, kCVImageBufferCGColorSpaceKey, CGColorSpace(name: CGColorSpace.sRGB)!, .shouldPropagate); frames = Array(repeating: s, count: 15) }
    if frames.isEmpty { for k in 0..<15 { frames.append(PretendFeed.draw(k, hue)) } }
    let t = DispatchSource.makeTimerSource(queue: q); var k = 0; t.schedule(deadline: .now(), repeating: 1.0 / 30, leeway: .milliseconds(2))
    t.setEventHandler { [self] in shower.show(frames[k % 15]); k += 1; lock.withLock { count_ = k } }
    t.resume(); timer = t; DispatchQueue.main.async { self.tell(.on) } } }
  func stop() { q.async { [self] in timer?.cancel(); timer = nil } }
}

/// The streamer's cameras: which there are, how each looks, and what can be done to them. Nothing opens before it is added.
final class Cameras: ObservableObject {
  enum State: Equatable { case off, starting, on, gone, trouble, denied, black, paused
    var word: String { switch self { case .off: "Off"; case .starting: "Starting…"; case .on: "On"; case .gone: "Not connected"; case .trouble: "No picture, trying again"; case .denied: "Camera access is off"; case .black: "Black picture: is its lens covered?"; case .paused: "Paused on the iPhone" } }
    /// Something the person may want to do something about.
    var bad: Bool { [.gone, .trouble, .denied, .black].contains(self) }
    /// Has something to show. The others give up their place until they do; a stream should not show an empty box.
    var showable: Bool { self == .on || self == .starting } }
  /// Why an iPhone was switched off without a click here. It stays off until the person wants it again.
  enum Rest: String { case ended, silent, other, near
    var word: String { switch self { case .ended: "Disconnected"; case .silent: "Off: no picture came"; case .other: "Off: one iPhone at a time"; case .near: "Nearby, off" } }
    var help: String { switch self { case .ended: "It was disconnected on the iPhone, or went out of reach. Show it to use it again. If it does not start, connect it by cable once."; case .silent: "The iPhone sent no more pictures. Show it to try again."
      case .other: "A Mac takes the picture of one iPhone at a time. Show this one, and the other goes off."; case .near: "It came back later. Nothing turns itself on while you may be streaming: show it when you want it." } } }
  @Published private(set) var looks: [CameraLook] = [] // the last is in front
  @Published private(set) var states: [String: State] = [:]
  @Published private(set) var free: [Card] = []
  @Published private(set) var rests: [String: Rest] = [:]
  private var manners: [String: PhoneManners] = [:], dozing = false, near = Set<String>()
  /// What the lists say about a camera.
  func word(_ c: CameraLook) -> String { if c.hidden || !shown { return c.hidden ? rests[c.id]?.word ?? State.off.word : State.off.word }; let s = states[c.id] ?? .starting; return s == .on && c.apart ? "In its own window" : s == .trouble && c.phone ? "No picture right now" : s.word }
  /// For tests: seconds an iPhone has really played since someone switched it on.
  func played(_ id: String) -> Int { manners[id]?.played ?? 0 }
  func help(_ c: CameraLook) -> String { c.hidden ? rests[c.id]?.help ?? "" : "" }
  /// Over the game, or in fixed places beside it.
  @Published private(set) var split = Layout.Split.over
  private(set) var share = Layout.usualShare
  /// The cameras are in the stream's window and the player's game stays clean.
  @Published var viewersOnly = false { didSet { if viewersOnly != oldValue { store?.set(viewersOnly, forKey: "viewersOnly"); moveOut(viewersOnly) } } }
  var moveOut: (Bool) -> Void = { _ in }
  /// The pixels a streaming app gets from the stream's window.
  @Published var streamSize: (Int, Int)?
  func snap(_ s: Layout.Split) { split = s; shown = true; keepSplit(); changed() }
  func divide(_ v: Double, done: Bool) { share = v; if done { keepSplit() }; changed() }
  private func keepSplit() { store?.set(split.rawValue, forKey: "cameraSplit"); store?.set(share, forKey: "cameraShare") }
  func nextSplit() { let a = Layout.Split.allCases.filter { $0 != .sides || looks.filter { !$0.hidden && !$0.apart }.count > 1 }; snap(a[((a.firstIndex(of: split) ?? -1) + 1) % a.count]) }
  @Published var shown = true { didSet { if shown != oldValue { if shown { askAgain() }; sync() } } }
  private(set) var feeds: [String: Feed] = [:]
  /// False in tests: then nothing asks for permission, writes the log or listens to the Mac's own devices.
  private let real: Bool
  private let store: UserDefaults?, devices: () -> [Card], make: (String, @escaping (State) -> Void) -> Feed
  var game: () -> String? = { nil }, ratio: () -> Double = { 16.0 / 9 }
  /// Devices given to a camera must not be opened as the game.
  var reserve: (Set<String>) -> Void = { _ in }
  var changed: () -> Void = {}
  /// Opens the panel with sliders for one camera.
  var adjust: (String) -> Void = { _ in }

  init(store: UserDefaults?, devices: @escaping () -> [Card], make: ((String, @escaping (State) -> Void) -> Feed)? = nil) {
    self.store = store; real = store != nil && make == nil; self.devices = devices; self.make = make ?? { LiveFeed(id: $0, tell: $1) }
    if let d = store?.data(forKey: "cameras"), let l = try? JSONDecoder().decode([Maybe].self, from: d) { for c in l.compactMap(\.look) where looks.count < Layout.most && look(c.id) == nil { looks.append(c) } }
    if let s = store?.string(forKey: "cameraSplit").flatMap(Layout.Split.init) { split = s }; viewersOnly = store?.bool(forKey: "viewersOnly") ?? false; if let v = store?.object(forKey: "cameraShare") as? Double { share = v }
  }
  /// One damaged entry must not cost the others.
  private struct Maybe: Decodable { let look: CameraLook?; init(from d: Decoder) throws { look = try? CameraLook(from: d) } }
  /// Every camera this Mac knows: built in, an iPhone, a webcam, a capture card. Only lists them; none is opened.
  static let finder = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .continuityCamera, .external], mediaType: .video, position: .unspecified)
  static func connected() -> [Card] {
    finder.devices.filter { !$0.isSuspended || $0.isContinuityCamera }.map { d in // a closed MacBook's own camera is asleep; an iPhone is paused by its owner
      let (v, p) = Card.ids(from: d.modelID); var c = Card(id: d.uniqueID, name: d.localizedName, vendor: v, product: p); c.isPhoneOrBuiltIn = d.isContinuityCamera || d.manufacturer == "Apple Inc." || d.deviceType == .builtInWideAngleCamera; c.isVirtual = d.transportType == 0x76697274; c.isPhone = d.isContinuityCamera; c.isPaused = d.isSuspended; return c } }
  func begin() { reserve(Set(looks.map(\.id))); askAgain(); refresh(); onePhone(); sync()
    let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.watch() }; RunLoop.main.add(t, forMode: .common); timer = t
    if real { eyes = Cameras.finder.observe(\.devices) { [weak self] _, _ in DispatchQueue.main.async { self?.refresh() } }
      // The list alone is not enough: a disconnected iPhone is back in it within the same second.
      ears.append(NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main) { [weak self] n in if let d = n.object as? AVCaptureDevice { self?.left(d.uniqueID) } })
      let w = NSWorkspace.shared.notificationCenter; ears.append(w.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.doze(true) }); ears.append(w.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.doze(false) }) } }
  private var ears: [NSObjectProtocol] = []
  /// The Mac sleeps or wakes: iPhones that vanish now were not ended by anyone.
  func doze(_ on: Bool) { dozing = on; if !on { askAgain() } }
  private func askAgain() { for c in looks where c.phone && !c.hidden { manners[c.id, default: PhoneManners()].asked(at: ticks) } }
  /// A camera went away. An iPhone that was running was ended by its owner: it goes off and stays off.
  func left(_ id: String) {
    guard let c = look(id), !c.hidden, shown, states[id] != .denied else { return }
    if c.phone, !dozing, manners[id]?.ended(at: ticks) == true { rest(id, .ended) } else if states[id] != .gone { halt(id); states[id] = .gone; changed() } }
  private func rest(_ id: String, _ why: Rest) { rests[id] = why; if real { Log.write("camera \((looks.firstIndex { $0.id == id } ?? -1) + 1): off, \(why)") }; if let i = looks.firstIndex(where: { $0.id == id }) { looks[i].hidden = true; keep() }; manners[id] = nil; sync() }
  /// Switching one iPhone on switches the other off. `id` is the one wanted now, otherwise the one in front stays.
  private func onePhone(_ id: String? = nil) { let on = looks.filter { $0.phone && !$0.hidden }; guard on.count > 1 else { return }; let stay = id ?? on.last { states[$0.id] == .on }?.id ?? on.last!.id
    for c in on where c.id != stay { rest(c.id, .other) } }
 // an iPhone that comes near announces itself
  func end() { timer?.invalidate(); timer = nil; eyes = nil; for e in ears { NotificationCenter.default.removeObserver(e); NSWorkspace.shared.notificationCenter.removeObserver(e) }; ears = []; for id in feeds.keys { halt(id) } }
  private var timer: Timer?, eyes: NSKeyValueObservation?, watches: [String: CameraWatch] = [:], ticks = 0
  /// Once a second: is what we say about each camera still true?
  func watch() {
    ticks += 1; if real, ticks % 2 == 0, !looks.isEmpty { refresh() } // an iPhone can be set to pause without a word; one look costs a microsecond
    for (id, f) in feeds { var w = watches[id] ?? CameraWatch(); let d = f.delivered, again = w.second(pictures: d.count, black: d.black); watches[id] = w
      let now = states[id] ?? .starting; guard now != .gone, now != .denied, now != .paused else { continue }
      if look(id)?.phone == true { // never started again behind its owner's back, once it has played
        if w.verdict != .silent, d.count > 0 { manners[id, default: PhoneManners()].picture() }
        else if w.verdict == .silent, manners[id]?.ended(at: ticks) == true || manners[id]?.mayReturn(at: ticks) != true { quiet[id, default: 0] += 1; if quiet[id]! > 15 { quiet[id] = nil; rest(id, .silent) } else if now != .trouble { become(id, .trouble) }; continue }
        if w.verdict != .silent { quiet[id] = nil } }
      let s: State = w.verdict == .silent ? .trouble : w.verdict == .black ? .black : d.count > 0 ? .on : now; if s != now, !(now == .starting && s == .trouble && d.count == 0 && !again) { become(id, s) }
      if again { f.stop(); f.start() } }
    for id in watches.keys where feeds[id] == nil { watches[id] = nil } }
  private var quiet: [String: Int] = [:]
  private func become(_ id: String, _ s: State) { states[id] = s; if real { Log.write("camera \((looks.firstIndex { $0.id == id } ?? -1) + 1): \(s.word)") }; changed() }
  /// Something was plugged in or out.
  func refresh() {
    let all = devices(), here = Set(all.map(\.id)); let f = Layout.offered(all, game: game(), used: Set(looks.map(\.id))); if f != free { free = f }
    let paused = Set(all.filter { $0.isPhone && $0.isPaused }.map(\.id)); near = here
    for d in all { if let i = looks.firstIndex(where: { $0.id == d.id }), looks[i].phone != d.isPhone { looks[i].phone = d.isPhone; if d.isPhone { manners[d.id, default: PhoneManners()].asked(at: ticks) }; keep(); onePhone() } } // saved by an older version
    for c in looks where !c.hidden && shown { let s = states[c.id]
      if !here.contains(c.id) { if s != .gone, s != .denied { left(c.id) } }
      else if s == .gone { if c.phone, !dozing, manners[c.id]?.mayReturn(at: ticks) != true { rest(c.id, .near) } else { halt(c.id); states[c.id] = nil; sync() } }
      else if paused.contains(c.id) { if s != .paused, s != .denied { become(c.id, .paused) } } // its session stays: ending it would take Resume off the iPhone
      else if s == .paused { watches[c.id] = nil; become(c.id, .starting) } }
  }
  /// iPhones nearby that are switched off: they can be chosen like a new camera.
  var resting: [CameraLook] { looks.filter { $0.phone && $0.hidden && near.contains($0.id) } }
  /// Starts what should run and stops what should not. A hidden camera is off, its light too.
  private func sync() {
    for c in looks { let want = shown && !c.hidden
      if want, feeds[c.id] == nil, states[c.id] != .gone, states[c.id] != .denied {
        turn += 1; let mine = turn; turns[c.id] = mine // what a stopped one still says no longer counts
        let f = make(c.id) { [weak self] s in guard let self, self.turns[c.id] == mine else { return }; if s == .gone { self.left(c.id); return }; if self.states[c.id] == .paused, s != .denied { return }; if self.states[c.id] != s { self.states[c.id] = s; if self.real { Log.write("camera \((self.looks.firstIndex { $0.id == c.id } ?? -1) + 1): \(s.word)") } }; self.changed() }; feeds[c.id] = f; f.start()
      } else if !want { halt(c.id); if states[c.id] != .off { states[c.id] = .off } } }
    for id in feeds.keys where !looks.contains(where: { $0.id == id }) { halt(id); states[id] = nil }
    changed() }
  private var turn = 0, turns: [String: Int] = [:]
  private func halt(_ id: String) { turns[id] = nil; feeds.removeValue(forKey: id)?.stop() }
  private func keep() { if let store, let d = try? JSONEncoder().encode(looks) { store.set(d, forKey: "cameras") } }

  func add(_ d: Card) {
    guard looks.count < Layout.most, !looks.contains(where: { $0.id == d.id }) else { return }
    func go() { shown = true; var n = CameraLook(id: d.id, name: d.name); n.phone = d.isPhone; if n.phone { manners[d.id, default: PhoneManners()].asked(at: ticks); for c in looks where c.phone && !c.hidden { rest(c.id, .other) } }; looks.append(Layout.welcome(n, among: looks, ratio: ratio())); reserve(Set(looks.map(\.id))); states[d.id] = nil; keep(); refresh(); sync(); Log.write("camera added, \(looks.count) now") }
    if !real { go(); return }
    switch AVCaptureDevice.authorizationStatus(for: .video) { case .authorized: go()
      case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { if ok { go() } } }
      default: go(); states[d.id] = .denied; changed() } }
  func remove(_ id: String) { rests[id] = nil; manners[id] = nil; looks.removeAll { $0.id == id }; reserve(Set(looks.map(\.id))); keep(); sync(); refresh() }
  func look(_ id: String) -> CameraLook? { looks.first { $0.id == id } }
  /// `done` is false while the mouse is still dragging: nothing is saved then.
  func set(_ c: CameraLook, done: Bool = true) { guard let i = looks.firstIndex(where: { $0.id == c.id }) else { return }; let old = looks[i]; if old != c { looks[i] = c; if old.hidden != c.hidden { rests[c.id] = nil; if !c.hidden { if c.phone { manners[c.id, default: PhoneManners()].asked(at: ticks); if states[c.id] == .gone, near.contains(c.id) { states[c.id] = nil }; onePhone(c.id) }; if !shown { shown = true } }; sync() } else { changed() } }; if done { keep() } }
  func edit(_ id: String, _ f: (inout CameraLook) -> Void) { guard var c = look(id) else { return }; f(&c); set(Layout.kept(c, ratio: ratio())) }
  /// Slimmer or wider at the same height.
  func reshape(_ id: String, to r: Double) { edit(id) { let h = Layout.height($0, ratio()); $0.shape = .free; $0.aspect = min(max(r, 0.25), 4); $0.width = h * $0.aspect / ratio() } }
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
    if c.hidden, let r = rests[id] { m.addItem(Choice(r.word, enabled: false) {}); m.addItem(.separator()) }
    if let s = states[id], !c.hidden, !s.showable, s != .off { m.addItem(Choice(s.word, enabled: false) {}); if s == .denied { m.addItem(Choice("Open System Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!) }) }; m.addItem(.separator()) }
    m.addItem(Choice("Show", on: !c.hidden) { [self] in edit(id) { $0.hidden.toggle() } }); m.addItem(Choice("Lock in Place", on: c.locked) { [self] in edit(id) { $0.locked.toggle() } }); m.addItem(.separator())
    m.addItem(Choice("Adjust…") { [self] in adjust(id) }); m.addItem(sub("Position", Layout.Spot.allCases.map { s in Choice(s.name, on: { let p = Layout.placed(c, s, ratio: r); return near(p.x, c.x) && near(p.y, c.y) }()) { [self] in edit(id) { $0 = Layout.placed($0, s, ratio: r) } } }))
    m.addItem(sub("Size", [("Small", 0.16), ("Medium", 0.24), ("Large", 0.36), ("Half", 0.5), ("Whole Picture", 1.0)].map { n, w in Choice(n, on: near(c.width, w)) { [self] in edit(id) { $0.width = w; if w == 1 { $0.shape = .wide; $0.x = 0.5; $0.y = 0.5 } } } }))
    m.addItem(sub("Shape", CameraLook.Shape.allCases.filter { $0 != .free || c.shape == .free }.map { s in Choice(s.name, on: c.shape == s) { [self] in edit(id) { let h = Layout.height($0, r); $0.shape = s; $0.width = h * s.ratio / r } } }))
    m.addItem(sub("Corners", [("Sharp", 0.0), ("Soft", 0.12), ("Round", 0.28)].map { n, v in Choice(n, on: near(c.corner, v), enabled: c.shape != .circle) { [self] in edit(id) { $0.corner = v } } }))
    m.addItem(sub("Frame", CameraLook.Edge.allCases.map { e in Choice(e.name, on: c.edge == e) { [self] in edit(id) { $0.edge = e } } }))
    m.addItem(sub("Soft Edges", [("Off", 0.0), ("Slight", 0.3), ("Medium", 0.6), ("Strong", 1.0)].map { n, v in Choice(n, on: near(c.soft, v)) { [self] in edit(id) { $0.soft = v } } }))
    m.addItem(sub("Fade Only", [("All Sides", 15), ("Left", 1), ("Right", 4), ("Top", 2), ("Bottom", 8), ("Left and Right", 5), ("Top and Bottom", 10)].map { n, v in Choice(n, on: c.sides == v, enabled: c.soft > 0 && c.shape != .circle) { [self] in edit(id) { $0.sides = v } } }))
    m.addItem(sub("Closer", [1.0, 1.25, 1.5, 2, 3].map { z in Choice(z == 1 ? "As the Camera Sees It" : "\(z.formatted()) ×", on: near(c.zoom, z)) { [self] in edit(id) { $0.zoom = z; if z == 1 { $0.panX = 0; $0.panY = 0 } } } }))
    m.addItem(sub("See-Through", [1.0, 0.85, 0.7, 0.5].map { o in Choice(o == 1 ? "Solid" : "\(Int(o * 100)) %", on: near(c.opacity, o)) { [self] in edit(id) { $0.opacity = o } } }))
    m.addItem(Choice("Mirror", on: c.mirror) { [self] in edit(id) { $0.mirror.toggle() } }); m.addItem(Choice("Shadow", on: c.shadow) { [self] in edit(id) { $0.shadow.toggle() } }); m.addItem(.separator())
    m.addItem(Choice("Bring to Front", enabled: looks.last?.id != id && !c.apart) { [self] in front(id) }); m.addItem(Choice("In Its Own Window", on: c.apart) { [self] in edit(id) { $0.apart.toggle(); $0.hidden = false } })
    m.addItem(Choice("Blur or Replace Background…") { Helper.shared.effects() }); m.addItem(.separator())
    m.addItem(Choice("Reset Look") { [self] in edit(id) { $0 = Layout.fresh($0) } }); m.addItem(Choice("Remove") { [self] in remove(id) }); return m }
  func layouts() -> NSMenuItem { sub("Layout", Layout.Split.allCases.map { s in let i = Choice(s.name, on: split == s, enabled: s != .sides || looks.filter { !$0.hidden && !$0.apart }.count > 1) { [self] in snap(s) }; i.image = Cameras.sketch(s); return i }) }
  /// A little drawing of a layout: the game filled, the cameras outlined.
  static func sketch(_ s: Layout.Split) -> NSImage {
    let i = NSImage(size: NSSize(width: 28, height: 18), flipped: true) { r in let b = r.insetBy(dx: 1, dy: 1), n = s == .sides ? 2 : 1, p = Layout.plan(s, cameras: n, share: s == .sides ? 0.5 : 0.36, in: b.insetBy(dx: -1.5, dy: -1.5).applying(CGAffineTransform(scaleX: 4, y: 4)))
      let small = CGAffineTransform(scaleX: 0.25, y: 0.25); NSColor.black.set(); NSBezierPath(roundedRect: s == .over ? b : p.game.applying(small), xRadius: 2, yRadius: 2).fill()
      let cells = s == .over ? [CGRect(x: b.maxX - 11, y: b.maxY - 8, width: 9, height: 6)] : p.cells.map { $0.applying(small) }
      for c in cells { let q = NSBezierPath(roundedRect: c.insetBy(dx: 0.75, dy: 0.75), xRadius: 1.5, yRadius: 1.5); if s == .over { NSGraphicsContext.current!.cgContext.setBlendMode(.clear); q.fill(); NSGraphicsContext.current!.cgContext.setBlendMode(.normal) }; q.lineWidth = 1.5; if s != .over { q.stroke() } }; return true }
    i.isTemplate = true; return i }
  func addMenu() -> NSMenu { let m = NSMenu(); m.autoenablesItems = false
    let busy = looks.first { $0.phone && !$0.hidden && shown }; func title(_ n: String, _ phone: Bool) -> String { phone && busy != nil ? "\(n), instead of \(busy!.name)" : n }
    for c in resting { m.addItem(Choice(title(c.name, true)) { [self] in edit(c.id) { $0.hidden = false } }) }
    if looks.count >= Layout.most { m.addItem(Choice("\(Layout.most) cameras is the most", enabled: false) {}) } else if free.isEmpty, !resting.isEmpty {} else if free.isEmpty { m.addItem(Choice("No other camera is connected", enabled: false) {}) } else { for d in free { m.addItem(Choice(title(d.name, d.isPhone)) { [self] in add(d) }) } }; return m }
  func menu() -> NSMenu {
    let m = NSMenu(); m.autoenablesItems = false; refresh(); let a = NSMenuItem(title: "Add Camera", action: nil, keyEquivalent: ""); a.submenu = addMenu(); m.addItem(a)
    if !looks.isEmpty { m.addItem(.separator()); for c in looks.reversed() { let i = NSMenuItem(title: c.name, action: nil, keyEquivalent: ""); i.submenu = menu(for: c.id); i.state = c.hidden ? .off : .on; m.addItem(i) }; m.addItem(.separator())
      m.addItem(layouts()); m.addItem(sub("Arrange Over the Game", Layout.Style.allCases.map { s in Choice(s.name) { [self] in arrange(s) } })); m.addItem(Choice("Show Cameras", on: shown, key: "c") { [self] in shown.toggle() }) }
    m.addItem(.separator()); m.addItem(Choice("Only for Viewers", on: viewersOnly) { [self] in viewersOnly.toggle() }) // also without a camera: a clean picture for the stream, and the way back
    return m }
}

/// Core Graphics ends the whole app when a corner is rounder than its rectangle allows, and a camera can be pulled very flat.
extension CGPath { static func soft(_ r: CGRect, _ c: CGFloat) -> CGPath { let k = max(0, min(c, r.width / 2 - 0.01, r.height / 2 - 0.01)); return r.width > 0 && r.height > 0 ? CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil) : CGPath(rect: r.standardized, transform: nil) } }
extension CGMutablePath { func addSoft(_ r: CGRect, _ c: CGFloat) { addPath(CGPath.soft(r, c)) } }

/// One camera on the screen: the picture in its shape, a frame, a shadow, and words when there is no picture.
final class Tile: NSView {
  let id: String; private let cameras: Cameras, clip = CALayer(), rim = CALayer(), fog = CALayer(), word = CATextLayer(), handles = CAShapeLayer(), hand = CALayer(); private weak var shownFeed: CALayer?
  var look: CameraLook, whole = false, cell = false; var active = false { didSet { if active != oldValue { arrange() } } }
  init(_ c: CameraLook, _ s: Cameras) { id = c.id; look = c; cameras = s; super.init(frame: .zero); wantsLayer = true; layer = CALayer(); layer!.masksToBounds = false
    clip.masksToBounds = true; clip.backgroundColor = NSColor(white: 0.10, alpha: 1).cgColor; clip.cornerCurve = .continuous; rim.cornerCurve = .continuous; word.alignmentMode = .center; word.isWrapped = true; word.foregroundColor = NSColor(white: 1, alpha: 0.75).cgColor
    handles.fillColor = NSColor.white.cgColor; handles.strokeColor = NSColor.black.withAlphaComponent(0.55).cgColor; handles.lineWidth = 1; hand.contents = Tile.palm; [clip, rim, handles, hand].forEach(layer!.addSublayer); clip.addSublayer(word) }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override func layout() { super.layout(); arrange() }
  override func viewDidChangeBackingProperties() { word.contentsScale = window?.backingScaleFactor ?? 2 }
  func arrange() {
    CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
    let b = bounds, side = min(b.width, b.height), round = whole ? 0 : cell ? min(18, side * look.corner) : look.shape == .circle ? side / 2 : side * look.corner; clip.frame = b; clip.cornerRadius = round; clip.opacity = Float(whole ? 1 : look.opacity)
    let feed = cameras.feeds[id]; if shownFeed !== feed?.layer { shownFeed?.removeFromSuperlayer(); shownFeed = feed?.layer; if let l = feed?.layer { clip.insertSublayer(l, at: 0) } }
    if let f = feed { let l = f.layer, s = Layout.cover(b.size, ratio: f.ratio, zoom: look.zoom); l.setAffineTransform(.identity); l.frame = CGRect(x: (b.width - s.width) / 2 * (1 + look.panX), y: (b.height - s.height) / 2 * (1 + look.panY), width: s.width, height: s.height); if look.mirror { l.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1)) }; l.isHidden = cameras.states[id] != .on }
    let s = cameras.states[id] ?? .starting; word.isHidden = s == .on; if s != .on { word.string = "\(look.name)\n\(s.word)"; word.fontSize = max(9, min(15, side * 0.09)); let h = word.fontSize * 3.2; word.frame = CGRect(x: 6, y: (b.height - h) / 2, width: max(0, b.width - 12), height: h) }
    let soft = whole ? 0 : look.soft, fade = side * 0.26 * soft; if fade > 1 { let all = look.shape == .circle && !cell, m = Tile.fog(round: round + fade * 0.4, fade: fade, circle: all, sides: all ? 15 : look.sides); fog.contents = m.0; fog.contentsCenter = m.1; fog.contentsScale = 1; fog.frame = b; clip.mask = fog; clip.cornerRadius = look.sides == 15 || all ? 0 : round } else { clip.mask = nil }
    rim.frame = b; rim.cornerRadius = round; rim.borderWidth = whole || fade > 1 || look.edge == .none ? 0 : max(1.5, side * 0.018); rim.borderColor = [.white: NSColor.white, .black: .black, .amber: NSColor(srgbRed: 1, green: 0.72, blue: 0.30, alpha: 1)][look.edge]?.cgColor
    layer!.shadowOpacity = look.shadow && !whole && !cell && fade <= 1 && look.width < 0.99 ? 0.45 : 0; layer!.shadowRadius = max(4, side * 0.05); layer!.shadowOffset = CGSize(width: 0, height: side * 0.02); layer!.shadowPath = CGPath.soft(b, round)
    handles.isHidden = !active || whole || cell || look.locked; let p = CGMutablePath(); for q in Tile.corners(b) { p.addEllipse(in: CGRect(x: q.1.x - 5, y: q.1.y - 5, width: 10, height: 10)) }; if look.shape != .circle { for q in Tile.edges(b) { let up = q.0 == .left || q.0 == .right, l = min(28, side * 0.3); p.addSoft(up ? CGRect(x: q.1.x - 3, y: q.1.y - l / 2, width: 6, height: l) : CGRect(x: q.1.x - l / 2, y: q.1.y - 3, width: l, height: 6), 3) } }; handles.path = p
    hand.isHidden = !active || whole || look.locked || side < 60 || !slides; hand.frame = Tile.handle(b) }
  /// Is there more of the camera's picture than its place shows?
  var slides: Bool { guard let f = cameras.feeds[id] else { return false }; let s = Layout.cover(bounds.size, ratio: f.ratio, zoom: look.zoom); return s.width - bounds.width > 2 || s.height - bounds.height > 2 }
  static func handle(_ b: CGRect) -> CGRect { CGRect(x: b.midX - 18, y: b.midY - 18, width: 36, height: 36) }
  static func edges(_ b: CGRect) -> [(Layout.Handle, CGPoint)] { [(.left, CGPoint(x: b.minX, y: b.midY)), (.right, CGPoint(x: b.maxX, y: b.midY)), (.top, CGPoint(x: b.midX, y: b.minY)), (.bottom, CGPoint(x: b.midX, y: b.maxY))] }
  private static let palm: CGImage? = { let i = NSImage(size: NSSize(width: 36, height: 36), flipped: false) { r in NSColor.black.withAlphaComponent(0.6).set(); NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill(); if let s = NSImage(systemSymbolName: "hand.draw", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 16, weight: .medium).applying(.init(paletteColors: [.white]))) { s.draw(in: NSRect(x: 18 - s.size.width / 2, y: 18 - s.size.height / 2, width: s.size.width, height: s.size.height)) }; return true }
    var r = NSRect(x: 0, y: 0, width: 72, height: 72); return i.cgImage(forProposedRect: &r, context: nil, hints: nil) }()
  private static var fogs: [String: (CGImage, CGRect)] = [:]
  /// A mask that fades towards the edges. Drawn once and stretched, so that it costs nothing while the camera runs.
  static func fog(round: Double, fade: Double, circle: Bool, sides: Int = 15) -> (CGImage, CGRect) {
    let r = circle ? 200 : (round + fade).rounded(.up), f = circle ? min(180, 200 * fade / max(1, round)) : fade, key = "\(Int(r)) \(Int(f)) \(circle) \(sides)"; if let m = fogs[key] { return m }
    let n = Int(2 * r + 3), c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!, b = CGRect(x: 0, y: 0, width: n, height: n); c.setBlendMode(.copy)
    for k in 0...48 { let x = Double(k) / 48, a = x * x * (3 - 2 * x), i = { () -> CGRect in let on = { (bit: Int) in sides & bit != 0 ? f * x : -2 * r }, l = on(1), t = on(2), e = on(4), o = on(8); return CGRect(x: l, y: o, width: b.width - l - e, height: b.height - t - o) }(); guard i.width > 1 else { break }; c.setFillColor(CGColor(gray: 1, alpha: a)); let q = min(i.width / 2, max(0, circle ? i.width / 2 : max(round - f * x, f * 0.35 * (1 - x) + 2))); c.addPath(CGPath(roundedRect: i, cornerWidth: q, cornerHeight: q, transform: nil)); c.fillPath() }
    let m = (c.makeImage()!, circle ? CGRect(x: 0, y: 0, width: 1, height: 1) : CGRect(x: 0.5, y: 0.5, width: 0.001, height: 0.001)); if fogs.count > 60 { fogs = [:] }; fogs[key] = m; return m }
  static func corners(_ b: CGRect) -> [(Layout.Handle, CGPoint)] { [(.topLeft, CGPoint(x: b.minX, y: b.minY)), (.topRight, CGPoint(x: b.maxX, y: b.minY)), (.bottomLeft, CGPoint(x: b.minX, y: b.maxY)), (.bottomRight, CGPoint(x: b.maxX, y: b.maxY))] }
}

/// The layer of cameras between the game and the controls. Clicks beside a camera go on to the game.
final class Stage: NSView {
  let cameras: Cameras; var ratio: () -> Double = { 16.0 / 9 }, moved: () -> Void = {}
  private var tiles: [String: Tile] = [:], windows: [String: Apart] = [:], guides = CAShapeLayer(), selected: String?, quiet: DispatchWorkItem?
  /// Tells the player which part of the window is the game's.
  var area: (CGRect) -> Void = { _ in }
  /// Puts a camera's own window on the screen. Tests keep them off it.
  static var open: (NSWindow) -> Void = { $0.orderFront(nil) }
  private let zone = CAShapeLayer(); private var plan = Layout.Plan(game: .zero, cells: [], bars: []), wish: Layout.Split?
  private enum Pull { case move, size(Layout.Handle), pan, bar }; private var pull: (Pull, CameraLook, NSPoint)?
  init(_ c: Cameras) { cameras = c; super.init(frame: .zero); wantsLayer = true; layer = CALayer(); guides.strokeColor = NSColor(srgbRed: 1, green: 0.72, blue: 0.30, alpha: 0.9).cgColor; guides.lineWidth = 1; guides.zPosition = 50; layer!.addSublayer(guides); zone.fillColor = NSColor(srgbRed: 1, green: 0.72, blue: 0.30, alpha: 0.28).cgColor; zone.strokeColor = NSColor(srgbRed: 1, green: 0.72, blue: 0.30, alpha: 0.95).cgColor; zone.lineWidth = 2; zone.zPosition = 49; layer!.addSublayer(zone); c.changed = { [weak self] in self?.refresh() }; setAccessibilityElement(false) }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func layout() { super.layout(); refresh() }
  private var picture: CGRect { Layout.picture(in: plan.cells.isEmpty ? bounds : plan.game, ratio: ratio()) }

  func refresh() {
    let live = cameras.shown ? cameras.looks.filter { !$0.hidden } : [], here = live.filter { !$0.apart && (cameras.states[$0.id] ?? .starting).showable }
    for (id, t) in tiles where !here.contains(where: { $0.id == id }) { t.removeFromSuperview(); tiles[id] = nil; if selected == id { selected = nil } }
    for (id, w) in windows where !live.contains(where: { $0.id == id && $0.apart }) { windows[id] = nil; w.leave() }
    plan = Layout.plan(cameras.split, cameras: here.count, share: cameras.share, in: bounds); let fixed = !plan.cells.isEmpty, order = fixed ? cameras.looks.filter { c in here.contains { $0.id == c.id } }.sorted { $0.id < $1.id }.map(\.id) : [] // a side keeps its order whichever camera is in front
    if bounds.width > 1, bounds.height > 1 { let g = plan.game; area(fixed ? CGRect(x: g.minX / bounds.width, y: g.minY / bounds.height, width: g.width / bounds.width, height: g.height / bounds.height) : CGRect(x: 0, y: 0, width: 1, height: 1)) }
    for (i, c) in here.enumerated() { let t = tiles[c.id] ?? { let t = Tile(c, cameras); t.setAccessibilityElement(true); t.setAccessibilityRole(.image); addSubview(t); tiles[c.id] = t; return t }(); t.look = c; t.cell = fixed; t.frame = fixed ? plan.cells[order.firstIndex(of: c.id) ?? 0] : Layout.frame(Layout.kept(c, ratio: ratio()), in: picture) /* a wider game leaves less height: moved in for now, its own place is not forgotten */; t.layer?.zPosition = CGFloat(i); t.active = selected == c.id; t.setAccessibilityLabel("Camera \(c.name)"); t.arrange() }
    for c in live where c.apart { if let w = windows[c.id] { w.tile.look = c; w.tile.arrange() } else { let w = Apart(c, cameras); windows[c.id] = w; Stage.open(w) } }
  }
  private func tile(at p: NSPoint) -> (Tile, Pull)? {
    for c in cameras.looks.reversed() { guard let t = tiles[c.id] else { continue }
      if !c.locked, plan.cells.isEmpty, let k = Tile.corners(t.frame).first(where: { hypot($0.1.x - p.x, $0.1.y - p.y) < 13 }) { return (t, .size(k.0)) }
      if !c.locked, !t.cell, c.shape != .circle, let k = Tile.edges(t.frame).first(where: { let up = $0.0 == .left || $0.0 == .right; return abs(up ? $0.1.x - p.x : $0.1.y - p.y) < 7 && abs(up ? $0.1.y - p.y : $0.1.x - p.x) < (up ? t.frame.height : t.frame.width) / 2 - 12 }) { return (t, .size(k.0)) }
      if !c.locked, t.active, t.slides, Tile.handle(t.frame).contains(p) { return (t, .pan) }
      if t.frame.contains(p), t.cell || c.shape != .circle || hypot(p.x - t.frame.midX, p.y - t.frame.midY) <= t.frame.width / 2 { return (t, .move) } }
    return nil }
  /// A locked camera lets a plain click through to the game, but its menu still opens.
  private func bar(at p: NSPoint) -> Bool { plan.bars.contains { $0.insetBy(dx: cameras.split.level ? 0 : -5, dy: cameras.split.level ? -5 : 0).contains(p) } }
  override func hitTest(_ p: NSPoint) -> NSView? { if bar(at: convert(p, from: superview)) { return self }; guard let (t, _) = tile(at: convert(p, from: superview)) else { return nil }; let e = NSApp.currentEvent; if t.look.locked, e?.type != .rightMouseDown, e?.modifierFlags.contains(.control) != true { return nil }; return self }
  override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
  private func select(_ id: String?) { selected = id; for (k, t) in tiles { t.active = k == id }; quiet?.cancel(); guard id != nil else { return } // the marks leave by themselves: a stream shows this window
    let w = DispatchWorkItem { [weak self] in guard let self, self.pull == nil else { return }; self.select(nil) }; quiet = w; DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w) }
  /// The mouse moved somewhere over the game.
  func hover(_ inWindow: NSPoint) { guard pull == nil, !tiles.isEmpty else { return }; if bar(at: convert(inWindow, from: nil)) { (cameras.split.level ? NSCursor.resizeUpDown : .resizeLeftRight).set(); return }; let h = tile(at: convert(inWindow, from: nil)); if let (t, k) = h, !t.look.locked { select(t.id); switch k { case .size(let c): (c == .left || c == .right ? NSCursor.resizeLeftRight : c == .top || c == .bottom ? .resizeUpDown : c == .topLeft || c == .bottomRight ? Stage.nwse : Stage.nesw).set(); default: NSCursor.openHand.set() } } else if selected != nil { select(nil); NSCursor.arrow.set() } }
  private static let nwse = arrow("arrow.up.left.and.arrow.down.right"), nesw = arrow("arrow.up.right.and.arrow.down.left")
  private static func arrow(_ n: String) -> NSCursor { NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 13, weight: .bold).applying(.init(paletteColors: [.white]))).map { i in let s = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { r in let g = NSShadow(); g.shadowColor = .black; g.shadowBlurRadius = 2; g.set(); i.draw(in: r.insetBy(dx: 3, dy: 3)); return true }; return NSCursor(image: s, hotSpot: NSPoint(x: 10, y: 10)) } ?? .crosshair }

  override func mouseDown(with e: NSEvent) { if e.modifierFlags.contains(.control) { rightMouseDown(with: e); return }
    let p = convert(e.locationInWindow, from: nil); if bar(at: p) { pull = (.bar, CameraLook(id: "", name: ""), p); return }; guard let (t, k) = tile(at: p), let c = cameras.look(t.id) else { return }; if opened(e, t.id) { return }; window?.makeFirstResponder(self); select(t.id); var how = k; if case .move = k, e.modifierFlags.contains(.option) { how = .pan }; pull = (how, c, p); if case .move = how { NSCursor.closedHand.set() } }
  override func mouseDragged(with e: NSEvent) {
    guard let (how, c, from) = pull else { return }; let p = convert(e.locationInWindow, from: nil), pic = picture
    switch how {
    case .bar: cameras.divide(Layout.share(cameras.split, at: p, in: bounds), done: false)
    case .move where !plan.cells.isEmpty && c.locked: return
    case .move where !plan.cells.isEmpty: // pulled out of its place: it follows the mouse over the game again
      // Inside its place the mouse slides the picture; taken well outside, the camera comes loose.
      if let f = tiles[c.id]?.frame, f.insetBy(dx: -36, dy: -36).contains(p) { slide(c, from, p); return }; cameras.snap(.over); let pic = picture; var n = c; n.x = (p.x - pic.minX) / pic.width; n.y = (p.y - pic.minY) / pic.height; n = Layout.kept(n, ratio: ratio()); cameras.set(n, done: false); pull = (.move, n, p)
    case .move: wish = Layout.edge(p, in: bounds); mark(wish); let (n, g) = Layout.moved(c, by: CGSize(width: p.x - from.x, height: p.y - from.y), in: pic, others: cameras.looks, reach: e.modifierFlags.contains(.command) ? 0 : 9); cameras.set(n, done: false); draw(g, pic)
    case .size(let k): cameras.set(Layout.resized(c, k, to: p, in: pic), done: false)
    case .pan: slide(c, from, p) } }
  private func slide(_ c: CameraLook, _ from: NSPoint, _ p: NSPoint) { guard let f = tiles[c.id]?.frame.size else { return }; var n = c; let s = Layout.cover(f, ratio: cameras.feeds[c.id]?.ratio ?? 16.0 / 9, zoom: c.zoom); if s.width - f.width > 1 { n.panX -= 2 * (p.x - from.x) / (s.width - f.width) }; if s.height - f.height > 1 { n.panY -= 2 * (p.y - from.y) / (s.height - f.height) }; cameras.set(Layout.kept(n, ratio: ratio()), done: false) }
  override func mouseUp(with e: NSEvent) { guard let (how, held, _) = pull else { return }; let id = held.id; pull = nil; mark(nil); if case .bar = how { cameras.divide(cameras.share, done: true); return }; if let w = wish { wish = nil; cameras.set(held); draw([], picture); cameras.snap(w); return }; draw([], picture); if let c = cameras.look(id) { cameras.set(c) }; select(id); NSCursor.openHand.set() }
  override func rightMouseDown(with e: NSEvent) { guard let (t, _) = tile(at: convert(e.locationInWindow, from: nil)) else { return }; NSMenu.popUpContextMenu(cameras.menu(for: t.id), with: e, for: self) }
  private func grow(_ e: NSEvent, _ f: Double) { guard let (t, _) = tile(at: convert(e.locationInWindow, from: nil)), let c = cameras.look(t.id), !c.locked else { return }; select(c.id)
    if e.modifierFlags.contains(.option) { cameras.edit(c.id) { $0.zoom *= f } } else if !plan.cells.isEmpty { return } else { cameras.set(Layout.scaled(c, by: f, ratio: ratio())) } }
  override func scrollWheel(with e: NSEvent) { let d = e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.004 : 0.04); if abs(d) > 0.0005, e.momentumPhase == [] { grow(e, 1 + min(0.2, max(-0.2, d))) } }
  /// A double click opens the sliders.
  private func opened(_ e: NSEvent, _ id: String) -> Bool { guard e.clickCount == 2 else { return false }; pull = nil; cameras.adjust(id); return true }
  override func magnify(with e: NSEvent) { grow(e, 1 + e.magnification) }
  override func keyDown(with e: NSEvent) {
    guard let id = selected, let c = cameras.look(id), !c.locked else { super.keyDown(with: e); return }; let s = e.modifierFlags.contains(.shift) ? 10.0 : 1.0
    let d: CGSize; switch e.keyCode { case 123: d = CGSize(width: -s, height: 0); case 124: d = CGSize(width: s, height: 0); case 125: d = CGSize(width: 0, height: s); case 126: d = CGSize(width: 0, height: -s); case 53: select(nil); return; default: super.keyDown(with: e); return }
    cameras.set(Layout.moved(c, by: d, in: picture, reach: 0).0); select(id) }
  /// Lights up the place the camera would snap to.
  private func mark(_ s: Layout.Split?) { CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }; let n = max(1, tiles.count); zone.path = s.map { s in let p = CGMutablePath(); for c in Layout.plan(s, cameras: n, share: cameras.share, in: bounds).cells { p.addSoft(c, 12) }; return p } }
  var placed: Layout.Plan { plan }
  private func draw(_ g: [Layout.Guide], _ p: CGRect) { CATransaction.begin(); CATransaction.setDisableActions(true); let l = CGMutablePath(); for x in g { if x.upright { let v = p.minX + x.at * p.width; l.move(to: CGPoint(x: v, y: p.minY)); l.addLine(to: CGPoint(x: v, y: p.maxY)) } else { let v = p.minY + x.at * p.height; l.move(to: CGPoint(x: p.minX, y: v)); l.addLine(to: CGPoint(x: p.maxX, y: v)) } }; guides.path = l; CATransaction.commit() }
  /// For tests: where a camera is on the screen now.
  func place(_ id: String) -> CGRect? { tiles[id]?.frame }
  var chosen: String? { selected }
  var resting: Bool { pull == nil && wish == nil && zone.path == nil && guides.path?.isEmpty != false }
  func own(_ id: String) -> NSWindow? { windows[id] }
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
