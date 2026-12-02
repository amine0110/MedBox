"""Fake medicine box photos (invented names) for Simulator tests.

Usage: python3 tools/make_samples.py OUT_DIR
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

FONT = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
FONT_R = "/System/Library/Fonts/Supplemental/Arial.ttf"
BOXES = [
    ("PARALENIX 500 mg", "paracétamol", "16 comprimés", "LOT K2231  EXP 09/2027", (30, 90, 200)),
    ("TUSSIFORM", "sirop adultes", "flacon 125 ml", "FAB 01/2025   PER 01/2027", (220, 110, 20)),
]

out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
for i, (name, sub, form, codes, color) in enumerate(BOXES, 1):
    img = Image.new("RGB", (1600, 1100), (238, 236, 230))
    d = ImageDraw.Draw(img)
    d.rectangle([150, 150, 1450, 950], fill=(255, 255, 255), outline=(180, 180, 180), width=4)
    d.rectangle([150, 150, 1450, 330], fill=color)
    d.text((200, 380), name, font=ImageFont.truetype(FONT, 120), fill=(20, 20, 30))
    d.text((200, 540), sub, font=ImageFont.truetype(FONT_R, 60), fill=(60, 60, 70))
    d.text((200, 640), form, font=ImageFont.truetype(FONT_R, 50), fill=(60, 60, 70))
    d.text((200, 820), codes, font=ImageFont.truetype(FONT_R, 44), fill=(40, 40, 40))
    img = img.rotate(3, expand=False, fillcolor=(238, 236, 230))
    img.save(out / f"box{i}.jpg", quality=88)
    print(out / f"box{i}.jpg")
