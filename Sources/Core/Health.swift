import Foundation

#if os(macOS)
let thisDevice = "Mac", deviceSymbol = "macbook"
#else
let thisDevice = "iPad", deviceSymbol = "ipad.landscape"
#endif

/// Where the app is, and what it has to say. The window and the menu bar use the same words.
enum GamePhase: Equatable { case waiting, ask(Card), permission, blocked, starting, busy, playing, noPicture, gone
  var title: String { switch self {
    case .waiting: "Connect your capture card"; case .gone: "Card unplugged"; case .starting: "Starting"; case .busy: "Another app is using your card"; case .permission: "Click Allow"; case .noPicture: "No picture from the card"
    case .blocked: "Allow access to see your game"; case .ask: "Is this your capture card?"; case .playing: "" } }
  func text(card: String?) -> String { switch self {
    case .waiting: "Your game appears here by itself. There is nothing to set up."
    case .gone: "Plug it back in and the game carries on."
    case .busy: "Close OBS or any other app that shows it. Your game then appears by itself."
    case .starting: "Opening \(card ?? "your card")…"
    case .permission: "Capture cards count as a camera and a microphone, so the system asks for each, once. Your own camera stays off unless you add it, and your microphone is never used."
    case .noPicture: "Check that the console is on, with its HDMI cable in the card’s input."
    case .blocked: "Capture cards count as cameras. Turn on CaptureCade under Camera and under Microphone."
    case .ask(let c): "“\(c.name)” is connected, but it does not say what it is."
    case .playing: "" } }
}
enum GameHint: Equatable { case slowPort, slowCable, black, heat, silent, noSound
  var icon: String { switch self { case .slowPort, .slowCable: "cable.connector"; case .black: "eye.slash"; case .heat: "thermometer.medium"; case .silent, .noSound: "speaker.slash" } }
  var title: String { switch self { case .slowPort, .slowCable: "This connection limits your card"; case .black: "The card sends a black picture"; case .heat: "This \(thisDevice) is hot"; case .silent: "Sound is blocked"; case .noSound: "No sound is coming from the card" } }
  var text: String { switch self {
    case .slowPort: "It is on a slow USB 2 link, which rules out 1080p at 60. Plug the card straight into the \(thisDevice)."
    case .slowCable: "The card is plugged straight in but runs at USB 2 speed, which rules out 1080p at 60. Use a USB 3 cable or adapter, such as the one that came with it."
    case .black: "Check that the console is awake and its HDMI cable is in the card’s input. If it is, copy protection may be on: on PlayStation 5, turn off Enable HDCP in Settings, System, HDMI."
    case .heat: "Extra picture work is paused until it cools down. The game keeps running."
    case .noSound: "The picture arrives, but its sound is frozen. Unplug every cable from the card, its power too if it has one, wait ten seconds and plug them back in. Sound starts by itself. If not, check that the console plays its sound over HDMI."
    case .silent: "Turn on CaptureCade under Microphone in System Settings, then open the app again. That is how the card’s sound gets in." } }
}

/// One second of play, as numbers.
struct Vitals: Equatable { var shown = 0, new = 0, dropped = 0, uneven = 0.0, delay = 0.0, sound = 0.0, eased = false }

/// Trouble has to last before it is called trouble, and to be over before the all-clear. One bad second is not worth a glance.
struct Steadiness {
  /// Whose fault a bad second is. A game that keeps its 30 or 60 and still looks uneven is ours; one that sends 27 is slow itself.
  enum Second { case fine, ours, game }
  private var past: [Second] = []; private(set) var rough = false, gameSlow = false
  static func judge(_ v: Vitals) -> Second {
    if v.dropped > 2 { return .ours }; guard v.new > 10, v.uneven > 0.08 else { return .fine }
    return abs(v.new - 30) <= 1 || abs(v.new - 60) <= 2 ? (v.uneven > 0.15 ? .ours : .fine) : .game }
  mutating func add(_ v: Vitals) {
    past.append(Steadiness.judge(v)); if past.count > 8 { past.removeFirst() }
    func lasting(_ was: Bool, _ k: Second) -> Bool { past.filter { $0 == k }.count >= 4 || (was && past.suffix(5).contains(k)) }
    rough = lasting(rough, .ours); gameSlow = lasting(gameSlow, .game) }
  mutating func reset() { past = []; rough = false; gameSlow = false }
}

/// The light in the menu bar and the words that go with it.
struct Health: Equatable {
  /// Each has its own shape as well as its colour, for people who cannot tell the colours apart.
  enum Light { case off, working, good, notice, problem }
  enum Action { case settings, reconnect, useCard }
  var light = Light.off, title = "", text = "", action: Action?
  /// Good to know, but nothing is wrong.
  var note = "", noteIcon = "headphones"
  /// The pictures themselves are fine, whatever else may not be.
  var smooth = true

  static func of(_ phase: GamePhase, hint: GameHint?, card: String?, now v: Vitals, rough: Bool, gameSlow: Bool = false) -> Health {
    switch phase {
    case .waiting, .gone: return Health(light: .off, title: phase.title, text: phase == .gone ? phase.text(card: card) : "Your game appears by itself once it is plugged in.")
    case .starting, .permission: return Health(light: .working, title: phase.title, text: phase.text(card: card))
    case .ask: return Health(light: .notice, title: phase.title, text: phase.text(card: card), action: .useCard)
    case .busy: return Health(light: .problem, title: phase.title, text: phase.text(card: card))
    case .blocked: return Health(light: .problem, title: phase.title, text: phase.text(card: card), action: .settings)
    case .noPicture: return Health(light: .problem, title: phase.title, text: phase.text(card: card), action: .reconnect)
    case .playing: break }
    if let h = hint { switch h {
      case .black, .noSound: return Health(light: .problem, title: h.title, text: h.text) // reconnecting from here cures neither
      case .silent: return Health(light: .problem, title: h.title, text: h.text, action: .settings)
      case .slowPort, .slowCable, .heat: return Health(light: .notice, title: h.title, text: h.text) } }
    if rough { return Health(light: .notice, title: "Not quite smooth", text: "Some pictures come late. Close apps that work hard. If it stays, reconnect the card.", action: .reconnect, smooth: false) }
    if v.eased { return Health(light: .notice, title: "Taking it easier", text: "This \(thisDevice) is busy or warm, so extra picture work is reduced. The game keeps running.") }
    var h = Health(light: .good, title: v.new < 3 ? "Ready, the picture is still" : "Playing smoothly")
    if gameSlow { h.title = "Playing"; h.note = "The game itself is slower right now. That comes from the console, not from this \(thisDevice)."; h.noteIcon = "gamecontroller" }
    else if v.sound - v.delay > 90 { h.note = "Wireless headphones run about \(Int(((v.sound - v.delay) / 10).rounded()) * 10) ms behind. Wired ones and the speakers stay in time." }
    return h
  }
}
