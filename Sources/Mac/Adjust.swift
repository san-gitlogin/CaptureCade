import AppKit
import Combine
import SwiftUI

/// Every fine control of one camera, live while you drag. Opened from its menu, from the list, or by a double click on it.
struct Adjust: View {
  static let width = 312.0
  @ObservedObject var cameras: Cameras; let id: String, close: () -> Void
  private var c: CameraLook { cameras.look(id) ?? CameraLook(id: id, name: "") }
  private func value(_ k: WritableKeyPath<CameraLook, Double>) -> Binding<Double> { Binding(get: { c[keyPath: k] }, set: { v in cameras.edit(id) { $0[keyPath: k] = v } }) }
  /// Slim to wide on one even scale. The height stays.
  private var shape: Binding<Double> { Binding(get: { log2(c.ratio) }, set: { v in cameras.reshape(id, to: pow(2, v)) }) }
  private var fixed: Bool { cameras.split != .over && !c.apart }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack { VStack(alignment: .leading, spacing: 3) { Text(c.name).font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle); Text((cameras.states[id] ?? .starting).word).font(.system(size: 12)).foregroundStyle(.secondary) }; Spacer(); Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).frame(width: 28, height: 28).background(.primary.opacity(0.07), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Close") }
      group("Your place in it") { row("Left to right", value(\.panX), -1...1, "arrow.left.and.right"); row("Up and down", value(\.panY), -1...1, "arrow.up.and.down"); row("Closer", value(\.zoom), 1...4, "plus.magnifyingglass") }
      if !fixed { group("Shape") { if c.shape != .circle { row("Slim to wide", shape, -2...2, "aspectratio") }; row("Size", value(\.width), Layout.least...1, "arrow.up.left.and.arrow.down.right") } }
      group("Edges") {
        row("Softness", value(\.soft), 0...1, "drop.halffull")
        HStack { Text("Fade at"); Spacer(minLength: 8); ForEach([(1, "arrow.left.to.line", "Left"), (4, "arrow.right.to.line", "Right"), (2, "arrow.up.to.line", "Top"), (8, "arrow.down.to.line", "Bottom")], id: \.0) { bit, icon, name in let on = c.sides & bit != 0
          Button { cameras.edit(id) { $0.sides ^= bit; if $0.soft == 0 { $0.soft = 0.5 } } } label: { Image(systemName: icon).font(.system(size: 13, weight: .medium)).frame(width: 34, height: 28).background(on ? AnyShapeStyle(Color.accentColor.opacity(0.28)) : AnyShapeStyle(.primary.opacity(0.06)), in: RoundedRectangle(cornerRadius: 8)) }.buttonStyle(.plain).help(name).accessibilityLabel("Fade at the \(name.lowercased())").accessibilityValue(on ? "On" : "Off") } }.frame(height: 36).disabled(c.shape == .circle && !fixed).opacity(c.shape == .circle && !fixed ? 0.4 : 1)
        row("Corners", value(\.corner), 0...0.5, "app").disabled(c.shape == .circle && !fixed); row("See-through", Binding(get: { 1 - c.opacity }, set: { v in cameras.edit(id) { $0.opacity = 1 - v } }), 0...0.8, "circle.lefthalf.filled") }
      HStack { Button("Reset") { cameras.edit(id) { $0 = Layout.fresh($0) } }; Spacer(); Toggle("Mirror", isOn: Binding(get: { c.mirror }, set: { v in cameras.edit(id) { $0.mirror = v } })).toggleStyle(.switch).controlSize(.mini) }.font(.system(size: 13))
    }.padding(20).frame(width: Adjust.width).fixedSize(horizontal: false, vertical: true)
  }
  private func group(_ t: String, @ViewBuilder _ v: () -> some View) -> some View { VStack(alignment: .leading, spacing: 6) { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 4); VStack(spacing: 0, content: v).padding(.horizontal, 14).padding(.vertical, 5).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous)) } }
  private func row(_ t: String, _ b: Binding<Double>, _ r: ClosedRange<Double>, _ icon: String) -> some View { HStack(spacing: 10) { Image(systemName: icon).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 18); Text(t).lineLimit(1).frame(width: 88, alignment: .leading); Slider(value: b, in: r).controlSize(.small).accessibilityLabel(t) }.font(.system(size: 13)).frame(height: 34) }
}

/// Holds the panel beside the camera it belongs to.
final class AdjustPanel: NSObject, NSWindowDelegate {
  private var panel: NSPanel?; private let cameras: Cameras; var place: (String) -> NSRect? = { _ in nil }
  private var id = "", gone: AnyCancellable?
  init(_ c: Cameras) { cameras = c; super.init(); gone = c.$looks.sink { [weak self] l in guard let self, self.panel != nil, !l.contains(where: { $0.id == self.id }) else { return }; DispatchQueue.main.async { self.panel?.close() } } } // its camera was removed
  func open(_ id: String) {
    panel?.close(); guard cameras.look(id) != nil else { return }; self.id = id
    let (p, host) = MenuBar.sheet(Adjust(cameras: cameras, id: id) { [weak self] in self?.panel?.close() }); p.isMovableByWindowBackground = true; p.level = .floating; p.delegate = self; panel = p
    let n = host.fittingSize, near = place(id) ?? .zero, s = (NSScreen.screens.first { $0.frame.intersects(near) } ?? NSScreen.main)?.visibleFrame ?? near
    let x = near.maxX + 14 + n.width <= s.maxX ? near.maxX + 14 : max(s.minX + 8, near.minX - 14 - n.width), y = min(max(near.midY - n.height / 2, s.minY + 8), s.maxY - n.height - 8)
    p.setFrame(NSRect(x: x, y: y, width: n.width, height: n.height), display: true); p.makeKeyAndOrderFront(nil) }
  var frame: NSRect? { panel?.frame }
  func windowWillClose(_ n: Notification) { panel = nil }
}
