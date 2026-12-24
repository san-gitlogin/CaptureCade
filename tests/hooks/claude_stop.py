#!/usr/bin/env python3
"""Claude Code Stop hook: source changes that were not tested since are sent back once."""
import json, subprocess, sys
from pathlib import Path
root = Path(__file__).resolve().parents[2]
if json.load(sys.stdin).get("stop_hook_active"): sys.exit(0)
report = root / "tests/.reports/summary.md"; tested = report.stat().st_mtime if report.exists() else 0
newer = [p for p in (root / "Sources").rglob("*") if p.is_file() and p.stat().st_mtime > tested]
if not newer: sys.exit(0)
r = subprocess.run([str(root / "tests/run.py"), "--quick"], capture_output=True, text=True)
if r.returncode: print(r.stdout[-3000:], file=sys.stderr); sys.exit(2)
