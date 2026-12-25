import CoreGraphics
import Foundation

/// One of the streamer's own cameras, laid over the game. All places and sizes are parts of the game picture, never points,
/// so a layout looks the same in a small window, in full screen and on another display.
struct CameraLook: Codable, Equatable, Identifiable {
  enum Shape: String, Codable, CaseIterable { case wide, square, tall, slim, circle, free
    var ratio: Double { switch self { case .wide, .free: 16.0 / 9; case .square, .circle: 1; case .tall: 3.0 / 4; case .slim: 9.0 / 16 } }
    var name: String { switch self { case .wide: "Wide"; case .square: "Square"; case .tall: "Upright"; case .slim: "Slim"; case .circle: "Circle"; case .free: "Your Own" } } }
  /// Width by height. A free shape is whatever its sides were pulled to.
  var ratio: Double { shape == .free ? aspect : shape.ratio }
  var aspect = 16.0 / 9
  enum Edge: String, Codable, CaseIterable { case none, white, black, amber; var name: String { self == .none ? "No Frame" : rawValue.capitalized } }
  private(set) var id: String; var name: String
  /// The middle, from the top left.
  var x = 0.5, y = 0.5, width = 0.24
  var shape = Shape.wide, edge = Edge.none, corner = 0.12, opacity = 1.0, mirror = false, shadow = true // not mirrored: a stream's viewers would read everything backwards
  /// Closer than the camera's own picture, and where to look then: -1 to 1 each way.
  var zoom = 1.0, panX = 0.0, panY = 0.0
  /// Hidden is off: the camera stops, and so does its light.
  var hidden = false, locked = false, apart = false
  /// Edges that fade into the game: 0 is sharp, 1 fades far in.
  var soft = 0.0
  /// Which edges fade: 1 left, 2 top, 4 right, 8 bottom.
  var sides = 15
  /// An iPhone. Remembered, because that must be known before it is near.
  var phone = false
  init(id: String, name: String) { self.id = id; self.name = name }

  // Settings written by an older or newer version still open: what is missing keeps its default.
  init(from d: Decoder) throws {
    let c = try d.container(keyedBy: CodingKeys.self); id = try c.decode(String.self, forKey: .id); name = try c.decode(String.self, forKey: .name)
    func v<T: Decodable>(_ k: CodingKeys, _ or: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? or }
    x = v(.x, 0.5); y = v(.y, 0.5); width = v(.width, 0.24); shape = v(.shape, .wide); edge = v(.edge, .none); corner = v(.corner, 0.12); opacity = v(.opacity, 1); mirror = v(.mirror, false); shadow = v(.shadow, true)
    zoom = v(.zoom, 1); panX = v(.panX, 0); panY = v(.panY, 0); hidden = v(.hidden, false); locked = v(.locked, false); apart = v(.apart, false); soft = v(.soft, 0); sides = v(.sides, 15); phone = v(.phone, false); aspect = v(.aspect, 16.0 / 9); self = Layout.kept(self, ratio: nil) // the game's shape is not known yet: only what no shape allows is put right
  }
}

enum Layout {
  static let least = 0.06, margin = 0.02, most = 4
  enum Spot: Int, CaseIterable { case topLeft, top, topRight, left, middle, right, bottomLeft, bottom, bottomRight
    var name: String { ["Top Left", "Top", "Top Right", "Left", "Middle", "Right", "Bottom Left", "Bottom", "Bottom Right"][rawValue] } }
  enum Handle: CaseIterable { case topLeft, topRight, bottomLeft, bottomRight, left, right, top, bottom
    var corner: Bool { switch self { case .left, .right, .top, .bottom: false; default: true } } }
  enum Style: String, CaseIterable { case corners, row, column, whole
    var name: String { switch self { case .corners: "In the Corners"; case .row: "Row Along the Bottom"; case .column: "Column on the Right"; case .whole: "First Camera Over the Whole Picture" } } }
  /// A line to draw while something snaps to it: upright at x, or level at y.
  struct Guide: Equatable { var upright: Bool, at: Double }

  /// The game's picture inside a window, without its black bars.
  static func picture(in b: CGRect, ratio: Double) -> CGRect { let w = min(b.width, b.height * ratio), h = w / max(0.1, ratio); return CGRect(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h) }
  static func height(_ c: CameraLook, _ ratio: Double) -> Double { c.width * ratio / c.ratio } // as a part of the picture's height
  static func frame(_ c: CameraLook, in p: CGRect) -> CGRect { let w = c.width * p.width, h = w / c.ratio; return CGRect(x: p.minX + c.x * p.width - w / 2, y: p.minY + c.y * p.height - h / 2, width: w, height: h) }

  /// Always a sane size and always wholly inside the picture: a camera can never get lost off the edge.
  static func kept(_ c: CameraLook, ratio: Double? = 16.0 / 9) -> CameraLook {
    var c = c; func sane(_ v: Double, _ or: Double) -> Double { v.isFinite ? v : or }
    c.aspect = min(max(sane(c.aspect, 16.0 / 9), 0.25), 4); let most = ratio.map { min(1, c.ratio / $0) } ?? 1, small = ratio.map { max(least, least * c.ratio / $0) } ?? least // neither too slim nor too flat to be found again
    c.width = min(max(sane(c.width, 0.24), small), most); let h = ratio.map { height(c, $0) } ?? 0
    c.x = min(max(sane(c.x, 0.5), c.width / 2), 1 - c.width / 2); c.y = min(max(sane(c.y, 0.5), h / 2), 1 - h / 2)
    c.zoom = min(max(sane(c.zoom, 1), 1), 4); c.panX = min(max(sane(c.panX, 0), -1), 1); c.panY = min(max(sane(c.panY, 0), -1), 1); c.opacity = min(max(sane(c.opacity, 1), 0.2), 1); c.corner = min(max(sane(c.corner, 0.12), 0), 0.5); c.soft = min(max(sane(c.soft, 0), 0), 1); c.sides &= 15; return c
  }
  /// Moves by points. Within `reach` it settles on the picture's edges, margins and middle, and in line with other cameras.
  static func moved(_ c: CameraLook, by d: CGSize, in p: CGRect, others: [CameraLook] = [], reach: Double = 9) -> (CameraLook, [Guide]) {
    guard p.width > 1, p.height > 1 else { return (c, []) }
    var c = c, guides: [Guide] = []; let ratio = p.width / p.height; c.x += d.width / p.width; c.y += d.height / p.height; c = kept(c, ratio: ratio)
    if reach > 0 {
      let o = others.filter { !$0.hidden && !$0.apart && $0.id != c.id }
      func settle(_ v: Double, half: Double, size: Double, edge: Double, lines: [(Double, Double)]) -> (Double, Double?) { // lines: where the middle would go, and where the guide is drawn
        let all = [(half, 0.0), (1 - half, 1.0), (edge + half, edge), (1 - edge - half, 1 - edge), (0.5, 0.5)] + lines
        let near = all.map { ($0, abs($0.0 - v) * size) }.filter { $0.1 <= reach }.min { $0.1 < $1.1 }; return near.map { ($0.0.0, $0.0.1) } ?? (v, nil) }
      let hw = c.width / 2, hh = height(c, ratio) / 2, gapX = margin, gapY = margin * ratio
      let xs = o.flatMap { k -> [(Double, Double)] in let l = k.x - k.width / 2, r = k.x + k.width / 2; return [(l + hw, l), (r - hw, r), (k.x, k.x), (r + gapX + hw, r + gapX), (l - gapX - hw, l - gapX)] }
      let ys = o.flatMap { k -> [(Double, Double)] in let h = height(k, ratio) / 2, t = k.y - h, b = k.y + h; return [(t + hh, t), (b - hh, b), (k.y, k.y), (b + gapY + hh, b + gapY), (t - gapY - hh, t - gapY)] }
      let (nx, gx) = settle(c.x, half: hw, size: p.width, edge: gapX, lines: xs), (ny, gy) = settle(c.y, half: hh, size: p.height, edge: gapY, lines: ys)
      c.x = nx; c.y = ny; if let gx { guides.append(Guide(upright: true, at: gx)) }; if let gy { guides.append(Guide(upright: false, at: gy)) } }
    return (kept(c, ratio: ratio), guides)
  }
  /// Pulls one corner to a point. The opposite corner stays where it is and the shape stays the same.
  static func resized(_ c: CameraLook, _ k: Handle, to q: CGPoint, in p: CGRect) -> CameraLook {
    guard p.width > 1, p.height > 1 else { return c }
    if !k.corner { // one side alone: the shape becomes its own, slim or flat, and the camera's picture is cut, never squashed
      var f = frame(c, in: p); let small = least * (k == .left || k == .right ? p.width : p.height)
      switch k { case .left: let x = min(max(q.x, p.minX), f.maxX - small); f = CGRect(x: x, y: f.minY, width: f.maxX - x, height: f.height); case .right: f.size.width = max(small, min(q.x, p.maxX) - f.minX)
        case .top: let y = min(max(q.y, p.minY), f.maxY - small); f = CGRect(x: f.minX, y: y, width: f.width, height: f.maxY - y); default: f.size.height = max(small, min(q.y, p.maxY) - f.minY) }
      let r = min(max(f.width / f.height, 0.25), 4); if r != f.width / f.height { return c }
      var n = c; n.shape = .free; n.aspect = r; n.width = f.width / p.width; n.x = (f.midX - p.minX) / p.width; n.y = (f.midY - p.minY) / p.height; return kept(n, ratio: p.width / p.height) }
    let f = frame(c, in: p), left = k == .topLeft || k == .bottomLeft, up = k == .topLeft || k == .topRight, ax = left ? f.maxX : f.minX, ay = up ? f.maxY : f.minY
    let tiny = max(least * p.width, least * p.height * c.ratio), room = min(left ? ax - p.minX : p.maxX - ax, (up ? ay - p.minY : p.maxY - ay) * c.ratio)
    let w = min(max(max(left ? ax - q.x : q.x - ax, (up ? ay - q.y : q.y - ay) * c.ratio), tiny), max(room, tiny)), h = w / c.ratio
    var n = c; n.width = w / p.width; n.x = ((left ? ax - w / 2 : ax + w / 2) - p.minX) / p.width; n.y = ((up ? ay - h / 2 : ay + h / 2) - p.minY) / p.height; return kept(n, ratio: p.width / p.height)
  }
  /// Grows or shrinks about its own middle.
  static func scaled(_ c: CameraLook, by f: Double, ratio: Double = 16.0 / 9) -> CameraLook { var n = c; n.width *= f; return kept(n, ratio: ratio) }
  static func placed(_ c: CameraLook, _ s: Spot, ratio: Double = 16.0 / 9) -> CameraLook {
    var n = kept(c, ratio: ratio); let col = s.rawValue % 3, row = s.rawValue / 3, hw = n.width / 2, hh = height(n, ratio) / 2, my = margin * ratio
    n.x = [margin + hw, 0.5, 1 - margin - hw][col]; n.y = [my + hh, 0.5, 1 - my - hh][row]; return kept(n, ratio: ratio) }
  /// Its look as it was at first, in the place where it is.
  static func fresh(_ c: CameraLook) -> CameraLook { var n = CameraLook(id: c.id, name: c.name); n.x = c.x; n.y = c.y; n.apart = c.apart; n.phone = c.phone; return kept(n) }
  /// A new camera goes to the first corner that is free.
  static func welcome(_ c: CameraLook, among o: [CameraLook], ratio: Double = 16.0 / 9) -> CameraLook {
    let unit = CGRect(x: 0, y: 0, width: ratio, height: 1), taken = o.filter { !$0.hidden && !$0.apart }.map { frame($0, in: unit) }
    let tries = [Spot.bottomRight, .topRight, .topLeft, .bottomLeft, .right, .left, .top, .bottom].map { placed(c, $0, ratio: ratio) }
    return tries.first { t in !taken.contains { $0.intersects(frame(t, in: unit)) } } ?? tries[0] }
  static func arranged(_ all: [CameraLook], _ s: Style, ratio: Double = 16.0 / 9) -> [CameraLook] {
    let live = all.indices.filter { !all[$0].hidden && !all[$0].apart }; guard !live.isEmpty else { return all }; var out = all; let n = Double(live.count)
    switch s {
    case .corners: for (i, k) in live.enumerated() { var c = out[k]; c.width = 0.22; out[k] = placed(c, [.bottomRight, .topRight, .topLeft, .bottomLeft][i % 4], ratio: ratio) }
    case .row, .column:
      let gap = s == .row ? margin : margin * ratio, room = 1 - gap * (n + 1), total = live.reduce(0.0) { $0 + (s == .row ? all[$1].ratio / ratio : 1) } // each as tall, or as wide, as the next
      let side = min(s == .row ? 0.30 : 0.24, s == .row ? room / total : 1); var at = 0.0
      let sizes = live.map { k -> Double in s == .row ? side * all[k].ratio / ratio : 0 }
      if s == .row { at = 1 - gap - sizes.reduce(0, +) - gap * (n - 1); for (i, k) in live.enumerated() { var c = out[k]; c.width = sizes[i]; c.x = at + sizes[i] / 2; c.y = 1 - margin * ratio - side / 2; at += sizes[i] + gap; out[k] = kept(c, ratio: ratio) } }
      else { var w = side; let tall = { (w: Double) in live.reduce(0.0) { $0 + w * ratio / all[$1].ratio } }; if tall(w) > room { w *= room / tall(w) }; at = gap
        for k in live { var c = out[k]; c.width = w; let h = height(c, ratio); c.x = 1 - margin - w / 2; c.y = at + h / 2; at += h + gap; out[k] = kept(c, ratio: ratio) } }
    case .whole: var c = out[live[0]]; c.shape = .wide; c.width = 1; c.x = 0.5; c.y = 0.5; out[live[0]] = kept(c, ratio: ratio); let first = out.remove(at: live[0]); out.insert(first, at: 0) // at the back, so the others stay in view
    }
    return out }

  /// Fixed places, like snapping windows: the game gets an area of its own and is never cut or covered.
  enum Split: String, Codable, CaseIterable { case over, left, right, top, bottom, sides
    var name: String { switch self { case .over: "Over the Game"; case .left: "Camera Left, Game Right"; case .right: "Game Left, Camera Right"; case .top: "Camera Above, Game Below"; case .bottom: "Game Above, Camera Below"; case .sides: "Cameras on Both Sides" } }
    var level: Bool { self == .top || self == .bottom } }
  struct Plan: Equatable { var game: CGRect, cells: [CGRect], bars: [CGRect] } // bars: the gaps that can be dragged
  static let shares = 0.12...0.5, usualShare = 0.28

  /// How large a camera's picture is when it fills a place without being squashed. What sticks out can be slid into view.
  static func cover(_ b: CGSize, ratio: Double, zoom: Double = 1) -> CGSize { let w = max(b.width, b.height * ratio) * max(1, zoom); return CGSize(width: w, height: w / max(0.1, ratio)) }
  /// Divides a window. `share` is what the cameras get. Several cameras share their side evenly. No camera: all of it is the game's.
  static func plan(_ s: Split, cameras n: Int, share: Double, in b: CGRect) -> Plan {
    guard s != .over, n > 0, b.width > 40, b.height > 40 else { return Plan(game: b, cells: [], bars: []) }
    let gap = max(4, min(b.width, b.height) * 0.012), k = min(max(share.isFinite ? share : usualShare, shares.lowerBound), shares.upperBound), i = b.insetBy(dx: gap, dy: gap)
    func stack(_ r: CGRect, _ n: Int, across: Bool) -> [CGRect] { let c = Double(n), w = across ? (r.width - gap * (c - 1)) / c : r.width, h = across ? r.height : (r.height - gap * (c - 1)) / c
      return (0..<n).map { CGRect(x: r.minX + (across ? Double($0) * (w + gap) : 0), y: r.minY + (across ? 0 : Double($0) * (h + gap)), width: w, height: h) } }
    let w = (i.width - gap) * k, h = (i.height - gap) * k
    switch s {
    case .left: return Plan(game: CGRect(x: i.minX + w + gap, y: i.minY, width: i.width - w - gap, height: i.height), cells: stack(CGRect(x: i.minX, y: i.minY, width: w, height: i.height), n, across: false), bars: [CGRect(x: i.minX + w, y: i.minY, width: gap, height: i.height)])
    case .right: return Plan(game: CGRect(x: i.minX, y: i.minY, width: i.width - w - gap, height: i.height), cells: stack(CGRect(x: i.maxX - w, y: i.minY, width: w, height: i.height), n, across: false), bars: [CGRect(x: i.maxX - w - gap, y: i.minY, width: gap, height: i.height)])
    case .top: return Plan(game: CGRect(x: i.minX, y: i.minY + h + gap, width: i.width, height: i.height - h - gap), cells: stack(CGRect(x: i.minX, y: i.minY, width: i.width, height: h), n, across: true), bars: [CGRect(x: i.minX, y: i.minY + h, width: i.width, height: gap)])
    case .bottom: return Plan(game: CGRect(x: i.minX, y: i.minY, width: i.width, height: i.height - h - gap), cells: stack(CGRect(x: i.minX, y: i.maxY - h, width: i.width, height: h), n, across: true), bars: [CGRect(x: i.minX, y: i.maxY - h - gap, width: i.width, height: gap)])
    case .sides:
      if n == 1 { return plan(.left, cameras: 1, share: share, in: b) }
      let e = (i.width - 2 * gap) * min(k, 0.4) / 2, l = stack(CGRect(x: i.minX, y: i.minY, width: e, height: i.height), (n + 1) / 2, across: false), r = stack(CGRect(x: i.maxX - e, y: i.minY, width: e, height: i.height), n / 2, across: false)
      return Plan(game: CGRect(x: i.minX + e + gap, y: i.minY, width: i.width - 2 * e - 2 * gap, height: i.height), cells: (0..<n).map { $0 % 2 == 0 ? l[$0 / 2] : r[$0 / 2] }, bars: [CGRect(x: i.minX + e, y: i.minY, width: gap, height: i.height), CGRect(x: i.maxX - e - gap, y: i.minY, width: gap, height: i.height)])
    case .over: return Plan(game: b, cells: [], bars: []) }
  }
  /// The share after the divider was dragged to a point.
  static func share(_ s: Split, at q: CGPoint, in b: CGRect) -> Double {
    let v: Double; switch s { case .left: v = (q.x - b.minX) / b.width; case .right: v = (b.maxX - q.x) / b.width; case .top: v = (q.y - b.minY) / b.height; case .bottom: v = (b.maxY - q.y) / b.height; case .sides: v = 2 * min(q.x - b.minX, b.maxX - q.x) / b.width; case .over: v = usualShare }
    return min(max(v, shares.lowerBound), shares.upperBound) }
  /// Which side a camera snaps to when it is let go here: only right at an edge, so that placing one near it stays easy.
  static func edge(_ q: CGPoint, in b: CGRect, reach: Double = 36) -> Split? {
    let d: [(Split, Double)] = [(.left, q.x - b.minX), (.right, b.maxX - q.x), (.top, q.y - b.minY), (.bottom, b.maxY - q.y)]; return d.min { $0.1 < $1.1 }.flatMap { $0.1 <= reach ? $0.0 : nil } }

  /// Where a window goes on another display: the same size if it fits, otherwise smaller in the same shape, in the middle.
  static func window(_ w: CGRect, on screen: CGRect) -> CGRect { let f = min(1, screen.width * 0.96 / max(1, w.width), screen.height * 0.96 / max(1, w.height)), s = CGSize(width: (w.width * f).rounded(), height: (w.height * f).rounded()); return CGRect(x: (screen.midX - s.width / 2).rounded(), y: (screen.midY - s.height / 2).rounded(), width: s.width, height: s.height) }

  /// Which devices may be laid over the game. Never the card the game comes from; a second capture card is fine, many use one for a big camera.
  static func offered(_ all: [Card], game: String?, used: Set<String>) -> [Card] {
    let cards = all.filter { $0.kind == .card }; return all.filter { c in c.id != game && !used.contains(c.id) && !(c.kind == .card && cards.count < 2) } }
}

/// What an iPhone going away means. macOS never says why, and a moment later it lists the phone again as if nothing had
/// happened. Starting it then would undo what the person just did on the phone.
struct PhoneManners {
  /// Seconds of real pictures since it was last switched on, and until when it may still come back alone.
  private(set) var played = 0; private var until = 0
  static let patience = 60, sure = 3
  /// The person switched it on, opened the app, or woke the Mac.
  mutating func asked(at s: Int) { played = 0; until = s + PhoneManners.patience }
  mutating func picture() { played += 1 }
  /// True: it was running and went away, so someone ended it. False: it was still starting, or the Mac slept; macOS also drops phones for a moment while it switches between two.
  func ended(at s: Int) -> Bool { played >= PhoneManners.sure }
  func mayReturn(at s: Int) -> Bool { s <= until }
}

/// Watches what a camera really delivers, once a second. "Running" is only what the system claims.
struct CameraWatch {
  enum Verdict: Equatable { case fine, black, silent }
  private var last = -1, still = 0, dark = 0, tries = 0, sinceTry = 0; private(set) var verdict = Verdict.fine
  /// `pictures` so far, and whether the newest is pure black. Returns true when the camera should be started anew.
  mutating func second(pictures: Int, black: Bool) -> Bool {
    if pictures == last { still += 1 } else { still = 0; tries = 0; dark = black ? dark + 1 : 0 }; last = pictures
    verdict = still >= 3 ? .silent : dark >= 3 ? .black : .fine; guard verdict == .silent else { sinceTry = 0; return false }
    sinceTry += 1; if sinceTry > [3, 6, 12, 30][min(tries, 3)] { sinceTry = 0; tries += 1; return true }; return false } // ever more patiently, but never giving up
}
