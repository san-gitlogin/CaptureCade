import CoreVideo
import Metal
import simd

/// Test signal drawn on the GPU: a panning world, objects crossing it, and a fixed HUD. Any time value can
/// be drawn, so the true in-between picture exists to score against.
final class Scene {
  static let source = """
  #include <metal_stdlib>
  using namespace metal;
  static float n1(float2 p){ return fract(sin(dot(floor(p),float2(12.9898,78.233)))*43758.5453); }
  static float ns(float2 p){ float2 f=fract(p); f=f*f*(3-2*f); return mix(mix(n1(p),n1(p+float2(1,0)),f.x),mix(n1(p+float2(0,1)),n1(p+1),f.x),f.y); }
  static float3 pic(float2 p, float t){
    float2 w=p+float2(t*14,t*4); float v=.25+.3*ns(w/60)+.2*ns(w/17)+.12*ns(w/5);
    float3 c=float3(v*.8,v,v*.7);
    for(int i=0;i<3;i++){ float2 o=float2(fmod(300+i*610+t*(i==1?-18.:11.),1920.),300+i*230+60*sin(t*.05+i));
      if(length(p-o)<70+i*15){ float s=ns((p-o)/9+i*7); c=float3(.9-.3*i,.3+.25*i,.2+.2*i)*(.6+.5*s);} }
    float2 h=p-float2(90,860);
    if(all(h>0)&&all(h<float2(330,130))){ float2 g=floor(h/6); c=(n1(g)>.55&&fmod(g.y,5.)>1)?float3(.95):c*.5; }
    float2 x=abs(p-float2(960,540)); if((x.x<2&&x.y<16)||(x.y<2&&x.x<16)) c=float3(1);
    return saturate(c); }
  struct T { float t, s, full, black; };
  kernel void sceneRGB(texture2d<float,access::write> o[[texture(0)]],constant T&k[[buffer(0)]],uint2 p[[thread_position_in_grid]]){ o.write(float4(k.black>0?float3(0):pic((float2(p)+.5)*k.s,k.t),1),p); }
  // rows: Y, Cb, Cr from RGB; bias in w
  kernel void sceneY(texture2d<float,access::write> o[[texture(0)]],constant T&k[[buffer(0)]],constant float4*m[[buffer(1)]],uint2 p[[thread_position_in_grid]]){
    o.write(dot(m[0],float4(k.black>0?float3(0):pic((float2(p)+.5)*k.s,k.t),1)),p); }
  kernel void sceneC(texture2d<float,access::write> o[[texture(0)]],constant T&k[[buffer(0)]],constant float4*m[[buffer(1)]],constant uint&half_h[[buffer(2)]],uint2 p[[thread_position_in_grid]]){
    float2 q=float2(p.x*2+.5,half_h?p.y*2+1:p.y+.5); float4 c=float4(k.black>0?float3(0):(pic((q+float2(-.5,0))*k.s,k.t)+2*pic(q*k.s,k.t)+pic((q+float2(.5,0))*k.s,k.t))/4,1);
    o.write(float4(dot(m[1],c),dot(m[2],c),0,0),p); }
  """
  private let device: MTLDevice, queue: MTLCommandQueue; private var p: [String: MTLComputePipelineState] = [:], cache: CVMetalTextureCache!, pool: CVPixelBufferPool!
  let width: Int, height: Int, code: OSType
  /// full: write computer range. wideTag: label as HDR PQ.
  init(device: MTLDevice, width: Int, height: Int, code: OSType = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) throws {
    self.device = device; queue = device.makeCommandQueue()!; (self.width, self.height, self.code) = (width, height, code)
    let l = try device.makeLibrary(source: Scene.source, options: nil); for n in l.functionNames { p[n] = try device.makeComputePipelineState(function: l.makeFunction(name: n)!) }
    CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
    CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height, kCVPixelBufferPixelFormatTypeKey: code, kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &pool)
  }
  private func matrix(full: Bool, deep: Bool) -> [SIMD4<Float>] { // RGB to stored codes, BT.709
    let m = deep ? 1023.0 : 255, u = deep ? 4.0 : 1, ys = full ? 1 : 219 * u / m, y0 = full ? 0 : 16 * u / m, cs = full ? 1 : 224 * u / m, c0 = 128 * u / m, s = deep ? 65472.0 / 65535 : 1, (r, g, b) = (0.2126, 0.7152, 0.0722)
    func f(_ v: [Double]) -> SIMD4<Float> { SIMD4(v.map { Float($0 * s) }) }
    return [f([r * ys, g * ys, b * ys, y0]), f([-r / 1.8556 * cs, -g / 1.8556 * cs, (1 - b) / 1.8556 * cs, c0]), f([(1 - r) / 1.5748 * cs, -g / 1.5748 * cs, -b / 1.5748 * cs, c0])]
  }
  func frame(_ t: Double, full: Bool = false, black: Bool = false, hdr: Bool = false) -> CVPixelBuffer {
    var b: CVPixelBuffer!; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &b)
    let cb = queue.makeCommandBuffer()!; var keep: [Any] = [], k = SIMD4<Float>(Float(t), Float(1920.0 / Double(width)), 0, black ? 1 : 0)
    let deep = code == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, m = matrix(full: full, deep: deep), packed = code == kCVPixelFormatType_422YpCbCr8 || code == kCVPixelFormatType_422YpCbCr8_yuvs
    func go(_ n: String, _ x: MTLTexture, _ half: UInt32 = 1) { let e = cb.makeComputeCommandEncoder()!; e.setComputePipelineState(p[n]!); e.setTexture(x, index: 0); e.setBytes(&k, length: 16, index: 0); e.setBytes(m, length: 48, index: 1); var h = half; e.setBytes(&h, length: 4, index: 2)
      e.dispatchThreads(MTLSize(width: x.width, height: x.height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 8, depth: 1)); e.endEncoding() }
    func wrap(_ i: Int, _ f: MTLPixelFormat) -> MTLTexture { var r: CVMetalTexture!; let pl = CVPixelBufferIsPlanar(b); CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, f, pl ? CVPixelBufferGetWidthOfPlane(b, i) : width, pl ? CVPixelBufferGetHeightOfPlane(b, i) : height, i, &r); keep.append(r!); return CVMetalTextureGetTexture(r)! }
    if packed { // the GPU cannot write packed 4:2:2, so draw planes and weave them
      let d = { (w: Int, f: MTLPixelFormat) -> MTLTexture in let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: self.height, mipmapped: false); d.usage = [.shaderWrite]; d.storageMode = .shared; return self.device.makeTexture(descriptor: d)! }
      let y = d(width, .r8Unorm), c = d(width / 2, .rg8Unorm); go("sceneY", y); go("sceneC", c, 0); cb.commit(); cb.waitUntilCompleted()
      var ys = [UInt8](repeating: 0, count: width * height), cs = ys; y.getBytes(&ys, bytesPerRow: width, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0); c.getBytes(&cs, bytesPerRow: width, from: MTLRegionMake2D(0, 0, width / 2, height), mipmapLevel: 0)
      CVPixelBufferLockBaseAddress(b, []); let o = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(b), first = code == kCVPixelFormatType_422YpCbCr8 ? 1 : 0
      ys.withUnsafeBufferPointer { ys in cs.withUnsafeBufferPointer { cs in DispatchQueue.concurrentPerform(iterations: height) { j in let q = o + j * row; for i in 0..<width { q[2 * i + first] = ys[j * width + i]; q[2 * i + 1 - first] = cs[j * width + i] } } } }
      CVPixelBufferUnlockBaseAddress(b, [])
    } else {
      if code == kCVPixelFormatType_32BGRA { go("sceneRGB", wrap(0, .bgra8Unorm)) } else { go("sceneY", wrap(0, deep ? .r16Unorm : .r8Unorm)); go("sceneC", wrap(1, deep ? .rg16Unorm : .rg8Unorm)) }
      cb.commit(); cb.waitUntilCompleted()
    }
    CVBufferSetAttachment(b, kCVImageBufferYCbCrMatrixKey, hdr ? kCVImageBufferYCbCrMatrix_ITU_R_2020 : kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(b, kCVImageBufferTransferFunctionKey, hdr ? kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ : kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
    _ = keep; return b
  }
  /// The same picture as plain RGB, for scoring.
  func truth(_ t: Double) -> [UInt8] {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false); d.usage = [.shaderWrite]; d.storageMode = .shared; let x = device.makeTexture(descriptor: d)!, cb = queue.makeCommandBuffer()!, e = cb.makeComputeCommandEncoder()!
    var k = SIMD4<Float>(Float(t), Float(1920.0 / Double(width)), 0, 0); e.setComputePipelineState(p["sceneRGB"]!); e.setTexture(x, index: 0); e.setBytes(&k, length: 16, index: 0)
    e.dispatchThreads(MTLSize(width: width, height: height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 8, depth: 1)); e.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    var o = [UInt8](repeating: 0, count: width * height * 4); x.getBytes(&o, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0); return o
  }
}
