<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/banner-light.svg">
    <img alt="CaptureCade" src="docs/assets/banner-light.svg" width="820">
  </picture>
</p>

<h1 align="center">Play GTA 6 at 60 fps on your Mac</h1>

<p align="center">Plug in a USB capture card, open the app, play. No OBS or QuickTime needed.<br>
Games that run at 30 fps are shown at 60. Tested with GTA 6 on a PlayStation 5.</p>

<p align="center"><a href="https://github.com/san-gitlogin/CaptureCade/releases/latest"><b>Download for Mac</b></a> · 1 MB · Apple silicon · macOS 14 or later · free for personal use</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/chip-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/chip-light.png">
    <img src="docs/assets/chip-light.png" width="820" alt="30 frames a second come in from the capture card. Unified memory: the GPU reads each frame where it arrives. The GPU finds the motion and draws the frame in between, about 13 % busy. The CPU uses about 20 % of one core. 60 frames a second come out.">
  </picture>
</p>

## Why not OBS or QuickTime?

They show the picture as it arrives: 30 fps stays 30. CaptureCade is made for playing, and uses the GPU in your Mac to draw the missing frames.

| | |
|---|---|
| **Smooth** | GTA 6 at 59 to 60 fps, 0 frames dropped |
| **Light** | About 20 % of one processor core |
| **Native** | Swift and Metal. No driver, no account, no network |
| **No setup** | Finds your card, its best mode and its sound |

Measured on a MacBook Pro M3 Pro. [All numbers](docs/MEASURED.md)

## Install

1. Open the [download](https://github.com/san-gitlogin/CaptureCade/releases/latest) and drag **CaptureCade** to **Applications**.
2. Open it. macOS says it cannot check the app: click **Done**.
3. In **System Settings, Privacy & Security**, click **Open Anyway**.
4. Allow the camera and the microphone. That is how a Mac sees a capture card.

On a PlayStation 5, turn off **Settings, System, HDMI, Enable HDCP**.

**Why the warning?** Apple checks only apps from paid developer accounts, and this one is free. The code is all here, it never goes online, and it saves no pictures or sound. [More](SECURITY.md)

## Streaming

Add up to four cameras, one of them an iPhone. Turn on **Only for Viewers**: they see you, and your own game stays clear.

In OBS, add **macOS Screen Capture** and choose the window **CaptureCade Stream**.

<p align="center">
  <img src="docs/assets/screens/07-menu-bar.png" width="270" alt="The menu bar panel: 60 FPS, delays, quick controls, cameras">
  &nbsp;&nbsp;
  <img src="docs/assets/screens/08-adjust.png" width="270" alt="Sliders for one camera: position, shape, edges">
</p>

## You need

- A Mac with an M1 or later.
- A USB capture card that works without a driver, as most do. [Cards](docs/CARDS.md)
- A USB 3 port for 1080p at 60.

**iPad:** a version is in the code, but nobody has tried it on a real iPad yet.

## Keys

`F` full screen · `M` mute · `0` `1` `2` smooth motion off, 60, highest · `C` cameras · `L` camera layout · `I` details

## Problems

| | |
|---|---|
| Black picture | Wake the console. Turn off HDCP |
| No sound | Unplug the card completely for ten seconds |
| Card not found | Try another cable, or a port on the Mac itself |
| iPhone camera went off | Click its eye in the menu bar panel. A Mac uses one iPhone at a time |

Something else? [Open an issue](https://github.com/san-gitlogin/CaptureCade/issues).

## Build it yourself

```bash
xcode-select --install   # once
tools/install.sh
```

[How it works](docs/ARCHITECTURE.md) · [Tests](docs/TESTING.md) · [What is not proven yet](docs/TEST_PLAN.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

## Licence

[PolyForm Noncommercial](LICENSE.md). Free for personal use. Not affiliated with Apple, Sony, Rockstar Games or any card maker.
