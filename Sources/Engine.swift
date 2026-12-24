import CoreVideo
import Foundation
import Metal
import MetalFX

/// One GPU pipeline, no CPU pixel work: capture surface -> RGB -> optional midpoint frame -> optional MetalFX upscale.
final class Engine {
  let device = MTLCreateSystemDefaultDevice()!
  let queue: MTLCommandQueue
  private var cache: CVMetalTextureCache!
  private var pso: [String: MTLComputePipelineState] = [:]

  private struct Slot { var rgb: MTLTexture; var luma: [MTLTexture] }
  private var slots: [Slot] = [], mids: [MTLTexture] = [], flow: [MTLTexture] = [], flowClean: [MTLTexture] = []
  private var cutBuffers: [MTLBuffer] = []
  private(set) var width = 0, height = 0
  private var index = 0, haveHistory = false
  private var scaler: MTLFXSpatialScaler?, scaled: MTLTexture?

  init(shaders: String) throws {
    queue = device.makeCommandQueue()!
    CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
    let lib = try device.makeLibrary(source: shaders, options: nil)
    for n in lib.functionNames { pso[n] = try device.makeComputePipelineState(function: lib.makeFunction(name: n)!) }
  }

  private func texture(_ w: Int, _ h: Int, _ f: MTLPixelFormat, _ extra: MTLTextureUsage = []) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(1, w), height: max(1, h), mipmapped: false)
    d.usage = [.shaderRead, .shaderWrite, extra]; d.storageMode = .private
    return device.makeTexture(descriptor: d)!
  }
  private func configure(_ w: Int, _ h: Int) {
    guard w != width || h != height else { return }
    (width, height, index, haveHistory) = (w, h, 0, false)
    let f = max(1.0, Double(w) / 960), bw = Int(Double(w) / f), bh = Int(Double(h) / f)
    let sizes = (0..<4).map { (max(8, bw >> $0), max(8, bh >> $0)) }
    slots = (0..<3).map { _ in Slot(rgb: texture(w, h, .bgra8Unorm, .renderTarget), luma: sizes.map { texture($0.0, $0.1, .r8Unorm) }) }
    mids = (0..<3).map { _ in texture(w, h, .bgra8Unorm, .renderTarget) }
    flow = sizes.map { texture(($0.0 + 3) / 4, ($0.1 + 3) / 4, .rgba16Float) }
    flowClean = sizes.map { texture(($0.0 + 3) / 4, ($0.1 + 3) / 4, .rgba16Float) }
    cutBuffers = (0..<3).map { _ in device.makeBuffer(length: 16, options: .storageModeShared)! }
  }
  /// Wraps the capture surface; the returned object keeps the surface alive until the GPU is done.
  private func plane(_ b: CVPixelBuffer, _ p: Int, _ f: MTLPixelFormat) -> CVMetalTexture? {
    var t: CVMetalTexture?
    CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, f, CVPixelBufferGetWidthOfPlane(b, p), CVPixelBufferGetHeightOfPlane(b, p), p, &t)
    return t
  }
  private func run(_ cb: MTLCommandBuffer, _ name: String, _ tex: [MTLTexture], over: MTLTexture, buffer: MTLBuffer? = nil, words: [UInt32] = []) {
    let e = cb.makeComputeCommandEncoder()!, p = pso[name]!
    e.label = name; e.setComputePipelineState(p); e.setTextures(tex, range: 0..<tex.count)
    if let buffer { e.setBuffer(buffer, offset: 0, index: 0) }
    if !words.isEmpty { e.setBytes(words, length: words.count * 4, index: 0) }
    let w = p.threadExecutionWidth
    e.dispatchThreads(MTLSize(width: over.width, height: over.height, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: max(1, min(8, p.maxTotalThreadsPerThreadgroup / w)), depth: 1))
    e.endEncoding()
  }

  /// Share of blocks that looked like a scene cut in the last finished frame. For tests.
  var cutShare: Double { Double(cutBuffers[(index + 2) % 3].contents().load(as: UInt32.self)) / Double(flow[0].width * flow[0].height) }
  /// Forget the previous picture (source change, long gap): the next frame has no midpoint.
  func reset() { haveHistory = false }

  /// Records all work for one captured frame. `mid` is the picture halfway between the last frame and this one.
  func process(_ b: CVPixelBuffer, into cb: MTLCommandBuffer, generate: Bool) -> (frame: MTLTexture, mid: MTLTexture?)? {
    let fmt = CVPixelBufferGetPixelFormatType(b)
    let full = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
    guard full || fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, let ky = plane(b, 0, .r8Unorm), let kc = plane(b, 1, .rg8Unorm),
          let y = CVMetalTextureGetTexture(ky), let c = CVMetalTextureGetTexture(kc) else { return nil }
    configure(CVPixelBufferGetWidth(b), CVPixelBufferGetHeight(b))
    let mat = CVBufferCopyAttachment(b, kCVImageBufferYCbCrMatrixKey, nil) as? String
    let conv: [UInt32] = [full ? 1 : 0, mat == (kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String) ? 1 : 0]
    let cur = slots[index % 3], prev = slots[(index + 2) % 3]
    run(cb, "toRGB", [y, c, cur.rgb], over: cur.rgb, words: conv)
    cb.addCompletedHandler { _ in withExtendedLifetime((b, ky, kc)) {} }
    var mid: MTLTexture?
    if generate {
      run(cb, "lumaBase", [y, cur.luma[0]], over: cur.luma[0])
      for l in 1..<4 { run(cb, "lumaDown", [cur.luma[l - 1], cur.luma[l]], over: cur.luma[l]) }
      if haveHistory {
        run(cb, "flowTop", [prev.luma[3], cur.luma[3], flow[3]], over: flow[3])
        run(cb, "flowMedian", [flow[3], flowClean[3]], over: flow[3])
        for l in [2, 1, 0] {
          run(cb, "flowRefine", [prev.luma[l], cur.luma[l], flowClean[l + 1], flow[l]], over: flow[l])
          run(cb, "flowMedian", [flow[l], flowClean[l]], over: flow[l])
        }
        let cut = cutBuffers[index % 3], m = mids[index % 3], e = cb.makeBlitCommandEncoder()!
        e.fill(buffer: cut, range: 0..<16, value: 0); e.endEncoding()
        run(cb, "cutCount", [flowClean[0]], over: flowClean[0], buffer: cut)
        run(cb, "warpMid", [prev.rgb, cur.rgb, prev.luma[0], cur.luma[0], flowClean[0], m], over: m, buffer: cut)
        mid = m
      }
    }
    haveHistory = generate; index += 1
    return (cur.rgb, mid)
  }

  /// Fits a picture into the drawable; MetalFX does the enlarging when there is any.
  func present(_ t: MTLTexture, to out: MTLTexture, in cb: MTLCommandBuffer, upscale: Bool) {
    let s = min(Double(out.width) / Double(t.width), Double(out.height) / Double(t.height))
    let w = Int(Double(t.width) * s), h = Int(Double(t.height) * s); var src = t
    if upscale, s > 1.01, MTLFXSpatialScalerDescriptor.supportsDevice(device) {
      if scaler?.outputWidth != w || scaler?.outputHeight != h || scaler?.inputWidth != t.width || scaler?.inputHeight != t.height {
        let d = MTLFXSpatialScalerDescriptor(); d.inputWidth = t.width; d.inputHeight = t.height; d.outputWidth = w; d.outputHeight = h
        d.colorTextureFormat = .bgra8Unorm; d.outputTextureFormat = .bgra8Unorm; d.colorProcessingMode = .perceptual
        scaler = d.makeSpatialScaler(device: device); scaled = scaler.map { texture(w, h, .bgra8Unorm, $0.outputTextureUsage) }
      }
      if let scaler, let scaled { scaler.colorTexture = t; scaler.outputTexture = scaled; scaler.encode(commandBuffer: cb); src = scaled }
    }
    let fit = [Float((out.width - w) / 2), Float((out.height - h) / 2), Float(w), Float(h)].map(\.bitPattern)
    run(cb, "present", [src, out], over: out, words: fit)
  }
}
