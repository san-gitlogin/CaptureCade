# Test plan: what people live through

Every situation we can think of, what must happen, and what holds it. Started 2026-12-25, after the owner found his game shrunk to 70 % of its
window: "only for viewers", a layout beside the game and a remembered window size were each tested, but never together.
So two things hold this list: named tests for single situations, and `tests/life.swift`, which does thousands of random things in random
order and checks after each that everything on this page still holds.

**Held by:** `life` random lives · `stories` the whole app with a simulated card · `chaos` the same under Apple's thread and memory checkers ·
`logic` `pixels` `face` parts of it · `card` the real card · `perf` speed · **hand** seen once by a person or measured on a real game, with its date ·
**open** nobody has proven it. A guard named here must exist; `static` checks that.

## 1. Starting

| # | Situation | What must happen | Held by |
|---|---|---|---|
| 1.1 | Opened with the card plugged in | the game is there, nothing asked | stories: `PS5 with a 30 fps game`; card |
| 1.2 | Opened without a card | says so, rests | stories: `nothing plugged in: says so and rests` |
| 1.3 | Card plugged in later, or sound appears after the picture | the game appears alone, with sound | stories: `the sound device appears after the picture`; card |
| 1.4 | First start on a Mac: camera and microphone questions, one after the other | asks once each, goes on by itself | logic: `permission`; face: every state has its own words |
| 1.5 | Permission refused | says where to switch it on | face |
| 1.6 | OBS, another app or a second copy of this one holds the card | says so, takes over alone when it is free; the first one plays on undisturbed | stories: `the other app lets go: the game appears alone`; card; hand 2026-12-25 (a second copy, over a real game) |
| 1.7 | An unknown device, a webcam, an iPhone nearby | never opened as the game without asking | stories: `an unknown device is asked about` |
| 1.8 | Settings from an older version, or damaged | what is good is kept | life: `a damaged camera in the settings costs only itself` |
| 1.9 | Quit and opened again, in any state | exactly as it was left | life |

## 2. The picture and the sound

| # | Situation | What must happen | Held by |
|---|---|---|---|
| 2.1 | 30 fps game, 60 fps game, slow scene after a fast one | filled to 60 evenly; left alone; nothing taken for a repeat | stories: `a 30 fps game filled to 60 is evenly spaced`, `a slow scene after a fast one: no picture is taken for a repeat` |
| 2.2 | 4K, HDR, USB 2, computer-range colours, every pixel layout | right colours, no stutter, explains a slow port | stories: `4K card in a smaller window`, `HDR signal`; pixels |
| 2.3 | Black picture (HDCP), console asleep, power cut and back | explains; recovers alone | stories: `console comes back after a power cut: game and sound return alone` |
| 2.4 | Picture without sound, sound that freezes and thaws | explains; the advice goes away again | stories: `frozen sound that comes back is heard and the advice goes away` |
| 2.5 | AirPods or another speaker chosen while playing | plays on there; the later sound is not reported as a fault | face; hand 2026-12-25 (AirPods, 172 ms, of which about 110 are Bluetooth) |
| 2.6 | Cable pulled and put back | returns alone | stories: `unplugged and plugged back in`; card |
| 2.7 | Broken frames, odd sound, stalls | never a crash, delay does not build up | stories: `broken frames and odd sound, kind`; chaos |

## 3. The window

| # | Situation | What must happen | Held by |
|---|---|---|---|
| 3.1 | Dragged through any size, full screen, small | smooth, whole picture | stories: `window dragged through sixty sizes` |
| 3.2 | Every button and key | does its job | stories: `every button and key does its job when pressed` |
| 3.3 | Closed with the red button while a stream or camera window is open | everything ends: sound, card, cameras | stories: `closing the game ends everything, also with a stream window open` |
| 3.4 | `F` after clicking the stream window | the game goes full screen, not the stream | stories: `every button and key does its job when pressed` |
| 3.5 | Covered, minimised, display asleep | draws nothing, sound goes on, comes back at once | chaos |
| 3.6 | Moved to another display, that display unplugged | same shape, keeps playing | logic: `another display`; **open** with two real displays |
| 3.7 | Lid closed, Mac asleep and awake again | game and cameras return alone | **open** |

## 4. Cameras

| # | Situation | What must happen | Held by |
|---|---|---|---|
| 4.1 | Any camera, any menu item, slider, drag, key, in any order | nothing sticks out, covers the game in a fixed layout, or gets lost | life |
| 4.2 | Pulled as flat, slim or small as it goes | can still be found and held; never ends the app | life: `shapes and sizes of a camera can be drawn, marked and held` |
| 4.3 | Black, silent, unplugged, access refused, and any mixture | named rightly, gives up its place, returns alone | face: `27 mixtures of good, black and silent cameras`; life |
| 4.4 | Hidden, removed, all off with `C` | the camera's light goes out, always | life |
| 4.5 | An old report from a camera that was stopped | does not count any more | life |
| 4.6 | Console changes its picture's shape (4:3, ultra wide) | cameras move in for now and go back to their own place later | life |
| 4.7 | Locked | the mouse cannot move it, clicks go to the game | life |
| 4.8 | A second capture card as a camera | never opened as the game | life; card |
| 4.9 | The camera helper crashes | back in seconds, the game notices nothing | hand 2026-12-25 |
| 4.11 | Disconnect tapped on the iPhone | it goes off, its place closes, nothing jumps in; it comes back only when the person adds or shows it | life: `two iPhones: Disconnect means off, one at a time, Pause waits, nothing turns itself on`; hand 2026-12-25: a real iPhone went away, was switched off, and nothing jumped in or started again |
| 4.12 | Two iPhones near one Mac | one runs, the other says why not; choosing one switches the other off | life: the same |
| 4.13 | Pause and Resume tapped on the iPhone, a minute or an hour later | waits, gives up its place, returns to it | life: the same; **open** by hand |
| 4.14 | iPhone carried out of reach and back; near only later; app opened again | never turns itself on while someone may be streaming | life: the same |
| 4.15 | The Mac sleeps with an iPhone running | comes back alone, nobody ended it | life |
| 4.10 | The same camera also used by OBS or FaceTime | both get it | **open** |
| 4.16 | Every shape, frame and soft edge pulled at every handle, in five windows and five game shapes; every layout with one to four cameras resized through all of them, the divider to both ends | the pulled side follows the mouse, nothing else moves, the frame fits, no look is changed by a layout | life: `every shape, frame, handle, window and game shape`, `every layout with one to four cameras` |

## 5. Streaming

| # | Situation | What must happen | Held by |
|---|---|---|---|
| 5.1 | "Only for viewers" with any layout, any window size, on at start or switched later | the player's own game always fills its window | face: `only for viewers: no layout ever takes room from the player's game`; life; stories |
| 5.2 | Switched off again | the cameras are back over the game, no copying goes on | life |
| 5.3 | The stream window lies behind the game, also in full screen | still 58 to 60 pictures a second for the streaming app | hand 2026-12-25 |
| 5.4 | The app is hidden, or someone tries to minimise the stream window | cannot freeze the stream | life |
| 5.5 | The stream window is made small | never under 720 lines, also after a move to a display without Retina; the panel says what viewers get | life: `moved to a display without Retina, the stream keeps 720 lines` |
| 5.6 | The stream window is closed by hand | cameras go off, they never jump onto the game | life |
| 5.7 | Last camera removed while streaming | clean game on the stream; the switch stays in the menu | life |
| 5.8 | Colours | the same as the player's | pixels: `the stream window` |
| 5.9 | The display with the stream window is unplugged | it moves to one that is there | **open** with two real displays |
| 5.10 | OBS itself takes the window, with the game's sound | works | **open** (measured only with the system's window capture, which OBS uses) |
| 5.11 | Switched on while the game is in full screen | the game stays in front, whole and smooth | stories: `only for viewers switched on in full screen: the game stays in front, whole and smooth` |

## 6. Speed, heat, long evenings

| # | Situation | What must happen | Held by |
|---|---|---|---|
| 6.1 | Real GTA 6, three real cameras, stream window, live capture of it, all at once | as smooth as without | hand 2026-12-25: 59.1 to 59.9 shown, 0 dropped, no sound break, no heat |
| 6.2 | Processor, graphics, memory, delay | inside `tests/budgets.json`, with and without the stream window, also from 4K | perf |
| 6.3 | Slow or hot Mac | does less instead of stuttering | logic: `governor`; perf |
| 6.4 | Hours | memory does not grow, sound without a gap | hand 2026-12-25: 25 minutes; **open** for hours |
| 6.5 | Stream window opened and closed all evening | nothing stays in memory | life: `stream windows opened and closed, none stays in memory` |
| 6.6 | A real M1, a 60 Hz screen, macOS 14 and 26, a real 4K card | the same | **open** |
