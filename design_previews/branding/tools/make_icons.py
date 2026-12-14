"""Render the Marea app icon (play button over two waves) and write every
platform icon size in place, keeping each existing file's dimensions.

Usage: python design_previews/branding/tools/make_icons.py   (from repo root)
Requires Pillow. Bundle ids and file names are not changed.
"""
import glob
from PIL import Image, ImageDraw

SS = 4096  # supersampled canvas
ABYSS, GLOW = (11, 15, 20), (23, 48, 64)
LAGOON, CORAL = (63, 199, 194), (255, 138, 92)


def bezier(p0, p1, p2, p3, n=80):
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(tuple(u**3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t**3 * d
                         for a, b, c, d in zip(p0, p1, p2, p3)))
    return out


def wave(y, amp):
    pts = []
    pts += bezier((8, y), (13, y), (13, y - amp), (18, y - amp))
    pts += bezier((18, y - amp), (23, y - amp), (23, y), (28, y))
    pts += bezier((28, y), (33, y), (33, y - amp), (38, y - amp))
    return pts


def mark(size, inset):
    """Square icon; the 48-unit symbol is centred inside `inset` fraction."""
    img = Image.new('RGB', (SS, SS), ABYSS)
    d = ImageDraw.Draw(img)
    # soft top-left glow
    for r in range(SS, 0, -32):
        k = r / SS
        col = tuple(int(g * (1 - k) + a * k) for g, a in zip(GLOW, ABYSS))
        d.ellipse([SS * 0.1 - r, -r * 0.6, SS * 0.1 + r, r * 0.9], fill=col)
    box = SS * inset
    s = box / 30  # symbol spans x 8..38 (30 units)
    ox = (SS - box) / 2 - 8 * s
    oy = (SS - 28 * s) / 2 - 10 * s + 1.5 * s
    tr = lambda p: (ox + p[0] * s, oy + p[1] * s)
    def stroke(pts, w, col):
        # Stamp discs along a densely resampled path: smooth round caps/joins.
        pts = [tr(p) for p in pts]
        r = w * s / 2
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            steps = max(1, int(((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5 / 3))
            for i in range(steps + 1):
                x = x0 + (x1 - x0) * i / steps
                y = y0 + (y1 - y0) * i / steps
                d.ellipse([x - r, y - r, x + r, y + r], fill=col)
    faded = tuple(int(c * 0.5 + a * 0.5) for c, a in zip(LAGOON, ABYSS))
    stroke(wave(38, 5), 3, faded)
    stroke(wave(30, 6), 4, LAGOON)
    d.polygon([tr((20, 10)), tr((34, 19)), tr((20, 28))], fill=CORAL)
    return img.resize((size, size), Image.LANCZOS)


def rounded(img, radius_frac=0.225, margin_frac=0.1):
    """macOS style: rounded square with transparent margin."""
    n = img.size[0]
    inner = int(n * (1 - 2 * margin_frac))
    body = img.resize((inner, inner), Image.LANCZOS).convert('RGBA')
    mask = Image.new('L', (inner * 4, inner * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, inner * 4 - 1, inner * 4 - 1], int(inner * 4 * radius_frac), fill=255)
    body.putalpha(mask.resize((inner, inner), Image.LANCZOS))
    out = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    out.paste(body, ((n - inner) // 2, (n - inner) // 2), body)
    return out


master = mark(1024, 0.62)
master.save('design_previews/branding/marea-icon-1024.png')
for p in glob.glob('ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png'):
    n = Image.open(p).size[0]
    master.resize((n, n), Image.LANCZOS).save(p)  # RGB, no alpha (App Store rule)
mac = rounded(master)
for p in glob.glob('macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png'):
    n = Image.open(p).size[0]
    mac.resize((n, n), Image.LANCZOS).save(p)
for p in glob.glob('android/app/src/main/res/mipmap-*/ic_launcher*.png'):
    n = Image.open(p).size[0]
    rounded(master, 0.5, 0.04).resize((n, n), Image.LANCZOS).save(p)
print('ok')
