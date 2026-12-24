# Architecture

```
card ─USB─> Capture ─frame, time, run─> Player.submit ──────────────> Player.draw ─> screen
              │                          capture thread               prompt or display thread
              │                          compare with last new        choose picture (Pacer)
              │                          Engine.take (GPU)            Engine.picture, Engine.show (GPU)
              └─sound─> Sound.feed ─ring in Native.c─> speakers' thread
Model (main thread) starts, watches and restarts all of it once a second. Governor watches lateness.
```

**A frame's life.** It stays in the card's memory; the GPU reads it there. About 130 lines are compared with the last
new picture. A repeat ends here. A new one is turned into RGB at the size it will be shown, and, when pictures must be
filled in, its motion against the last one is found in blocks, coarse to fine.

**Filling in.** For a moment t between two pictures every pixel follows the best nearby motion from both sides. Three
rules protect what games care about: things that stand still stay put (HUD), thin overlays survive (crosshair), and a
scene cut shows a whole picture.

**Timing.** `Pacer.due` (100 Hz screens and up): each picture at its own moment. `Pacer.tick` (slower screens): even
spacing on the screen's true refresh times, chosen just before the refresh. Both return to the shortest delay after trouble.

**Sound.** Card and speakers have different clocks. The lowest buffer level in each second steers the speed by at most 0.2 %.

**Giving way.** full, light motion, light scaling, plain. Down when over 5 % of pictures are late or the GPU is 80 %
busy with us; up again after calm time that doubles with every failed try. Heat and Low Power Mode set a floor.
