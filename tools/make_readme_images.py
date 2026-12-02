#!/usr/bin/env python3
"""Builds the README images from Simulator screenshots of the demo data.

Take the screenshots with `-demo` (fake medicines only), save them as
docs/images/raw-{list,illness,detail,search,dark}.png, then run this script.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
IMG = ROOT / "docs" / "images"
ICON = ROOT / "MedBox/Assets.xcassets/AppIcon.appiconset/icon.png"
FONT = "/System/Library/Fonts/HelveticaNeue.ttc"
FACES = {"regular": 0, "bold": 1, "medium": 10}


def font(size, face="bold"):
    return ImageFont.truetype(FONT, size, index=FACES[face])


def phone(path, width):
    """Screenshot in a rounded black frame, with a soft shadow."""
    shot = Image.open(path).convert("RGB")
    h = round(shot.height * width / shot.width)
    shot = shot.resize((width, h), Image.LANCZOS)
    bezel = max(8, width // 32)
    W, H = width + 2 * bezel, h + 2 * bezel
    r_out, r_in = width // 7, width // 7 - bezel // 2
    frame = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(frame)
    d.rounded_rectangle((0, 0, W - 1, H - 1), r_out, fill=(18, 18, 20, 255))
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, width - 1, h - 1), r_in, fill=255)
    frame.paste(shot, (bezel, bezel), mask)
    pad = 60
    out = Image.new("RGBA", (W + 2 * pad, H + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", out.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 24, pad + W, pad + H + 24), r_out, fill=(0, 0, 0, 90))
    out = Image.alpha_composite(out, sh.filter(ImageFilter.GaussianBlur(28)))
    out.alpha_composite(frame, (pad, pad))
    return out


def gradient(size, top, bottom):
    w, h = size
    g = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / (h - 1)
        g.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return g.resize((w, h)).convert("RGBA")


def hero():
    W, H = 2400, 1200
    img = gradient((W, H), (20, 184, 166), (37, 99, 235))
    d = ImageDraw.Draw(img)
    icon = Image.open(ICON).convert("RGBA").resize((220, 220), Image.LANCZOS)
    m = Image.new("L", icon.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, 219, 219), 50, fill=255)
    img.paste(icon, (140, 300), m)
    d.text((140, 560), "MedBox", font=font(150, "bold"), fill="white")
    sub = font(54, "regular")
    for i, line in enumerate(["The medicines at home:", "what they are for,", "how to take them,", "and when they expire."]):
        d.text((146, 750 + i * 70), line, font=sub, fill=(255, 255, 255, 235))
    light = phone(IMG / "raw-list.png", 520)
    dark = phone(IMG / "raw-dark.png", 520)
    img.alpha_composite(dark, (1700, 110))
    img.alpha_composite(light, (1180, 40))
    img.convert("RGB").save(IMG / "hero.png", optimize=True)


def strip():
    names = [("raw-list.png", "Sorted by expiry"), ("raw-illness.png", "Browse by illness"),
             ("raw-search.png", "Search anything"), ("raw-detail.png", "All in one page")]
    phones = [phone(IMG / n, 460) for n, _ in names]
    pw, ph = phones[0].size
    gap = -10
    W = len(phones) * pw + (len(phones) - 1) * gap + 80
    H = ph + 170
    img = Image.new("RGBA", (W, H), (242, 242, 247, 255))
    d = ImageDraw.Draw(img)
    f = font(40, "medium")
    for i, (p, (_, label)) in enumerate(zip(phones, names)):
        x = 40 + i * (pw + gap)
        tw = d.textlength(label, font=f)
        d.text((x + (pw - tw) / 2, 50), label, font=f, fill=(28, 28, 30))
        img.alpha_composite(p, (x, 110))
    img.convert("RGB").save(IMG / "screens.png", optimize=True)


if __name__ == "__main__":
    hero()
    strip()
    print("wrote", IMG / "hero.png", IMG / "screens.png")
