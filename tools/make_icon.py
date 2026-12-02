"""Draws the MedBox app icon (1024 px, light and dark variants).

Usage: python3 tools/make_icon.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "MedBox/Assets.xcassets/AppIcon.appiconset"
S = 4096


def gradient(c1, c2):
    small = Image.new("RGB", (256, 256))
    px = small.load()
    for y in range(256):
        for x in range(256):
            t = min(1, (x * 0.4 + y * 0.6) / 255)
            px[x, y] = tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))
    return small.resize((S, S), Image.Resampling.BICUBIC)


def icon(dark=False):
    img = gradient((16, 40, 52), (8, 70, 62)) if dark else gradient((20, 170, 150), (16, 110, 190))
    # box with shadow
    w, h = int(S * 0.56), int(S * 0.46)
    x0, y0 = (S - w) // 2, int(S * 0.30)
    shadow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x0, y0 + 90, x0 + w, y0 + h + 90], 220, fill=120)
    img.paste((5, 25, 40), (0, 0), shadow.filter(ImageFilter.GaussianBlur(110)))
    d = ImageDraw.Draw(img)
    box = (236, 242, 248) if dark else (255, 255, 255)
    d.rounded_rectangle([x0, y0, x0 + w, y0 + h], 220, fill=box)
    # lid
    lid_h = int(h * 0.22)
    d.rounded_rectangle([x0 - 60, y0 - lid_h // 2, x0 + w + 60, y0 + lid_h // 2], 160, fill=box)
    d.rectangle([x0, y0 + lid_h // 2 + 30, x0 + w, y0 + lid_h // 2 + 70], fill=(210, 222, 230))
    # cross
    cx, cy, a, b = S // 2, y0 + int(h * 0.60), 340, 115
    red = (232, 72, 85)
    d.rounded_rectangle([cx - b, cy - a, cx + b, cy + a], 60, fill=red)
    d.rounded_rectangle([cx - a, cy - b, cx + a, cy + b], 60, fill=red)
    # handle
    d.rounded_rectangle([cx - 380, y0 - lid_h // 2 - 300, cx + 380, y0 - lid_h // 2 + 40], 200,
                        outline=box, width=150)
    return img.resize((1024, 1024), Image.Resampling.LANCZOS)


icon().save(OUT / "icon.png")
icon(dark=True).save(OUT / "icon-dark.png")
print("icons written")
