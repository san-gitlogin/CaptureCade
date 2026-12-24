// Prints the window number of a process, for screenshots. Asks for no permission.
import CoreGraphics
import Foundation
guard CGPreflightScreenCaptureAccess() else { print("none"); exit(0) }
let pid = Int(CommandLine.arguments[1])!
for w in CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as! [[String: Any]] where w[kCGWindowOwnerPID as String] as? Int == pid { print(w[kCGWindowNumber as String]!); break }
