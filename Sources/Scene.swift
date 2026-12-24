import CoreVideo
import Metal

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
  struct T { float t; float s; };
  kernel void sceneY(texture2d<float,access::write> o[[texture(0)]],constant T&k[[buffer(0)]],uint2 p[[thread_position_in_grid]]){
    o.write(.062745+.858824*dot(pic((float2(p)+.5)*k.s,k.t),float3(.2126,.7152,.0722)),p); }
  kernel void sceneC(texture2d<float,access::write> o[[texture(0)]],constant T&k[[buffer(0)]],uint2 p[[thread_position_in_grid]]){
    float3 c=pic((float2(p)*2+1)*k.s,k.t); float l=dot(c,float3(.2126,.7152,.0722));
    o.write(float4(.50196+.878431*float2((c.b-l)/1.8556,(c.r-l)/1.5748),0,0),p); }
  """
  private let device: MTLDevice, queue: MTLCommandQueue, y: MTLComputePipelineState, c: MTLComputePipelineState
  private var cache: CVMetalTextureCache!, pool: CVPixelBufferPool!
  let width: Int, height: Int
  init(device: MTLDevice, width: Int, height: Int) throws {
    self.device = device; queue = device.makeCommandQueue()!; (self.width, self.height) = (width, height)
    let l = try device.makeLibrary(source: Scene.source, options: nil)
    y = try device.makeComputePipelineState(function: l.makeFunction(name: "sceneY")!); c = try device.makeComputePipelineState(function: l.makeFunction(name: "sceneC")!)
    CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
    CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height, kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
      kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &pool)
  }
  func frame(_ t: Double) -> CVPixelBuffer {
    var b: CVPixelBuffer!; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &b)
    let cb = queue.makeCommandBuffer()!; var k = (Float(t), Float(1920.0 / Double(width))); var keep: [CVMetalTexture] = []
    for (p, f, s) in [(0, MTLPixelFormat.r8Unorm, y), (1, .rg8Unorm, c)] {
      var r: CVMetalTexture!; CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, f, CVPixelBufferGetWidthOfPlane(b, p), CVPixelBufferGetHeightOfPlane(b, p), p, &r)
      keep.append(r); let x = CVMetalTextureGetTexture(r)!, e = cb.makeComputeCommandEncoder()!
      e.setComputePipelineState(s); e.setTexture(x, index: 0); e.setBytes(&k, length: 8, index: 0)
      e.dispatchThreads(MTLSize(width: x.width, height: x.height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)); e.endEncoding()
    }
    cb.commit(); cb.waitUntilCompleted(); _ = keep; return b
  }
}
