"""The menu bar icon in its five states, from build/face, with words: python3 assets/demo/menu_icon.py"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
R = Path(__file__).resolve().parents[2]; f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 28)
for m, ink in (("dark", "#C9CCD6"), ("light", "#454A57")):
    a = Image.open(R / f"build/face/icon-{m}.png").convert("RGB"); o = Image.new("RGB", (1500, 190), a.getpixel((2, 2))); d = ImageDraw.Draw(o)
    for k, t in enumerate(["No card", "Starting", "Smooth", "Warning", "Problem"]):
        o.paste(a.crop((k * 184, 0, (k + 1) * 184, 48)).resize((276, 72), Image.LANCZOS), (12 + k * 296, 34)); d.text((24 + k * 296, 122), t, font=f, fill=ink)
    o.save(R / f"docs/assets/screens/menu-icon-{m}.png", optimize=True)
