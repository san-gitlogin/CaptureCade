# Decisions

Why CaptureCade behaves the way it does. Before changing a behaviour, read its entry. To go against one, add an
entry that revises it and says why; never bend a test quietly. `tests/run.py` fails when a test named here is gone.

## D-01 · 2026-12-24 · One click, no setup

The app finds the card, the mode and the sound by itself. Every setting has a working default. **Why:** the owner:
"basically with just single click I must be able to play GTA 6 from my PS5".

- `nothing plugged in: says so and rests`
- `unplugged and plugged back in`
- `card sends nothing: tries other modes, then says so`

## D-02 · 2026-12-24 · Only capture cards are opened

macOS lists iPhones, webcams and virtual cameras in the same list. They are never opened; an unknown device is asked
about. Sound comes from the card's own USB identity, never the Mac's microphone. **Why:** on the owner's Mac both
iPhones appear as external cameras, and version 0.1 would have opened one.

- `iPhones, webcams and virtual cameras never are`
- `sound is matched by hardware, never the Mac's microphone`
- `an unknown device is asked about`

## D-03 · 2026-12-24 · Rates that divide 60 come first

Consoles send 60 Hz. A 50 fps mode stutters forever, so 1080p30 beats 1080p50. **Why:** the owner's V-Z632 offers
exactly that trap on a USB 2 port.

- `V-Z632 on USB 2: 1080p30`
- `MS2109: 1080p30`

## D-04 · 2026-12-24 · Smooth motion fills 30 up to 60 by default

GTA 6 runs at 30 on every console. In-between pictures cost half a game frame of delay (16.7 ms), which is why a
60 fps game is left alone unless 120 is chosen, and why there is an Off.

- `a 60 fps game is left alone`
- `smooth motion off`
- `scene cut: keeps a whole picture, never a mixture`
- `around the crosshair`

## D-05 · 2026-12-24 · Delay never builds up

After any hiccup the delay returns to normal within a fraction of a second. Fast screens (100 Hz and up) show each
picture at its own moment; slower ones follow the screen's ticks and choose the picture as late as possible.
**Why:** measured, not guessed. A 50 ms hiccup, a late screen callback and ProMotion's stretched refreshes each left
lasting lag in 0.2.

- `busy computer, 50 ms hiccup every 4 s`
- `screen callbacks up to 6 ms late`
- `ProMotion stretching refreshes`
- `card pauses 60 ms again and again: delay does not build up`

## D-06 · 2026-12-24 · Two screen buffers, and a clock that keeps ProMotion at 120

With three buffers the GTA 6 case took 35-38 ms to reach the screen, with two 21 ms, although a race under screen
recording preferred three. Two buffers cost worst cases
of 14-17 ms in that race (Apple 11-12), so its limit there is 18. The display clock keeps running even when it draws nothing: without it ProMotion drops to 60.

- `GTA 6 case: 30 fps game, 1080p60 card`
- `120 pictures a second`
- `race against Apple's video layer`

## D-07 · 2026-12-24 · Own enlarger by default, MetalFX as an option

On real footage reduced to 720p and enlarged again ours came closer to the original (36.6 dB against 35.4), for about a
quarter of the graphics time and 125 MB less.

- `4K card in a smaller window`

## D-08 · 2026-12-24 · A light guest on any chip

No code asks which chip this is. It watches whether pictures are ready in time and gives extras up in order. It never
changes a system sound setting, never uses the network, and does no graphics work while its window is hidden.
**Why:** the owner: "without anything that affects any other apps", down to a basic M1.

- `no code depends on the name of a chip`
- `the app never changes system sound settings`
- `the app never talks to the network`
- `a slow graphics chip (13 times the motion work)`

## D-09 · 2026-12-24 · Threads share nothing without a lock

Every capture run has a number; the capture thread owns what it learns and starts over when the number changes.
**Why:** 0.2 passed every test, yet the thread checker found 27 warnings under random stress.

- `Random unplugs, mode changes, broken frames, resizes, stalls`

## D-10 · 2026-12-24 · Problems are explained in the person's words

A black picture first asks about the console and cable, then HDCP: without a console the owner's card sends black too.

- `black picture: explains after five seconds`
- `card on a USB 2 port: plays and explains`

## D-11 · 2026-12-24 · Camera and microphone are asked for separately

Either question can be left open or refused alone. **Why:** on the owner's Mac the camera was allowed and the microphone
never asked for, so the real card stayed silent. A refused microphone still plays the picture and says so.

- `the microphone is asked for even when the camera was allowed long ago`

## D-12 · 2026-12-24 · The sound device may appear late

The picture never waits for sound. Whenever something is plugged in, and 1, 3 and 10 seconds after starting, missing
sound is looked for and joined to the running picture (one picture pause of about 0.15 s on the owner's card).
**Why:** the owner replugged the card and it came back silent: its microphone half registered after its camera half.

- `the sound device appears after the picture`
- `unplugged and plugged back in`
- `sound that appears after the picture is connected while playing`

## D-13 · 2026-12-24 · Sound that is late fades over to the present

Clock drift is steered at 0.2 % at most, which nobody hears. More than 25 ms late for a whole second is not drift but a
pause; then sound cross-fades to the present within 10 ms. **Why:** measured on the real card: 109 ms late after a
pause, still 69 ms twenty seconds later.

- `speakers pause %.0f ms again and again`

## D-14 · 2026-12-24 · A slow link is blamed on the right part

The USB path shows whether a hub is in between. With a hub: plug straight in. Without one: the cable or adapter.

- `a slow link is blamed on the hub or on the cable, whichever it is`
- `USB 2 speed although plugged straight in: names the cable`

## D-15 · 2026-12-24 · The name is CaptureCade

Capture card plus arcade, chosen by the owner: a name should say what the app does. The old name was Silicon Capture.
The hidden identity `local.siliconcapture` and the certificate "Silicon Capture Development" stay as they are: macOS ties
the camera and microphone permission to them. **Checked:** no match in the US trademark register, on GitHub or Homebrew.
**Not checked:** the registers of India and Europe, and names that merely sound alike.

- `the old name is gone, the permission identity is not`

## D-16 · 2026-12-25 · Empty sound is said out loud, and one piece is kept in reserve

The first real console gave a perfect picture and only zeros as sound. The app stayed quiet about it. Even a quiet game is not
perfectly still for long, so ten such seconds with a visible picture bring a hint; it goes away with the first real sound.
Later that day the same card sent a fixed -256 instead of zeros: only movement counts as sound, never "not zero".
In the same session the sound ran dry once: the clock correction kept learning during a long approach and overshot, and 5 ms
of reserve is less than the 10.7 ms piece this card sends. Now it learns only near the target and keeps one piece.

- `picture but empty sound: explains after ten seconds`
- `late settles without running dry`
- `the game can be heard`

## D-17 · 2026-12-25 · Tests press the buttons

"no button works for me": the overlay passed on every click that hit no view of its own, and SwiftUI buttons have none. Only
the volume slider did. No test had ever clicked. Now the controls report where they are (`Touch`), clicks there stay in the
overlay, and a test sends real mouse and key events to each control and checks what it changed, not that it exists.
Another app holding the card arrives as AVFoundation error -11817, thrown or as a later notice; both lead to the same words.

- `every button and key does its job when pressed`
- `another app holds the card: says so`
- `the other app lets go: the game appears alone`
- `console loses power mid-game: explains`
- `disconnected while playing`

## D-18 · 2026-12-25 · At 120 evenness comes before the last milliseconds

"I see at some point 120fps shows lags." The count said 120, the spacing did not: made pictures need 3 to 5 ms of graphics
work and real ones 1, and each went out as soon as it was ready. **Measured** (simulated 60 fps game, M3 Pro), uneven share and reported delay:
sent when ready 5 to 25 %, 11 ms; quick ones started later 6 to 34 %, 16 ms; handed over by the processor 6 %, 19 ms;
three buffers instead of two 50 %, 61 ms; `CAMetalDisplayLink` 0 %, 53 ms; a show time that has already passed **0 %, 29 ms**. Chosen.
The first number flatters: it reports pictures between two refreshes, so the way to the glass is missing from it. The same
is true of the quickest way at 60 and of our side of the race against Apple's layer. At 60 the quickest way stays: there
the owner can choose the least delay.

- `120 pictures a second`
- `120 on a slow graphics chip`
- `a game that skips a picture`

## D-19 · 2026-12-25 · Glide: pictures are played like sound

"I see few lags now", while playing. Recording every frame on the owner's Mac showed three causes.
**1.** Changes under 2 % of the usual were taken for repeats: 261 real pictures lost in 45 s. This card repeats to the last bit, so any change counts.
**2.** Waiting for a free buffer counted as "graphics chip too slow": filling switched itself off with the chip 15 % busy.
**3.** The card runs at about 60.8 beside the console's 60. Once a second it repeats a frame, and once a second one is missing
before it reaches us (the frame-duration settings do not change that; the frames' own times are counted, not measured).
Showing pictures as they arrive cannot be even then. Now each gets its place on the console's timeline, and every refresh
shows what belongs there. **Tried and dropped:** guessing which frame was lost and scheduling by it (no better for 30 fps games);
steering the speed like the sound clock (even, but 30 ms more delay). **Measured** on the recorded GTA 6 times: stutters 3.7 % before,
0.3 % now at 60, 0.8 % and 0.1 % at 120. On the real screen 1340 of 1343 pictures stayed exactly two refreshes.
The first version counted calls instead of time: every missed refresh stayed as delay, up to 124 ms within two minutes of real play.
Now the screen's own clock counts, and a pause of the game itself is joined, not played through.
A fixed show time of 0.001 shows nothing at all; it has to be a moment that has just passed.

- `real GTA 6 at`
- `real GTA 6 while the app keeps missing refreshes`
- `a slow scene after a fast one: no picture is taken for a repeat`
- `a 30 fps game filled to 60 is evenly spaced`

## D-20 · 2026-12-25 · A light in the menu bar

Asked for by the owner: status, quick actions, warnings and FPS without covering the game. The icon is a template, so the system
colours it; only the light has a colour, and a shape of its own (ring, half, dot, triangle, mark) for people who cannot tell colours apart.
Nothing moves: an animation up there would cost power for hours. Numbers go through `Pulse`, apart from `Model`, so that one a second
never redraws anything over the game. The panel takes no focus from the game. Trouble must last four of eight seconds to light up.
A remedy is offered only if it is known to help: reconnecting does not cure frozen sound, so there is no such button.
`NSGlassEffectView` is asked for by name: this SDK (15.5) does not know it. **Not checked:** its real look on macOS 26.

- `states: light, words and remedy fit`
- `a game that slows down by itself is named, not blamed on the Mac`
- `every warning says what to do`
- `one bad second is ignored, four are not, and five good ones clear it`
- `when the system has NSGlassEffectView: the panel sits in it, with its corners`
- `with its menu bar icon and panel open the game stays as smooth`

## D-21 · 2026-12-25 · What counts as late

On an imitated slow chip (13 times the motion work) gliding left 10 to 39 % of the pictures uneven and nobody noticed, while Lowest
delay gave everything up and fell to 40 a second. Now a gliding picture must be ready within 7 ms, a quick one before the next is due,
and lateness alone only trims extras: made pictures go when the chip is really full. After: 0.7 % uneven at 60, and 60 with Lowest delay.
The delay limits in `budgets.json` rose with D-19, which trades about 15 ms for evenness; an evenness limit came with them.

- `slow graphics chip, Lowest delay`
- `a slow graphics chip`

## D-22 · 2026-12-25 · Cameras lie on the game, they do not go through it

Most people with a capture card stream, and want themselves in the picture. OBS mixes every source into one picture for every frame.
Here each camera is a layer of its own that the system draws (`AVCaptureVideoPreviewLayer`): not one picture of a camera passes
through our code, and the game's way to the screen knows nothing of them. **Measured** on the running GTA 6, three cameras on and off
in turns: 59.9 shown, 0 dropped, 0.7 % uneven, both ways. At 120, simulated, one run each: 115.7 against 119.7 shown, 1.1 against 0.2 % uneven.
From OBS: sources one can hide and lock, an order, snapping with a key to switch it off, and precise places. Left out: scenes, a mixer.
Places are parts of the picture, so one layout serves every window size. A camera cannot leave the picture and get lost.
Hidden means off. 720p is asked for: a camera in a corner needs no more. Its device is not locked, so other apps can use it as well.
A device given to a camera is never opened as the game, and the game's card is not offered as a camera.
**Not done:** green screen (needs work on every picture; macOS's own background replacement is offered instead), recording, streaming.

- `random moves, pulls, shapes and arrangements: never outside, never out of shape, none lost`
- `three cameras over the game: all run and it stays as smooth`
- `a real device as a camera over a simulated game`
- `the game's own card is never offered as a camera; a second card is`
- `no test ever opens a person's own camera`
- `built-in, iPhone and plugged-in cameras are all looked for`

## D-23 · 2026-12-25 · Fixed places, and the game is never cut

Asked for by the owner: "video on the left and game on the right without cutting the game, like snapping windows". The window is
divided by `Layout.plan`; the game is drawn smaller into its own area by the same single pass as before, so it costs nothing. The area
is apart from the player's settings: a change of those restarts the pacing, and dragging a divider would stutter.
A camera snaps only within 16 points of an edge, so that placing one near the edge stays easy.

- `divided windows: the game whole and in shape, nothing covers anything`
- `camera left, game right: the game is whole and as smooth`
- `every fixed layout: from the menu, two cameras beside the game, the game's area handed on`

## D-24 · 2026-12-25 · Cameras in a process of their own

With the owner's three real cameras the game lost a second whenever they were switched on: 6 pictures, then 114 at once, and a break
in the sound. Measured: `startRunning` took 1.1 s and every other capture of the same process stood still that long; from a second
process there was no gap at all. So the cameras moved into an XPC helper inside the app. This changes D-22: pictures now pass through
the app as shared memory, 30 a second for each camera, on a thread of their own, and are handed to a system layer at once.
**After:** no gap over 45 ms while three cameras start, helper at 5 % of a core. Killed on purpose it is back in two seconds.
The helper never asks for permission and ends with the app, so no camera can stay on by itself.

- `the app never starts a camera in its own process`
- `a real device as a camera over a simulated game`

## D-25 · 2026-12-25 · On means there is a picture

The owner's second iPhone was "On" in the menu and a black box on the screen: it ran, but its pictures were pure black. "Running" is
what the system claims, so now the pictures themselves decide, looked at once a second: none for three seconds is silent (tried again
after 3, 6, 12 and then every 30 s), pure black for three seconds is a covered lens. Neither keeps a place on the stream.
Layout changes were called slow; measured with three real cameras they are on the glass in 19 to 27 ms. What felt slow was the
aim: the pointer had to come within 16 points of the edge. Now 36.
Soft edges are a mask drawn once and stretched, not a blur worked out for every picture.

- `mixtures of good, black and silent cameras`
- `a covered lens is named after three seconds`
- `soft edges fade evenly to nothing`

## D-26 · 2026-12-25 · What the player sees and what the viewers see

"It is hard to play with my video on, it hides the HUD." Streamers never see their own overlay: OBS puts it on the viewers' picture only.
Here a second window does that. It gets every picture straight from the card, drawn by the system, and the cameras move over there;
the player's window goes back to nothing but the game. **Measured:** covered by the game and with the game in full screen, a live
capture still gets 58 pictures a second. A single screenshot of the covered window looks frozen; that is the screenshot, not the window.
Fine control: a slider for softness and a switch for each edge, because fading only the side next to the game is what makes it seamless.

- `only for viewers: the player's game is clean and as smooth`
- `only the chosen side fades`
- `the hand in the middle slides the picture and leaves the camera where it is`
- `pulling one side makes it slim or tall and moves nothing else`

**0.9.1:** opening at a remembered size, the stream window laid out the cameras before they were connected to it, and the player's game
gave up the room instead. The window now makes that connection itself, before anything else.

- `only for viewers: no layout ever takes room from the player's game`

## D-27 · 2026-12-25 · Test combinations, not features

The owner found by playing what 200 tests had missed, because each looked at one feature. Now a random streamer uses the real menus,
mouse events and windows, off the screen, and a list of promises is checked after every action. In its first hour it found a crash, a
camera shrunk to a line and a forgotten place. What connects the windows moved out of the app into `Director`, so that the tests run the
same lines as the app. Eight old and invented faults were put back: seven were found. The eighth, the crash, needs both of its safeguards taken out;
then the sweep of shapes finds it too.

- `random lives of a streamer`
- `shapes and sizes of a camera can be drawn, marked and held`

## D-28 · 2026-12-25 · The stream's colours are told, not guessed

A layer of the system applies the camera curve of BT.709 to video. Consoles draw for screens, so the game looked paler to viewers: middle
brightness 110 against 98 on the player's side. Each picture now carries what the engine found out about it. 0.9.2 set only the
labels, and its test with a made-up picture passed while the real one stayed pale: a capture session also attaches a colour profile, which
wins. The made-up card now carries one too. Checked on the real layer with a grey ramp and on the real game.

- `The stream window: a layer of the system must show the same colours`

## D-29 · 2026-12-25 · What is done on the iPhone counts

The owner tapped Disconnect on one iPhone; the other jumped in; disconnected that one too, and the first came back. The app did this: it
starts again whatever stops, which is right for a pulled cable and wrong for a decision. macOS drops all iPhones from its list for a moment
when one is ended, lists them again within the same second, and never says why. And it gives its picture to one iPhone only; the other
sends black. So an iPhone has manners of its own:

- It is started only because a person asked: added, shown, the app opened, the Mac woken. Not because it is in the list again.
- If it had played for three seconds and goes away, someone ended it. In its first three seconds, or while the Mac sleeps, it may return.
  Out of reach looks exactly the same to us and is treated the same. A camera that turns itself on during a stream is worse than one click.
- One at a time, like a switch. The other keeps its row, its place and the reason why it is off.
- Pause keeps the session: ending it would take Resume off the iPhone.

- `two iPhones: Disconnect means off, one at a time, Pause waits, nothing turns itself on`

## D-30 · 2026-12-25 · Two limits that tested the wrong thing

**Processor.** The limit of 12 % of a core came from 0.3.0 and has failed since 0.5.0. Built from history and measured side by side in the
same minutes: 0.5.0 17.0, 0.6.0 17.3, 0.7.0 17.3, now 17.1. It is the price of constant speed (D-19), about a third of it the made-up
card itself, and not a slow growth. The limit is now 20.

**Lowest delay on a slow chip.** Its evenness swings by luck from run to run in every version (0.5.0: 1, 3, 94, 29; now: 4, 2, 27, 2). That
mode promises delay, "stutters included". The case now checks the delay, which is what it promises, and the 60 pictures.

**Thirteen times slower.** No Mac is. Its evenness follows whatever else runs on this Mac (0.3 to 54 %), so that case checks the 60 pictures,
that none is dropped and that the app does less. The case like an M1 keeps a limit on evenness: 10 %, after 0 to 9.5 in all its runs.

- `slow graphics chip, Lowest delay`
- `GTA 6 case: 30 fps game, 1080p60 card`
