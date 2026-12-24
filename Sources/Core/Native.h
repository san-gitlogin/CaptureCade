// The two jobs that must never wait or allocate: feeding the speakers, and looking at every captured frame.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// --- Sound: one writer thread (the card), one reader thread (the speakers), two different clocks. ---
typedef struct SCSound SCSound;
typedef struct { double delayMs, marginMs, ratePpm; uint64_t gaps, skips; bool playing; } SCSoundState;
SCSound *sc_sound_new(double inRate, double outRate);
void sc_sound_free(SCSound *);
void sc_sound_write(SCSound *, const float *left, const float *right, int stride, int frames);
void sc_sound_read(SCSound *, float *left, float *right, int frames);
void sc_sound_volume(SCSound *, float volume);
void sc_sound_hold(SCSound *, double ms); // extra delay so sound does not run ahead of the picture
SCSoundState sc_sound_state(SCSound *);

// --- Picture: what changed since the last new frame, read from every 8th or 16th line. ---
typedef struct { uint32_t changed, samples; uint8_t brightest; uint32_t outOfRange, luma; } SCLook;
// lumaStep/lumaAt: where brightness sits in each line (1/0 planar, 2/0 yuvs, 2/1 2vuy). wide: 16-bit samples.
SCLook sc_look(const uint8_t *base, size_t rowBytes, size_t lineBytes, int lines, int every, int phase, int lumaStep, int lumaAt, bool wide, const uint8_t *reference);
size_t sc_keep(const uint8_t *base, size_t rowBytes, size_t lineBytes, int lines, int every, int phase, uint8_t *reference);
