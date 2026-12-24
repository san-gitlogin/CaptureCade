---
name: silicon-capture-testing
description: Run, read and extend the Silicon Capture tests. Use after any change to Sources, when a test fails, when a bug is reported, or when asked about speed, delay, dropped frames, memory or stability.
---
1. `tests/run.py --quick` while working; `tests/run.py` before done; add `--card` when a card is plugged in and the app is closed.
2. A reported bug: write the test first (pure logic in `tests/logic.swift`, pixels in `tests/pixels.swift`, whole-app behaviour as a line in `STORIES`), show it failing, then fix.
3. Budgets live in `tests/budgets.json`. Loosen one only with a reason in `docs/DECISIONS.md`. "Mac is busy" is a skip, not a pass: run again later.
4. Chaos findings are in `tests/.reports/chaos-*.txt`; the seed in the name repeats the story: `--sim ps5 --chaos SEED`.
5. Delay: `delay50` is what macOS reports; `wait95` is the part this app adds by waiting. If `wait95` is small and `delay50` large, look at buffers and the screen's rate, not at the pacer.
