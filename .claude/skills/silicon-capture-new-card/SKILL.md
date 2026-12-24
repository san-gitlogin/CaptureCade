---
name: silicon-capture-new-card
description: Support or debug a specific capture card in Silicon Capture. Use when a card is not found, opens in the wrong mode, has no sound, wrong colours or a black picture, or when a new card's facts should be recorded.
---
1. Read `~/Library/Logs/Silicon Capture/log.txt`: identity, link speed, modes, what was asked for, what arrived, why there is no sound.
2. Add the card's real mode list to `tests/logic.swift` as a test before changing the ranking in `Cards.swift`.
3. Not found: compare vendor id and name with `Card.vendors` and the name list. Never widen the rules so far that a webcam or iPhone passes.
4. Record it in `docs/CARDS.md` with the date and how it was learned (measured here, or from which source).
