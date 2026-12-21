"""Draws the Hihou icon and writes every Android size and the one inside the app.

Run from the app folder: python3 tool/make_hihou_icon.py
Needs Pillow. An original drawing: a full moon, a tower and a jade.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

S = 1728  # 108 dp at 16x
RES = Path('android/app/src/main/res')
SIZES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def background():
    im = Image.new('RGB', (S, S))
    d = ImageDraw.Draw(im)
    for y in range(S):
        t = y / S
        d.line([(0, y), (S, y)], fill=(int(10 + 34 * t), int(12 + 10 * t), int(30 + 34 * t)))
    return im.convert('RGBA')


def scaled(points, cx, cy, k):
    return [(cx + x * k, cy + y * k) for x, y in points]


def foreground():
    im = Image.new('RGBA', (S, S))
    c = S // 2
    glow = Image.new('RGBA', (S, S))
    ImageDraw.Draw(glow).ellipse([c - 530, c - 590, c + 530, c + 470], fill=(255, 196, 70, 120))
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(60)))
    # Moon, lit from the upper left.
    moon = Image.new('RGBA', (S, S))
    d = ImageDraw.Draw(moon)
    for i in range(120):
        t = i / 119
        r = 480 * (1 - t * 0.9)
        ox = -130 * t
        d.ellipse([c + ox - r, c - 60 + ox - r, c + ox + r, c - 60 + ox + r],
                  fill=(int(196 + 56 * t), int(134 + 86 * t), int(38 + 88 * t), 255))
    marks = Image.new('RGBA', (S, S))
    m = ImageDraw.Draw(marks)
    for x, y, r in ((-230, -210, 90), (-60, -330, 55), (190, -250, 110), (300, -40, 60), (-330, 10, 60)):
        m.ellipse([c + x - r, c + y - r, c + x + r, c + y + r], fill=(150, 92, 20, 90))
    moon.alpha_composite(marks.filter(ImageFilter.GaussianBlur(14)))
    # Hills and a tower against the moon.
    dark = (20, 16, 34, 255)
    d = ImageDraw.Draw(moon)
    d.polygon([(0, S), (0, c + 330), (c - 420, c + 210), (c - 200, c + 290), (c, c + 200),
               (c + 230, c + 300), (c + 430, c + 200), (S, c + 330), (S, S)], fill=dark)
    for w, top, bottom in ((60, -330, -150), (92, -180, 60), (130, 30, 400)):
        d.polygon([(c - w * .8, c + top), (c + w * .8, c + top), (c + w, c + bottom), (c - w, c + bottom)], fill=dark)
        d.polygon([(c - w * 1.35, c + top + 14), (c, c + top - 80), (c + w * 1.35, c + top + 14)], fill=dark)
    # Clip to the moon's disc.
    mask = Image.new('L', (S, S))
    ImageDraw.Draw(mask).ellipse([c - 480, c - 540, c + 480, c + 420], fill=255)
    im.paste(moon, (0, 0), mask)
    # Jade: a cut stone in front.
    k, gy = 3.0, c + 200
    top, light, mid, deep = (196, 255, 214), (92, 224, 150), (30, 168, 104), (10, 104, 70)
    P = {'a': (-60, -60), 'b': (60, -60), 'c': (100, -10), 'd': (0, 105), 'e': (-100, -10),
         'f': (-34, -10), 'g': (34, -10), 'h': (0, -60)}
    d = ImageDraw.Draw(im)
    edge = scaled([(-66, -70), (66, -70), (113, -10), (0, 120), (-113, -10)], c, gy, k)
    d.polygon(edge, fill=(10, 22, 26, 255))
    for face, colour in (('aef', light), ('ahf', top), ('hfg', light), ('hbg', mid), ('bgc', deep),
                         ('efd', mid), ('fgd', light), ('gcd', deep)):
        d.polygon(scaled([P[p] for p in face], c, gy, k), fill=colour + (255,))
    return im


def main():
    bg, fg = background(), foreground()
    whole = bg.copy()
    whole.alpha_composite(fg)
    for name, k in SIZES.items():
        out = RES / f'mipmap-{name}'
        n = round(108 * k)
        bg.resize((n, n), Image.LANCZOS).convert('RGB').save(out / 'ic_launcher_background.png')
        fg.resize((n, n), Image.LANCZOS).save(out / 'ic_launcher_foreground.png')
        # Before Android 8: the visible middle, with round corners.
        m = round(S * 18 / 108)
        old = whole.crop((m, m, S - m, S - m))
        mask = Image.new('L', old.size)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, old.width - 1, old.height - 1], 220, fill=255)
        old.putalpha(mask)
        n = round(48 * k)
        old.resize((n, n), Image.LANCZOS).save(out / 'ic_launcher.png')
    # Inside the app.
    old.resize((288, 288), Image.LANCZOS).save('assets/branding/logo.png')
    whole.convert('RGB').resize((1024, 1024), Image.LANCZOS).save('assets/branding/icon.png')


if __name__ == '__main__':
    main()
