#include "Native.h"
#include <arm_neon.h>
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

enum { TAPS = 64, PHASES = 512, CAP = 1 << 16, MASK = CAP - 1 };
struct SCSound {
  float *ring, *table;            // stereo pairs; PHASES+1 filters of TAPS
  _Atomic uint64_t w, r;
  _Atomic float volume; _Atomic double hold; _Atomic int block; // the largest piece the card sends at once
  double in, out, frac, trim, glide, drift, margin;
  int64_t low; int seen, calm; bool playing; float gain;
  int64_t leap; int leapAt, leapFor; // a catch-up jump in progress: how far, and how much of its cross-fade is done
  _Atomic uint64_t gaps, skips; _Atomic double sDelay, sMargin, sPpm; _Atomic bool sPlaying;
};
static double bessel(double x) { double s = 1, t = 1; for (int k = 1; k < 40; k++) { t *= (x / 2 / k) * (x / 2 / k); s += t; } return s; }

SCSound *sc_sound_new(double in, double out) {
  SCSound *s = calloc(1, sizeof *s);
  s->ring = calloc(CAP * 2, sizeof(float)); s->table = malloc(sizeof(float) * TAPS * (PHASES + 1));
  s->in = in; s->out = out; s->margin = in * .005; s->volume = 1; s->low = INT64_MAX;
  // Kaiser-windowed sinc: flat to 20 kHz, about 90 dB down where images would fold back.
  double fc = .925 * (out < in ? out / in : 1), beta = 8.9;
  for (int p = 0; p <= PHASES; p++) {
    double sum = 0; float *t = s->table + p * TAPS;
    for (int i = 0; i < TAPS; i++) {
      double x = i - (TAPS / 2 - 1) - (double)p / PHASES, y = x / (TAPS / 2);
      double k = fabs(y) < 1 ? bessel(beta * sqrt(1 - y * y)) / bessel(beta) : 0, a = M_PI * x * fc;
      sum += t[i] = (float)(k * (fabs(a) < 1e-9 ? 1 : sin(a) / a));
    }
    for (int i = 0; i < TAPS; i++) t[i] /= (float)sum;
  }
  return s;
}
void sc_sound_free(SCSound *s) { if (s) { free(s->ring); free(s->table); free(s); } }
void sc_sound_volume(SCSound *s, float v) { atomic_store_explicit(&s->volume, v, memory_order_relaxed); }
void sc_sound_hold(SCSound *s, double ms) { atomic_store_explicit(&s->hold, ms, memory_order_relaxed); }

void sc_sound_write(SCSound *s, const float *l, const float *r, int stride, int n) {
  uint64_t w = atomic_load_explicit(&s->w, memory_order_relaxed), rd = atomic_load_explicit(&s->r, memory_order_acquire);
  if (w - rd + n + TAPS > CAP) return; // nobody is listening (output asleep): keep what is there
  for (int i = 0; i < n; i++) { uint64_t k = ((w + i) & MASK) * 2; s->ring[k] = l[i * stride]; s->ring[k + 1] = r[i * stride]; }
  if (n > atomic_load_explicit(&s->block, memory_order_relaxed)) atomic_store_explicit(&s->block, n, memory_order_relaxed);
  atomic_store_explicit(&s->w, w + n, memory_order_release);
}

static inline void sample(const SCSound *s, uint64_t r, const float *t, float m, float *l, float *q) {
  const float *u = t + TAPS; float a = 0, b = 0;
  for (int k = 0; k < TAPS; k++) { float c = t[k] + (u[k] - t[k]) * m; uint64_t at = ((r + k) & MASK) * 2; a += c * s->ring[at]; b += c * s->ring[at + 1]; }
  *l = a; *q = b;
}

void sc_sound_read(SCSound *s, float *L, float *R, int n) {
  uint64_t w = atomic_load_explicit(&s->w, memory_order_acquire), r = atomic_load_explicit(&s->r, memory_order_relaxed);
  double base = s->in / s->out, hold = atomic_load_explicit(&s->hold, memory_order_relaxed) * s->in / 1000;
  // The two clocks slide past each other, so now and then a whole piece arrives just after it was needed.
  double least = fmin(s->in * .025, fmax(s->in * .005, atomic_load_explicit(&s->block, memory_order_relaxed) + s->in * .001)); if (s->margin < least) s->margin = least;
  double want = s->margin > hold ? s->margin : hold;
  int64_t have = (int64_t)(w - r) - TAPS, need = (int64_t)ceil(n * base * 1.003) + 1;
  if (!s->playing && have >= need + (int64_t)want) { s->playing = true; s->low = INT64_MAX; s->seen = 0; }
  if (s->playing && have > (int64_t)(s->in * .25)) { // far behind, for example after the Mac slept: jump to now
    r = w - TAPS - need - (uint64_t)want; s->gain = 0; have = (int64_t)(w - r) - TAPS; s->leap = 0; s->low = INT64_MAX; s->seen = 0; atomic_fetch_add_explicit(&s->skips, 1, memory_order_relaxed);
  }
  float target = s->playing ? atomic_load_explicit(&s->volume, memory_order_relaxed) : 0, step = 1.f / (float)(s->out * .004);
  double soft = 1 - exp(-1 / (s->out * .8)); int i = 0; // speed changes glide, so there is nothing to hear
  for (; s->playing && i < n; i++) {
    if ((int64_t)(w - r) <= TAPS) { // ran dry: fade was impossible, so remember to keep more next time
      s->playing = false; s->gain = 0; s->calm = 0; s->leap = 0; atomic_fetch_add_explicit(&s->gaps, 1, memory_order_relaxed);
      if (s->margin < s->in * .04) s->margin += s->in * .004;
      break;
    }
    double p = s->frac * PHASES; int q = (int)p; float m = (float)(p - q), a, b; const float *t = s->table + q * TAPS;
    sample(s, r, t, m, &a, &b);
    if (s->leap) {
      if ((int64_t)(w - r) - s->leap <= TAPS) s->leap = 0; // not enough left after all: stay where we are
      else {
        float c, d, x = (float)++s->leapAt / (float)s->leapFor; sample(s, r + (uint64_t)s->leap, t, m, &c, &d); a += (c - a) * x; b += (d - b) * x;
        if (s->leapAt >= s->leapFor) { r += (uint64_t)s->leap; s->leap = 0; }
      }
    }
    s->gain += fmaxf(-step, fminf(step, target - s->gain)); L[i] = a * s->gain; R[i] = b * s->gain;
    s->glide += (s->trim - s->glide) * soft; s->frac += base * (1 + s->glide); int adv = (int)s->frac; r += adv; s->frac -= adv;
  }
  for (; i < n; i++) L[i] = R[i] = 0;
  atomic_store_explicit(&s->r, r, memory_order_release);
  // Two clocks never agree. Steer the lowest level seen in each second towards the margin by changing
  // speed by at most 0.2 %, which nobody can hear, instead of dropping or repeating samples.
  int64_t left = (int64_t)(w - r) - TAPS; if (left < s->low) s->low = left; s->seen += n;
  if (s->playing && s->seen >= s->out) {
    double e = (s->low - want) / s->in;
    // Late for a whole second by more than anyone's clock can explain: something paused. At 0.2 % that would take most
    // of a minute, so fade over to the present within 10 ms instead.
    if (e > .025 && !s->leap) { s->leap = s->low - (int64_t)want; s->leapAt = 0; s->leapFor = (int)(s->out * .01); atomic_fetch_add_explicit(&s->skips, 1, memory_order_relaxed); e = 0; }
    // Learn the clocks' difference only near the target. Learning during a long approach overshoots it and runs dry.
    if (fabs(e) < .006) { s->drift += e * .0009; s->drift = fmax(-.0015, fmin(.0015, s->drift)); }
    s->trim = fmax(-.002, fmin(.002, e * (e < 0 ? .2 : .06) + s->drift));
    atomic_store_explicit(&s->sDelay, (left + TAPS / 2) * 1000.0 / s->in, memory_order_relaxed); atomic_store_explicit(&s->sPpm, s->trim * 1e6, memory_order_relaxed);
    if (++s->calm > 120 && s->margin > least) { s->margin -= s->in * .001; s->calm = 60; } // two clean minutes: try less delay
    s->low = INT64_MAX; s->seen = 0;
  }
  atomic_store_explicit(&s->sMargin, want * 1000 / s->in, memory_order_relaxed); atomic_store_explicit(&s->sPlaying, s->playing, memory_order_relaxed);
}
SCSoundState sc_sound_state(SCSound *s) { return (SCSoundState){ s->sDelay, s->sMargin, s->sPpm, s->gaps, s->skips, s->sPlaying }; }

SCLook sc_look(const uint8_t *base, size_t row, size_t bytes, int lines, int every, int phase, int step, int at, bool wide, const uint8_t *ref) {
  SCLook o = { 0 };
  for (int y = phase; y < lines; y += every) {
    const uint8_t *p = base + (size_t)y * row; uint32_t c = 0, x = 0; uint8_t top = 0;
    if (wide) { // 10-bit samples: compare the 8 bits that matter, in the high byte
      for (size_t i = 1; i < bytes; i += 2) { int d = p[i] - (ref ? ref[i] : p[i]); c += d > 2 || d < -2; if (p[i] > top) top = p[i]; }
      o.samples += bytes / 2; o.luma += bytes / 2;
    } else {
      if (ref) {
        size_t i = 0; const uint8x16_t three = vdupq_n_u8(3);
        while (i + 16 <= bytes) { // 16 bytes at once; the small counters are emptied before they can overflow
          uint8x16_t n = vdupq_n_u8(0); for (int k = 0; k < 255 && i + 16 <= bytes; k++, i += 16) n = vsubq_u8(n, vcgtq_u8(vabdq_u8(vld1q_u8(p + i), vld1q_u8(ref + i)), three));
          c += vaddlvq_u8(n);
        }
        for (; i < bytes; i++) { int d = p[i] - ref[i]; c += d > 3 || d < -3; }
      }
      for (size_t i = at; i < bytes; i += step * 5) { uint8_t v = p[i]; x += (v < 10) | (v > 245); if (v > top) top = v; }
      o.samples += bytes; o.luma += bytes / (step * 5);
    }
    o.changed += c; o.outOfRange += x; if (top > o.brightest) o.brightest = top; if (ref) ref += bytes;
  }
  return o;
}
size_t sc_keep(const uint8_t *base, size_t row, size_t bytes, int lines, int every, int phase, uint8_t *ref) {
  size_t n = 0; for (int y = phase; y < lines; y += every, n += bytes) memcpy(ref + n, base + (size_t)y * row, bytes); return n;
}
