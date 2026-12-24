// Draws the app icon: the HDMI port every console has, lit from inside, because here the port becomes the screen.
// swiftc assets/icon.swift -o build/icon && build/icon assets/AppIcon.icns docs/assets/icon.png
import AppKit
import SwiftUI
let space = CGColorSpace(name: CGColorSpace.displayP3)!
func col(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, a])! }
func fade(_ c: [CGColor], _ l: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: space, colors: c as CFArray, locations: l)! }
/// Wide on top, corners cut in at the bottom.
func port(_ r: CGRect, cut: Double, drop: Double, round: Double) -> CGPath {
  let p = [CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.maxX, y: r.minY + drop), CGPoint(x: r.maxX - cut, y: r.minY), CGPoint(x: r.minX + cut, y: r.minY), CGPoint(x: r.minX, y: r.minY + drop)]
  let m = CGMutablePath(); m.move(to: CGPoint(x: r.midX, y: r.maxY)); for i in 1...6 { m.addArc(tangent1End: p[i % 6], tangent2End: p[(i + 1) % 6], radius: round) }; m.closeSubpath(); return m }
func pill(_ r: CGRect) -> CGPath { CGPath(roundedRect: r, cornerWidth: r.height / 2, cornerHeight: r.height / 2, transform: nil) }

/// The two smallest sizes get a bigger port on whole pixels and no fine shading: detail there is only dirt.
func image(_ n: Int) -> CGImage {
  let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!, k = Double(n) / 1024, small = n <= 32
  c.scaleBy(x: k, y: k)
  let box = small ? CGRect(x: 64, y: 64, width: 896, height: 896) : CGRect(x: 100, y: 100, width: 824, height: 824), tile = SwiftUI.RoundedRectangle(cornerRadius: box.width * 0.225, style: .continuous).path(in: box).cgPath
  c.saveGState(); if !small { c.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k, color: col(0, 0, 0, 0.32)) } // shadows ignore the scale above
  c.addPath(tile); c.setFillColor(col(0.99, 0.46, 0.28)); c.fillPath(); c.restoreGState()
  c.addPath(tile); c.clip()
  c.drawLinearGradient(fade([col(1, 0.79, 0.36), col(1, 0.50, 0.25), col(0.91, 0.18, 0.37)], [0, 0.5, 1]), start: CGPoint(x: 512, y: box.maxY), end: CGPoint(x: 512, y: box.minY), options: [])
  let r = small ? CGRect(x: 192, y: 320, width: 640, height: 384) : CGRect(x: 206, y: 312, width: 612, height: 384), cut = small ? 96.0 : 92.0, drop = small ? 160.0 : 158.0, hole = port(r, cut: cut, drop: drop, round: small ? 40 : 46)
  if !small { // light catching the lower lip, so the port sits in the surface
    c.saveGState(); c.translateBy(x: 0, y: -7); c.addPath(hole); c.setFillColor(col(1, 0.78, 0.62, 0.55)); c.fillPath(); c.restoreGState() }
  c.saveGState(); c.addPath(hole); c.clip(); c.drawLinearGradient(fade([col(0.07, 0.03, 0.07), col(0.17, 0.05, 0.11)], [0, 1]), start: CGPoint(x: 512, y: r.maxY), end: CGPoint(x: 512, y: r.minY), options: [])
  let bar = small ? CGRect(x: 320, y: 512, width: 384, height: 64) : CGRect(x: 334, y: 494, width: 356, height: 70)
  if !small { // the contacts glow
    c.setShadow(offset: .zero, blur: 90 * k, color: col(1, 0.45, 0.25, 0.95)) }
  c.addPath(pill(bar)); c.setFillColor(col(1, 0.90, 0.70)); c.fillPath(); c.restoreGState()
  return c.makeImage()!
}
func save(_ i: CGImage, _ path: String) { let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(d, i, nil); CGImageDestinationFinalize(d) }
@main struct Main { static func main() throws {
  let set = FileManager.default.temporaryDirectory.appendingPathComponent("SC-\(getpid()).iconset"); try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: set) }
  for s in [16, 32, 128, 256, 512] { save(image(s), set.appendingPathComponent("icon_\(s)x\(s).png").path); save(image(s * 2), set.appendingPathComponent("icon_\(s)x\(s)@2x.png").path) }
  let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); p.arguments = ["-c", "icns", set.path, "-o", CommandLine.arguments[1]]; try p.run(); p.waitUntilExit(); save(image(512), CommandLine.arguments[2]) } }
