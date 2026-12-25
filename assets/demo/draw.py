"""Draws the made-up game and the made-up streamers seen in the README. Nothing here comes from a real game or a real person.
python3 assets/demo/draw.py  ->  assets/demo/game.png, camera0.png, camera1.png"""
import math, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont
HERE = Path(__file__).parent; K = 2
def grad(w, h, stops):
    im = Image.new("RGB", (1, h)); px = im.load()
    for y in range(h):
        t = y / (h - 1)
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if a <= t <= b: u = (t - a) / (b - a); px[0, y] = tuple(round(p + (q - p) * u) for p, q in zip(ca, cb)); break
    return im.resize((w, h))
def font(s, bold=True):
    for f in ("/System/Library/Fonts/SFCompactRounded.ttf", "/System/Library/Fonts/SFNSRounded.ttf", "/System/Library/Fonts/HelveticaNeue.ttc"):
        try:
            t = ImageFont.truetype(f, s)
            try: t.set_variation_by_axes([700 if bold else 500])
            except Exception: pass
            return t
        except OSError: pass
    return ImageFont.load_default(s)
def glow(im, draw, blur, times=1):
    l = Image.new("RGBA", im.size, (0, 0, 0, 0)); draw(ImageDraw.Draw(l)); c = max(l.getcolors(1 << 24), key=lambda q: q[0] * (q[1][3] > 250))[1]
    g = Image.new("RGBA", im.size, c[:3] + (0,)); g.putalpha(l.getchannel("A").filter(ImageFilter.GaussianBlur(blur))) # light in one colour: blurring black in with it would leave a dark ring
    for _ in range(times): im.alpha_composite(g)
    im.alpha_composite(l)
def game():
    W, H = 1920 * K, 1080 * K; hz = int(H * .53); random.seed(4)
    im = grad(W, H, [(0, (24, 14, 58)), (.22, (86, 30, 110)), (.42, (238, 84, 110)), (.53, (255, 178, 96)), (.531, (26, 16, 44)), (1, (12, 8, 24))]).convert("RGBA"); d = ImageDraw.Draw(im)
    for _ in range(170): x, y, r = random.random() * W, random.random() ** 2 * hz * .55, random.choice([1, 1, 2]) * K; d.ellipse((x, y, x + r, y + r), fill=(255, 240, 255, random.randint(70, 200)))
    cx, cy, R = W * .5, hz - 70 * K, 205 * K
    glow(im, lambda q: q.ellipse((cx - R, cy - R, cx + R, cy + R), fill=(255, 210, 120, 255)), 60 * K); d = ImageDraw.Draw(im)
    for layer, (base, amp, col) in enumerate([(hz, 190, (122, 42, 108)), (hz, 120, (74, 26, 82)), (hz, 62, (40, 17, 56))]):
        p = [(0, hz)]; ph = [random.random() * 6 for _ in range(4)]
        for x in range(0, W + 1, 8 * K): u = x / W; e = abs(u - .5) * 2; p.append((x, base - amp * K * (.25 + .75 * e) * (.55 + .25 * math.sin(u * 9 + ph[0]) + .14 * math.sin(u * 23 + ph[1]) + .06 * math.sin(u * 61 + ph[2]))))
        d.polygon(p + [(W, hz)], fill=col)
    d.rectangle((0, hz, W, H), fill=(22, 13, 38)); van = W * .5
    for k in range(26): y = hz + (H - hz) * (k / 25) ** 2.3; d.line((0, y, W, y), fill=(92, 40, 120), width=max(1, int((1 + k / 9) * K)))
    for k in range(-26, 27): d.line((van + k * 16 * K, hz, van + k * 250 * K, H), fill=(78, 34, 108), width=2 * K)
    def road(t, half): return van + (half * (28 + 980 * t)) * K
    top, bot = hz, H; f = lambda t: hz + (H - hz) * t
    d.polygon([(van - 30 * K, top), (van + 30 * K, top), (van + 1010 * K, bot), (van - 1010 * K, bot)], fill=(30, 26, 48))
    for s in (-1, 1): glow(im, lambda q, s=s: q.polygon([(van + s * 28 * K, top), (van + s * 31 * K, top), (van + s * 1010 * K, bot), (van + s * 960 * K, bot)], fill=(80, 235, 255, 255)), 14 * K)
    d = ImageDraw.Draw(im)
    for k in range(1, 9): a, b = (k / 9) ** 2.4, ((k + .45) / 9) ** 2.4; d.polygon([(van - (2 + 9 * a) * K, f(a)), (van + (2 + 9 * a) * K, f(a)), (van + (2 + 9 * b) * K, f(b)), (van - (2 + 9 * b) * K, f(b))], fill=(255, 226, 170))
    for side in (-1, 1):
        for k in range(7):
            t = .02 + (k / 6.4) ** 2.2 * .55; x = van + side * (70 + 1250 * t) * K; y = f(t); h = (40 + 760 * t) * K; w = (3 + 16 * t) * K
            tx, ty = x + side * w * 1.4, y - h; d.polygon([(x - w * .7, y), (x + w * .7, y), (tx + w * .32, ty), (tx - w * .32, ty)], fill=(26, 12, 40))
            for a in range(11): # a frond rises, bends over and hangs, with leaflets along its underside
                ang = math.radians(-178 + a * 17.6 + 5 * math.sin(k * 3 + a)); L = h * (.40 + .06 * math.sin(a * 2.3 + k)); pts = []
                for q in range(15): u = q / 14; pts.append((tx + math.cos(ang) * L * u, ty + math.sin(ang) * L * u * .62 + L * .72 * u * u))
                d.line(pts, fill=(26, 12, 40), width=max(1, int(w * .22)), joint="curve")
                for q in range(1, 15): (ax, ay), u = pts[q], q / 14; n = L * .30 * math.sin(math.pi * min(1, u * .9 + .08)); s_ = 1 if math.cos(ang) >= 0 else -1; b = L * .035; d.polygon([(ax - b, ay), (ax + b, ay), (ax + s_ * n * .42, ay + n)], fill=(26, 12, 40))
    # the car, from behind
    x, y, s = W * .5 + 40 * K, H * .80, 1.18 * K
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0)); ImageDraw.Draw(sh).ellipse((x - 235 * s, y + 70 * s, x + 235 * s, y + 125 * s), fill=(0, 0, 0, 190)); im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(16 * K))); d = ImageDraw.Draw(im)
    for q in (-1, 1): d.rounded_rectangle((x + q * 165 * s - 38 * s, y + 20 * s, x + q * 165 * s + 38 * s, y + 104 * s), 14 * s, fill=(12, 10, 18))
    d.polygon([(x - 128 * s, y - 40 * s), (x - 92 * s, y - 112 * s), (x + 92 * s, y - 112 * s), (x + 128 * s, y - 40 * s)], fill=(30, 20, 48)); d.polygon([(x - 104 * s, y - 44 * s), (x - 78 * s, y - 100 * s), (x + 78 * s, y - 100 * s), (x + 104 * s, y - 44 * s)], fill=(255, 150, 120)); d.polygon([(x - 104 * s, y - 44 * s), (x - 92 * s, y - 70 * s), (x + 92 * s, y - 70 * s), (x + 104 * s, y - 44 * s)], fill=(120, 52, 110))
    d.rounded_rectangle((x - 205 * s, y - 46 * s, x + 205 * s, y + 66 * s), 34 * s, fill=(250, 96, 62)); d.rounded_rectangle((x - 205 * s, y - 46 * s, x + 205 * s, y - 14 * s), 16 * s, fill=(255, 146, 96)); d.rounded_rectangle((x - 176 * s, y + 34 * s, x + 176 * s, y + 80 * s), 16 * s, fill=(34, 22, 44)); d.rounded_rectangle((x - 44 * s, y + 26 * s, x + 44 * s, y + 56 * s), 6 * s, fill=(248, 240, 230)); d.text((x, y + 41 * s), "CADE", font=font(int(22 * s)), fill=(40, 24, 50), anchor="mm")
    d.rounded_rectangle((x - 232 * s, y - 92 * s, x + 232 * s, y - 76 * s), 8 * s, fill=(34, 22, 44)); [d.rectangle((x + q * 150 * s - 6 * s, y - 80 * s, x + q * 150 * s + 6 * s, y - 40 * s), fill=(34, 22, 44)) for q in (-1, 1)]
    for q in (-1, 1): glow(im, lambda g, q=q: g.rounded_rectangle((x + q * 140 * s - 50 * s, y - 6 * s, x + q * 140 * s + 50 * s, y + 14 * s), 9 * s, fill=(255, 60, 80, 255)), 18 * K, 2)
    # what a player needs to see
    hud = Image.new("RGBA", im.size, (0, 0, 0, 0)); h = ImageDraw.Draw(hud); m = 56 * K; ink = (255, 255, 255, 255); soft = (255, 255, 255, 170); back = (14, 8, 28, 150)
    h.rounded_rectangle((m, m, m + 250 * K, m + 116 * K), 22 * K, fill=back); h.text((m + 26 * K, m + 18 * K), "LAP", font=font(24 * K), fill=soft); h.text((m + 26 * K, m + 44 * K), "2/3", font=font(52 * K), fill=ink); h.text((m + 142 * K, m + 18 * K), "POS", font=font(24 * K), fill=soft); h.text((m + 142 * K, m + 44 * K), "1st", font=font(52 * K), fill=(255, 206, 96, 255))
    h.rounded_rectangle((W - m - 270 * K, m, W - m, m + 116 * K), 22 * K, fill=back); h.text((W - m - 26 * K, m + 18 * K), "BEST 1:21.80", font=font(24 * K), fill=soft, anchor="ra"); h.text((W - m - 26 * K, m + 44 * K), "1:23.45", font=font(52 * K), fill=ink, anchor="ra")
    r = 112 * K; a, b = m + r, H - m - r; h.ellipse((a - r, b - r, a + r, b + r), fill=back, outline=(255, 255, 255, 90), width=3 * K); tr = [(a + math.cos(t / 40 * 2 * math.pi) * r * (.62 + .13 * math.sin(3 * t / 40 * 2 * math.pi)), b + math.sin(t / 40 * 2 * math.pi) * r * (.55 + .12 * math.cos(2 * t / 40 * 2 * math.pi))) for t in range(41)]; h.line(tr, fill=(255, 255, 255, 220), width=7 * K, joint="curve"); h.ellipse((tr[9][0] - 11 * K, tr[9][1] - 11 * K, tr[9][0] + 11 * K, tr[9][1] + 11 * K), fill=(255, 96, 62, 255))
    r = 132 * K; a, b = W - m - r, H - m - r; h.ellipse((a - r, b - r, a + r, b + r), fill=back); h.arc((a - r + 14 * K, b - r + 14 * K, a + r - 14 * K, b + r - 14 * K), 140, 400, fill=(255, 255, 255, 60), width=13 * K); h.arc((a - r + 14 * K, b - r + 14 * K, a + r - 14 * K, b + r - 14 * K), 140, 338, fill=(80, 235, 255, 255), width=13 * K); h.text((a, b - 8 * K), "212", font=font(82 * K), fill=ink, anchor="mm"); h.text((a, b + 52 * K), "km/h", font=font(26 * K), fill=soft, anchor="mm")
    im.alpha_composite(hud); im.convert("RGB").resize((1920, 1080), Image.LANCZOS).save(HERE / "game.png")
def person(name, wall, light, skin, hair, shirt, cans, long):
    W, H = 1280 * K, 720 * K; im = grad(W, H, [(0, wall[0]), (1, wall[1])]).convert("RGBA")
    glow(im, lambda d: d.rounded_rectangle((90 * K, 110 * K, 330 * K, 126 * K), 8 * K, fill=light), 40 * K, 2); glow(im, lambda d: d.rounded_rectangle((960 * K, 70 * K, 976 * K, 420 * K), 8 * K, fill=light), 46 * K, 2); d = ImageDraw.Draw(im)
    d.rounded_rectangle((90 * K, 330 * K, 350 * K, 344 * K), 5 * K, fill=(20, 16, 30, 150)); [d.rounded_rectangle((110 * K + i * 34 * K, (330 - q) * K, 136 * K + i * 34 * K, 330 * K), 4 * K, fill=c) for i, (q, c) in enumerate([(84, (250, 150, 90)), (104, (90, 200, 220)), (72, (240, 90, 120)), (96, (250, 210, 120)), (88, (150, 130, 230))])]
    x, y = 640 * K, 330 * K
    if long: d.rounded_rectangle((x - 172 * K, y - 130 * K, x + 172 * K, y + 250 * K), 120 * K, fill=hair)
    d.rounded_rectangle((x - 300 * K, y + 205 * K, x + 300 * K, y + 700 * K), 150 * K, fill=shirt); d.rounded_rectangle((x - 58 * K, y + 90 * K, x + 58 * K, y + 250 * K), 50 * K, fill=tuple(int(c * .88) for c in skin)); d.ellipse((x - 74 * K, y + 186 * K, x + 74 * K, y + 256 * K), fill=tuple(int(c * .88) for c in skin))
    d.rounded_rectangle((x - 134 * K, y - 160 * K, x + 134 * K, y + 162 * K), 128 * K, fill=skin); d.chord((x - 150 * K, y - 196 * K, x + 150 * K, y + 60 * K), 180, 360, fill=hair); d.polygon([(x - 150 * K, y - 70 * K), (x + 150 * K, y - 70 * K), (x + 118 * K, y - 34 * K), (x + 20 * K, y - 62 * K), (x - 90 * K, y - 26 * K)], fill=hair)
    for q in (-1, 1): d.ellipse((x + q * 56 * K - 13 * K, y - 4 * K, x + q * 56 * K + 13 * K, y + 26 * K), fill=(36, 26, 40)); d.ellipse((x + q * 56 * K - 6 * K, y, x + q * 56 * K + 2 * K, y + 8 * K), fill=(255, 255, 255)); d.arc((x + q * 56 * K - 28 * K, y - 40 * K, x + q * 56 * K + 28 * K, y + 6 * K), 205, 335, fill=hair, width=8 * K)
    d.chord((x - 44 * K, y + 52 * K, x + 44 * K, y + 118 * K), 0, 180, fill=(150, 50, 70)); d.chord((x - 38 * K, y + 74 * K, x + 38 * K, y + 98 * K), 0, 180, fill=(255, 250, 246))
    d.arc((x - 176 * K, y - 214 * K, x + 176 * K, y + 130 * K), 182, 358, fill=cans, width=24 * K)
    for q in (-1, 1): d.rounded_rectangle((x + q * 160 * K - 34 * K, y - 56 * K, x + q * 160 * K + 34 * K, y + 72 * K), 30 * K, fill=cans); d.rounded_rectangle((x + q * 160 * K - 12 * K, y - 26 * K, x + q * 160 * K + 12 * K, y + 40 * K), 10 * K, fill=light)
    d.arc((x - 168 * K, y - 20 * K, x + 60 * K, y + 150 * K), 80, 178, fill=cans, width=9 * K); d.rounded_rectangle((x - 66 * K, y + 132 * K, x - 14 * K, y + 156 * K), 12 * K, fill=cans)
    im.convert("RGB").resize((1280, 720), Image.LANCZOS).save(HERE / name)
if __name__ == "__main__":
    game(); person("camera0.png", ((46, 30, 78), (20, 14, 40)), (255, 120, 90, 255), (236, 186, 152), (60, 36, 40), (255, 128, 84), (34, 30, 48), False); person("camera1.png", ((18, 58, 84), (10, 26, 46)), (90, 230, 250, 255), (156, 104, 76), (30, 22, 30), (108, 92, 220), (238, 238, 246), True)
