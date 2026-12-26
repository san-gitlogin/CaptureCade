#!/usr/bin/env python3
"""THE test command for CaptureCade.

  tests/run.py              everything that needs no card (about two minutes)
  tests/run.py --unseen     what can be proven without a window, in the background: while someone plays on this Mac
  tests/run.py --quick      static + logic + pixels, no windows (what the commit hook runs)
  tests/run.py --card       + the real capture card plugged into this Mac
  tests/run.py --tier perf  one tier: static logic pixels face life stories chaos perf pad card
  tests/run.py doctor       what this Mac can run, without running it

Windows opened by tests float, take no focus, ignore the mouse and close themselves. Sound output is silent.
A skipped tier is always named with its reason. Exit code 0 only when nothing failed.
"""
import argparse, hashlib, json, os, plistlib, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD, REPORTS = ROOT / "build", ROOT / "tests" / ".reports"
APP = "CaptureCade.app/Contents/MacOS/CaptureCade"
CORE = ROOT / "Sources" / "Core"
SWIFT = ["swiftc", "-O", "-parse-as-library", "-swift-version", "5", "-target", "arm64-apple-macos14.0", "-import-objc-header", str(CORE / "Native.h")]
BUDGET = json.loads((ROOT / "tests" / "budgets.json").read_text())
UNSEEN = False
results = []  # (tier, name, ok, detail)


def note(tier, name, ok, detail=""):
    results.append((tier, name, ok, detail))
    print(f"  {'ok  ' if ok else 'FAIL' if ok is False else 'skip'} {name}{': ' + detail if detail else ''}", flush=True)


def sh(cmd, timeout=170, **kw):
    return subprocess.run([*(["taskpolicy", "-b"] if UNSEEN else []), *[str(c) for c in cmd]], cwd=ROOT, capture_output=True, text=True, timeout=timeout, **kw)


def compile_tool(out, sources):
    obj = BUILD / f"{out}.native.o"
    r = sh(["clang", "-O3", "-Wall", "-Werror", "-target", "arm64-apple-macos14.0", "-c", CORE / "Native.c", "-o", obj])
    if r.returncode == 0:
        r = sh(SWIFT + [str(CORE / f"{s}.swift") for s in sources] + [str(ROOT / "tests" / f"{out}.swift"), str(obj), "-o", str(BUILD / out)])
    return "" if r.returncode == 0 else "\n".join(l for l in r.stderr.splitlines() if "error" in l)[:600] or r.stderr[:600]


def build_app(folder, san=""):
    r = sh([ROOT / "tools" / "build.sh", f"build/{folder}"], env={**os.environ, "SAN": san})
    return "" if r.returncode == 0 and (BUILD / folder / APP).exists() else (r.stdout + r.stderr)[-800:]


def play(args, folder="dev", seconds=6):
    """Runs the app with the simulated card and returns what it measured."""
    r = sh([BUILD / folder / APP, *args.split(), *(["--unseen"] if UNSEEN else []), "--seconds", seconds], timeout=seconds + 60, env={**os.environ, "TSAN_OPTIONS": f"suppressions={ROOT / 'tests' / 'tsan.txt'}"})
    m = re.search(r"^RESULT (\{.*\})$", r.stdout, re.M)
    return (json.loads(m[1]) if m else {}), r


# ---------------------------------------------------------------- tiers

def static():
    """Promises that can be checked by reading."""
    text = {p: p.read_text() for p in ROOT.rglob("*") if p.suffix in {".swift", ".c", ".h", ".metal", ".md", ".sh", ".py", ".json"} and "build" not in p.parts and ".git" not in p.parts and ".reports" not in p.parts}
    decisions = (ROOT / "docs" / "DECISIONS.md").read_text()
    everything = "\n".join(t for p, t in text.items() if "tests" in p.parts)
    missing = [f"{b.splitlines()[0]}: {g}" for b in decisions.split("\n## ")[1:] for g in (re.findall(r"^- `([^`]+)`", b, re.M) or ["names no guard"]) if g not in everything]
    note("static", "every decision still has its tests", not missing, "; ".join(missing)[:400])
    rows = [[c.strip() for c in l.strip("| ").split(" | ")] for l in (ROOT / "docs" / "TEST_PLAN.md").read_text().splitlines() if re.match(r"\| \d", l)]; low = everything.lower()
    loose = [f"{r[0]}: {g}" for r in rows for g in (re.findall(r"`([^`]+)`", r[-1]) if len(r) == 4 else ["not four columns"]) if g != "F" and g.lower() not in low] + [f"{r[0]}: held by nothing" for r in rows if len(r) == 4 and not re.search(r"life|stories|chaos|logic|pixels|face|card|perf|hand|open", r[3])]
    note("static", "every situation in the test plan is held by a test, a hand or is called open", bool(rows) and not loose, "; ".join(loose)[:400] or f"{len(rows)} situations, {sum('open' in r[3] for r in rows)} with something still open")
    version = (ROOT / "VERSION").read_text().strip()
    note("static", "the version is in the changelog", f"## {version}" in (ROOT / "CHANGELOG.md").read_text(), version)
    links = [f"{p.relative_to(ROOT)} -> {l}" for p, t in text.items() if p.suffix == ".md" for l in re.findall(r"\]\((?!https?:|#|mailto:)([^)#]+)", t) + re.findall(r'src(?:set)?="(?!https?:)([^"]+)"', t) if not (p.parent / l).exists()]
    note("static", "links in the documents work", not links, ", ".join(links)[:300])
    note("static", "a test longer than a minute never blocks the screen", "if seconds <= 60 { window.level = .floating" in text[ROOT / "Sources" / "Mac" / "App.swift"])
    old = [str(p.relative_to(ROOT)) for p, t in text.items() if ("Sources" in p.parts or "tools" in p.parts or p.name in {"README.md", "AGENTS.md"}) and re.search(r"Silicon ?Capture(?! Development|[)]?[.]app.*before 0[.]4)", t)]
    note("static", "the old name is gone, the permission identity is not", not old and "<string>local.siliconcapture</string>" in text[ROOT / "tools" / "build.sh"], ", ".join(old))
    calls = [p.name for p, t in text.items() if "Sources" in p.parts and re.search(r"URLSession|NWConnection|CFSocket|import Network\b", t)]
    faces = [p.name for p, t in text.items() if "tests" in p.parts and re.search(r"LiveFeed\(|builtInWide|--live-camera\W+(?!\W*r\[)", t) and p.name != "run.py"]
    kinds = text[ROOT / "Sources" / "Mac" / "Cameras.swift"]; note("static", "built-in, iPhone and plugged-in cameras are all looked for", all(k in kinds for k in (".builtInWideAngleCamera", ".continuityCamera", ".external")) and "NSCameraUseContinuityCameraDeviceType" in text[ROOT / "tools" / "build.sh"])
    note("static", "the app never starts a camera in its own process", "AVCaptureSession(" not in kinds and "AVCaptureSession(" in text[ROOT / "Sources" / "Cameras" / "main.swift"])
    note("static", "no test ever opens a person's own camera", not faces, ", ".join(faces))
    note("static", "the app never talks to the network", not calls, ", ".join(calls))
    device = [p.name for p, t in text.items() if "Sources" in p.parts and "AudioObjectSetPropertyData" in t]
    note("static", "the app never changes system sound settings", not device, ", ".join(device))
    names = [p.name for p, t in text.items() if "Sources" in p.parts and re.search(r'"(M[1-9]|A1[0-9])\b', t)]
    note("static", "no code depends on the name of a chip", not names, ", ".join(names))
    secret = [str(p.relative_to(ROOT)) for p in ROOT.rglob("*") if p.suffix in {".p12", ".pem", ".keychain-db"} and "build" not in p.parts]
    note("static", "no keys in the project", not secret, ", ".join(secret))


def tool(tier, sources):
    err = compile_tool(tier, sources)
    if err: note(tier, "compiles", False, err); return
    r = sh([BUILD / tier])
    for line in r.stdout.splitlines():
        if line.startswith(("  ok", "  FAIL")): note(tier, line[7:].strip(), line.startswith("  ok"))
    if not re.search(r"^(LOGIC|PIXELS) (PASS|FAIL)", r.stdout, re.M): note(tier, "ran to the end", False, (r.stderr or f"exit {r.returncode}")[-300:])


def logic(): tool("logic", ["Cards", "Pacer", "Governor", "Health", "Layout"])
def pixels(): tool("pixels", ["Engine", "Scene"])


def life():
    """Random lives of a streamer: every menu item, drag, key, unplugged camera and closed window in any order, everything checked after each."""
    obj = BUILD / "life.native.o"; sh(["clang", "-O2", "-target", "arm64-apple-macos14.0", "-c", CORE / "Native.c", "-o", obj])
    r = sh(["swiftc", "-O", "-swift-version", "5", "-target", "arm64-apple-macos14.0", "-parse-as-library", "-import-objc-header", CORE / "Native.h", *sorted(CORE.glob("*.swift")), *[ROOT / "Sources" / "Mac" / f"{n}.swift" for n in ("MenuBar", "Cameras", "Adjust", "Viewers")], ROOT / "Sources" / "Cameras" / "Link.swift", ROOT / "tests" / "life.swift", obj, "-o", BUILD / "life"])
    if r.returncode: note("life", "compiles", False, "\n".join(l for l in r.stderr.splitlines() if "error" in l)[:600]); return
    seed = int(time.time()) % 1000000; seen = set()
    with ThreadPoolExecutor(3) as pool:
        for s, r in zip((1, seed, seed + 500000), pool.map(lambda s: sh([BUILD / "life", s, 60, 250], timeout=150), (1, seed, seed + 500000))):
            (REPORTS / f"life-{s}.txt").write_text(r.stdout + r.stderr)
            for line in r.stdout.splitlines():
                name = line[7:].strip()
                if line.startswith("  ok") and (key := re.sub(r"\d+|[(:].*", "", name)) not in seen: seen.add(key); note("life", name, True)
                elif line.startswith("  FAIL"): note("life", name, False, f"the way there: tests/.reports/life-{s}.txt, again with build/life {s}")
            if "LIFE " not in r.stdout: note("life", f"seed {s} ran to the end", False, "the app would have crashed: " + (r.stderr.strip()[-250:] or f"exit {r.returncode}"))


def face():
    """The menu bar icon and its panel, drawn into build/face in every state without showing a window. Look at the pictures too."""
    obj = BUILD / "face.native.o"; sh(["clang", "-O2", "-target", "arm64-apple-macos14.0", "-c", CORE / "Native.c", "-o", obj])
    r = sh(["swiftc", "-swift-version", "5", "-target", "arm64-apple-macos14.0", "-parse-as-library", "-import-objc-header", CORE / "Native.h", *sorted(CORE.glob("*.swift")), ROOT / "Sources" / "Mac" / "MenuBar.swift", ROOT / "Sources" / "Mac" / "Cameras.swift", ROOT / "Sources" / "Mac" / "Adjust.swift", ROOT / "Sources" / "Mac" / "Viewers.swift", ROOT / "Sources" / "Cameras" / "Link.swift", ROOT / "tests" / "face.swift", obj, "-o", BUILD / "facetool"])
    if r.returncode: note("face", "compiles", False, "\n".join(l for l in r.stderr.splitlines() if "error" in l)[:600]); return
    r = sh([BUILD / "facetool", BUILD / "face"])
    for line in r.stdout.splitlines():
        if line.startswith(("  ok", "  FAIL")): note("face", line[7:].strip(), line.startswith("  ok"))
    if "FACE " not in r.stdout: note("face", "ran to the end", False, (r.stderr or f"exit {r.returncode}")[-300:])


# name, arguments, seconds, what must be true at the end
STORIES = [
    ("nothing plugged in: says so and rests", "--sim none", 5, lambda r: r["phase"] == "waiting" and r["cpu"] < 6),
    ("an unknown device is asked about", "--sim unsure", 4, lambda r: r["phase"] == "ask"),
    ("PS5 with a 30 fps game", "--sim ps5", 7, lambda r: r["phase"] == "playing" and r["shown"] > 57 and r["filled"] > 27 and r["soundGaps"] == 0),
    ("the same on a 60 Hz screen's timing", "--sim ps5 --slowscreen", 7, lambda r: r["shown"] > 57 and r["filled"] > 27),
    ("a 60 fps game is left alone", "--sim ps5 --game 60", 6, lambda r: r["shown"] > 57 and r["filled"] < 1),
    ("smooth motion off", "--sim ps5 --fill 0", 6, lambda r: 27 < r["shown"] < 33 and r["filled"] < 1),
    ("4K card in a smaller window", "--sim 4k", 7, lambda r: r["shown"] > 56 and r["width"] == 3840),
    ("HDR signal", "--sim hdr", 6, lambda r: r["shown"] > 56 and r["layout"] == "x420"),
    ("card on a USB 2 port: plays and explains", "--sim usb2", 6, lambda r: r["phase"] == "playing" and r["hint"] == "slowPort"),
    ("USB 2 speed although plugged straight in: names the cable", "--sim usb2direct", 6, lambda r: r["phase"] == "playing" and r["hint"] == "slowCable"),
    ("black picture: explains after five seconds", "--sim black", 9, lambda r: r["hint"] == "black" and r["phase"] == "playing"),
    ("picture but empty sound: explains after ten seconds", "--sim nosound", 14, lambda r: r["phase"] == "playing" and r["hint"] == "noSound" and not r["heard"]),
    ("a slow scene after a fast one: no picture is taken for a repeat", "--sim crawl --game 60", 9, lambda r: r["new"] > 57 and r["shown"] > 57),
    ("a 30 fps game filled to 60 is evenly spaced", "--sim ps5", 7, lambda r: r["shown"] > 58 and r["uneven"] < 2),
    ("sound that freezes mid-game is explained", "--sim freeze", 27, lambda r: r["phase"] == "playing" and r["hint"] == "noSound" and r["heard"]),
    ("frozen sound that comes back is heard and the advice goes away", "--sim thaw", 17, lambda r: r["phase"] == "playing" and not r["hint"] and r["heard"]),
    ("console loses power mid-game: explains", "--sim poweroff", 15, lambda r: r["phase"] == "playing" and r["hint"] == "black"),
    ("console comes back after a power cut: game and sound return alone", "--sim powercut", 18, lambda r: r["phase"] == "playing" and not r["hint"] and r["heard"]),
    ("another app holds the card: says so", "--sim busy", 3, lambda r: r["phase"] == "busy"),
    ("the other app lets go: the game appears alone", "--sim busy", 8, lambda r: r["phase"] == "playing" and r["heard"]),
    ("card sends nothing: tries other modes, then says so", "--sim silent", 15, lambda r: r["phase"] == "noPicture"),
    ("unplugged and plugged back in", "--sim replug", 11, lambda r: r["phase"] == "playing" and r["shown"] > 25 and r["heard"]),
    ("the sound device appears after the picture", "--sim latesound", 7, lambda r: r["phase"] == "playing" and r["heard"] and r["soundGaps"] == 0 and r["shown"] > 57),
    ("card pauses 60 ms again and again: delay does not build up", "--sim ps5 --stalls", 9, lambda r: r["phase"] == "playing" and r["wait95"] < 12 and r["shown"] > 45),
    ("with its menu bar icon and panel open the game stays as smooth", "--sim ps5 --menubar --panel", 9, lambda r: r["panel"] == "opened, lit good, 60 FPS, closed" and r["shown"] > 57 and r["dropped"] < 1),
    ("three cameras over the game: all run and it stays as smooth", "--sim ps5 --cameras 3", 8, lambda r: r["cameras"] == "3 over, 3 on" and r["shown"] > 57 and r["dropped"] < 1 and r["filled"] > 27),
    ("camera left, game right: the game is whole and as smooth", "--sim ps5 --cameras 2 --split left", 8, lambda r: r["cameras"] == "2 over, 2 on" and 0.25 < r["area"][0] < 0.35 and r["shown"] > 57 and r["dropped"] < 1),
    ("only for viewers: the player's game is clean and as smooth", "--sim ps5 --cameras 2 --split left --viewers", 8, lambda r: r["cameras"] == "2 over, 2 on" and r["area"] == [0, 0, 1, 1] and r["shown"] > 57 and r["dropped"] < 1),
    ("only for viewers, cameras beside the game: the player keeps the whole game", "--sim ps5 --cameras 2 --split left --viewers", 5, lambda r: r["cameras"] == "2 over, 2 on" and r["area"] == [0, 0, 1, 1] and r["viewers"] and r["phase"] == "playing"),
    ("only for viewers switched on in full screen: the game stays in front, whole and smooth", "--sim ps5 --full --cameras 2 --split left --stream-shown --viewers-after 5", 12, lambda r: r["full"] and r["viewers"] and r["inFront"] and r["area"] == [0, 0, 1, 1] and r["shown"] > 55),
    ("closing the game ends everything, also with a stream window open", "--sim ps5 --cameras 2 --viewers --close 3", 12, lambda r: r["ended"] and r["seconds"] < 6),
    ("every button and key does its job when pressed", "--sim usb2 --press", 9, lambda r: r["pressed"] == "full, mute, sound on, motion off, motion 60, motion most, options, key m, full, key i, key 1, close"),
    ("window dragged through sixty sizes", "--sim ps5 --resize", 9, lambda r: r["phase"] == "playing" and r["shown"] > 45),
] + [(f"broken frames and odd sound, kind {k}", f"--sim ps5 --strange {k}", 6, lambda r: r["phase"] == "playing" and r["shown"] > 20) for k in range(7)]


def eyes(s):
    """Does this story judge what is on the glass? Then it needs a window."""
    return bool({"shown", "filled", "dropped", "uneven", "wait95", "panel", "pressed", "cpu"} & set(s[3].__code__.co_consts))


def stories():
    p = sh([BUILD / "dev" / APP, "--away", "--sim none"], timeout=10); note("stories", "a test without a simulated card refuses to start", p.returncode == 2, p.stdout.strip()[:80])
    left = [s for s in STORIES if UNSEEN and eyes(s)]
    if left: note("stories", f"{len(left)} scenarios that judge the picture on the glass", None, "need a window: run without --unseen")
    def one(s):
        r, p = play(s[1], seconds=s[2]); return s, r, p
    again = []
    with ThreadPoolExecutor(1 if UNSEEN else 4) as pool:
        for s, r, p in pool.map(one, [s for s in STORIES if s not in left]):
            if r and s[3](r): note("stories", s[0], True)
            else: again.append(s)
    for s in again:  # four at once share one graphics chip; judge a failure alone before believing it
        s, r, p = one(s); good = bool(r) and s[3](r)
        keep = ("phase", "hint", "shown", "filled", "wait95", "soundGaps", "heard", "cpu", "layout", "pressed")
        note("stories", s[0], good, "passed when run alone" if good else (json.dumps({k: round(v, 1) if isinstance(v, float) else v for k, v in r.items() if k in keep}) if r else f"exit {p.returncode} {p.stderr[-200:]}"))


def chaos():
    """Random unplugs, mode changes, broken frames, resizes, stalls: eight a second, under the thread and memory checkers."""
    with ThreadPoolExecutor(2) as pool: errs = list(pool.map(lambda a: build_app(*a), [("tsan", "thread"), ("asan", "address,undefined")]))
    for e in filter(None, errs): note("chaos", "builds with checkers", False, e); return
    seed = int(time.time()) % 100000
    jobs = [("tsan", 1), ("tsan", seed), ("asan", 2), ("asan", seed + 1)]
    def one(j): return j, *play(f"--sim ps5 --cameras 2 --chaos {j[1]}", folder=j[0], seconds=18)
    with ThreadPoolExecutor(1 if UNSEEN else 4) as pool:
        for (kind, sd), r, p in pool.map(one, jobs):
            bad = sorted(set(re.findall(r"SUMMARY: (.*)|runtime error: (.*)", p.stdout + p.stderr)))
            (REPORTS / f"chaos-{kind}-{sd}.txt").write_text(p.stdout + p.stderr)
            note("chaos", f"{'threads' if kind == 'tsan' else 'memory'}, seed {sd}", not bad and p.returncode == 0 and r.get("phase") == "playing", f"{r.get('events', 0)} events" if not bad else f"{len(bad)} findings: {bad[0]}"[:300])


def busy():
    """How much processor everything else is using. Timing on a busy Mac says little about the app."""
    out = sh(["ps", "-Aceo", "pcpu,comm"]).stdout.splitlines()[1:]
    return sum(float(l.split()[0]) for l in out if "CaptureCade" not in l and "ps" != l.split(None, 1)[1])


def judge(tier, name, r, budget):
    over = [f"{k} {r.get(k, 0):.1f} (allowed {'at least' if v[0] == '>' else 'at most'} {v[1]})" for k, v in budget.items() if (r.get(k, 0) < v[1] if v[0] == ">" else r.get(k, 1e9) > v[1])]
    load = busy() if over else 0
    if over and load > 90: note(tier, name, None, f"this Mac is busy ({load:.0f}% of a core elsewhere), measured " + "; ".join(over)); return r
    note(tier, name, not over, "; ".join(over) or ", ".join(f"{k} {r[k]:.1f}" for k in budget))
    return r


def perf():
    """One at a time, on a quiet machine. A miss is measured once more before it counts; both numbers are kept."""
    out = {}
    for name, b in BUDGET["app"].items():
        r, _ = play(b["args"], seconds=b["seconds"])
        if not r: note("perf", name, False, "no result"); continue
        r["growth"] = r["mem"] - r["memEarly"]; miss = any((r[k] < v[1] if v[0] == ">" else r[k] > v[1]) for k, v in b["budget"].items())
        if miss: first = r; r, _ = play(b["args"], seconds=b["seconds"]); r["growth"] = r["mem"] - r["memEarly"]; r["first try"] = {k: first[k] for k in b["budget"]}
        out[name] = judge("perf", name, r, b["budget"])
    err = compile_tool("race", ["Engine", "Player", "Pacer", "Governor"])
    if err: note("perf", "race compiles", False, err)
    else:
        def race(who):
            t = sh([BUILD / "race", who], timeout=40).stdout; m = re.search(r"delay p50 ([\d.]+) p95 ([\d.]+)", t); return (float(m[1]), float(m[2])) if m else None
        a, o = race("apple"), race("ours")
        if not a or not o: note("perf", "race against Apple's video layer", None, "this terminal may not record the screen (System Settings, Privacy, Screen Recording)")
        else:
            if o[0] - a[0] > BUDGET["race"]["behindApple"] or o[1] > BUDGET["race"]["p95"]: a, o = race("apple") or a, race("ours") or o
            out["race"] = {"apple": a, "ours": o}
            note("perf", "race against Apple's video layer", o[0] - a[0] <= BUDGET["race"]["behindApple"] and o[1] <= BUDGET["race"]["p95"], f"ours {o[0]} ms (p95 {o[1]}), Apple {a[0]} ms (p95 {a[1]})")
    (REPORTS / "perf.json").write_text(json.dumps(out, indent=1))


def pad():
    r = sh([ROOT / "tools" / "build_pad.sh"])
    if r.returncode: note("pad", "iPad app compiles", False, (r.stdout + r.stderr)[-400:]); return
    # Opened the way a person opens it. Started straight from a terminal, UIKit itself can abort before the app's code runs.
    out = Path(tempfile.mkdtemp()); sh(["open", "-n", "-W", "--stdout", out / "o", "--stderr", out / "e", BUILD / "Pad.app", "--args", "--sim", "ps5", "--seconds", "6"], timeout=40)
    said, err = [(out / f).read_text() if (out / f).exists() else "" for f in "oe"]; m = re.search(r"phase (\w+) in (\d+) drawn (\d+)", said)
    note("pad", "iPad app compiles and plays (Mac Catalyst, not a real iPad)", bool(m) and m[1] == "playing" and int(m[3]) > 180, m[0] if m else err[-200:])


def card():
    """The real card. Works without a console too: then the card's own black picture is what must arrive steadily."""
    found = sh(["ioreg", "-p", "IOUSB", "-l", "-w0"]).stdout; known = re.findall(r'"idVendor" = (4057|1994|21325|13407|10549|7899)\b', found)
    if not known: note("card", "real card", None, "no known capture card is plugged in"); return
    app = BUILD / "dev" / "CaptureCade.app"
    if sh(["pgrep", "-x", "CaptureCade"]).stdout.strip(): note("card", "real card", None, "the app is open and using it; close it and run again"); return
    def run(seconds, *more):
        out = Path(tempfile.mkdtemp()) / "card.txt"; sh(["open", "-n", app, "--args", "--card-test", "--seconds", seconds, "--out", out, *more])
        for _ in range(seconds * 2 + 24):
            time.sleep(0.5)
            if out.exists(): time.sleep(1); return json.loads(out.read_text()[7:])
        sh(["pkill", "-f", "--", "--card-test"]); return None
    r = run(14)
    if not r: note("card", "real card", False, "no answer: is the camera question open on the screen?"); return
    (REPORTS / "card.json").write_text(json.dumps(r, indent=1))
    rate = float(re.search(r"(\d+) fps", r["mode"])[1]) if r["mode"] else 0
    note("card", f"{r['card']} opens by itself", r["phase"] == "playing", r["mode"] or r["phase"])
    note("card", "every frame arrives", r["in"] > rate * 0.985, f"{r['in']:.1f} of {rate:.0f} a second, longest wait {r['arrivalMax']:.0f} ms")
    note("card", "none are dropped", r["dropped"] == 0, f"{r['dropped']:.0f}")
    note("card", "sound is connected", bool(r["sound"]), r["sound"] or "none: allow the microphone for CaptureCade (its log says why)")
    if r["sound"] and r["brightest"] >= 27: note("card", "the game can be heard", bool(r["heard"]), "" if r["heard"] else "the card delivers only zeros: check the console's sound output")
    if r["sound"]:
        note("card", "sound without gaps", r["soundGaps"] == 0, f"{r['soundGaps']} gaps, {r['soundDelay']:.0f} ms")
        l = run(14, "--late-sound", "5") or {}; (REPORTS / "card-late.json").write_text(json.dumps(l, indent=1))
        note("card", "sound that appears after the picture is connected while playing", bool(l.get("sound")) and l["phase"] == "playing" and l["dropped"] == 0, f"longest picture wait {l.get('arrivalMax', 0):.0f} ms, {l.get('soundGaps', '?')} gaps")
    tool_ = BUILD / "replug"; sh(["clang", "-o", tool_, ROOT / "tests" / "replug.c", "-framework", "IOKit", "-framework", "CoreFoundation"])
    with ThreadPoolExecutor(2) as pool:
        job = pool.submit(run, 16); time.sleep(6); cut = sh([tool_]).returncode; p = job.result() or {}
        if cut: note("card", "disconnected while playing", None, "this card cannot be restarted from software")
        else: note("card", "disconnected while playing: picture and sound return alone", p.get("phase") == "playing" and bool(p.get("sound")) and p.get("heard") == r["heard"], f"{p.get('phase')}, longest wait {p.get('arrivalMax', 0) / 1000:.1f} s, sound {p.get('sound') or 'none'}")
        first = pool.submit(run, 7); time.sleep(2.5); second = run(16) or {}; first = first.result() or {}
        note("card", "another app holds the card: says so, then plays alone", bool(second.get("sawBusy")) and second["phase"] == "playing" and first.get("dropped") == 0, f"said so: {second.get('sawBusy')}, then {second.get('phase')}")
    c = run(9, "--sim", "ps5", "--live-camera", r["card"]) or {}
    dark = r["brightest"] < 27  # with the console off it must be named black and give up its place
    note("card", "a real device as a camera over a simulated game", (c.get("cameraWords") == ["Black picture: is its lens covered?"] and c["cameras"].startswith("0 over") if dark else c.get("cameras") == "1 over, 1 on") and c.get("dropped") == 0, f"{c.get('cameras')}, {c.get('cameraWords')}, game {c.get('shown', 0):.0f} shown")
    if r["brightest"] < 27: note("card", "a game on the screen", None, "the card sends black: no console connected, or HDCP is on")
    else: note("card", "a game on the screen", r["shown"] > 55, f"{r['new']:.0f} new a second, {r['shown']:.0f} shown, {r['delay50']:.0f} ms")


TIERS = {"static": static, "logic": logic, "pixels": pixels, "face": face, "life": life, "stories": stories, "chaos": chaos, "perf": perf, "pad": pad, "card": card}


def doctor():
    for name, ok in [("swift and clang (xcode-select --install)", shutil.which("swiftc") and shutil.which("clang")), ("Apple Silicon", os.uname().machine == "arm64"), ("signing identity (~/.siliconcapture-signing)", (Path.home() / ".siliconcapture-signing" / "dev.keychain-db").exists()),
                     ("build folder reachable (it is a link to the SSD)", BUILD.exists()), ("installed in Applications", Path("/Applications/CaptureCade.app").exists()), ("Xcode, only for a real iPad", shutil.which("xcodebuild") and sh(["xcodebuild", "-version"]).returncode == 0)]:
        print(f"  {'yes' if ok else 'no '}  {name}")


def main():
    global UNSEEN
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter); a.add_argument("what", nargs="?"); a.add_argument("--quick", action="store_true"); a.add_argument("--unseen", action="store_true"); a.add_argument("--card", action="store_true"); a.add_argument("--tier", action="append", choices=TIERS); o = a.parse_args()
    if o.what == "doctor": return doctor()
    if BUILD.is_symlink() and not BUILD.exists(): sys.exit("The build folder links to the SSD, which is not connected. Connect it, or replace the link: rm build && mkdir build")
    BUILD.mkdir(exist_ok=True); REPORTS.mkdir(exist_ok=True); start = time.time()
    UNSEEN = o.unseen  # one simulated game at a time, on the efficiency cores: three at once cost a real game two seconds of smoothness
    tiers = o.tier or (["static", "logic", "pixels"] if o.quick else ["static", "logic", "pixels", "face", "life", "stories", "chaos"] if UNSEEN else [t for t in TIERS if t != "card" or o.card])
    if {"stories", "perf", "card"} & set(tiers):
        err = build_app("dev")
        if err: note("build", "the app builds", False, err); tiers = []
    for t in tiers:
        print(t.upper(), flush=True); s = time.time()
        try: TIERS[t]()
        except Exception as e: note(t, "tier finished", False, f"{type(e).__name__}: {e}"[:300])
        print(f"  ({time.time() - s:.0f} s)")
    if "card" not in tiers and not o.quick and not o.tier: note("card", "real card", None, "not asked for: add --card")
    if UNSEEN and not o.tier: note("perf", "speed on the glass, iPad", None, "need a window: run without --unseen")
    failed, skipped = [r for r in results if r[2] is False], [r for r in results if r[2] is None]
    rows = [f"| {t} | {sum(r[0] == t and r[2] is True for r in results)} | {sum(r[0] == t and r[2] is False for r in results)} | {sum(r[0] == t and r[2] is None for r in results)} |" for t in dict.fromkeys(r[0] for r in results)]
    summary = "\n".join(["| tier | passed | failed | skipped |", "|---|---|---|---|", *rows, ""] + [f"- FAILED {r[0]}: {r[1]}: {r[3]}" for r in failed] + [f"- skipped {r[0]}: {r[1]}: {r[3]}" for r in skipped])
    # What passed, for exactly these sources: tools/release.sh reads it. A skipped or failed tier does not count.
    code = lambda: hashlib.sha256(b"".join(p.relative_to(ROOT).as_posix().encode() + p.read_bytes() for d in ("Sources", "tools", "tests") for p in sorted((ROOT / d).rglob("*")) if p.is_file() and not {".reports", "__pycache__"} & set(p.parts) and p.name != ".DS_Store")).hexdigest()
    book = REPORTS / "passed.json"; old = json.loads(book.read_text()) if book.exists() else {}; key = code(); done = old.get(key, [])
    if not UNSEEN: done = [t for t in done if not any(r[0] == t and r[2] is False for r in results)] + [t for t in tiers if t not in done and any(r[0] == t and r[2] for r in results) and not any(r[0] == t and r[2] is not True and "no console connected" not in str(r[3]) for r in results)]
    book.write_text(json.dumps({key: sorted(set(done))}))
    (REPORTS / "summary.md").write_text(summary + "\n"); print(f"\n{summary}\n{'FAILED' if failed else 'PASSED'} in {time.time() - start:.0f} s"); sys.exit(bool(failed))


if __name__ == "__main__": main()
