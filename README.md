<img src="docs/assets/icon.png" width="112" alt="CaptureCade icon">

# CaptureCade

**Play your console on your Mac, through a USB capture card. Built for Apple silicon.** Open the app and the game is there.

![The app while playing, with its controls showing](docs/assets/playing.png)

## Start

1. Plug the capture card straight into the Mac, and the console's HDMI cable into the card.
2. On a PlayStation 5, turn off **Enable HDCP** in Settings, System, HDMI.
3. Open **CaptureCade**. The first time, macOS asks for the camera and microphone: that is how it sees capture cards. Click Allow twice.

Move the mouse for the controls. `F` full screen, `M` mute, `I` details, `0` `1` `2` smooth motion off, 60, highest.

## What it does for you

- Finds the card among webcams and iPhones, picks the best size and rate, and connects its sound.
- Makes a 30 fps game such as GTA 6 move at 60, with real in-between pictures.
- Keeps delay low and even, and recovers alone from unplugging and hiccups.
- Does less on a slow or hot Mac instead of stuttering, and nothing at all while hidden.
- Uses no network and stores no pictures or sound.

## Needs

An Apple Silicon Mac with macOS 14 or later, and a card that follows the USB Video Class standard (nearly all USB cards).
A USB 3 port is needed for 1080p at 60. [More about cards](docs/CARDS.md).

## Yourself in the picture

Move the mouse over the game and click the camera button, then **Add Camera**: the built-in one, an iPhone, a webcam, or a second
capture card. Drag it where you like, pull a corner to resize, right-click for everything else. **C** hides and shows them all.
**Streaming:** switch on **Only for Viewers** in the camera menu. Your own game stays clean, and your streaming app takes the window
"CaptureCade Stream", where game and cameras come together. It may lie behind the game, but do not minimise it.

## If something is wrong

| You see | Do |
|---|---|
| "Connect your capture card" | Try another cable or port. Webcams and iPhones are ignored on purpose |
| A black picture | Is the console awake and its cable in the card's input? Then turn off HDCP |
| "This connection limits your card" | Plug it into the Mac itself, not a hub |
| No sound | Unplug every cable from the card, its power too, for ten seconds. Check that the console plays its sound over HDMI. On the Mac: System Settings, Privacy & Security, Microphone: turn on CaptureCade |
| Left and right are swapped | Options, Swap left and right sound |
| Anything else | Help, Show Log in Finder |

## Build and test

```bash
tools/install.sh        # build and put into Applications (needs only xcode-select --install)
tests/run.py            # every test that needs no card
tests/run.py --card     # plus your real card
```

[Architecture](docs/ARCHITECTURE.md) · [Decisions](docs/DECISIONS.md) · [Testing](docs/TESTING.md) · [Cards](docs/CARDS.md) ·
[Where things stand](docs/PROGRESS.md) · [Changelog](CHANGELOG.md) · [For AI agents](AGENTS.md)

[PolyForm Noncommercial](LICENSE.md). Not affiliated with Apple, Sony or any card maker.
