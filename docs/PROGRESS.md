# Where things stand

Version 0.9.5, 2026-12-25. Local git only; nothing is published.

**Works, measured:** everything in `tests/run.py`. The owner's V-Z632 opens by itself and delivers 30 of 30 frames.

**Not proven yet**
- [ ] A real game: no console has been connected.
- [ ] Hearing a real game: the card's sound connects and runs without gaps, but it was silence (no console).
- [x] The card at USB 3 speed: seen 2026-12-25, 1080p60 `yuvs`, 60 of 60 pictures, about 4 ms.
- [x] Sound from a real PS5, heard by the owner on 2026-12-25. Before that the card's sound was frozen, for OBS too; pulling its cable cured it. What froze it is not known.
- [ ] The true delay from the card to the glass. The quick way at 60 reports pictures between two refreshes, so its number leaves out the last step. A phone filming both screens in slow motion would tell.
- [ ] A real M1. Slower chips are only imitated here, by repeating the graphics work.
- [x] GTA 6 on the real PS5, 2026-12-25: filled to 60, 1340 of 1343 pictures on the screen for exactly two refreshes.
- [x] Long run: 25 minutes of GTA 6 while streaming, 2026-12-25: sound without a gap, memory 187 to 193 MB, no heat warning.
- [x] Three demo cameras over the running GTA 6, 2026-12-25: 59.9 shown, 0 dropped, 0.7 % uneven, the same as without. Dragged, snapped, pulled, scrolled, locked and set apart with a real mouse.
- [ ] With 0.7.0 not run again: chaos, iPad, the whole speed set. Three cameras at 120 cost about four pictures a second in one run: measure again.
- [x] The owner's own MacBook camera, 2026-12-25: 60 shown, 0 % uneven while it runs.
- [x] The MacBook camera and two iPhones at once over the real game: 30 pictures a second each, helper at 5 % of a core, no gap in the game when they start. **Read wrongly at first:** one of the two iPhones only ever sent black pictures. A Mac takes one iPhone at a time (D-29).
- [ ] 0.9.5 with the real iPhones: Disconnect, Pause and Resume tapped by hand.
- [x] Only for viewers, with the real game and demo cameras: a live window capture (ScreenCaptureKit, as streaming apps use) gets 58 pictures a second from the stream window, covered by the game or with the game in full screen; the game keeps 60.
- [ ] OBS itself on that window, two displays, and everything else called open in [the test plan](TEST_PLAN.md).
- [ ] 0.9.2: the 25 scenarios that judge the glass, speed, iPad and card tiers wait for a free screen.
- [ ] With 0.8.0 to 0.9.0 not run: scenarios, chaos, iPad, speed, card tiers (the owner was using the Mac).
- [ ] Two displays, and OBS taking the window: not tried yet.
- [x] The menu bar icon live, clicked with a real mouse over a running GTA 6, 2026-12-25. Panel open or closed: the same processor use.
- [ ] Liquid Glass never seen: this Mac runs macOS 15.
- [x] All tiers with 0.6.0, except: the processor limit of the GTA 6 case (16.5 % against 12). The build before measures the same at that moment, Spotlight was busy. To be repeated on a quiet Mac.
- [x] Every control pressed with a real mouse on the real app with a running PS5; 120 pictures a second in full screen, 11 ms.
- [ ] M1, MacBook Neo, a 60 Hz screen, a real iPad (needs Xcode).
- [ ] Hours of play; full screen with 0.3.

**Ideas, not started:** recording, opening by itself when a card is plugged in, sending the picture to an iPhone.
