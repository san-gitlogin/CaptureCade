import AppKit
import AVFoundation

/// What the viewers see, in a window of its own: the game with the cameras. The player's own window stays clean, and this one
/// may lie behind it. The game's pictures come straight from the card and are drawn by the system: nothing here can hold up the game.
final class Viewers: NSWindow, NSWindowDelegate {
  static let name = "CaptureCade Stream"
  private let game = Shower(), stage: Stage, closed: () -> Void; private(set) var area = CGRect(x: 0, y: 0, width: 1, height: 1); private var leaving = false
  private final class Ground: NSView { var moved: (NSPoint) -> Void = { _ in }, laid: () -> Void = {}
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); laid() }
    override func updateTrackingAreas() { trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)); super.updateTrackingAreas() }
    override func mouseMoved(with e: NSEvent) { moved(e.locationInWindow) }
    override func mouseDown(with e: NSEvent) { window?.performDrag(with: e) } }
  init(_ s: Stage, closed: @escaping () -> Void) {
    stage = s; self.closed = closed; super.init(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    title = Viewers.name; titleVisibility = .hidden; titlebarAppearsTransparent = true; isReleasedWhenClosed = false; backgroundColor = .black; contentAspectRatio = NSSize(width: 16, height: 9); minSize = NSSize(width: 480, height: 270); appearance = NSAppearance(named: .darkAqua); collectionBehavior = .fullScreenPrimary; delegate = self
    let g = Ground(frame: NSRect(x: 0, y: 0, width: 960, height: 540)); g.wantsLayer = true; g.layer!.backgroundColor = .black; game.layer.videoGravity = .resizeAspect; g.layer!.addSublayer(game.layer); contentView = g
    // First of all: from here on the cameras take their room from this window, never from the player's. Even the next line can lay them out.
    stage.area = { [weak self] in self?.give($0) }
    stage.frame = g.bounds; stage.autoresizingMask = [.width, .height]; g.addSubview(stage); g.moved = { [weak self] in self?.stage.hover($0); self?.lights(true) }; g.laid = { [weak self] in self?.settle() }; center(); setFrameAutosaveName("stream"); settle(); lights(false)
  }
  /// Any thread: one captured picture.
  func show(_ b: CVPixelBuffer) { game.show(b) }
  func give(_ a: CGRect) { area = a; settle() }
  private func settle() { guard let b = contentView?.bounds else { return }; CATransaction.begin(); CATransaction.setDisableActions(true); game.layer.frame = CGRect(x: b.width * area.minX, y: b.height * area.minY, width: b.width * area.width, height: b.height * area.height); CATransaction.commit() }
  /// The window's buttons would be on the stream.
  private var quiet: DispatchWorkItem?
  private func lights(_ on: Bool) { for k in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(k)?.alphaValue = on ? 1 : 0 }; quiet?.cancel(); guard on else { return }; let w = DispatchWorkItem { [weak self] in self?.lights(false) }; quiet = w; DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w) }
  func leave() { leaving = true; close() }
  func windowWillClose(_ n: Notification) { if !leaving { leaving = true; let c = closed; DispatchQueue.main.async(execute: c) } }
}
