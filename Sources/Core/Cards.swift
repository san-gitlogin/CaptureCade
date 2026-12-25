import Foundation

/// What we know about a video device before opening it.
struct Card: Equatable, Identifiable {
  let id: String, name: String
  var vendor = 0, product = 0
  var isPhoneOrBuiltIn = false, isVirtual = false
  /// An iPhone used as a camera, and whether it is paused there. A Mac takes the picture of one iPhone at a time.
  var isPhone = false, isPaused = false
  enum Kind { case card, unsure, never }

  /// macOS offers iPhones, webcams and virtual cameras in the same list as capture cards.
  var kind: Kind {
    if isPhoneOrBuiltIn { return .never }
    let n = name.lowercased()
    if ["facecam", "webcam", "brio", "c920", "c922", "kiyo", "streamcam", "insta360", "obsbot", "facetime"].contains(where: n.contains) { return .never }
    if isVirtual { return .never }
    if Card.vendors.contains(vendor) { return .card }
    if ["capture", "hdmi", "cam link", "game link", "live gamer", "hd60", "4k60", "4k x", "4k s", "magewell", "shadowcast", "ripsaw", "ultrastudio", "usb video", "usb3 video", "usb3. 0", "av to usb", "ezcap", "usb3.0 video"].contains(where: n.contains) { return .card }
    return .unsure
  }
  /// The part of a USB sound device's model that names the same piece of hardware: "V-Z632:345F:2130".
  func matches(soundModel: String, name soundName: String) -> Bool {
    vendor != 0 && soundModel.uppercased().hasSuffix(String(format: ":%04X:%04X", vendor, product)) || soundName == name
  }
  // Elgato, AVerMedia, MacroSilicon (nearly every low-cost card), Magewell, Blackmagic, Genki.
  static let vendors: Set<Int> = [0x0fd9, 0x07ca, 0x534d, 0x345f, 0x2935, 0x1edb]

  /// MacroSilicon MS2109 announces its 48 kHz stereo sound as 96 kHz mono (Linux carries the same correction).
  func soundIsMislabelledStereo(channels: Int, rate: Double) -> Bool { channels == 1 && rate == 96000 && (vendor == 0x534d || kind == .card) }

  /// "UVC Camera VendorID_21325 ProductID_8457" on macOS.
  static func ids(from model: String) -> (Int, Int) {
    func number(after k: String) -> Int { model.range(of: k).map { Int(model[$0.upperBound...].prefix { $0.isNumber }) ?? 0 } ?? 0 }
    return (number(after: "VendorID_"), number(after: "ProductID_"))
  }
}

/// One size, rate and pixel layout a card offers. `format` and `range` point back into the device's own list.
struct Mode: Equatable {
  var width: Int, height: Int, rate: Double, code: String, format = 0, range = 0
  var label: String { "\(sizeName)  \(Int(rate.rounded())) fps" }
  var sizeName: String { width * 9 == height * 16 ? (height == 2160 ? "4K" : "\(height)p") : "\(width) × \(height)" }

  /// The menu leaves out sizes no console sends and rates that stutter with 60 Hz.
  var worthOffering: Bool { let t = 60 / rate; return height >= 480 && rate > 23 && (width * 9 == height * 16 || width == 720) && (rate > 60.5 || abs(t - t.rounded()) < 0.02) }
  /// Some cards take any rate between two limits instead of a list. Their highest, say 70, would stutter with a console's 60.
  static func rates(from low: Double, to high: Double) -> [Double] {
    guard high - low > high * 0.01 else { return [high] }
    let usual = [240.0, 120, 60, 50, 30, 25].filter { $0 >= low * 0.999 && $0 <= high * 1.001 }; return usual.isEmpty ? [high] : usual
  }
  private static let layouts: [String: Double] = ["yuvs": 4, "2vuy": 4, "yuvf": 4, "420v": 3, "420f": 3, "x420": 2, "BGRA": 1]
  /// Best first. The rest are kept as fallbacks, because some cards list modes they cannot deliver.
  static func ranked(_ all: [Mode]) -> [Mode] {
    func key(_ m: Mode) -> [Double] {
      let shape = abs(Double(m.width) / Double(m.height) - 16.0 / 9) < 0.02       // consoles send 16:9; other shapes are stretched by the card
      let detailed = m.height >= 1080 && m.rate >= 23                             // a raw 1080p mode at 5 fps is no use
      let layout = Mode.layouts[m.code] ?? 0 // full colour detail first, compressed last
      let turns = 60 / m.rate, even = abs(turns - max(1, turns.rounded())) < 0.02 || m.rate > 60 // consoles send 60: 50 or 25 would stutter forever
      return [shape ? 1 : 0, detailed ? 1 : 0, even ? 1 : 0, m.rate >= 47 ? 1 : 0, Double(min(m.width * m.height, 3840 * 2160)), min(m.rate, 60).rounded(), layout, -m.rate]
    }
    return all.filter { $0.rate >= 14 && $0.width >= 320 }.map { ($0, key($0)) }.sorted { a, b in
      for (x, y) in zip(a.1, b.1) where x != y { return x > y }; return false }.map(\.0)
  }
  /// One entry per size and rate, for the menu.
  static func choices(_ all: [Mode]) -> [Mode] {
    var seen = Set<String>(); return ranked(all).filter { seen.insert($0.label).inserted }
      .sorted { ($0.width * $0.height, $0.rate) > ($1.width * $1.height, $1.rate) }
  }
}

/// What to do about the system's two questions. Each can be answered, refused or still open, in any combination.
enum Access { case yes, no, open
  enum Step: Equatable { case go, askCamera, askMicrophone, blocked }
  /// Without the camera there is no picture. Without the microphone the game still plays, silently, with a hint.
  static func next(camera: Access, microphone: Access) -> Step { camera == .no ? .blocked : camera == .open ? .askCamera : microphone == .open ? .askMicrophone : .go }
}

/// How the card reaches this device. A USB 2 link rules out 1080p at 60; what helps depends on where the slow part is.
enum Link { case fast, slowHub, slowDirect
  /// `speed` is the system's number (2 and below is USB 2). In `location` every hexadecimal digit after the first two is
  /// a port on the way: one digit means the card sits in the computer itself, more mean a hub or dock in between.
  static func from(speed: Int, location: UInt32) -> Link { speed > 2 ? .fast : location & 0x000F_FFFF == 0 ? .slowDirect : .slowHub }
}
