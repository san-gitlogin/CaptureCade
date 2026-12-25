"""Draws the README banner, light and dark: flat colours, and the one thing the app is for. python3 assets/banner.py"""
from pathlib import Path
OUT = Path(__file__).resolve().parents[1] / "docs" / "assets"; F = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif"
for mode, bg, ink, soft, tick, hot in [("light", "#F4F2EE", "#16151A", "#5D5A63", "#16151A", "#E4501F"), ("dark", "#16151A", "#F4F2EE", "#A5A2AB", "#F4F2EE", "#FF6B3A")]:
    x0, w, step = 700, 18, 26.0; t = lambda x, y, s, c, z, b=400, more="": f'<text x="{x}" y="{y}" fill="{c}" font-family="{F}" font-size="{z}" font-weight="{b}"{more}>{s}</text>'
    top = "".join(f'<rect x="{x0 + i * step * 2:g}" y="96" width="{w}" height="58" rx="3" fill="{tick}"/>' for i in range(8))
    low = "".join(f'<rect x="{x0 + i * step:g}" y="206" width="{w}" height="58" rx="3" fill="{hot if i % 2 else tick}"/>' for i in range(16))
    (OUT / f"banner-{mode}.svg").write_text(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 330" width="1200" height="330" role="img" aria-label="CaptureCade: 30 fps in, 60 fps out. Native capture card app for Apple silicon.">
  <rect width="1200" height="330" rx="16" fill="{bg}"/>
  <path d="M64 56h38v13l-7 9H71l-7-9z" fill="{hot}"/><rect x="73" y="62" width="20" height="4" rx="2" fill="{bg}"/>
  {t(116, 77, "CaptureCade", ink, 26, 600)}
  {t(60, 168, "30 fps in.", ink, 68, 700, ' letter-spacing="-2"')}
  {t(60, 238, "60 fps out.", hot, 68, 700, ' letter-spacing="-2"')}
  {t(64, 286, "Native capture card app for Apple silicon", soft, 22)}
  {t(x0, 80, "Game sends 30", soft, 17)}{top}
  {t(x0, 190, "You see 60", soft, 17)}{low}
</svg>
''')
