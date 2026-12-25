# Agent instructions: CaptureCade

The shared brief for every AI assistant here (Claude, Codex, Copilot, Gemini, Cursor). Read it before changing anything.

## What this is

A native app that shows a console through a USB capture card on Apple Silicon Macs, with the iPad sharing all but the
frame. Two things decide everything:

1. **Delay is the product.** Nothing on the way from card to screen may wait, queue or allocate without need.
2. **The person only opens the app.** If they must choose, search or fix something, the app has failed first.

## Layout

```
Sources/Core/     shared by Mac and iPad
  Cards.swift       which device is a card, which mode is best (pure logic)
  Pacer.swift       which picture when (pure arithmetic on times)
  Governor.swift    what to give up on a slow or hot chip (pure logic)
  Native.c/.h       sound clock and resampler, frame comparison
  Engine.swift, Shaders.metal   all pixel work, on the GPU
  Player.swift      capture thread in, screen thread out
  Capture.swift     real cards through AVFoundation; the log
  Sound.swift       any PCM in, the system's chosen output
  Health.swift      where things stand, in words; the light in the menu bar (pure logic)
  Model.swift       runs it all: finding, starting, recovering, hints
  Views.swift       everything drawn over the game
  SimCard.swift, Scene.swift    the simulated card and its test picture
  Layout.swift      where cameras lie over the game (pure arithmetic)
Sources/Cameras/  the camera helper, a process of its own (XPC)
Sources/Mac, Sources/Pad        the window around it; Mac/Cameras.swift, Adjust, Viewers (with Director: who sees the cameras), MenuBar
tests/run.py      THE test command; budgets.json holds the limits
tools/            build, install, release
docs/             ARCHITECTURE, DECISIONS, TESTING, CARDS, RELEASING, PROGRESS
```

## Rules

- **Read [docs/DECISIONS.md](docs/DECISIONS.md) before changing a behaviour.** Revise with a new entry, never by bending a test.
- **`tests/run.py` before saying done**, `--card` too when the owner's card is plugged in. Say what was skipped.
- **A bug becomes a test first.** Show it failing on the old code, then fix it.
- **Measure in real use.** Simulation missed stretched ProMotion refreshes, and the race under screen recording chose the
  wrong buffer count. A number is only true for the setup it was measured in; write that down with it.
- **Threads:** capture thread owns signal state, screen thread owns drawing, `lock` guards what crosses. Run the chaos tier
  after touching Player, Engine, Sound, Capture or Model.
- **Look at every changed screen** (`tools/shot.sh`) as a person would: no wrapped labels, one clear action, nothing over the game.
- **Never** name a chip in code, change a system sound setting, use the network, open a device that is not a card, or
  keep pictures or sound in the log.
- **On the owner's Mac:** test windows float, take no focus and close themselves. Never go full screen unless the Mac has
  been idle for a minute. Never open a person's own camera; `--cameras 3` brings demo ones. Anything that asks for permission is announced first.
- **Copy nothing** from Veyra (GPL-3.0), OBS (GPL) or Frameback (GPL). Facts and ideas are fine, code is not.
- Never push, publish or release without the owner's word. `docs/PROGRESS.md` says where things stand; update it.
