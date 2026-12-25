"""Writes the words on the rendered chip: python3 assets/chip/label.py build/shots/chip.png  ->  docs/assets/chip-light.png, chip-dark.png"""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
SRC = sys.argv[1]; P = json.load(open(SRC + ".json")); R = Image.open(SRC); W, H = R.size; OUT = Path(__file__).resolve().parents[2] / "docs" / "assets"
def font(z, b):
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", z)
    f.set_variation_by_axes([{"Optical Size": 28, "Width": 100, "GRAD": 400, "Weight": b}.get(a["name"].decode() if isinstance(a["name"], bytes) else a["name"], a["default"]) for a in f.get_variation_axes()]); return f
T, B = font(40, 680), font(32, 420)
# part: where the words stand, title, lines
L = {"in": (110, 520, "30 frames in", ["1080p, uncompressed,", "from the capture card"]),
     "memory": (640, 46, "Unified memory", ["The GPU reads each frame where", "it arrives. No copy to a graphics card"]),
     "gpu": (1290, 90, "GPU", ["Finds the motion and draws the", "frame in between. About 13 % busy"]),
     "cpu": (560, 830, "CPU", ["About 20 % of one core.", "The rest is free for your stream"]),
     "out": (1400, 850, "60 frames out", ["The orange ones are new"])}
for mode, bg, ink, soft, hot in [("light", "#F4F2EE", "#16151A", "#5D5A63", "#D9481A"), ("dark", "#1E1D23", "#F4F2EE", "#A9A6B0", "#FF6B3A")]:
    i = Image.new("RGB", (W, H), bg); i.paste(R, (0, 0), R); d = ImageDraw.Draw(i)
    for k, (x, y, t, body) in L.items():
        px, py = P[k][0] * W, P[k][1] * H; tall = 50 + 40 * len(body); below = y > py; ex, ey = x, y + 6 if below else y + tall
        d.line([(px, py), (px, ey if abs(px - x) < 2 else ey), ], fill=ink, width=3) if x - 40 <= px <= x + 560 else d.line([(px, py), (x + 40, ey)], fill=ink, width=3)
        d.ellipse((px - 8, py - 8, px + 8, py + 8), fill=ink, outline=bg, width=2); c = hot if k in ("gpu", "out") else ink
        d.text((x, y + (14 if below else 0)), t, font=T, fill=c); [d.text((x, y + (64 if below else 50) + 40 * n), s, font=B, fill=soft) for n, s in enumerate(body)]
    i.save(OUT / f"chip-{mode}.png", optimize=True)
