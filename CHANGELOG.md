# Changelog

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
