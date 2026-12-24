import AVFoundation
import SwiftUI
import UIKit

// iPad with a USB-C port, iPadOS 17 or later. Everything that matters is shared with the Mac; this is only the frame around it.

final class PadGameView: UIView {
  let player: Player
  init(_ p: Player) { player = p; super.init(frame: .zero); backgroundColor = .black; layer.addSublayer(p.layer) }
  required init?(coder: NSCoder) { fatalError() }
  override func layoutSubviews() {
    super.layoutSubviews(); let s = window?.screen.nativeScale ?? UITraitCollection.current.displayScale
    CATransaction.begin(); CATransaction.setDisableActions(true); player.layer.frame = bounds; player.layer.contentsScale = s
    let n = CGSize(width: max(1, (bounds.width * s).rounded()), height: max(1, (bounds.height * s).rounded())); if player.layer.drawableSize != n { player.layer.drawableSize = n; player.redraw() }; CATransaction.commit()
  }
}
final class PadShell: ObservableObject { @Published var controls = false }
struct PadRoot: View { @ObservedObject var shell: PadShell; let model: Model, rate: Int
  var body: some View { Overlay(model: model, controls: shell.controls, screenRate: rate, fullScreen: { shell.controls = false }, openSettings: { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }) } }

final class PadController: UIViewController {
  let shell = PadShell(); var player: Player!, model: Model!, hide: DispatchWorkItem?
  override var prefersStatusBarHidden: Bool { true }
  override var prefersHomeIndicatorAutoHidden: Bool { true }
  override func loadView() {
    player = Player(engine: try! Engine(shaders: String(contentsOf: Bundle.main.url(forResource: "Shaders", withExtension: "metal")!, encoding: .utf8))); view = PadGameView(player) }
  override func viewDidLoad() {
    super.viewDidLoad(); let a = CommandLine.arguments, sim = a.firstIndex(of: "--sim").map { SimCard(device: player.engine.device, story: a[$0 + 1], game: 30) }; if sim != nil { Log.on = false }
    #if !targetEnvironment(macCatalyst)
    // Input from the card, output to the speakers or headphones, small buffers.
    let s = AVAudioSession.sharedInstance(); try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]); try? s.setPreferredIOBufferDuration(0.005); try? s.setActive(true)
    #endif
    model = Model(player: player, source: sim ?? Capture(), store: sim == nil ? .standard : nil); let quiet = sim != nil; model.sound.change { $0.silentOutput = quiet }; model.screenRate = UIScreen.main.maximumFramesPerSecond
    let h = UIHostingController(rootView: PadRoot(shell: shell, model: model, rate: UIScreen.main.maximumFramesPerSecond)); h.view.backgroundColor = .clear; addChild(h); h.view.frame = view.bounds; h.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(h.view); h.didMove(toParent: self)
    let t = UITapGestureRecognizer(target: self, action: #selector(tapped)); t.cancelsTouchesInView = false; view.addGestureRecognizer(t)
    player.attach(CADisplayLink(target: player!, selector: #selector(Player.tick(_:)))); UIApplication.shared.isIdleTimerDisabled = true; if a.contains("--controls") { shell.controls = true }
    for (n, on) in [(UIApplication.didEnterBackgroundNotification, false), (UIApplication.willEnterForegroundNotification, true)] { NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.player.settings.visible = on } }
    model.measuring = sim != nil; model.look()
    if let i = a.firstIndex(of: "--seconds") { DispatchQueue.main.asyncAfter(deadline: .now() + Double(a[i + 1])!) { let r = self.model.history.dropFirst(2); print("ipad shell: phase \(self.model.phase) in \(r.map(\.frames).reduce(0, +)) drawn \(r.map(\.drawn).reduce(0, +)) shown \(r.map { $0.shown.count }.reduce(0, +)) filled \(r.map(\.made).reduce(0, +)) dropped \(r.map(\.dropped).reduce(0, +)) seconds \(r.count)"); fflush(stdout); exit(0) } }
  }
  @objc private func tapped() { shell.controls = true; hide?.cancel(); let w = DispatchWorkItem { [weak self] in self?.shell.controls = false }; hide = w; DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w) }
}
@main final class PadDelegate: UIResponder, UIApplicationDelegate {
  var window: UIWindow?
  func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { let w = UIWindow(frame: UIScreen.main.bounds); w.rootViewController = PadController(); w.makeKeyAndVisible(); window = w; return true }
}
