"""Puts the photographs from tools/photo.sh and the panels from tests/run.py --tier face into docs/assets/screens."""
from pathlib import Path
from PIL import Image, ImageDraw
ROOT = Path(__file__).resolve().parents[2]; OUT = ROOT / "docs" / "assets" / "screens"; OUT.mkdir(parents=True, exist_ok=True)
def save(src, name, width, r):
    i = Image.open(ROOT / "build" / src).convert("RGB"); w = width or i.width; i = i.resize((w, round(i.height * w / i.width)), Image.LANCZOS)
    m = Image.new("L", (i.width * 2, i.height * 2), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, m.width - 1, m.height - 1), r * 2, fill=255); i.putalpha(m.resize(i.size, Image.LANCZOS)); i.save(OUT / (name + ".png"), optimize=True)
for n, o, w in [("playing", "01-playing", 1600), ("clean", "02-you-see", 1200), ("stream", "03-viewers-see", 1200), ("beside", "04-beside", 1200), ("soft", "05-soft", 1200), ("waiting", "06-waiting", 1200)]:
    if (ROOT / "build" / "shots" / f"{n}.png").exists(): save(f"shots/{n}.png", o, w, round(w * .012))
for n, o in [("menu-bar", "07-menu-bar"), ("adjust", "08-adjust")]: save(f"face/readme-{n}.png", o, None, 36)
