# Silicon Capture (prototype, 0.1)

Capture-card viewer for Apple Silicon: shows a console's picture at 120 fps from a 60 fps signal, with MetalFX upscaling.
Swift and Metal only. All code here was written from scratch; nothing was copied from Veyra (GPL-3.0).

- `./build.sh` builds `build/Silicon Capture.app` (Command Line Tools are enough). Open it, plug in a USB (UVC) card.
- `./score.sh` checks generated frames against real ones. `./live.sh` measures what reaches the screen, using a demo signal.
- Shaders: `Sources/Shaders.metal`. Pipeline: `Engine.swift`. Timing: `Player.swift`. Card input: `Capture.swift`.

## Measured on an M3 Pro (18 GB), macOS 15.8.1, 2026-12-24

| | Ours | Apple VTFrameRateConversion |
|---|---|---|
| One 1080p in-between frame | 1-4 ms GPU | 26 ms |
| Real footage, 1080p | 41.6 dB | 41.9 dB |
| Synthetic game scene, 1080p | 45.0 dB | 41.6 dB |

Blending two frames scores 34.9 dB on the same footage. One real clip only. GPU times move with the GPU clock.
Apple at 4K: 73 ms (blank frames).

Low Delay mode presents with display sync off, which cut arrival-to-screen from about 50 to about 20 ms. The time is
what macOS reports in a window, not an optical measurement.

## Not done / not tested
No real capture card or sound yet; HDR and 10-bit; recording; crash or long-run testing; neural enhancement.
