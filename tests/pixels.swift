// Every pixel layout a card can send must come out as the same picture, at every size; and new pictures must be right.
import AVFoundation
import CoreImage
import Metal
var bad = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok  " : "  FAIL", what); if !ok { bad += 1 } }
@main struct Main {
  static let shaders = try! String(contentsOfFile: "Sources/Core/Shaders.metal", encoding: .utf8)
  static func bytes(_ e: Engine, _ t: MTLTexture) -> [UInt8] {
    let w = t.width, h = t.height, b = e.device.makeBuffer(length: w * h * 4, options: .storageModeShared)!, c = e.queue.makeCommandBuffer()!, k = c.makeBlitCommandEncoder()!
    k.copy(from: t, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1), to: b, destinationOffset: 0, destinationBytesPerRow: w * 4, destinationBytesPerImage: w * h * 4); k.endEncoding(); c.commit(); c.waitUntilCompleted()
    var o = [UInt8](repeating: 0, count: w * h * 4); if t.pixelFormat == .rgb10a2Unorm { let p = b.contents().assumingMemoryBound(to: UInt32.self); for i in 0..<w * h { let v = p[i]; o[i*4] = UInt8((v >> 20 & 1023) * 255 / 1023); o[i*4+1] = UInt8((v >> 10 & 1023) * 255 / 1023); o[i*4+2] = UInt8((v & 1023) * 255 / 1023) } } else { memcpy(&o, b.contents(), o.count) }
    return o }
  static func psnr(_ a: [UInt8], _ b: [UInt8]) -> Double { var s = 0; a.withUnsafeBufferPointer { a in b.withUnsafeBufferPointer { b in for i in stride(from: 0, to: a.count, by: 4) { for c in 0..<3 { let d = Int(a[i+c]) - Int(b[i+c]); s += d * d } } } }; return 10 * log10(65025 / max(1e-6, Double(s) / Double(a.count / 4 * 3))) }
  static func main() throws {
    setvbuf(stdout, nil, _IOLBF, 0); let e = try Engine(shaders: shaders)
    func take(_ e: Engine, _ b: CVPixelBuffer, fit: (Int, Int)? = nil, motion: Bool = false) -> (Engine.Motion, Double) { let c = e.queue.makeCommandBuffer()!, m = e.take(b, into: c, fit: fit, motion: motion)!; c.commit(); c.waitUntilCompleted(); precondition(c.error == nil, "\(c.error!)"); return (m, (c.gpuEndTime - c.gpuStartTime) * 1e3) }
    print("Layouts")
    for (n, c, s) in [("YUY2", kCVPixelFormatType_422YpCbCr8_yuvs, [(1920, 1080), (1280, 720), (720, 480), (3840, 2160)]), ("UYVY", kCVPixelFormatType_422YpCbCr8, [(1920, 1080), (720, 576)]), ("NV12", kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, [(1920, 1080), (2560, 1440), (3840, 2160)]), ("P010", kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, [(1920, 1080), (3840, 2160)]), ("BGRA", kCVPixelFormatType_32BGRA, [(1920, 1080)])] {
      for (w, h) in s { let sc = try Scene(device: e.device, width: w, height: h, code: c), p = psnr(bytes(e, take(e, sc.frame(40)).0.to.rgb), sc.truth(40)); check(p > (c == kCVPixelFormatType_32BGRA ? 60 : 34), String(format: "%@ %dx%d: %.1f dB", n, w, h, p)) } }
    let nv = try Scene(device: e.device, width: 1920, height: 1080), truth = nv.truth(40)
    e.fullRange = true; let f = psnr(bytes(e, take(e, nv.frame(40, full: true)).0.to.rgb), truth); e.fullRange = false; check(f > 34, String(format: "computer-range signal: %.1f dB", f))
    print("The stream window: a layer of the system must show the same colours as the player's picture")
    do { let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
      func system(_ b: CVPixelBuffer) -> [UInt8] { let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b); var o = [UInt8](repeating: 0, count: w * h * 4); CIContext(options: nil).render(CIImage(cvPixelBuffer: b), toBitmap: &o, rowBytes: w * 4, bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .BGRA8, colorSpace: sRGB); return o }
      for (n, code) in [("YUY2", kCVPixelFormatType_422YpCbCr8_yuvs), ("NV12", kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)] { let sc = try Scene(device: e.device, width: 1920, height: 1080, code: code), b = sc.frame(40)
        for (k, v) in [(kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_601_4), (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2), (kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2)] { CVBufferSetAttachment(b, k, v, .shouldPropagate) } // as cards label it
        CVBufferSetAttachment(b, kCVImageBufferCGColorSpaceKey, CGColorSpace(name: CGColorSpace.itur_709)!, .shouldPropagate); if n == "NV12" { CVBufferSetAttachment(b, kCVImageBufferICCProfileKey, CGColorSpace(name: CGColorSpace.itur_709)!.copyICCData()!, .shouldPropagate) } // and this wins over the rest
        let mine = bytes(e, take(e, b).0.to.rgb), before = psnr(system(b), mine); Engine.label(b, .automatic); let after = psnr(system(b), mine); check(after > 34 && after > before + 6, String(format: "%@: %.1f dB, unlabelled it was %.1f", n, after, before)) } }
    print("Smaller window: 4K reduced once, checked against a high-quality reduction")
    do { let sc = try Scene(device: e.device, width: 3840, height: 2160), m = take(e, sc.frame(40), fit: (1920, 1080)).0; check(m.to.rgb.width == 1920, "works at 1920 instead of 3840"); let big = sc.truth(40); var box = [UInt8](repeating: 255, count: 1920 * 1080 * 4)
      for y in 0..<1080 { for x in 0..<1920 { for c in 0..<3 { var s = 0; for (i, j) in [(0, 0), (1, 0), (0, 1), (1, 1)] { s += Int(big[((2*y+j)*3840 + 2*x+i)*4 + c]) }; box[(y*1920+x)*4+c] = UInt8((s + 2) / 4) } } }; let p = psnr(bytes(e, m.to.rgb), box); check(p > 38, String(format: "%.1f dB", p)) }
    print("New pictures against the true ones (1080p game scene, one 30 fps step)")
    for t in [0.25, 0.5, 0.75] { let g = try Engine(shaders: shaders); var worst = 99.0, cost: [Double] = []; for k in 0..<4 { let a = 40.0 + Double(k) * 2; g.forget(); _ = take(g, nv.frame(a), motion: true); let (m, ms) = take(g, nv.frame(a + 2), motion: true); let c = g.queue.makeCommandBuffer()!, x = g.picture(m, at: t, in: c); c.commit(); c.waitUntilCompleted(); cost.append(ms + (c.gpuEndTime - c.gpuStartTime) * 1e3); worst = min(worst, psnr(bytes(g, x), nv.truth(a + 2 * t))) }
      let blend = zip(nv.truth(40), nv.truth(42)).map { UInt8(Double($0) * (1 - t) + Double($1) * t) }; check(worst > 34, String(format: "at %.2f: %.1f dB (mixing the two would give %.1f), %.1f ms of GPU", t, worst, psnr(blend, nv.truth(40 + 2 * t)), cost.sorted()[1])) }
    do { // the parts of the screen that must not shimmer: crosshair and HUD, with the world moving behind them
      func part(_ a: [UInt8], _ x: Int, _ y: Int, _ w: Int, _ h: Int) -> [UInt8] { (y..<y+h).flatMap { j in a[(j*1920+x)*4..<(j*1920+x+w)*4] } }
      var cross = 99.0, hud = 99.0; for k in 0..<4 { let g = try Engine(shaders: shaders), a = 40.0 + Double(k) * 2; _ = take(g, nv.frame(a), motion: true); let m = take(g, nv.frame(a + 2), motion: true).0, c = g.queue.makeCommandBuffer()!, x = g.picture(m, at: 0.5, in: c); c.commit(); c.waitUntilCompleted(); let b = bytes(g, x), t = nv.truth(a + 1)
        if k == 0, let o = ProcessInfo.processInfo.environment["SC_CROP"] { try Data(part(b, 910, 490, 100, 100) + part(t, 910, 490, 100, 100)).write(to: URL(fileURLWithPath: o)) }
        cross = min(cross, psnr(part(b, 910, 490, 100, 100), part(t, 910, 490, 100, 100))); hud = min(hud, psnr(part(b, 70, 840, 370, 170), part(t, 70, 840, 370, 170))) }
      check(cross > 30 && hud > 28, String(format: "around the crosshair %.1f dB, around the HUD %.1f dB", cross, hud)) }
    do { let g = try Engine(shaders: shaders); _ = take(g, nv.frame(10), motion: true); let m = take(g, nv.frame(9000), motion: true).0, c = g.queue.makeCommandBuffer()!, x = g.picture(m, at: 0.4, in: c); c.commit(); c.waitUntilCompleted(); check(psnr(bytes(g, x), nv.truth(10)) > 34, "scene cut: keeps a whole picture, never a mixture") }
    print("Enlarging 1080p to 2560x1440, GPU time")
    do { let m = take(e, nv.frame(40)).0; for best in [true, false] { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 2560, height: 1440, mipmapped: false); d.usage = [.renderTarget, .shaderWrite]; d.storageMode = .private; let o = e.device.makeTexture(descriptor: d)!; var v: [Double] = []
      for _ in 0..<40 { let c = e.queue.makeCommandBuffer()!; e.show(m.to.rgb, on: o, in: c, shape: 16.0/9, best: best); c.commit(); c.waitUntilCompleted(); v.append((c.gpuEndTime - c.gpuStartTime) * 1e3); usleep(4000) }; let q = v.sorted(); print(String(format: "       %@: %.2f ms", best ? "MetalFX" : "light  ", q[20])) } }
    print("Looking for repeats")
    let y = try Scene(device: e.device, width: 1920, height: 1080, code: kCVPixelFormatType_422YpCbCr8_yuvs), a = y.frame(5), b = y.frame(5), c = y.frame(5.5); var ref = [UInt8](repeating: 0, count: 135 * 3840)
    func look(_ x: CVPixelBuffer) -> SCLook { CVPixelBufferLockBaseAddress(x, .readOnly); defer { CVPixelBufferUnlockBaseAddress(x, .readOnly) }; let p = CVPixelBufferGetBaseAddress(x)!.assumingMemoryBound(to: UInt8.self); if ref[1] == 0 { sc_keep(p, CVPixelBufferGetBytesPerRow(x), 3840, 1080, 8, 0, &ref) }; return sc_look(p, CVPixelBufferGetBytesPerRow(x), 3840, 1080, 8, 0, 2, 0, false, ref) }
    _ = look(a); let same = look(b).changed, moved = look(c).changed, s = DispatchTime.now().uptimeNanoseconds; for _ in 0..<100 { _ = look(c) }; check(same == 0 && moved > 5000, "the same picture: \(same) differences; a moved one: \(moved); " + String(format: "%.0f microseconds to tell", Double(DispatchTime.now().uptimeNanoseconds - s) / 1e5))
    print(bad == 0 ? "PIXELS PASS" : "PIXELS FAIL: \(bad)"); exit(bad == 0 ? 0 : 1)
  }
}
