// Photographs a window of a process, also outside the screen: photo <pid> <window title> <file.png> [scale]
import AppKit
import ScreenCaptureKit
let a = CommandLine.arguments, app = NSApplication.shared; app.setActivationPolicy(.prohibited)
Task { @MainActor in do {
  let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
  guard let w = c.windows.filter({ $0.owningApplication?.processID == Int32(a[1]) && ($0.title ?? "") == a[2] }).max(by: { $0.frame.width < $1.frame.width }) else { print("no window \(a[2]); there are: \(c.windows.filter { $0.owningApplication?.processID == Int32(a[1]) }.map { "\($0.title ?? "-") \($0.frame)" })"); exit(1) }
  let g = SCStreamConfiguration(), k = a.count > 4 ? Double(a[4])! : 2; g.width = Int(w.frame.width * k); g.height = Int(w.frame.height * k); g.colorSpaceName = CGColorSpace.sRGB; g.showsCursor = false; g.ignoreShadowsSingleWindow = true; g.captureResolution = .best
  let i = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: g)
  try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3])); print("\(a[3]) \(i.width)x\(i.height)"); exit(0) } catch { print(error.localizedDescription); exit(1) } }
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(1) }; app.run()
