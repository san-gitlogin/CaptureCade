# Silicon Capture 0.2

Play a console on an Apple Silicon Mac through a USB capture card. Open the app; the game appears. Swift, Metal and a little C.
Written from scratch: nothing is copied from Veyra (GPL-3.0) or OBS.

- `./build.sh` builds `build/Silicon Capture.app` (Command Line Tools are enough, macOS 14 or later).
- `./test.sh` runs every test that needs no card and opens no window (about 15 s).
- `./shot.sh name --sim STORY --seconds 6` photographs a state after `./build.sh build/dev`. Stories: ps5, 4k, hdr, usb2, black, silent, replug, unsure, none.
- `./build-pad.sh` compiles the iPad app against UIKit on this Mac (Catalyst). A build for a real iPad needs Xcode.
- What happened with a real card: Help, Show Log in Finder (`~/Library/Logs/Silicon Capture/log.txt`).

## How it works

| Part | File | In short |
|---|---|---|
| Finding the card | `Cards.swift`, `Capture.swift` | macOS lists iPhones, webcams and virtual cameras next to capture cards; only cards are opened. Sound is matched by USB identity, never the Mac's microphone. |
| Choosing the mode | `Cards.swift` | 16:9, 1080p or more, a rate that divides 60, then 60 fps, then size, then uncompressed. Dead modes are skipped after 4 s. |
| Picture | `Engine.swift`, `Shaders.metal` | The GPU reads the card's memory directly. YUY2, UYVY, NV12, 10-bit, BGRA; TV and computer range; HDR10 and HLG passed on as HDR. |
| Smooth motion | same | A 30 fps game arrives as 60 with every picture doubled. Repeats are detected and real in-between pictures are made. |
| Timing | `Pacer.swift`, `Player.swift` | The display's clock decides; even spacing first, lasting delay never. |
| Sound | `Native.c`, `Sound.swift` | Follows the card's clock by changing speed at most 0.2 %. Never changes the output device's settings. |
| Weak chips | `Governor.swift` | Watches whether pictures are ready in time, not which chip it is. Gives up extras in steps, then takes them back. |

## Measured 2026-12-24, M3 Pro, macOS 15.8.1, simulated card (30 fps game in a 1080p60 signal)

| | |
|---|---|
| 50 s run | 59.9 pictures/s shown, 0 dropped, 0 sound gaps |
| Card to screen | 31 ms typical, 46 ms slowest 5 % (the made picture shows first; the real one follows half a step later). 45-47 ms with Lowest delay off |
| Load | GPU 14 %, 7 % of one CPU core, 197 MB, no growth |
| 13 times the motion work, as a stand-in for a slow GPU | 60 shown/s, 0 dropped, after stepping down by itself |
| Enlarging real footage 720p to 1080p | 36.6 dB; MetalFX 35.4 dB at about 4 times the GPU time |

Times are what macOS reports, not a camera pointed at the screen.

## Not proven yet

- A live picture and sound from a real card. The owner's V-Z632 (MS2130, 345f:2130) was only listed, not opened.
- M1, A18 Pro (MacBook Neo) or any chip other than the M3 Pro.
- A real iPad. iPhone cannot use USB capture cards; Vision Pro needs a special Apple entitlement.
- Colours when a card labels HD as BT.601: treated as BT.709; Options, Colours overrides it.
- MS2109 sound correction (from Linux's notes), 4K60 and HDR from real cards, PCIe or driver-based cards (Blackmagic, Magewell Pro).
