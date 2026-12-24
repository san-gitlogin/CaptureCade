# Releasing

1. `VERSION` and `CHANGELOG.md`. 2. `tests/run.py --card`, no failures, skips explained. 3. `tools/install.sh`, then play for ten minutes.
4. `tools/release.sh` writes a zip and its checksum to `build/release/`. 5. Ask the owner before anything is pushed or published.

The signature is a self-made certificate in `~/.siliconcapture-signing`. It keeps the camera permission across updates on
this Mac. Other people's Macs will warn about it; giving the app to others properly needs an Apple Developer account.
