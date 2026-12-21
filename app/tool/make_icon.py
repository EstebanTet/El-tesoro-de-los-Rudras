"""Draws the DSnes app icon and writes every Android size.

Run from the repo root: python3 tool/make_icon.py
Needs Pillow.

The launcher icon is the app bar's brand mark: four face-button dots in a
diamond (blue top, red right, yellow bottom, green left) on a
charcoal-to-purple background. assets/branding/logo.png (empty library,
missing box art) stays a generic dual-screen handheld. Shapes are drawn 4x
larger and scaled down, so the edges are smooth at every size.
"""
from pathlib import Path

from PIL import Image, ImageDraw

SS = 4  # supersampling factor

BG_TOP = (34, 30, 52)
BG_BOTTOM = (76, 64, 168)
SHELL = (213, 211, 220)
SHELL_EDGE = (178, 175, 190)
HINGE = (150, 146, 164)
SCREEN = (22, 21, 26)
SKY = (76, 126, 232)
SKY_LOW = (178, 171, 232)
HILL = (61, 186, 106)
HILL_DARK = (40, 140, 78)
SUN = (245, 192, 46)
PANEL = (34, 31, 39)
RED = (229, 72, 77)
YELLOW = (245, 192, 46)
GREEN = (61, 186, 106)
BLUE = (76, 126, 232)
PURPLE = (108, 95, 211)


def _background(size):
    img = Image.new('RGBA', (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        c = tuple(round(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM))
        d.line([(0, y), (size, y)], fill=c + (255,))
    return img


def _device(size, scale=1.0):
    """The handheld, centred, filling `scale` of the 108-unit adaptive canvas."""
    s = size * SS
    img = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    u = s / 108 * scale  # one adaptive-icon unit
    ox = oy = s / 2 - 54 * u  # top-left of the 108-unit box

    def box(x0, y0, x1, y1):
        return [ox + x0 * u, oy + y0 * u, ox + x1 * u, oy + y1 * u]

    def rr(x0, y0, x1, y1, r, fill):
        d.rounded_rectangle(box(x0, y0, x1, y1), radius=r * u, fill=fill)

    # Upper shell and top screen (wide).
    rr(26, 25, 82, 55, 6, SHELL_EDGE)
    rr(26, 24, 82, 53.5, 6, SHELL)
    rr(30, 28, 78, 50, 3, SCREEN)
    # Game on the top screen (sky, sun, hills), clipped to the screen.
    game = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    g = ImageDraw.Draw(game)
    g.rectangle(box(32, 30, 76, 48), fill=SKY)
    g.rectangle(box(32, 40, 76, 48), fill=SKY_LOW)
    g.ellipse(box(62, 32, 69, 39), fill=SUN)
    g.ellipse(box(26, 41, 54, 60), fill=HILL_DARK)
    g.ellipse(box(44, 39, 80, 64), fill=HILL)
    clip = Image.new('L', (s, s), 0)
    ImageDraw.Draw(clip).rounded_rectangle(box(32, 30, 76, 48), radius=1.5 * u, fill=255)
    img.paste(game, (0, 0), clip)

    # Hinge.
    rr(36, 54.5, 72, 57.5, 1.5, HINGE)

    # Lower shell, bottom screen and controls.
    rr(26, 59, 82, 86, 6, SHELL_EDGE)
    rr(26, 58, 82, 84.5, 6, SHELL)
    rr(41, 61.5, 67, 81, 2.5, SCREEN)
    rr(43, 63.5, 65, 79, 1.5, PANEL)
    # Panel bars: the live game info.
    rr(45, 66, 61, 68.5, 1.2, YELLOW)
    rr(45, 71, 55, 73.5, 1.2, PURPLE)
    rr(45, 76, 58, 78.5, 1.2, GREEN)
    # D-pad.
    rr(29.5, 69, 38.5, 72, 1, SCREEN)
    rr(32.5, 66, 35.5, 75, 1, SCREEN)
    # Face buttons, diamond like the console's.
    for cx, cy, c in ((75, 66.5, BLUE), (78.5, 70.5, RED), (75, 74.5, GREEN), (71.5, 70.5, YELLOW)):
        d.ellipse(box(cx - 2.2, cy - 2.2, cx + 2.2, cy + 2.2), fill=c)

    return img.resize((size, size), Image.LANCZOS)


def _dots(size, scale=1.0):
    """Four dots in a diamond, centred; [scale] 1.0 fits the adaptive-icon
    safe zone (66 of 108)."""
    s = size * SS
    img = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = s / 2
    r = s * 0.105 * scale  # dot radius
    off = s * 0.19 * scale  # centre to dot centre
    shadow = (0, 0, 0, 70)
    for dx, dy, col in ((0, -off, BLUE), (off, 0, RED), (0, off, YELLOW), (-off, 0, GREEN)):
        x, y = c + dx, c + dy
        d.ellipse([x - r, y - r + s * 0.012, x + r, y + r + s * 0.012], fill=shadow)
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)
    return img.resize((size, size), Image.LANCZOS)


def _icon(size, scale=1.0):
    img = _background(size)
    img.alpha_composite(_dots(size, scale))
    return img


def _rounded(img, radius_frac=0.22):
    s = img.width
    mask = Image.new('L', (s * SS, s * SS), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, s * SS - 1, s * SS - 1],
                                           radius=s * SS * radius_frac, fill=255)
    out = img.copy()
    out.putalpha(mask.resize((s, s), Image.LANCZOS))
    return out


def main():
    root = Path(__file__).resolve().parent.parent
    res = root / 'android/app/src/main/res'
    legacy = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
    adaptive = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}
    for d, s in legacy.items():
        # Legacy icons have no mask: draw the device larger on a rounded tile.
        _rounded(_icon(s, scale=1.35)).save(res / f'mipmap-{d}/ic_launcher.png')
    for d, s in adaptive.items():
        _dots(s).save(res / f'mipmap-{d}/ic_launcher_foreground.png')
        _background(s).save(res / f'mipmap-{d}/ic_launcher_background.png')
    any_dpi = res / 'mipmap-anydpi-v26'
    any_dpi.mkdir(exist_ok=True)
    (any_dpi / 'ic_launcher.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '</adaptive-icon>\n')
    branding = root / 'assets/branding'
    branding.mkdir(parents=True, exist_ok=True)
    _rounded(_icon(1024, scale=1.35)).save(branding / 'icon.png')
    _device(288, scale=1.6).save(branding / 'logo.png')


if __name__ == '__main__':
    main()
