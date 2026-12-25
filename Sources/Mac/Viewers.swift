import AppKit
import AVFoundation
import Combine

/// A window that tests and the README's photographs can keep outside every screen, where nobody sees it.
class Pane: NSWindow { static var away = false
  override func constrainFrameRect(_ f: NSRect, to s: NSScreen?) -> NSRect { Pane.away ? f : super.constrainFrameRect(f, to: s) } }

/// What the viewers see, in a window of its own: the game with the cameras. The player's own window stays clean, and this one
/// may lie behind it. The game's pictures come straight from the card and are drawn by the system: nothing here can hold up the game.
final class Viewers: Pane, NSWindowDelegate {
  static let name = "CaptureCade Stream"
  private let game = Shower(), stage: Stage, closed: () -> Void, sized: (Int, Int) -> Void; private(set) var area = CGRect(x: 0, y: 0, width: 1, height: 1); private var leaving = false
  private final class Ground: NSView { var moved: (NSPoint) -> Void = { _ in }, laid: () -> Void = {}, sharp: () -> Void = {}
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); laid() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); sharp(); laid() }
    override func updateTrackingAreas() { trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)); super.updateTrackingAreas() }
    override func mouseMoved(with e: NSEvent) { moved(e.locationInWindow) }
    override func mouseDown(with e: NSEvent) { window?.performDrag(with: e) } }
  /// Streaming apps take a window with as many pixels as it has. Under 720 lines the viewers would get a blurred game.
  static func least(scale: Double) -> NSSize { NSSize(width: 1280 / max(1, scale), height: 720 / max(1, scale)) }
  init(_ s: Stage, remember: Bool = true, sized: @escaping (Int, Int) -> Void = { _, _ in }, closed: @escaping () -> Void) {
    // It cannot be minimised: that would freeze the stream.
    stage = s; self.closed = closed; self.sized = sized; super.init(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    title = Viewers.name; titleVisibility = .hidden; titlebarAppearsTransparent = true; isReleasedWhenClosed = false; backgroundColor = .black; contentAspectRatio = NSSize(width: 16, height: 9); appearance = NSAppearance(named: .darkAqua); collectionBehavior = .fullScreenPrimary; delegate = self
    canHide = false // hiding the app is for the player's screen, the stream goes on
    let g = Ground(frame: NSRect(x: 0, y: 0, width: 960, height: 540)); g.wantsLayer = true; g.layer!.backgroundColor = .black; game.layer.videoGravity = .resizeAspect; g.layer!.addSublayer(game.layer); contentView = g
    // First of all: from here on the cameras take their room from this window, never from the player's. Even the next line can lay them out.
    stage.area = { [weak self] in self?.give($0) }
    stage.frame = g.bounds; stage.autoresizingMask = [.width, .height]; g.addSubview(stage); g.moved = { [weak self] in self?.stage.hover($0); self?.lights(true) }; g.laid = { [weak self] in self?.settle() }; center(); if remember { setFrameAutosaveName("stream") }
    enough(backingScaleFactor); g.sharp = { [weak self] in guard let self else { return }; let k = self.backingScaleFactor; DispatchQueue.main.async { [weak self] in self?.enough(k) } }
    if Pane.away { level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1); setFrameOrigin(NSPoint(x: -9000, y: -9000)) } else if !NSScreen.screens.isEmpty, !NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: 40, dy: 40).intersects(frame) }) { center() } // the display it was on is gone
    settle(); lights(false)
  }
  /// Never under 720 lines: also after a move to a display with fewer pixels to the point, or when an older version left it smaller.
  func enough(_ scale: Double) { let least = Viewers.least(scale: scale), b = contentView?.bounds.size ?? .zero; contentMinSize = least; if b.width < least.width - 0.5 { let f = frame; setFrame(NSRect(x: f.minX, y: f.maxY - least.height, width: least.width, height: least.height), display: false) } }
  /// Any thread: one captured picture.
  func show(_ b: CVPixelBuffer) { game.show(b) }
  private func give(_ a: CGRect) { area = a; settle() }
  /// How many pixels a streaming app gets.
  var pixels: (Int, Int) { let b = contentView?.bounds.size ?? .zero, k = backingScaleFactor; return (Int(b.width * k), Int(b.height * k)) }
  private func settle() { guard let b = contentView?.bounds else { return }; CATransaction.begin(); CATransaction.setDisableActions(true); game.layer.frame = CGRect(x: b.width * area.minX, y: b.height * area.minY, width: b.width * area.width, height: b.height * area.height); CATransaction.commit(); let p = pixels; sized(p.0, p.1) }
  /// Where the game is drawn in this window.
  var gameFrame: CGRect { game.layer.frame }
  /// The window's buttons would be on the stream.
  private var quiet: DispatchWorkItem?
  private func lights(_ on: Bool) { for k in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(k)?.alphaValue = on ? 1 : 0 }; quiet?.cancel(); guard on else { return }; let w = DispatchWorkItem { [weak self] in self?.lights(false) }; quiet = w; DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w) }
  func leave() { leaving = true; close() }
  func windowWillClose(_ n: Notification) { if !leaving { leaving = true; let c = closed; DispatchQueue.main.async(execute: c) } }
}

/// Decides in which window the cameras are, and so whose picture makes room for them. The app and the tests use this same one:
/// what connects the windows is where the mistakes are, not the windows.
final class Director {
  let cameras: Cameras, stage: Stage; private(set) var viewers: Viewers?
  private let home: NSView, front: NSView?, room: (CGRect) -> Void, copy: (((CVPixelBuffer) -> Void)?) -> Void, open: (Viewers) -> Void, remember: Bool
  static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
  /// `home` is the player's view, `front` what stays above the cameras there. `room` gives the game its part of the player's
  /// window, `copy` takes who else wants its pictures, `open` puts a new stream window on the screen.
  init(_ c: Cameras, home: NSView, front: NSView? = nil, remember: Bool = true, room: @escaping (CGRect) -> Void, copy: @escaping (((CVPixelBuffer) -> Void)?) -> Void, open: @escaping (Viewers) -> Void) {
    cameras = c; self.home = home; self.front = front; self.remember = remember; self.room = room; self.copy = copy; self.open = open
    stage = Stage(c); stage.ratio = c.ratio; stage.autoresizingMask = [.width, .height]; settleHome(); c.moveOut = { [weak self] in self?.stream($0) }
  }
  private func settleHome() { stage.area = room; stage.frame = home.bounds; if let front { home.addSubview(stage, positioned: .below, relativeTo: front) } else { home.addSubview(stage) } }
  func begin() { cameras.begin(); if cameras.viewersOnly { stream(true) } }
  private func stream(_ on: Bool) {
    if on, viewers == nil {
      stage.removeFromSuperview()
      let v = Viewers(stage, remember: remember, sized: { [weak self] w, h in guard let c = self?.cameras, c.streamSize?.0 != w || c.streamSize?.1 != h else { return }; DispatchQueue.main.async { c.streamSize = (w, h) } }) { [weak self] in self?.cameras.shown = false; self?.cameras.viewersOnly = false } // closed by hand: the cameras go off, they do not jump onto the game
      viewers = v; room(Director.whole); copy { [weak v] in v?.show($0) }; open(v); Log.write("stream window open, \(v.pixels.0) x \(v.pixels.1)")
    } else if !on, let v = viewers { copy(nil); viewers = nil; stage.removeFromSuperview(); v.leave(); settleHome(); Log.write("stream window closed") }
    stage.refresh() }
}
