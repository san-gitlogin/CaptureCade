#include <metal_stdlib>
using namespace metal;
constexpr sampler lin(filter::linear, address::clamp_to_edge);

// Any capture layout to gamma-encoded RGB at working size. One pass, reading the card's own memory.
struct Convert { float4 r, g, b; uint kind, taps; float chromaShift; }; // kind: 0 planes, 1 packed 4:2:2, 2 RGB
static half3 toRGB(half3 ycc, constant Convert &k) {
  float4 v = float4(float3(ycc), 1); return half3(saturate(float3(dot(k.r, v), dot(k.g, v), dot(k.b, v))));
}
kernel void ingest(texture2d<half> y [[texture(0)]], texture2d<half> c [[texture(1)]], texture2d<half, access::write> o [[texture(2)]],
                   constant Convert &k [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
  float2 out = float2(o.get_width(), o.get_height()), u = (float2(p) + .5) / out; half3 v = 0;
  if (k.taps == 1) {
    if (k.kind == 0) v = half3(y.read(p).r, c.sample(lin, u + float2(k.chromaShift, 0)).rg);
    else if (k.kind == 2) { o.write(half4(y.read(p).rgb, 1), p); return; }
    else { // colour is stored once per two pixels, on the left one
      half3 t = y.read(p).rgb; v = t.grb;
      if (p.x & 1) { half3 n = y.read(uint2(min(p.x + 1, y.get_width() - 1), p.y)).rgb; v = half3(t.g, (t.b + n.b) * .5h, (t.r + n.r) * .5h); } else v = half3(t.g, t.b, t.r);
    }
  } else {
    float2 cell = 1 / out;
    for (uint j = 0; j < k.taps; j++) for (uint i = 0; i < k.taps; i++) {
      float2 q = u + ((float2(i, j) + .5) / float(k.taps) - .5) * cell;
      if (k.kind == 0) v += half3(y.sample(lin, q).r, c.sample(lin, q + float2(k.chromaShift, 0)).rg);
      else { half3 t = y.sample(lin, q).rgb; v += k.kind == 2 ? t : half3(t.g, t.b, t.r); }
    }
    v /= half(k.taps * k.taps);
    if (k.kind == 2) { o.write(half4(v, 1), p); return; }
  }
  o.write(half4(toRGB(v, k), 1), p);
}

// Brightness for motion search: four bilinear taps cover up to a 4x4 block.
kernel void lumaBase(texture2d<half> i [[texture(0)]], texture2d<half, access::write> o [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
  float2 s = 1 / float2(o.get_width(), o.get_height()), u = (float2(p) + .5) * s, q = s * .25;
  half3 c = i.sample(lin, u - q).rgb + i.sample(lin, u + q).rgb + i.sample(lin, u + float2(q.x, -q.y)).rgb + i.sample(lin, u + float2(-q.x, q.y)).rgb;
  o.write(dot(c, half3(.0532h, .1788h, .018h)), p);
}
kernel void lumaDown(texture2d<half> i [[texture(0)]], texture2d<half, access::write> o [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
  o.write(i.sample(lin, (float2(p) + .5) / float2(o.get_width(), o.get_height())), p);
}

// Motion is found AT the halfway picture: v (level pixels, A to B) is right when half a step back into A and
// half a step forward into B look the same. That leaves no holes to fill afterwards.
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

// The picture at time t between A and B. Each pixel picks among nearby block vectors and "standing still"; standing
// still is what keeps a HUD, crosshair or subtitle sharp over a moving world.
kernel void between(texture2d<half> ca [[texture(0)]], texture2d<half> cb [[texture(1)]], texture2d<half> la [[texture(2)]], texture2d<half> lb [[texture(3)]],
                    texture2d<float> f [[texture(4)]], texture2d<half, access::write> o [[texture(5)]], constant uint *bad [[buffer(1)]], constant float &t [[buffer(0)]],
                    uint2 p [[thread_position_in_grid]]) {
  float2 u = (float2(p) + .5) / float2(o.get_width(), o.get_height());
  int2 fs = int2(f.get_width(), f.get_height());
  if (*bad > uint(fs.x * fs.y) * 15 / 100) { o.write(t < .5 ? ca.sample(lin, u) : cb.sample(lin, u), p); return; }
  float2 ls = float2(la.get_width(), la.get_height()), inv = 1 / ls;
  half4 za = ca.sample(lin, u), zb = cb.sample(lin, u);
  float still = dot(abs(float3(za.rgb) - float3(zb.rgb)), float3(1.0 / 3));
  float2 g = u * ls / 4 - .5; int2 i = int2(floor(g)); float2 w = g - float2(i), best = 0; float bc = 1e9;
  for (int n = 0; n < 5; n++) {
    float2 v; float near;
    if (n < 4) { int2 d = int2(n & 1, n >> 1); v = f.read(uint2(clamp(i + d, int2(0), fs - 1))).xy; near = (d.x ? w.x : 1 - w.x) * (d.y ? w.y : 1 - w.y); }
    else { if (abs(t - .5) < .01) break; v = f.sample(lin, u - best * (t - .5) * inv).xy; near = .5; } // the block that will be here at time t
    float k = abs(float(la.sample(lin, u - v * t * inv).r) - float(lb.sample(lin, u + v * (1 - t) * inv).r)) + .02 * (1 - near);
    if (k < bc) { bc = k; best = v; }
  }
  float2 pa = u - best * t * inv, pb = u + best * (1 - t) * inv; half4 a = ca.sample(lin, pa), b = cb.sample(lin, pb);
  float moved = dot(abs(float3(a.rgb) - float3(b.rgb)), float3(1.0 / 3));
  // The two sides disagree: something covers one of them. If that side sits on a picture part that stands still
  // (a crosshair, a HUD edge), it belongs to the overlay and must not be dragged along; use the other side.
  float fa = dot(abs(float3(a.rgb) - float3(cb.sample(lin, pa).rgb)), float3(1.0 / 3)), fb = dot(abs(float3(b.rgb) - float3(ca.sample(lin, pb).rgb)), float3(1.0 / 3));
  float side = smoothstep(.05, .12, moved) * ((1 - smoothstep(.008, .02, fa)) * smoothstep(.03, .07, fb) - (1 - smoothstep(.008, .02, fb)) * smoothstep(.03, .07, fa)); // + a is fixed, - b is fixed
  float w1 = clamp(t + side, 0.0, 1.0);
  float keep = smoothstep(.0, .02, moved - still) * (1 - smoothstep(.01, .035, still));
  half4 made = mix(a, b, half(w1));
  // A thin overlay, such as the arm of a crosshair: the same in both pictures, with neighbours along it that also stand
  // still, yet nothing like the world that motion would put here.
  float odd = dot(abs(float3(za.rgb) - float3(made.rgb)), float3(1.0 / 3));
  if (still < .015 && odd > .11) {
    float2 px = 1 / float2(o.get_width(), o.get_height()); float4 n;
    for (int i = 0; i < 4; i++) { float2 q = u + px * (i < 2 ? float2(i * 2 - 1, 0) : float2(0, i * 2 - 5)) * 1.5; n[i] = dot(abs(float3(ca.sample(lin, q).rgb) - float3(cb.sample(lin, q).rgb)), float3(1.0 / 3)); }
    keep = max(keep, (1 - smoothstep(.006, .015, still)) * smoothstep(.11, .19, odd) * (1 - smoothstep(.01, .03, min(max(n[0], n[1]), max(n[2], n[3])))));
  }
  o.write(mix(made, mix(za, zb, half(t)), half(keep)), p);
}

// Last step: into the screen's buffer, black outside the picture. Compute, not drawing: the drawing hardware would
// reserve some 80 MB for itself.
static half3 plain(texture2d<half> i, float2 u) { return i.sample(lin, u).rgb; }
// Cubic enlarging in five reads. On real footage it lands closer to the original than MetalFX, for a fifth of the work.
constant float CRISP = -.8; // -0.5 is Catmull-Rom; lower is crisper
static half3 sharp(texture2d<half> i, float2 u) {
  float2 s = float2(i.get_width(), i.get_height()), p = u * s, c = floor(p - .5) + .5, f = p - c, f2 = f * f, f3 = f2 * f; float k = CRISP;
  float2 w0 = k * (f3 - 2 * f2 + f), w1 = (k + 2) * f3 - (k + 3) * f2 + 1, w2 = -(k + 2) * f3 + (2 * k + 3) * f2 - k * f, w3 = k * (f2 - f3), w12 = w1 + w2;
  float2 a = (c - 1) / s, m = (c + w2 / w12) / s, b = (c + 2) / s;
  half3 v = i.sample(lin, float2(m.x, a.y)).rgb * half(w12.x * w0.y) + i.sample(lin, float2(a.x, m.y)).rgb * half(w0.x * w12.y) + i.sample(lin, m).rgb * half(w12.x * w12.y)
          + i.sample(lin, float2(b.x, m.y)).rgb * half(w3.x * w12.y) + i.sample(lin, float2(m.x, b.y)).rgb * half(w12.x * w3.y);
  return saturate(v / half(w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y));
}
struct Place { float2 origin, size; uint sharp; };
kernel void show(texture2d<half> i [[texture(0)]], texture2d<half, access::write> o [[texture(1)]], constant Place &k [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
  float2 u = (float2(p) + .5 - k.origin) / k.size;
  o.write(half4(all(u > 0) && all(u < 1) ? (k.sharp ? sharp(i, u) : plain(i, u)) : half3(0), 1), p);
}
