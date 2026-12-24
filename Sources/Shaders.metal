#include <metal_stdlib>
using namespace metal;
constexpr sampler lin(filter::linear, address::clamp_to_edge);

// 4:2:0 / 4:2:2 biplanar video range to gamma-encoded RGB. mat: 0 = BT.709, 1 = BT.601.
struct Conv { uint full; uint mat; };
kernel void toRGB(texture2d<half> y [[texture(0)]], texture2d<half> c [[texture(1)]], texture2d<half, access::write> o [[texture(2)]],
                  constant Conv &k [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
  float2 u = (float2(p) + .5) / float2(o.get_width(), o.get_height());
  half l = y.read(p).r; half2 d = c.sample(lin, u).rg - .50196h;
  if (!k.full) { l = (l - .062745h) * 1.164384h; d *= 1.138393h; }
  half4 m = k.mat ? half4(1.402h, .344136h, .714136h, 1.772h) : half4(1.5748h, .187324h, .468124h, 1.8556h);
  o.write(half4(saturate(half3(l + m.x * d.y, l - m.y * d.x - m.z * d.y, l + m.w * d.x)), 1), p);
}

// Matching luma, about 960 wide: four bilinear taps cover up to a 4x4 source block.
kernel void lumaBase(texture2d<half> y [[texture(0)]], texture2d<half, access::write> o [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
  float2 s = 1 / float2(o.get_width(), o.get_height()), u = (float2(p) + .5) * s, q = s * .25;
  o.write((y.sample(lin, u - q) + y.sample(lin, u + q) + y.sample(lin, u + float2(q.x, -q.y)) + y.sample(lin, u + float2(-q.x, q.y))) * .25h, p);
}
kernel void lumaDown(texture2d<half> i [[texture(0)]], texture2d<half, access::write> o [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
  o.write(i.sample(lin, (float2(p) + .5) / float2(o.get_width(), o.get_height())), p);
}

// Motion is estimated AT the new frame, not at A or B: v (level pixels, A to B) is the vector
// whose half steps back into A and forward into B agree. No holes to fill afterwards.
static float cost(texture2d<half> a, texture2d<half> b, float2 c, float2 v, float2 inv) {
  float s = 0;
  for (int y = -3; y <= 3; y += 2) for (int x = -3; x <= 3; x += 2) {
    float2 q = c + float2(x, y);
    s += abs(float(a.sample(lin, (q - v * .5) * inv).r) - float(b.sample(lin, (q + v * .5) * inv).r));
  }
  return s / 16;
}
constant float LAMBDA = .0012; // smoothness price per pixel away from the prediction
kernel void flowTop(texture2d<half> a [[texture(0)]], texture2d<half> b [[texture(1)]], texture2d<float, access::write> o [[texture(2)]], uint2 p [[thread_position_in_grid]]) {
  float2 inv = 1 / float2(a.get_width(), a.get_height()), c = float2(p) * 4 + 2, best = 0; float bc = cost(a, b, c, 0, inv) - .002;
  for (int y = -5; y <= 5; y++) for (int x = -8; x <= 8; x++) {
    float2 v = float2(x, y); float k = cost(a, b, c, v, inv) + LAMBDA * length(v);
    if (k < bc) { bc = k; best = v; }
  }
  o.write(float4(best, bc, 0), p);
}
kernel void flowRefine(texture2d<half> a [[texture(0)]], texture2d<half> b [[texture(1)]], texture2d<float> up [[texture(2)]], texture2d<float, access::write> o [[texture(3)]],
                       uint2 p [[thread_position_in_grid]]) {
  float2 inv = 1 / float2(a.get_width(), a.get_height()), c = float2(p) * 4 + 2;
  int2 lim = int2(up.get_width(), up.get_height()) - 1, u = int2(p / 2);
  float2 pred = up.read(uint2(clamp(u, int2(0), lim))).xy * 2, best = 0; float bc = cost(a, b, c, 0, inv) - .002;
  for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
    float2 v = up.read(uint2(clamp(u + int2(x, y), int2(0), lim))).xy * 2;
    float k = cost(a, b, c, v, inv) + LAMBDA * length(v - pred) * .5;
    if (k < bc) { bc = k; best = v; }
  }
  for (float st = 1; st > .3; st *= .5) {
    float2 base = best;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) if (x || y) {
      float2 v = base + float2(x, y) * st; float k = cost(a, b, c, v, inv) + LAMBDA * length(v - pred) * .5;
      if (k < bc) { bc = k; best = v; }
    }
  }
  o.write(float4(best, bc, 0), p);
}
// Vector median: throws out lone wrong vectors, keeps motion edges.
kernel void flowMedian(texture2d<float> i [[texture(0)]], texture2d<float, access::write> o [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
  int2 lim = int2(i.get_width(), i.get_height()) - 1; float3 v[9]; int n = 0;
  for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) v[n++] = i.read(uint2(clamp(int2(p) + int2(x, y), int2(0), lim))).xyz;
  float bs = 1e9; float3 r = v[4];
  for (int j = 0; j < 9; j++) { float s = 0; for (int k = 0; k < 9; k++) s += length(v[j].xy - v[k].xy); if (j == 4) s *= .9; if (s < bs) { bs = s; r = v[j]; } }
  o.write(float4(r, 0), p);
}
// Scene cut: share of blocks that match nowhere, or match only with a vector unlike both neighbours'.
kernel void cutCount(texture2d<float> f [[texture(0)]], device atomic_uint *n [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
  uint2 e = uint2(f.get_width(), f.get_height()) - 1; float3 c = f.read(p).xyz;
  float d = min(length(c.xy - f.read(min(p + uint2(1, 0), e)).xy), length(c.xy - f.read(min(p + uint2(0, 1), e)).xy));
  if (c.z > .06 || (c.z > .008 && d > 1.5)) atomic_fetch_add_explicit(n, 1, memory_order_relaxed);
}
// Each pixel picks among its four nearby block vectors and "standing still". Standing still is
// what keeps a HUD, crosshair or subtitle sharp over a moving world.
kernel void warpMid(texture2d<half> ca [[texture(0)]], texture2d<half> cb [[texture(1)]], texture2d<half> la [[texture(2)]], texture2d<half> lb [[texture(3)]],
                    texture2d<float> f [[texture(4)]], texture2d<half, access::write> o [[texture(5)]], device uint *bad [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
  float2 u = (float2(p) + .5) / float2(o.get_width(), o.get_height());
  uint2 fs = uint2(f.get_width(), f.get_height());
  if (*bad > fs.x * fs.y * 15 / 100) { o.write(ca.sample(lin, u), p); return; }
  float2 inv = 1 / float2(la.get_width(), la.get_height());
  half4 za = ca.sample(lin, u), zb = cb.sample(lin, u);
  float still = dot(abs(float3(za.rgb) - float3(zb.rgb)), float3(1.0 / 3));
  float2 g = u * float2(la.get_width(), la.get_height()) / 4 - .5; int2 i = int2(floor(g)); float2 t = g - float2(i);
  float2 best = 0; float bc = 1e9;
  for (int y = 0; y <= 1; y++) for (int x = 0; x <= 1; x++) {
    float2 v = f.read(uint2(clamp(i + int2(x, y), int2(0), int2(fs) - 1))).xy;
    float w = (x ? t.x : 1 - t.x) * (y ? t.y : 1 - t.y);
    float2 h = v * .5 * inv;
    float k = abs(float(la.sample(lin, u - h).r) - float(lb.sample(lin, u + h).r)) + .02 * (1 - w);
    if (k < bc) { bc = k; best = v; }
  }
  float2 h = best * .5 * inv; half4 a = ca.sample(lin, u - h), b = cb.sample(lin, u + h);
  half4 m = mix(a, b, .5h);
  float moved = dot(abs(float3(a.rgb) - float3(b.rgb)), float3(1.0 / 3));
  float keep = smoothstep(.0, .02, moved - still) * (1 - smoothstep(.01, .035, still));
  o.write(mix(m, mix(za, zb, .5h), half(keep)), p);
}
// Final fit into the drawable, black bars outside.
struct Fit { float4 rect; };
kernel void present(texture2d<half> i [[texture(0)]], texture2d<half, access::write> o [[texture(1)]], constant Fit &r [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
  float2 u = (float2(p) + .5 - r.rect.xy) / r.rect.zw;
  o.write(all(u >= 0) && all(u <= 1) ? i.sample(lin, u) : half4(0, 0, 0, 1), p);
}
