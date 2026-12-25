import AVFoundation
import Combine
import SwiftUI

/// Runs the whole thing so that the person does not have to: finds the card, picks the mode, recovers from trouble.
final class Model: ObservableObject {
  typealias Phase = GamePhase
  @Published private(set) var phase = Phase.waiting { didSet { if phase != oldValue { if phase == .playing { pulse.fresh() }; tell() } } }
  @Published private(set) var card: Card?
  @Published private(set) var mode: Mode?
  @Published private(set) var choices: [Mode] = []
  @Published private(set) var cards: [Card] = []
  @Published private(set) var hint: Hint? { didSet { if hint != oldValue { tell() } } }
  /// For the menu bar. Apart from this object, so that a number a second never redraws anything over the game.
  let pulse = Pulse()
  var onLook: () -> Void = {}
  /// Tests only: a line in the log every second.
  var chatty = false
  @Published var volume = 1.0 { didSet { let v = Float(volume); sound.change { $0.volume = v }; keep("volume", volume) } }
  @Published var muted = false { didSet { let m = muted; sound.change { $0.muted = m } } }
  @Published var fill = Fill.sixty { didSet { player.settings.rate = fill.rate; keep("fill", fill.rawValue) } }
  /// Off: played at constant speed from a small reserve. On: every picture as soon as it can be there, stutters included.
  @Published var lowDelay = false { didSet { pace(); keep("quick", lowDelay) } }
  @Published var metalFX = false { didSet { player.settings.metalFX = metalFX; keep("metalFX", metalFX) } }
  @Published var swapSides = false { didSet { let w = swapSides; sound.change { $0.swapSides = w }; keep("swapSides", swapSides) } }
  @Published var colours = Engine.Colours.automatic { didSet { player.settings.colours = colours; keep("colours", colours.rawValue) } }
  @Published private(set) var details = ""
  @Published var showDetails = false

  enum Fill: Int, CaseIterable, Identifiable { case off, sixty, most; var id: Int { rawValue }; var rate: Double { [0, 60, 240][rawValue] } }
  typealias Hint = GameHint

  let player: Player, sound = Sound(), source: CardSource
  private let store: UserDefaults?, simulated: Bool
  private var order: [Mode] = [], attempt = 0, run = 0, firstFrame = false, trouble = 0, activity: NSObjectProtocol?, timer: Timer?, dark = 0, sawPicture = false, retry: DispatchWorkItem?
  private(set) var history: [Player.Report] = []
  /// Tests keep every second; a person playing for hours must not.
  var measuring = false

  init(player: Player, source: CardSource, store: UserDefaults?) {
    self.player = player; self.source = source; self.store = store; simulated = !(source is Capture) // only real cards may make the system ask for permission
    if let s = store {
      s.register(defaults: ["volume": 1.0, "fill": 1, "quick": false]); volume = s.double(forKey: "volume"); fill = Fill(rawValue: s.integer(forKey: "fill")) ?? .sixty; lowDelay = s.bool(forKey: "quick")
      swapSides = s.bool(forKey: "swapSides"); metalFX = s.bool(forKey: "metalFX"); colours = .init(rawValue: s.integer(forKey: "colours")) ?? .automatic
    }
    let v = Float(volume), w = swapSides; sound.change { $0.volume = v; $0.swapSides = w }
    player.settings = Player.Settings(rate: fill.rate, metalFX: metalFX, colours: colours); pace()
    source.onFrame = { [player] b, t, r in player.submit(b, at: t, run: r) }
    player.onFirst = { [weak self] r in self?.arrived(r) }
    source.onCards = { [weak self] in self?.look() }
    source.onTrouble = { [weak self] m in self?.recover(m) }
    source.onSound = { [sound] l, d, n in sound.feed(l, d, frames: n) }
    let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.second() }; RunLoop.main.add(t, forMode: .common); timer = t // also while a menu is open
    NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.heat() }
    NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.heat() }
    heat()
  }
  /// The most pictures the current screen can show each second.
  var screenRate = 60 { didSet { pace() } }
  private func pace() { var s = player.settings; s.prompt = lowDelay && screenRate >= 100; s.steady = !lowDelay; player.settings = s }
  private func keep(_ k: String, _ v: Any) { store?.set(v, forKey: k) }
  private func heat() {
    let t = ProcessInfo.processInfo.thermalState, low = ProcessInfo.processInfo.isLowPowerModeEnabled
    player.limit(t == .critical ? .plain : t == .serious ? .lightScaling : low ? .lightMotion : .full)
    if t == .critical { hint = .heat } else if hint == .heat { hint = nil }
  }

  // MARK: Finding and opening

  /// Devices the person laid over the game as a camera. They are never opened as the game.
  var reserved: Set<String> = [] { didSet { if reserved != oldValue, looked { look() } } }
  private var looked = false
  /// Called at launch and whenever something is plugged in or out.
  func look() {
    looked = true; onLook()
    cards = source.cards().filter { $0.kind != .never && !reserved.contains($0.id) }
    if let c = card, cards.contains(c) { if phase == .gone { open(c) } else { source.findSound() }; return }
    if card != nil { Log.write("card unplugged"); close(); phase = .gone }
    let remembered = store?.string(forKey: "card"), sure = cards.filter { $0.kind == .card }
    if let c = cards.first(where: { $0.id == remembered }) ?? sure.first { open(c) }
    else if let c = cards.first { phase = .ask(c) }
    else if phase != .gone { phase = .waiting }
  }
  func open(_ c: Card, _ forced: Mode? = nil) {
    if !simulated {
      func state(_ t: AVMediaType) -> Access { switch AVCaptureDevice.authorizationStatus(for: t) { case .authorized: .yes; case .notDetermined: .open; default: .no } }
      let step = Access.next(camera: state(.video), microphone: state(.audio))
      switch step {
      case .go: break
      case .blocked: phase = .blocked; return
      case .askCamera, .askMicrophone:
        guard phase != .permission || asking != step else { return } // already on the screen
        phase = .permission; asking = step; AVCaptureDevice.requestAccess(for: step == .askCamera ? .video : .audio) { _ in DispatchQueue.main.async { self.asking = nil; self.open(c, forced) } }; return
      }
    }
    let all = source.modes(c), saved = store?.string(forKey: "mode \(c.name)"); choices = Mode.choices(all); order = Mode.ranked(all)
    if let want = forced ?? choices.first(where: { $0.label == saved }), let i = order.firstIndex(where: { $0.label == want.label }) { order.insert(order.remove(at: i), at: 0) }
    guard !order.isEmpty else { phase = .noPicture; return }
    if c.kind == .unsure || cards.count > 1 { keep("card", c.id) }
    card = c; attempt = 0; sound.change { $0.mislabelled = c.soundIsMislabelledStereo }
    Log.write("card \(c.name) [\(String(format: "%04x:%04x", c.vendor, c.product))] link: \(source.link(c)); offers \(choices.map(\.label).joined(separator: ", "))")
    begin()
  }
  /// nil means automatic.
  func choose(_ m: Mode?) { guard let c = card else { return }; store?.set(m?.label, forKey: "mode \(c.name)"); open(c, m) }
  var isAutomatic: Bool { card.flatMap { store?.string(forKey: "mode \($0.name)") } == nil }

  private func begin() {
    guard let c = card else { return }; run += 1; let me = run, m = order[min(attempt, order.count - 1)]
    retry?.cancel(); firstFrame = false; sawPicture = false; dark = 0; quiet = 0; if hint != .heat { hint = nil }; mode = m; if phase != .busy { phase = .starting }; sound.stop() // "in use" stays on the screen while trying again
    source.start(c, m, run: me) { [weak self] e in DispatchQueue.main.async { guard let self, self.run == me else { return }; if let e { self.recover(e) } } }
    // Some cards list modes they cannot deliver. No picture in four seconds: try the next size.
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
      guard let self, self.run == me, !self.firstFrame, self.phase == .starting || self.phase == .busy else { return }
      if let next = self.order.indices.first(where: { $0 > self.attempt && self.order[$0].label != m.label }), self.attempt < 12, next < self.order.count, Set(self.order[0...next].map(\.label)).count <= 4 { Log.write("no picture at \(m.label), trying \(self.order[next].label)"); self.attempt = next; self.begin() }
      else { Log.write("no picture in any mode"); self.phase = .noPicture; self.attempt = 0 }
    }
  }
  private func arrived(_ r: Int) {
    guard r == run else { return }; firstFrame = true; phase = .playing; trouble = 0
    if activity == nil { activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled, .latencyCritical], reason: "Showing a game") }
    if !simulated, AVCaptureDevice.authorizationStatus(for: .audio) == .denied { hint = .silent }
    else if let c = card, source.link(c) != .fast, !choices.contains(where: { $0.height >= 1080 && $0.rate > 55 }) { hint = source.link(c) == .slowHub ? .slowPort : .slowCable }
  }
  /// What a source answers when another app holds the card.
  static let inUse = "Another app is using the card"
  private func recover(_ why: String) {
    guard card != nil else { return }; if trouble < 5 || trouble % 60 == 0 { Log.write("trouble: \(why)") }; trouble += 1; run += 1; source.stop(); let busy = why == Self.inUse; phase = busy ? .busy : .starting
    let w = DispatchWorkItem { [weak self] in guard let self, let c = self.card, self.source.cards().contains(c) else { return }; self.begin() }; retry = w
    DispatchQueue.main.asyncAfter(deadline: .now() + (busy ? 1 : min(8, 0.5 * pow(2, Double(min(trouble, 9) - 1)))), execute: w)
  }
  private func close() { run += 1; retry?.cancel(); source.stop(); sound.stop(); card = nil; mode = nil; hint = nil; if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil } }
  func quit() { close() }
  /// Tests only: takes on a state without a card, to look at what is shown for it.
  func pose(_ p: Phase, hint h: Hint? = nil, card c: Card? = nil, mode m: Mode? = nil, seconds: [Vitals] = []) { timer?.invalidate(); card = c; mode = m; phase = p; hint = h; pulse.fresh(); seconds.forEach { tell($0) }; tell() }
  private func tell(_ v: Vitals? = nil) { pulse.take(phase, hint: hint, card: card?.name, v) }
  /// Closes the card and opens it again, or looks for one.
  func reconnect() { if let c = card { Log.write("reconnect asked for"); trouble = 0; open(c) } else { look() } }
  func dismissHint() { if hint == .noSound { quiet = -.max }; if hint == .black { dark = -.max }; hint = nil }

  // MARK: Once a second

  private func second() {
    let r = player.take(); if measuring { history.append(r) }
    guard phase == .playing || phase == .noPicture else { return }
    if r.frames == 0, phase == .playing { stillness += 1; if stillness == 3 { recover("no frames for three seconds") } } else { stillness = 0; if r.frames > 0, phase == .noPicture { phase = .playing } }
    // Copy protection shows up as a perfectly black, silent picture.
    let sig = player.signal, snd = sound.state, ear = sound.listen()
    // Later it means the console went off or to sleep; a loading screen is black too, so then wait longer.
    if sig.brightest > 26 || ear.moving >= 5 { sawPicture = true; dark = 0; if hint == .black { hint = nil } }
    else if r.frames > 0, dark >= 0 { dark += 1; if dark >= (sawPicture ? 10 : 5), hint != .heat, hint != .silent { hint = .black } }
    // Even a quiet game is never perfectly still for long: then the console sends its sound somewhere else.
    if ear.moving >= 5 { quiet = min(quiet, 0); if hint == .noSound { hint = nil } }
    else if ear.pieces > 0, sig.brightest > 26, r.new >= 10, quiet >= 0 { quiet += 1; if quiet >= (snd.heard ? 20 : 10), hint == nil { hint = .noSound } } // a still menu may be silent
    let mid = { (v: [Double]) in v.isEmpty ? 0 : v.sorted()[v.count / 2] }, d = mid(r.delay)
    if d > 0 { sound.follow(pictureDelay: d) }
    tell(Vitals(shown: r.shown.count, new: r.new, dropped: r.dropped, uneven: r.uneven, delay: d, sound: snd.format.isEmpty ? 0 : snd.core.delayMs + snd.outputMs, eased: player.level > .full))
    // A short hiccup would fall between two notes: write it down when it happens, at most once in five seconds.
    if !simulated, logged >= 40, let m = mode, r.uneven > 0.25 || r.dropped > 0 || Double(r.frames) < m.rate * 0.9 || snd.core.gaps > gapsNoted, Date().timeIntervalSince(hiccup) > 5 {
      hiccup = Date(); Log.write("hiccup: \(r.frames) in · \(r.new) new · \(r.shown.count) shown · \(r.dropped) dropped · uneven \(Int(r.uneven * 100))% · picture \(Int(d)) ms · graphics \(Int(r.gpu * 100))% \(player.level) · sound gaps \(snd.core.gaps) · heat \(ProcessInfo.processInfo.thermalState.rawValue)") }
    gapsNoted = snd.core.gaps
    let note = !simulated && (logged < 40 || chatty || logged % 30 == 0); if !simulated { logged += 1 } // every second at first, then twice a minute
    if showDetails || note {
      let s = snd.core, out = snd.outputMs
      details = String(format: "%d in · %d new · %d shown · %d filled in · %d dropped\npicture %.0f ms · sound %.0f ms · %@\ngraphics %.0f%% · %@ %@", r.frames, r.new, r.shown.count, r.made, r.dropped, d, s.delayMs + out, snd.format.isEmpty ? "no sound" : snd.format, r.gpu * 100, sig.code, player.level == .full ? "full quality" : "\(player.level)")
      if note { Log.write(details.replacingOccurrences(of: "\n", with: " · ") + " · uneven \(Int((r.uneven * 100).rounded()))% · gaps \(s.gaps) · jumps \(s.skips) · sound swing \(ear.swing), moving in \(ear.moving) of \(ear.pieces) pieces · brightest \(sig.brightest) · range \(sig.fullRange ? "full" : "tv")") }
    }
  }
  private var asking: Access.Step?, stillness = 0, hiccup = Date.distantPast, gapsNoted: UInt64 = 0, logged = 0, quiet = 0
}

/// What the menu bar shows. Changes once a second at most.
final class Pulse: ObservableObject {
  @Published private(set) var health = Health()
  @Published private(set) var now = Vitals()
  /// Pictures shown in each of the last sixty seconds, newest last.
  @Published private(set) var past: [Int] = []
  /// Calm to read: the middle of the last three seconds.
  var rate: Int? { now.new < 3 || past.isEmpty ? nil : past.suffix(3).sorted()[past.suffix(3).count / 2] }
  private var steady = Steadiness(), warm = 0
  func fresh() { steady.reset(); past = []; now = Vitals(); warm = 0 }
  func take(_ p: GamePhase, hint: GameHint?, card: String?, _ v: Vitals?) {
    if let v { now = v; warm += 1; if warm > 1 { past.append(v.shown) }; if past.count > 60 { past.removeFirst() }; // the first second is only part of one
      if warm > 4 { steady.add(v) } } // the first seconds of a start are always rough
    let h = Health.of(p, hint: hint, card: card, now: now, rough: steady.rough, gameSlow: steady.gameSlow); if h != health { health = h }
  }
}
