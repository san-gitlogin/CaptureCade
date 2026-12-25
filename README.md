<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/banner-light.svg">
    <img alt="CaptureCade, a native capture card app for Mac with Apple silicon: 30 fps in, 60 fps out" src="docs/assets/banner-light.svg" width="820">
  </picture>
</p>

<h1 align="center">Capture card app for Mac: play your console at 60 fps</h1>

<p align="center">Connect a PS5, Xbox or Switch to your Mac with a USB capture card and play in a window or full screen.<br>
30 fps games are shown at 60, and your cameras go right into the picture. No OBS or QuickTime needed.</p>

<p align="center"><b>GTA 6 is locked to 30 fps on every console. With CaptureCade you see it at 60, or up to 120 on a 120 Hz screen.</b><br>
<sub>Tested on a PlayStation 5: 59 to 60 fps, no dropped frames. The game runs on your console; your Mac draws the extra frames.</sub></p>

<p align="center"><a href="https://github.com/san-gitlogin/CaptureCade/releases/latest"><b>Download for Mac</b></a> · 1 MB · Apple silicon · macOS 14 or later · free for personal use</p>

<p align="center"><a href="https://youtu.be/lxAOvIHASrw"><img src="docs/assets/video-thumb.jpg" width="820" alt="Video: I play my console on my Mac at 60 fps while the game runs at 30"></a><br>
<b><a href="https://youtu.be/lxAOvIHASrw">Watch it switched off and on in GTA 6</a></b> · 1:32 · choose 1080p60 to see the difference</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/chip-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/chip-light.png">
    <img src="docs/assets/chip-light.png" width="820" alt="30 frames a second come in from the capture card. Unified memory: the GPU reads each frame where it arrives. The GPU finds the motion and draws the frame in between, about 13 % busy. The CPU uses about 20 % of one core. 60 frames a second come out.">
  </picture>
</p>

<p align="center"><img src="docs/assets/screens/01-playing.png" width="820" alt="The CaptureCade window: the game, two cameras over it, and the control bar with smooth motion, volume, cameras, options and full screen"></p>

## Features

| | |
|---|---|
| **60 fps** | Draws the missing frames of 30 fps games. 120 on a 120 Hz screen |
| **Plug and play** | Finds your card, its best mode and its sound by itself |
| **Cameras** | Up to four: MacBook, iPhone, webcam or a second card |
| **Layouts** | Cameras over the game, or beside it in five fixed layouts |
| **Camera looks** | Size, shape, zoom, frame, soft edges, see-through |
| **Only for Viewers** | They see your cameras, your own game stays clear |
| **Menu bar icon** | Live fps, volume, mute, full screen and cameras in one click |
| **Sound** | Volume, mute, swap left and right |
| **Lowest delay** | One switch for fast games |
| **Fixes itself** | Comes back after a pulled cable or a sleeping console, and says what is wrong |

## Why not OBS or QuickTime for a capture card?

They show the picture as it arrives: 30 fps stays 30. CaptureCade is made for playing, and uses the GPU in your Mac to draw the missing frames.
In GTA 6 that gave 59 to 60 fps with no dropped frames, for about 20 % of one processor core.
Drawing a frame in between means waiting for the next one, so the picture is about 55 ms behind the console's signal. **Lowest delay** shortens that. [All numbers](docs/MEASURED.md)

It is a native app in Swift and Metal: 1 MB, no driver, no account, no network.

## Cameras and streaming

<p align="center"><img src="docs/assets/screens/04-beside.png" width="620" alt="The game on the left, two cameras beside it on the right"></p>

Click the camera button, then **Add Camera**. Drag it anywhere, pull a corner to resize, double-click for more.

**To stream:** turn on **Only for Viewers**. In OBS, add **macOS Screen Capture** and choose the window **CaptureCade Stream**.

## Menu bar

The icon shows how your game is running. Click it for quick controls.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screens/menu-icon-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/screens/menu-icon-light.png">
    <img src="docs/assets/screens/menu-icon-light.png" width="620" alt="The menu bar icon in five states: no card, starting, smooth at 60 FPS, warning, problem">
  </picture>
</p>

<p align="center">
  <img src="docs/assets/screens/07-menu-bar.png" width="270" alt="The menu bar panel: 60 FPS, delays, quick controls, cameras">
  &nbsp;&nbsp;
  <img src="docs/assets/screens/08-adjust.png" width="270" alt="Sliders for one camera: position, shape, edges">
</p>

## Install on macOS

1. Open the [download](https://github.com/san-gitlogin/CaptureCade/releases/latest) and drag **CaptureCade** to **Applications**.
2. Open it. macOS says it cannot check the app: click **Done**.
3. In **System Settings, Privacy & Security**, click **Open Anyway**.
4. Allow the camera and the microphone. That is how a Mac sees a capture card.

On a PlayStation 5, turn off **Settings, System, HDMI, Enable HDCP**.

**Why the warning?** Apple checks only apps from paid developer accounts, and this one is free. The code is all here, it never goes online, and it saves no pictures or sound. [More](SECURITY.md)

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

Free for personal use, and for individual streamers, also when they earn money with their streams.
Companies, esports teams and tournament organizers need to [ask first](LICENSE.md#commercial-use).

[PolyForm Noncommercial, with a permission for streamers](LICENSE.md). Not affiliated with Apple, Sony, Rockstar Games or any card maker.
