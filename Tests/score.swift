// score ours|apple <video or "scene"> [width height] : rebuild every odd frame from its neighbours, compare with the real one.
import AVFoundation
import Metal
import VideoToolbox

@main struct Score {
  static func load(_ path: String, _ n: Int, skip: Int) async throws -> [CVPixelBuffer] {
    let a = AVURLAsset(url: URL(fileURLWithPath: path)), t = try await a.loadTracks(withMediaType: .video)[0], r = try AVAssetReader(asset: a)
    let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferMetalCompatibilityKey as String: true])
    r.add(o); r.startReading(); var v: [CVPixelBuffer] = [], i = 0
    while v.count < n, let s = o.copyNextSampleBuffer() { if i >= skip, let b = CMSampleBufferGetImageBuffer(s) { v.append(b) }; i += 1 }
    r.cancelReading(); return v
  }
  static func main() async throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    let arg = CommandLine.arguments, apple = arg[1] == "apple", what = arg[2]
    let e = try Engine(shaders: String(contentsOfFile: "Sources/Shaders.metal", encoding: .utf8)), dev = e.device
    var frames: [CVPixelBuffer]
    if what == "scene" { let s = try Scene(device: dev, width: Int(arg[3])!, height: Int(arg[4])!); frames = (0..<25).map { s.frame(40 + Double($0) * 0.5) } }
    else if what == "cut" { let s = try Scene(device: dev, width: 1920, height: 1080); frames = [s.frame(10), s.frame(10), s.frame(9000)] }
    else { frames = try await load(what, 41, skip: arg.count > 3 ? Int(arg[3])! : 60) }
    let w = CVPixelBufferGetWidth(frames[0]), h = CVPixelBufferGetHeight(frames[0]), bpr = w * 4
    func shared() -> MTLBuffer { dev.makeBuffer(length: bpr * h, options: .storageModeShared)! }
    func copy(_ t: MTLTexture, _ b: MTLBuffer, _ cb: MTLCommandBuffer) {
      let k = cb.makeBlitCommandEncoder()!
      k.copy(from: t, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1), to: b, destinationOffset: 0, destinationBytesPerRow: bpr, destinationBytesPerImage: bpr * h); k.endEncoding()
    }
    func psnr(_ a: MTLBuffer, _ f: (Int) -> Int) -> Double { // green channel
      let p = a.contents().assumingMemoryBound(to: UInt8.self); var s = 0; for i in stride(from: 1, to: bpr * h, by: 4) { let d = Int(p[i]) - f(i); s += d * d }
      return s == 0 ? 99 : 10 * log10(255 * 255 / (Double(s) / Double(w * h)))
    }
    var rgb: [MTLBuffer] = []; let conv = try Engine(shaders: String(contentsOfFile: "Sources/Shaders.metal", encoding: .utf8))
    for f in frames { let cb = conv.queue.makeCommandBuffer()!, b = shared(), r = conv.process(f, into: cb, generate: false)!; 
      let k = cb.makeBlitCommandEncoder()!; k.endEncoding(); copy(r.frame, b, cb); cb.commit(); cb.waitUntilCompleted(); rgb.append(b) }
    var cuts: [Double] = []; var mids: [MTLBuffer] = [], ms: [Double] = []
    if !apple {
      // Copy in a second command buffer so the timing is only the live work.
      for i in stride(from: 0, to: frames.count, by: 2) {
        let cb = e.queue.makeCommandBuffer()!, r = e.process(frames[i], into: cb, generate: true)!; cb.commit(); cb.waitUntilCompleted()
        if let m = r.mid { cuts.append(e.cutShare); ms.append((cb.gpuEndTime - cb.gpuStartTime) * 1e3); let b = shared(), c2 = e.queue.makeCommandBuffer()!; copy(m, b, c2); c2.commit(); c2.waitUntilCompleted(); mids.append(b) }
      }
    } else {
      let cfg = VTFrameRateConversionConfiguration(frameWidth: w, frameHeight: h, usePrecomputedFlow: false, qualityPrioritization: .normal, revision: .revision1)!, p = VTFrameProcessor(); try p.startSession(configuration: cfg)
      var tr: VTPixelTransferSession!; VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &tr)
      func make(_ d: [String: Any], _ f: OSType) -> CVPixelBuffer { var d = d; for k in [kCVPixelBufferPixelFormatTypeKey, kCVPixelBufferWidthKey, kCVPixelBufferHeightKey] { d.removeValue(forKey: k as String) }
        d[kCVPixelBufferIOSurfacePropertiesKey as String] = [String: Any](); var b: CVPixelBuffer!; CVPixelBufferCreate(nil, w, h, f, d as CFDictionary, &b); return b }
      func half(_ i: Int) -> CVPixelBuffer { // our own RGB, so both methods start from identical pixels
        let b = make(cfg.sourcePixelBufferAttributes, kCVPixelFormatType_64RGBAHalf); CVPixelBufferLockBaseAddress(b, []); let s = rgb[i].contents().assumingMemoryBound(to: UInt8.self), r = CVPixelBufferGetBytesPerRow(b)
        for y in 0..<h { let d = CVPixelBufferGetBaseAddress(b)!.advanced(by: y * r).assumingMemoryBound(to: Float16.self); for x in 0..<w { let q = (y * w + x) * 4; d[x*4] = Float16(s[q+2]) / 255; d[x*4+1] = Float16(s[q+1]) / 255; d[x*4+2] = Float16(s[q]) / 255; d[x*4+3] = 1 } }
        CVPixelBufferUnlockBaseAddress(b, []); return b }
      var a = half(0)
      for i in stride(from: 2, to: frames.count, by: 2) {
        let b = half(i), o = make(cfg.destinationPixelBufferAttributes, kCVPixelFormatType_64RGBAHalf), t = { (x: Int) in CMTime(value: Int64(x), timescale: 60) }
        let prm = VTFrameRateConversionParameters(sourceFrame: .init(buffer: a, presentationTimeStamp: t(i-2))!, nextFrame: .init(buffer: b, presentationTimeStamp: t(i))!, opticalFlow: nil, interpolationPhase: [0.5], submissionMode: i == 2 ? .random : .sequential, destinationFrames: [.init(buffer: o, presentationTimeStamp: t(i-1))!])!
        let s = DispatchTime.now().uptimeNanoseconds; _ = try await p.process(parameters: prm); ms.append(Double(DispatchTime.now().uptimeNanoseconds - s) / 1e6)
        CVPixelBufferLockBaseAddress(o, .readOnly); let m = shared(), d = m.contents().assumingMemoryBound(to: UInt8.self), r = CVPixelBufferGetBytesPerRow(o)
        for y in 0..<h { let q = CVPixelBufferGetBaseAddress(o)!.advanced(by: y * r).assumingMemoryBound(to: Float16.self); for x in 0..<w { for (c, k) in [(2, 0), (1, 1), (0, 2)] { d[(y*w+x)*4+c] = UInt8(max(0, min(255, Float(q[x*4+k]) * 255 + 0.5))) }; d[(y*w+x)*4+3] = 255 } }
        CVPixelBufferUnlockBaseAddress(o, .readOnly); mids.append(m); a = b
      }
      p.endSession()
    }
    if !apple { print(String(format: "  cut signal max %.3f", cuts.max() ?? 0)) }
    if what == "cut" { let d = psnr(mids[0]) { Int(rgb[0].contents().assumingMemoryBound(to: UInt8.self)[$0]) }; print(String(format: "scene cut: holds the old picture, %.0f dB  %@", d, d > 45 ? "PASS" : "FAIL")); exit(d > 45 ? 0 : 1) }
    var ours: [Double] = [], rep: [Double] = [], mix: [Double] = []
    for (j, m) in mids.enumerated() {
      let i = j * 2 + 1; func u(_ k: Int) -> UnsafeMutablePointer<UInt8> { rgb[k].contents().assumingMemoryBound(to: UInt8.self) }; let a = u(i-1), t = u(i), b = u(i+1)
      let r = psnr(rgb[i-1]) { Int(t[$0]) }; if r > 60 { continue } // a still picture proves nothing
      rep.append(r); ours.append(psnr(m) { Int(t[$0]) })
      var s = 0; for q in stride(from: 1, to: bpr * h, by: 4) { let d = (Int(a[q]) + Int(b[q]) + 1) / 2 - Int(t[q]); s += d * d }; mix.append(10 * log10(255 * 255 / (Double(max(s, 1)) / Double(w * h))))
    }
    guard !ours.isEmpty else { print("no moving frames"); return }
    let avg = { (v: [Double]) in v.reduce(0, +) / Double(v.count) }, st = ms.dropFirst(2).sorted()
    print(String(format: "%@ %@ %dx%d  made %.2f dB (worst %.2f) | blend %.2f | repeat %.2f | time p50 %.2f max %.2f ms  pairs %d", arg[1], (what as NSString).lastPathComponent, w, h, avg(ours), ours.min()!, avg(mix), avg(rep), st[st.count/2], st.last!, ours.count))
    defer { if let k = arg.firstIndex(of: "--min"), avg(ours) < Double(arg[k+1])! { print("FAIL: below \(arg[k+1]) dB"); exit(1) } }
    if let k = arg.firstIndex(of: "--png") { let j = mids.count / 2
      for (n, b) in [("made", mids[j]), ("true", rgb[j*2+1])] {
        let c = CGContext(data: b.contents(), width: w, height: h, bitsPerComponent: 8, bytesPerRow: bpr, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arg[k+1] + "-\(n).png") as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d) } }
  }
}
