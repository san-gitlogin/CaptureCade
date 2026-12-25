<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/banner-light.svg">
    <img alt="CaptureCade" src="docs/assets/banner-light.svg" width="820">
  </picture>
</p>

<h1 align="center">Play GTA 6 at 60 fps on your Mac</h1>

<p align="center">GTA 6 runs at 30 on the console. CaptureCade takes the picture from your USB capture card<br>and builds the frames in between, live. Tested with GTA 6 on a PlayStation 5.</p>

<p align="center"><a href="https://github.com/san-gitlogin/CaptureCade/releases/latest"><b>Download for Mac</b></a> · 1 MB · macOS 14 or later · Apple silicon · free for personal use</p>

<p align="center"><img src="docs/assets/screens/01-playing.png" width="820" alt="A game playing in CaptureCade, with the controls showing at the bottom"></p>

| | |
|---|---|
| **60 fps** | 30 fps games shown at 60. In GTA 6: 59 to 60 a second, 0 dropped |
| **Fast** | 3.6 ms from the app to the screen in *Lowest delay*. Apple's own video layer: 8.1 ms in the same test |
| **Light** | 1 MB to download. About 20 % of one processor core while playing |
| **Native** | Swift and Metal, on Apple's frameworks only. No Electron, no driver, no account |
| **Mac and iPad** | One engine for both. The Mac app is ready; the [iPad version](#ipad) can be built, and has not been tried on a real iPad |

<sub>Measured on a MacBook Pro M3 Pro ([details](#how-fast-it-is-measured)). The pictures show the real app with a made-up game.</sub>

---

## Contents

- [Install](#install) · [Can I trust it?](#can-i-trust-it)
- [What it does](#what-it-does)
- [Streaming: they see you, you see the game](#streaming-they-see-you-you-see-the-game)
- [How fast it is, measured](#how-fast-it-is-measured)
- [What you need](#what-you-need)
- [Keys](#keys) · [If something is wrong](#if-something-is-wrong)
- [What is not proven yet](#what-is-not-proven-yet)
- [Build and test](#build-and-test) · [Licence](#licence)

---

## Install

1. Download **CaptureCade-….dmg** from [Releases](https://github.com/san-gitlogin/CaptureCade/releases/latest) and open it.
2. Drag **CaptureCade** onto **Applications**.
3. Open it from Applications. macOS says it cannot check the app. Click **Done**.
4. Open **System Settings, Privacy & Security**, scroll down to *Security*, and click **Open Anyway**. Enter your password, then click **Open**.
5. macOS asks for the camera and the microphone. Click **Allow** twice: that is how a Mac sees a capture card.

Steps 3 to 5 happen once. On a PlayStation 5, also turn off **Settings, System, HDMI, Enable HDCP**, or the picture stays black.

Then plug the card straight into the Mac, and the console's HDMI cable into the card. That is all.

<p align="center"><img src="docs/assets/screens/06-waiting.png" width="560" alt="CaptureCade waiting for a card: console, HDMI, capture card, USB, this Mac"></p>

### Can I trust it?

**Apple has not checked this app.** Apple checks only apps whose makers pay for its developer programme, and CaptureCade is a
free project by one person. That is why step 4 exists. macOS is right to ask, so here is what you can check instead of taking our word:

- **All of the code is here.** You can read it, and [build it yourself](#build-and-test) with one command. Then macOS has nothing to ask.
- **It never uses the network.** There is no network code in it, and a test fails if any appears.
- **It stores no pictures and no sound.** Your cameras stay off until you add one, and their light goes out when you hide them.
- **It changes nothing on your Mac:** no driver, no administrator rights, no system settings. To remove it, drag it to the Bin.
- **You can check the download:** `shasum -a 256 CaptureCade-*.dmg` must match the checksum on the release page.

Only open a copy that you downloaded from this page. More in [SECURITY.md](SECURITY.md).

---

## What it does

| | |
|---|---|
| **Starts by itself** | Finds the card among webcams and iPhones, picks the best size and rate, connects its sound. |
| **Smooth** | GTA 6 and other 30 fps games move at 60, with real in-between pictures. Or 120, or off. |
| **Even** | Some cards double or lose a picture every second. CaptureCade puts each one back where it belongs in time. |
| **Recovers alone** | Pulled cable, console asleep, power cut, another app holding the card: it says what is wrong in plain words and comes back alone. |
| **Light** | About a fifth of one processor core. It does less on a hot or slow Mac instead of stuttering, and draws nothing while its window is covered. |
| **At a glance** | A light in the menu bar shows how the game is running, with quick controls under it. |

<table>
<tr>
<td align="center" width="50%"><img src="docs/assets/screens/07-menu-bar.png" width="300" alt="The menu bar panel: 60 FPS, delays, quick controls, cameras"><br><b>In the menu bar</b><br><sub>Green is smooth. If it is not, it says why</sub></td>
<td align="center" width="50%"><img src="docs/assets/screens/08-adjust.png" width="300" alt="Sliders for one camera"><br><b>Each camera, just so</b><br><sub>Where you are in the picture, shape, soft edges, corners</sub></td>
</tr>
</table>

---

## Streaming: they see you, you see the game

Your own face over the game hides the map and the speedometer. So switch on **Only for Viewers**: your game stays whole, and a
second window, *CaptureCade Stream*, shows it with your cameras.

<table>
<tr>
<td align="center" width="50%"><img src="docs/assets/screens/02-you-see.png" alt="The player's window: only the game"><br><b>What you see</b></td>
<td align="center" width="50%"><img src="docs/assets/screens/03-viewers-see.png" alt="The stream window: the game with the streamer's camera"><br><b>What your viewers see</b></td>
</tr>
</table>

1. Move the mouse over the game, click the camera button, then **Add Camera**: the Mac's own, an iPhone, a webcam. Up to four, one of them an iPhone.
2. In the same menu, choose **Only for Viewers**.
3. In OBS (macOS 13 or later), add **macOS Screen Capture**, method **Window Capture**, window **CaptureCade Stream**. OBS can take the sound with it.

The stream window may lie behind your game, also in full screen. The larger it is, the sharper your stream; the menu bar panel shows the size.

Cameras can lie over the game or have a place beside it, so that nothing is covered. Drag them, pull a corner or a side,
double-click for sliders.

<table>
<tr>
<td align="center" width="50%"><img src="docs/assets/screens/04-beside.png" alt="Two cameras beside the game"><br><b>Beside the game</b><br><sub>Six fixed layouts; <code>L</code> goes to the next</sub></td>
<td align="center" width="50%"><img src="docs/assets/screens/05-soft.png" alt="One round camera and one with soft edges"><br><b>Or over it</b><br><sub>Any shape, with a frame or soft edges</sub></td>
</tr>
</table>

---

## How fast it is, measured

One evening of GTA 6 on a PlayStation 5, through a 1080p60 USB 3 card (MS2130), on a MacBook Pro M3 Pro. All of this ran at
once: the game at 60, two real cameras, the stream window, and a live capture of it, as a streaming app does.

| | |
|---|---|
| Pictures on the screen | 59 to 60 a second |
| Pictures dropped | 0 |
| Pictures the streaming side gets | 58 a second |
| Card to screen, smooth motion at 60 | about 55 ms, of which 33 ms are the wait for the next picture of a 30 fps game |
| Sound | about 60 ms on the Mac's speakers, no breaks. Bluetooth headphones add 110 ms or more |
| Processor | about 20 % of one core, and 7 % of one for the cameras |
| Memory | about 350 MB with the cameras, and it did not grow |
| Heat | no warning from macOS |

**Lowest delay** in the menu bar panel shows every picture as soon as it can be there, with more small stutters. In a test with 60 fps
pictures, half reached the screen within 3.6 ms, against 8.1 ms through Apple's `AVSampleBufferDisplayLayer`. The slowest 5 % took about
as long in both, 12 to 13 ms. This leaves out the time in the card and the cable.

---

## What you need

- A Mac with Apple silicon (M1 or later) and macOS 14 or later. Intel Macs cannot run it.
- A USB capture card that works without a driver ("UVC"). Nearly all do. [What we know about cards](docs/CARDS.md)
- For 1080p at 60, a USB 3 port and cable, without a hub in between.

### iPad

The iPad version shares the engine and needs a USB-C iPad with iPadOS 17 or later. It builds and plays in our tests on a Mac.
It has not been tried on a real iPad, and has no cameras or stream window. To install it you need Xcode; there is no download yet.

An iPhone cannot take a capture card, but it can be one of your cameras.

---

## Keys

| Key | |
|---|---|
| `F` | Full screen |
| `M` | Mute |
| `0` `1` `2` | Smooth motion off, 60, highest |
| `C` | Show or hide your cameras |
| `L` | Next camera layout |
| `I` | Details, for the curious |

---

## If something is wrong

| You see | Do |
|---|---|
| "Connect your capture card" | Try another cable or port. Webcams and iPhones are ignored on purpose |
| A black picture | Is the console awake, and its cable in the card's *input*? Then turn off HDCP |
| "This connection limits your card" | Plug it into the Mac itself, not into a hub |
| No sound | Unplug every cable from the card, its power too, for ten seconds. Then look in System Settings, Privacy & Security, Microphone |
| Left and right are swapped | Options, *Swap left and right sound* |
| A camera is missing | The menu bar panel says why, for example "Black picture: is its lens covered?" |
| An iPhone went off | You tapped Disconnect on it, or it went out of reach. Click its eye in the menu bar panel. A Mac takes one iPhone at a time |
| Anything else | Help, *Show Log in Finder*, and [open an issue](https://github.com/san-gitlogin/CaptureCade/issues) with it. It holds names of devices and numbers, never pictures |

---

## What is not proven yet

We would rather say it here than have you find out:

- It was built and measured on one Mac (M3 Pro, macOS 15) with one card and one console, a PlayStation 5. Other consoles, other chips, macOS 14 and 26, and 4K cards should work, and the tests imitate them, but nobody has seen them.
- The stream was measured with the same system capture that OBS uses, not yet with OBS itself.
- Two displays, a Mac that sleeps in the middle of a game, and many hours without a break.

[Every situation we thought of, and what holds it](docs/TEST_PLAN.md). If you have another Mac or card, tell us how it went.

---

## Build and test

Needs only Apple's Command Line Tools (`xcode-select --install`), not Xcode.

```bash
git clone https://github.com/san-gitlogin/CaptureCade && cd CaptureCade
tools/install.sh         # build it and put it into Applications
tests/run.py             # every test that needs no card
tests/run.py --unseen    # the ones that can run while someone plays
tests/run.py --card      # plus your real card
```

[Architecture](docs/ARCHITECTURE.md) · [Decisions](docs/DECISIONS.md) · [Testing](docs/TESTING.md) · [Cards](docs/CARDS.md) ·
[Where things stand](docs/PROGRESS.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [For AI agents](AGENTS.md)

---

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE.md): free for personal and other noncommercial use, with the whole source open to read,
change and share. Not for sale.

CaptureCade is not made or approved by Apple, Sony, Microsoft, Nintendo or any maker of games or cards. Their names belong to them.
