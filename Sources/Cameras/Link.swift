import Foundation
import IOSurface

/// What the app and its camera helper say to each other. Pictures travel as shared memory: nothing is copied.
let cameraHelper = "local.siliconcapture.cameras"
@objc protocol CameraWork { func begin(_ id: String); func end(_ id: String); func effects() }
@objc protocol CameraNews { func picture(_ id: String, _ s: IOSurface, shown: @escaping () -> Void); func state(_ id: String, _ s: String) }
