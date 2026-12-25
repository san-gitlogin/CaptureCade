import SwiftUI

#if os(macOS)
let thisDevice = "Mac", deviceSymbol = "macbook"
#else
let thisDevice = "iPad", deviceSymbol = "ipad.landscape"
#endif

/// Everything that is ever drawn over the game. While you play, that is nothing at all.
struct Overlay: View {
  @ObservedObject var model: Model
  var controls: Bool, screenRate: Int, fullScreen: () -> Void, openSettings: () -> Void
  var body: some View {
    ZStack {
      if model.phase != .playing { Status(model: model, openSettings: openSettings).transition(.opacity) }
      VStack(spacing: 0) {
        if let h = model.hint, model.phase == .playing { HintView(hint: h, close: model.dismissHint).touchable("hint").padding(.top, 40).transition(.move(edge: .top).combined(with: .opacity)) }
        if model.showDetails, model.phase == .playing { HStack { Text(model.details).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white).padding(10).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 8)); Spacer() }.padding(.leading, 16).padding(.top, model.hint == nil ? 40 : 10) }
        Spacer()
        if controls, model.phase == .playing { Controls(model: model, screenRate: screenRate, fullScreen: fullScreen).touchable("controls").padding(.horizontal, 16).padding(.bottom, 20).transition(.opacity) }
      }
    }
    .animation(.easeOut(duration: 0.18), value: controls).animation(.easeOut(duration: 0.25), value: model.phase).animation(.easeOut(duration: 0.25), value: model.hint)
    .environment(\.colorScheme, .dark)
  }
}

// MARK: Before the game appears

private struct Status: View {
  @ObservedObject var model: Model; var openSettings: () -> Void
  var body: some View {
    VStack(spacing: 34) {
      Chain(broken: broken).frame(maxWidth: 470)
      VStack(spacing: 8) {
        Text(title).font(.system(size: 24, weight: .semibold)).multilineTextAlignment(.center)
        Text(text).font(.system(size: 14)).foregroundStyle(.white.opacity(0.62)).multilineTextAlignment(.center).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
      }.frame(maxWidth: 430)
      Group {
        switch model.phase {
        case .blocked: Button("Open System Settings", action: openSettings)
        case .ask(let c): Button("Use “\(c.name)”") { model.open(c) }
        default: EmptyView()
        }
      }.buttonStyle(Primary())
    }
    .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.045)).foregroundStyle(.white)
    .accessibilityElement(children: .contain)
  }
  private var broken: Chain.Link { switch model.phase { case .noPicture: .hdmi; case .starting, .busy: .none; case .blocked, .waiting, .gone, .ask: .usb; case .playing, .permission: .none } }
  private var title: String { switch model.phase {
    case .waiting: "Connect your capture card"; case .gone: "Card unplugged"; case .starting: "Starting"; case .busy: "Another app is using your card"; case .permission: "Click Allow"; case .noPicture: "No picture from the card"
    case .blocked: "Allow access to see your game"; case .ask: "Is this your capture card?"; case .playing: "" } }
  private var text: String { switch model.phase {
    case .waiting: "Your game appears here by itself. There is nothing to set up."
    case .gone: "Plug it back in and the game carries on."
    case .busy: "Close OBS or any other app that shows it. Your game then appears here by itself."
    case .starting: "Opening \(model.card?.name ?? "your card")…"
    case .permission: "Capture cards count as a camera and a microphone, so the system asks for each, once. Your own camera and microphone are never used."
    case .noPicture: "Check that the console is on, with its HDMI cable in the card’s input."
    case .blocked: "Capture cards count as cameras. Turn on CaptureCade under Camera and under Microphone."
    case .ask(let c): "“\(c.name)” is connected, but it does not say what it is."; case .playing: "" } }
}

/// Console, card, computer: shows which cable to look at.
private struct Chain: View {
  enum Link { case none, hdmi, usb }
  var broken: Link
  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      Node(name: "Console") { Image(systemName: "gamecontroller").font(.system(size: 34, weight: .light)) }
      Cable(name: "HDMI", ok: broken != .hdmi)
      Node(name: "Capture card", dim: broken == .usb) {
        RoundedRectangle(cornerRadius: 7).strokeBorder(style: StrokeStyle(lineWidth: 1.6, dash: broken == .usb ? [4, 3.5] : [])).frame(width: 50, height: 30)
          .overlay { HStack { Capsule().frame(width: 2.5, height: 10); Spacer(); Capsule().frame(width: 2.5, height: 7) }.padding(.horizontal, 7) }
      }
      Cable(name: "USB", ok: broken != .usb)
      Node(name: "This \(thisDevice)") { Image(systemName: deviceSymbol).font(.system(size: 34, weight: .light)) }
    }.accessibilityHidden(true)
  }
  private struct Node<Art: View>: View {
    var name: String, dim = false; @ViewBuilder var art: Art
    var body: some View { VStack(spacing: 10) { art.frame(width: 76, height: 48).foregroundStyle(.white.opacity(dim ? 0.55 : 0.92)); Text(name).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).fixedSize() }.frame(width: 84) }
  }
  private struct Cable: View {
    var name: String, ok: Bool
    var body: some View {
      VStack(spacing: 5) {
        Text(name).font(.system(size: 10, weight: .medium)).foregroundStyle(ok ? .white.opacity(0.5) : Accent.color)
        Line().stroke(ok ? .white.opacity(0.4) : Accent.color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: ok ? [] : [1, 6])).frame(height: 2)
      }.padding(.top, 7).frame(maxWidth: .infinity)
    }
  }
  private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

enum Accent { static let color = Color(red: 1.0, green: 0.72, blue: 0.30) }

private struct Primary: ButtonStyle {
  func makeBody(configuration c: Configuration) -> some View { c.label.font(.system(size: 14, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 20).frame(height: 44).background(.white.opacity(c.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 11)) }
}

// MARK: Over the game

private struct HintView: View {
  var hint: Model.Hint, close: () -> Void
  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Accent.color).frame(width: 22, height: 20)
      VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 13, weight: .semibold)); Text(text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true) }
      Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.6)).frame(width: 28, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Close").touchable("Close")
    }.padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 11).frame(maxWidth: 440).background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 13)).foregroundStyle(.white).padding(.horizontal, 16)
  }
  private var icon: String { switch hint { case .slowPort, .slowCable: "cable.connector"; case .black: "eye.slash"; case .heat: "thermometer.medium"; case .silent, .noSound: "speaker.slash" } }
  private var title: String { switch hint { case .slowPort, .slowCable: "This connection limits your card"; case .black: "The card sends a black picture"; case .heat: "This \(thisDevice) is hot"; case .silent: "Sound is blocked"; case .noSound: "No sound is coming from the card" } }
  private var text: String { switch hint {
    case .slowPort: "It is on a slow USB 2 link, which rules out 1080p at 60. Plug the card straight into the \(thisDevice)."
    case .slowCable: "The card is plugged straight in but runs at USB 2 speed, which rules out 1080p at 60. Use a USB 3 cable or adapter, such as the one that came with it."
    case .black: "Check that the console is awake and its HDMI cable is in the card’s input. If it is, copy protection may be on: on PlayStation 5, turn off Enable HDCP in Settings, System, HDMI."
    case .heat: "Extra picture work is paused until it cools down. The game keeps running."
    case .noSound: "The picture arrives, but its sound is frozen. Unplug the card’s USB and HDMI cables, wait ten seconds and plug them back in. Sound starts by itself. If not, check that the console plays its sound over HDMI."
    case .silent: "Turn on CaptureCade under Microphone in System Settings, then open the app again. That is how the card’s sound gets in." } }
}

private struct Controls: View {
  @ObservedObject var model: Model; var screenRate: Int, fullScreen: () -> Void
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 2) {
        Text(model.card?.name ?? "").font(.system(size: 13, weight: .semibold)).lineLimit(1)
        Text(model.mode?.label ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).monospacedDigit().lineLimit(1)
      }.frame(minWidth: 92, alignment: .leading).padding(.leading, 18)
      Spacer(minLength: 16)
      HStack(spacing: 9) { Text("Smooth motion").font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).lineLimit(1).fixedSize(); Segments(value: $model.fill, options: options) }
      Spacer(minLength: 16)
      Tool(model.muted || model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", model.muted ? "Sound on" : "Mute") { model.muted.toggle() }
      Slider(value: Binding(get: { model.muted ? 0 : model.volume }, set: { model.volume = $0; if model.muted { model.muted = false } })).frame(width: 104).controlSize(.small).tint(.white).accessibilityLabel("Volume")
      Rectangle().fill(.white.opacity(0.14)).frame(width: 1, height: 22).padding(.leading, 14).padding(.trailing, 4)
      Menu { MoreMenu(model: model) } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 44).contentShape(Rectangle()) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("Picture and sound options").accessibilityLabel("Options").touchable("Options")
      Tool("arrow.up.left.and.arrow.down.right", "Full screen", fullScreen).padding(.trailing, 6)
    }
    .frame(height: 58).frame(maxWidth: 740).background(.black.opacity(0.35)).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.1))).foregroundStyle(.white)
  }
  private var options: [(Model.Fill, String)] { screenRate > 70 ? [(.off, "Off"), (.sixty, "60"), (.most, "\(screenRate)")] : [(.off, "Off"), (.sixty, "60")] }
}
private struct Tool: View {
  var icon: String, name: String, action: () -> Void
  init(_ i: String, _ n: String, _ a: @escaping () -> Void) { icon = i; name = n; action = a }
  var body: some View { Button(action: action) { Image(systemName: icon).font(.system(size: 14, weight: .medium)).frame(width: 40, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).help(name).accessibilityLabel(name).touchable(name == "Sound on" ? "Mute" : name) }
}
private struct Segments: View {
  @Binding var value: Model.Fill; var options: [(Model.Fill, String)]
  var body: some View {
    HStack(spacing: 2) { ForEach(options, id: \.0) { o in let on = value == o.0 || (value == .most && o.0 == .sixty && options.count == 2)
      Button { value = o.0 } label: { Text(o.1).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(on ? .black : .white.opacity(0.8)).frame(width: 38, height: 26).background(on ? .white.opacity(0.92) : .clear, in: RoundedRectangle(cornerRadius: 6.5)).contentShape(Rectangle()) }.buttonStyle(.plain).touchable("Motion \(o.0.rawValue)")
        .accessibilityLabel(o.0 == .off ? "Smooth motion off" : "Smooth motion, \(o.1) pictures a second").accessibilityAddTraits(on ? .isSelected : []) } }
      .padding(3).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
  }
}

/// The few things worth changing. Every one has a sensible answer already.
struct MoreMenu: View {
  @ObservedObject var model: Model
  var body: some View {
    Picker("Signal", selection: Binding(get: { model.isAutomatic ? nil : model.mode?.label }, set: { l in model.choose(model.choices.first { $0.label == l }) })) {
      Text("Automatic").tag(String?.none); ForEach(model.choices.filter(\.worthOffering), id: \.label) { Text($0.label).tag(String?.some($0.label)) } }.pickerStyle(.menu)
    if model.cards.count > 1 { Picker("Card", selection: Binding(get: { model.card?.id ?? "" }, set: { i in if let c = model.cards.first(where: { $0.id == i }) { model.open(c) } })) { ForEach(model.cards) { Text($0.name).tag($0.id) } }.pickerStyle(.menu) }
    Picker("Colours", selection: $model.colours) { Text("Automatic").tag(Engine.Colours.automatic); Text("HD (BT.709)").tag(Engine.Colours.hd); Text("Older (BT.601)").tag(Engine.Colours.older) }.pickerStyle(.menu)
    Divider()
    Toggle("Lowest delay", isOn: $model.lowDelay); Toggle("Enlarge with MetalFX", isOn: $model.metalFX); Toggle("Swap left and right sound", isOn: $model.swapSides); Toggle("Show details", isOn: $model.showDetails)
  }
}

/// Where the overlay wants clicks. SwiftUI draws its buttons without a view of their own, so the window cannot find them.
enum Touch {
  static var areas: [String: CGRect] = [:]
  static func wants(_ p: CGPoint) -> Bool { areas.values.contains { $0.contains(p) } }
}
private struct Touchable: ViewModifier { var name: String
  func body(content: Content) -> some View {
    content.background(GeometryReader { g in Color.clear.onAppear { Touch.areas[name] = g.frame(in: .global) }.onChange(of: g.frame(in: .global)) { _, f in Touch.areas[name] = f } }).onDisappear { Touch.areas[name] = nil } } }
extension View { func touchable(_ name: String) -> some View { modifier(Touchable(name: name)) } }
