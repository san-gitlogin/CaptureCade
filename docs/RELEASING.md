# Releasing

1. `VERSION` and `CHANGELOG.md`. 2. `tests/run.py --card` on a quiet Mac. `tools/release.sh` refuses unless every tier passed with exactly this code. 3. `tools/install.sh`, then play for ten minutes.
4. `tools/release.sh` writes a disk image and its checksum to `build/release/`. If the look changed: `tools/photo.sh`, `tests/run.py --tier face`, `assets/demo/readme.py`. 5. Ask the owner before anything is pushed or published.

The signature is a self-made certificate in `~/.siliconcapture-signing`. It keeps the camera permission across updates on
this Mac. Other people's Macs will warn about it; giving the app to others properly needs an Apple Developer account.

## What search engines and GitHub read

Set these with the first publish; the README's title and first lines use the same words.

- **Description:** Capture card app for Mac. Play PS5, Xbox or Switch at 60 fps through a USB capture card, 30 fps games like GTA 6 included. Native for Apple silicon.
- **Topics:** capture-card, gta6, macos, apple-silicon, ps5, frame-interpolation, frame-generation, 60fps, hdmi-capture, uvc, usb-video, metal, swift, streaming, webcam-overlay, menubar-app, console-gaming, low-latency, obs-alternative
- **Release title:** CaptureCade <version>: capture card app for Mac
- **Social preview** (Settings, General): the banner as a 1280 x 640 picture, `docs/assets/social.png`.
