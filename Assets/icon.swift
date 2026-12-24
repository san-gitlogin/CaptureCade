// Draws the app icon: a screen with one frame catching up behind another.
import AppKit
let S = 1024.0, img = NSImage(size: NSSize(width: S, height: S)); img.lockFocus(); let c = NSGraphicsContext.current!.cgContext
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
c.addPath(tile); c.clip(); c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0.17, alpha: 1), CGColor(gray: 0.05, alpha: 1)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
func frame(_ x: Double, _ y: Double, _ w: Double, _ col: CGColor, fill: Bool) { let p = CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: w * 9 / 16), cornerWidth: 40, cornerHeight: 40, transform: nil); c.addPath(p); if fill { c.setFillColor(col); c.fillPath() } else { c.setStrokeColor(col); c.setLineWidth(20); c.strokePath() } }
let amber = CGColor(red: 1, green: 0.72, blue: 0.30, alpha: 1)
frame(228, 470, 440, CGColor(gray: 1, alpha: 0.30), fill: false); frame(292, 410, 440, CGColor(gray: 1, alpha: 0.55), fill: false)
frame(356, 330, 440, amber, fill: true)
img.unlockFocus(); let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!; try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
