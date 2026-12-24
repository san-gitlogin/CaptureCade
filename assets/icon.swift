// Draws the app icon: a screen with one frame catching up behind another.
import AppKit
let S = 1024.0, img = NSImage(size: NSSize(width: S, height: S)); img.lockFocus(); let c = NSGraphicsContext.current!.cgContext
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
c.addPath(tile); c.clip(); c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0.17, alpha: 1), CGColor(gray: 0.05, alpha: 1)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
// Each frame hides the ones behind it, so no lines cross.
func frame(_ x: Double, _ y: Double, line: Double, fill: CGColor) { let r = CGRect(x: x, y: y, width: 496, height: 310), p = CGPath(roundedRect: r, cornerWidth: 54, cornerHeight: 54, transform: nil)
  c.addPath(p); c.setFillColor(fill); c.fillPath(); if line > 0 { c.addPath(p); c.setStrokeColor(CGColor(gray: line, alpha: 1)); c.setLineWidth(18); c.strokePath() } }
frame(200, 453, line: 0.36, fill: CGColor(gray: 0.13, alpha: 1)); frame(264, 357, line: 0.62, fill: CGColor(gray: 0.13, alpha: 1))
frame(328, 261, line: 0, fill: CGColor(red: 1, green: 0.72, blue: 0.30, alpha: 1))
let t = CGMutablePath(); t.move(to: CGPoint(x: 533, y: 340)); t.addLine(to: CGPoint(x: 533, y: 492)); t.addLine(to: CGPoint(x: 662, y: 416)); t.closeSubpath()
c.addPath(t); c.setFillColor(CGColor(gray: 0.08, alpha: 1)); c.setStrokeColor(CGColor(gray: 0.08, alpha: 1)); c.setLineWidth(26); c.setLineJoin(.round); c.drawPath(using: .fillStroke)
img.unlockFocus(); let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!; try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
