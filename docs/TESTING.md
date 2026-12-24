# Testing

```bash
tests/run.py            # everything that needs no card
tests/run.py --quick    # static, logic, pixels; no windows (the commit hook)
tests/run.py --card     # plus the card plugged into this Mac
tests/run.py doctor     # what this Mac can run
```

| Tier | What it proves |
|---|---|
| static | Decisions still have tests, versions and links agree, no network, no chip names, no keys |
| logic | Card and mode choice from real cards' lists; a minute of pacing per case; ten minutes of sound per case |
| pixels | Every layout gives the same picture; in-between pictures against true ones; crosshair and HUD |
| stories | What a person lives: unplugging, black picture, USB 2, broken frames, dragging the window |
| chaos | Eight random disasters a second under Apple's thread and memory checkers; two fixed and two new seeds each run |
| perf | Shown, dropped, delay, load, memory growth against `tests/budgets.json`, and a race against Apple's own video layer |
| pad | The iPad app compiles against UIKit and plays, on this Mac |
| card | The real card: opens alone, every frame arrives, none dropped, sound connected |

A failing story is repeated alone, a failing budget is measured twice; both are reported. "Skipped" always says why.
Reports are in `tests/.reports/`. Install the hooks with `git config core.hooksPath tests/hooks`.

**Not covered:** light leaving the screen (needs a high-speed camera), other chips, a real iPad, cards other than the owner's.
