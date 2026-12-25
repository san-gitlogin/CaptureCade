# Changelog

## 1.0.0

First public release.

- 30 fps games such as GTA 6 shown at 60, or up to 120 on a 120 Hz screen.
- Finds the capture card, its best mode and its sound by itself, and comes back alone after a pulled cable or a sleeping console.
- Up to four cameras over the game or beside it. "Only for Viewers" keeps your own game clear.
- A menu bar icon with live fps and quick controls.

Tested with a PlayStation 5 on a MacBook Pro M3 Pro. Other consoles, chips and cards should work; tell us how it went.

## 0.9.7

- The stream window keeps at least 720 lines when it is moved to a display without Retina.

## 0.9.6

- Tests only: switching to "Only for viewers" in full screen, `F` from any window, the cost of the stream window, a card whose console is off as a camera.

## 0.9.5

- Disconnect on the iPhone means off: its place closes, the others adjust, and it stays off until you add or show it again. Before, the app started it again, and with two iPhones they took turns.
- One iPhone at a time, because a Mac takes the picture of only one: showing one switches the other off, and the menu says "instead of". The second one no longer sits there black and blamed for a covered lens.
- Pause on the iPhone waits for Resume, however long. An iPhone that went out of reach or came near later never turns itself on.

## 0.9.4

- Ready to be given to others: a disk image, first-start steps, a new README.
- Test options without a simulated card are refused, so that a test can never open over someone's game as a second real app.

## 0.9.3

- The stream's colours, now also with a real card: its pictures carry a colour profile that won over the label 0.9.2 gave them.

## 0.9.2

- The stream window shows the same colours as the player's game. It was paler before.
- A camera pulled very flat in a small window ended the app. It no longer does, and no camera can become too small to find again.
- Closing the game window ends everything. With a stream or camera window open, sound and cameras used to run on.
- Hiding the app no longer freezes the stream, and the stream window cannot be minimised by mistake. It is never under 720 lines, and the panel says what viewers get.
- `F` always means the game, also after a click on the stream window. "Only for Viewers" stays in the menu without a camera.
- With a console picture that is not 16:9, cameras keep their exact place when the app is opened again.
- One damaged entry in the settings no longer costs all cameras. The Adjust panel closes when its camera is removed.
- Tests: thousands of random streamer's lives, checked after every action; a written plan of every situation; `--unseen` for testing while someone plays.

## 0.9.1

- Only for viewers: a layout with cameras beside the game also made the player's own game smaller. It now always fills the window.

## 0.9.0

- Only for viewers: your own game stays clean, and a second window, "CaptureCade Stream", shows it with your cameras. Let OBS take that one. It may lie behind the game, also in full screen.
- Adjust: a panel with sliders for each camera. Where you are in the picture, closer, slim to wide, size, softness and at which edges, corners, see-through. Double-click a camera, or use its menu.
- Pull a side of a camera to make it slim or flat. The hand in its middle slides the picture, so that you are in view. In a fixed place a plain drag does that.
- A paused iPhone is recognised although it writes a few words on its black picture.

## 0.8.1

- Soft edges: a camera can fade into the game, slightly, medium or strongly. No measurable cost.
- A camera is called On only when its pictures arrive. A covered lens, one that sends nothing, one that is away and one without permission each have their own words in the menu and the panel.
- Such a camera gives up its place to the others and comes back by itself. A stream never shows an empty box.
- Pulling a camera to an edge snaps much earlier.

## 0.8.0

- Fixed places for cameras, like snapping windows: left, right, above, below or on both sides. The game gets an area of its own and is never cut. Pick one from the camera menu or the menu bar panel, press L for the next, or pull a camera to an edge of the window and let go.
- Pull the gap between them to share the room differently. Hide all cameras and the game grows back.
- Cameras run in a helper of their own. Starting one used to hold up the game for a second; now nothing is felt, and a camera that crashes comes back without the game noticing.
- Option-drag slides a camera's picture inside its frame, so that you are in the middle of a narrow place.

## 0.7.0

- Your own cameras over the game, up to four: drag to move, pull a corner to resize, scroll to grow, arrow keys to nudge. They settle on margins, the middle and each other; hold Command to place freely.
- Right-click a camera for its place, size, shape, corners, frame, zoom, see-through, mirror, shadow and lock, for macOS's own background blur and replacement, or for a window of its own.
- Arrange all of them at once, hide them with C. A hidden camera is off, its light too. The layout is remembered.
- The game can be sent to another display from the Game menu.
- More room in the menu bar panel, with the cameras in it. On a low screen it scrolls.

## 0.6.0

- An icon in the menu bar: the HDMI port with a status light, and the pictures shown each second. Each state has its own shape as well as its colour.
- Its panel says what is going on in plain words, shows the last minute, offers the one thing that helps when something is wrong, and has the controls. A right-click gives the short menu.
- Slower chips: much more even with smooth motion, and Lowest delay no longer falls to 40 pictures a second there.
- When the game itself slows down, the panel says so instead of blaming the Mac.
- Liquid Glass on macOS 26, the classic material before it, a solid plate with Reduce Transparency.

## 0.5.1

- Cards that take any rate up to a limit (Magewell) run at the console's 60, not at their own 70 or 150.
- Cards that compress: a repeated picture is recognised even if it comes back with a little noise.
- The log writes down every short hiccup when it happens, with the heat level. Two notes a minute could miss it.
- The advice for frozen sound says to unplug the card's power as well.

## 0.5.0

- Pictures are played the way sound is: at one constant speed, from the smallest reserve that works. Capture cards run on their own clock; next to a console's exact 60 they double one picture a second and lose another. Both are now hidden, the lost one is made anew. Costs about 14 ms; Options, Lowest delay goes back to the quickest way.
- A slow scene after a fast one no longer loses pictures. The app took small changes for repeats.
- Smooth motion no longer switches itself off on a fast chip: waiting for the screen was mistaken for a slow chip.

## 0.4.4

- Smooth motion at 120 is even: every picture stays for exactly one refresh. Up to a third of them came early or late before, which the count of 120 a second hid.
- When a game skips a picture, the motion no longer jumps.
- A chip that cannot keep up 120 gets a clean 60 instead of something in between.
- The log shows how many pictures were uneven.

## 0.4.3

- The buttons work. Full screen, mute, smooth motion, options and the close button of a message let every click fall through to the game.
- The keys 0, 1 and 2 choose smooth motion, as the menu says. They needed the command key by mistake.
- When another app holds the card, CaptureCade says so and starts within a second or so of it being released (it was up to eight).
- A console that goes off in the middle of a game is explained, and the game returns alone.
- "No sound" is no longer said about a quiet menu that stands still.

## 0.4.2

- Frozen sound is recognised by its lack of movement, not only by zeros, and the advice is to restart the card.
- The log keeps a line twice a minute for as long as the game is open.

## 0.4.1

- When the picture arrives but its sound never moves (zeros or any fixed number), the app says so after ten seconds and what to do.
- Sound no longer runs dry about 40 seconds after the start: it settles on its delay without overshooting, and keeps one whole piece from the card in reserve (about 6 ms more).
- The log shows how loud the card's sound is, so a silent console can be told from a fault in the app.

## 0.4.0

- The app is now called CaptureCade (it was Silicon Capture). Permissions and settings carry over.

## 0.3.1

- Sound comes back after the card is replugged. macOS announces the sound device after the picture; the app only looked once.
- After a pause (a busy Mac, a new output) sound is back on time in about two seconds. It could stay up to 250 ms late for a minute or more.
- A card plugged straight in that still runs at USB 2 speed now gets advice about its cable, not about a hub.
- New icon: the console's HDMI port, lit from inside, readable down to 16 pixels.

## 0.3.0

- Delay no longer builds up after a hiccup, a late screen callback or a stretched ProMotion refresh.
- GTA 6 case, card to screen: about 21 ms, was 31-33.
- Threads no longer share data without a lock (27 findings under stress, now none).
- Broken frames and odd sound formats are ignored instead of trusted.
- A black picture first suggests the console and cable, then HDCP. The menu lists only useful sizes.
- The microphone is asked for even when the camera was allowed earlier; without it the card stayed silent.
- The log says exactly why there is no sound.
- New icon, installer, test command with eight tiers, documents and agent rules.

## 0.2.0

- Any USB Video Class card, automatic mode, smooth motion, drift-corrected sound, new interface, iPad shell.

## 0.1.0

- First prototype.
