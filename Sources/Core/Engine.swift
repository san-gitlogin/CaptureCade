import CoreVideo
import Foundation
import Metal
import MetalFX

/// All pixel work. Nothing here touches the CPU: the card's memory is read by the GPU directly.
final class Engine {
  // Two threads use this class and share nothing: `take`, `forget`, `fullRange` belong to the capture thread; `picture` and `show` to the screen thread.
  enum Colours: Int { case automatic, hd, older }          // BT.709 or BT.601, when a card labels its signal wrongly
  enum Dynamic { case standard, pq, hlg }
  final class Frame { fileprivate(set) var rgb: MTLTexture, luma: [MTLTexture]; init(_ r: MTLTexture, _ l: [MTLTexture]) { rgb = r; luma = l } }
  /// The newest picture and how it moved from the one before. `flow` is nil when there is nothing to fill in.
  struct Motion { let from: Frame?, to: Frame, flow: MTLTexture?, cut: MTLBuffer?, dynamic: Dynamic }

  static let layouts: [OSType] = [kCVPixelFormatType_422YpCbCr8_yuvs, kCVPixelFormatType_422YpCbCr8, kCVPixelFormatType_422YpCbCr8FullRange, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                  kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_32BGRA]
  static func readable(_ b: CVPixelBuffer) -> Bool { layouts.contains(CVPixelBufferGetPixelFormatType(b)) && CVPixelBufferGetIOSurface(b) != nil && CVPixelBufferGetWidth(b) <= 16384 && CVPixelBufferGetHeight(b) <= 16384 }
  let device: MTLDevice, queue: MTLCommandQueue
  /// Set when pixels darker than video black keep turning up: the card sends full range whatever its label says.
  var fullRange = false
  private var cache: CVMetalTextureCache!
  private var compute: [String: MTLComputePipelineState] = [:]
  private var shape = [0, 0, 0, 0], frames: [Frame] = [], flows: [(MTLTexture, MTLBuffer)] = [], raw: [MTLTexture] = [], clean: [MTLTexture] = []
  private var index = 0, last: Frame?
  private var middle: MTLTexture?, scaler: MTLFXSpatialScaler?, scaled: MTLTexture?

  init(shaders: String) throws {
    guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(maxCommandBufferCount: 12) else { throw NSError(domain: "Engine", code: 1, userInfo: [NSLocalizedDescriptionKey: "No Metal graphics"]) }
    device = d; queue = q; queue.label = "picture"
    CVMetalTextureCacheCreate(nil, nil, d, nil, &cache)
    let library = try d.makeLibrary(source: shaders, options: nil)
    for n in library.functionNames { compute[n] = try d.makeComputePipelineState(function: library.makeFunction(name: n)!) }
  }

  private func texture(_ w: Int, _ h: Int, _ f: MTLPixelFormat, _ extra: MTLTextureUsage = []) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(1, w), height: max(1, h), mipmapped: false)
    d.usage = [.shaderRead, .shaderWrite, extra]; d.storageMode = .private; return device.makeTexture(descriptor: d)!
  }
  private func prepare(_ w: Int, _ h: Int, deep: Bool, search: Int, motion: Bool) {
    let want = [w, h, deep ? 1 : 0, motion ? search : 0]; guard want != shape else { return }
    shape = want; index = 0; last = nil; let f = deep ? MTLPixelFormat.rgb10a2Unorm : .bgra8Unorm
    let k = max(1, Double(w) / Double(search)), sizes = (0..<4).map { (max(8, Int(Double(w) / k) >> $0), max(8, Int(Double(h) / k) >> $0)) }
    frames = (0..<7).map { _ in Frame(texture(w, h, f, .renderTarget), motion ? sizes.map { texture($0.0, $0.1, .r8Unorm) } : []) }
    let cells = motion ? sizes.map { (($0.0 + 3) / 4, ($0.1 + 3) / 4) } : []
    raw = cells.map { texture($0.0, $0.1, .rgba16Float) }; clean = cells.dropFirst().map { texture($0.0, $0.1, .rgba16Float) }
    flows = motion ? (0..<7).map { _ in (texture(cells[0].0, cells[0].1, .rgba16Float), device.makeBuffer(length: 16, options: .storageModeShared)!) } : []
  }
  private func plane(_ b: CVPixelBuffer, _ p: Int, _ f: MTLPixelFormat) -> CVMetalTexture? {
    var t: CVMetalTexture?; let planar = CVPixelBufferIsPlanar(b)
    CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, f, planar ? CVPixelBufferGetWidthOfPlane(b, p) : CVPixelBufferGetWidth(b), planar ? CVPixelBufferGetHeightOfPlane(b, p) : CVPixelBufferGetHeight(b), p, &t)
    return t
  }
  private func run(_ e: MTLComputeCommandEncoder, _ name: String, _ t: [MTLTexture], over: MTLTexture) {
    let p = compute[name]!, w = p.threadExecutionWidth
    e.setComputePipelineState(p); e.setTextures(t, range: 0..<t.count)
    e.dispatchThreads(MTLSize(width: over.width, height: over.height, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: max(1, min(8, p.maxTotalThreadsPerThreadgroup / w)), depth: 1))
  }

  /// YCbCr to RGB as three rows, including range and bit depth.
  static func matrix(kr: Double, kb: Double, full: Bool, deep: Bool) -> [SIMD4<Float>] {
    let s = deep ? 65535.0 / 65472 : 1, m = deep ? 1023.0 : 255, u = deep ? 4.0 : 1
    let y0 = full ? 0 : 16 * u / m, ys = full ? 1 : m / (219 * u), c0 = 128 * u / m, cs = full ? 1 : m / (224 * u), kg = 1 - kr - kb
    func row(_ cb: Double, _ cr: Double) -> SIMD4<Float> { SIMD4(Float(ys * s), Float(cb * cs * s), Float(cr * cs * s), Float(-y0 * ys - (cb + cr) * cs * c0)) }
    return [row(0, 2 - 2 * kr), row(-kb * (2 - 2 * kb) / kg, -kr * (2 - 2 * kr) / kg), row(2 - 2 * kb, 0)]
  }

  private static func standard(_ matrix: String?, _ colours: Colours, _ h: Int) -> (wide: Bool, old: Bool) {
    (matrix == kCVImageBufferYCbCrMatrix_ITU_R_2020 as String, colours == .older || (colours == .automatic && matrix == kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String && h < 720)) } // HDMI at 720 lines and up is BT.709
  /// Tells the system what `take` worked out about a picture's colours, so that a layer of the system shows it as this engine does.
  /// Without it the system applies the BT.709 camera curve and the picture is paler than the player's.
  static func label(_ b: CVPixelBuffer, _ colours: Colours) {
    let tag = { (k: CFString) in CVBufferCopyAttachment(b, k, nil) as? String }, curve = tag(kCVImageBufferTransferFunctionKey)
    if curve == kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String || curve == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String { return }
    let s = standard(tag(kCVImageBufferYCbCrMatrixKey), colours, CVPixelBufferGetHeight(b)), set = { (k: CFString, v: CFTypeRef) in CVBufferSetAttachment(b, k, v, .shouldPropagate) }
    if !s.wide { set(kCVImageBufferYCbCrMatrixKey, s.old ? kCVImageBufferYCbCrMatrix_ITU_R_601_4 : kCVImageBufferYCbCrMatrix_ITU_R_709_2); set(kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2) }
    set(kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB)
    // Pictures from a capture session also carry a whole colour profile, and that wins over the labels above. Measured on the real layer.
    CVBufferRemoveAttachment(b, kCVImageBufferICCProfileKey); if s.wide { CVBufferRemoveAttachment(b, kCVImageBufferCGColorSpaceKey) } else { set(kCVImageBufferCGColorSpaceKey, sRGB) } }
  private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

  /// Records everything one captured frame needs. `fit` is the size it will be shown at: a 4K signal in a smaller window
  /// is reduced once, here, so nothing later has to move 4K around.
  func take(_ b: CVPixelBuffer, into cb: MTLCommandBuffer, fit: (Int, Int)?, motion: Bool, search: Int = 960, colours: Colours = .automatic) -> Motion? {
    let code = CVPixelBufferGetPixelFormatType(b), w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b)
    var kind: UInt32 = 0, deep = false, labelledFull = false, planes: [CVMetalTexture?] = []
    switch code {
    case kCVPixelFormatType_422YpCbCr8_yuvs, kCVPixelFormatType_422YpCbCr8FullRange: kind = 1; labelledFull = code != kCVPixelFormatType_422YpCbCr8_yuvs; planes = [plane(b, 0, .gbgr422)]
    case kCVPixelFormatType_422YpCbCr8: kind = 1; planes = [plane(b, 0, .bgrg422)]
    case kCVPixelFormatType_32BGRA: kind = 2; planes = [plane(b, 0, .bgra8Unorm)]
    case kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange: deep = true; planes = [plane(b, 0, .r16Unorm), plane(b, 1, .rg16Unorm)]
    case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange: labelledFull = code == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange; planes = [plane(b, 0, .r8Unorm), plane(b, 1, .rg8Unorm)]
    default: return nil
    }
    let t = planes.compactMap { $0.flatMap(CVMetalTextureGetTexture) }; guard t.count == planes.count else { return nil }
    let tag = { (k: CFString) in CVBufferCopyAttachment(b, k, nil) as? String }
    let matrix = tag(kCVImageBufferYCbCrMatrixKey), curve = tag(kCVImageBufferTransferFunctionKey)
    let dynamic: Dynamic = curve == kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String ? .pq : curve == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String ? .hlg : .standard
    let (wide, old) = Engine.standard(matrix, colours, h)
    let rows = Engine.matrix(kr: wide ? 0.2627 : old ? 0.299 : 0.2126, kb: wide ? 0.0593 : old ? 0.114 : 0.0722, full: labelledFull || fullRange, deep: deep)

    var ww = w, hh = h
    if let fit, fit.0 >= 320, fit.0 * 20 < w * 19 { ww = (fit.0 + 7) & ~7; hh = max(8, h * ww / w) }
    prepare(ww, hh, deep: deep, search: search, motion: motion)
    let now = frames[index % frames.count], e = cb.makeComputeCommandEncoder()!
    struct Convert { var r, g, b: SIMD4<Float>; var kind, taps: UInt32; var shift: Float; var pad: Float = 0 }
    var k = Convert(r: rows[0], g: rows[1], b: rows[2], kind: kind, taps: ww == w ? 1 : w > ww * 2 ? 4 : 2, shift: 0.25 / Float((w + 1) / 2))
    e.setBytes(&k, length: MemoryLayout<Convert>.stride, index: 0)
    run(e, "ingest", [t[0], t[t.count - 1], now.rgb], over: now.rgb)
    cb.addCompletedHandler { _ in withExtendedLifetime((b, planes)) {} }
    var flow: MTLTexture?, cut: MTLBuffer?
    if motion {
      run(e, "lumaBase", [now.rgb, now.luma[0]], over: now.luma[0])
      for l in 1..<4 { run(e, "lumaDown", [now.luma[l - 1], now.luma[l]], over: now.luma[l]) }
      if let old = last {
        let (out, count) = flows[index % flows.count]; count.contents().storeBytes(of: 0, as: UInt32.self)
        run(e, "flowTop", [old.luma[3], now.luma[3], raw[3]], over: raw[3]); run(e, "flowMedian", [raw[3], clean[2]], over: raw[3])
        for l in [2, 1, 0] {
          run(e, "flowRefine", [old.luma[l], now.luma[l], clean[l], raw[l]], over: raw[l])
          run(e, "flowMedian", [raw[l], l == 0 ? out : clean[l - 1]], over: raw[l])
        }
        e.setBuffer(count, offset: 0, index: 0); run(e, "cutCount", [out], over: out); flow = out; cut = count
      }
    }
    e.endEncoding(); defer { last = motion ? now : nil; index += 1 }
    return Motion(from: last, to: now, flow: flow, cut: cut, dynamic: dynamic)
  }
  func burn(_ times: Int, _ m: Motion, in cb: MTLCommandBuffer) {
    guard let a = m.from, m.flow != nil, raw.count == 4 else { return }
    for _ in 0..<times { let e = cb.makeComputeCommandEncoder()!; run(e, "flowTop", [a.luma[3], m.to.luma[3], raw[3]], over: raw[3]); for l in [2, 1, 0] { run(e, "flowRefine", [a.luma[l], m.to.luma[l], clean[l], raw[l]], over: raw[l]) }; e.endEncoding() }
  }
  /// The next picture has nothing to do with the last one.
  func forget() { last = nil }

  /// The picture at `t` (0 = previous, 1 = newest).
  func picture(_ m: Motion, at t: Double, in cb: MTLCommandBuffer) -> MTLTexture {
    guard t < 0.999, let a = m.from, let f = m.flow, let cut = m.cut, a.rgb.width == m.to.rgb.width else { return m.to.rgb }
    let s = m.to.rgb; if middle?.width != s.width || middle?.height != s.height || middle?.pixelFormat != s.pixelFormat { middle = texture(s.width, s.height, s.pixelFormat, .renderTarget) }
    let e = cb.makeComputeCommandEncoder()!; var x = Float(t); e.setBytes(&x, length: 4, index: 0); e.setBuffer(cut, offset: 0, index: 1)
    run(e, "between", [a.rgb, s, a.luma[0], m.to.luma[0], f, middle!], over: middle!); e.endEncoding(); return middle!
  }

  /// Fits a picture on the screen with black around it, enlarging with MetalFX when `best`.
  func show(_ t: MTLTexture, on out: MTLTexture, in cb: MTLCommandBuffer, shape ratio: Double, best: Bool, area: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) {
    // `area` is the part of the window that belongs to the game when cameras have places beside it.
    let aw = Double(out.width) * area.width, ah = Double(out.height) * area.height, s = min(aw / ratio, ah), w = Int((s * ratio).rounded()), h = Int(s.rounded()); var src = t, sharp = w > t.width + 8
    if best, w * 100 > t.width * 104, h >= t.height, MTLFXSpatialScalerDescriptor.supportsDevice(device) {
      if scaler?.outputWidth != w || scaler?.outputHeight != h || scaler?.inputWidth != t.width || scaler?.inputHeight != t.height || scaler?.colorTextureFormat != t.pixelFormat {
        let d = MTLFXSpatialScalerDescriptor(); d.inputWidth = t.width; d.inputHeight = t.height; d.outputWidth = w; d.outputHeight = h
        d.colorTextureFormat = t.pixelFormat; d.outputTextureFormat = t.pixelFormat; d.colorProcessingMode = .perceptual
        scaler = d.makeSpatialScaler(device: device); scaled = scaler.map { texture(w, h, t.pixelFormat, $0.outputTextureUsage) }
      }
      if let scaler, let scaled { scaler.colorTexture = t; scaler.outputTexture = scaled; scaler.encode(commandBuffer: cb); src = scaled; sharp = false }
    } else if !best { scaler = nil; scaled = nil }
    struct Place { var x, y, w, h: Float; var sharp: UInt32, pad: UInt32 = 0 }
    var k = Place(x: Float(Int(Double(out.width) * area.minX + (aw - Double(w)) / 2)), y: Float(Int(Double(out.height) * area.minY + (ah - Double(h)) / 2)), w: Float(w), h: Float(h), sharp: sharp ? 1 : 0)
    let e = cb.makeComputeCommandEncoder()!; e.setBytes(&k, length: MemoryLayout<Place>.stride, index: 0); run(e, "show", [src, out], over: out); e.endEncoding()
  }
}
