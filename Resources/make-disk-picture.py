"""Draws the background of the download window. Needs Pillow. Run: python3 Resources/make-disk-picture.py"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

W, H, K = 680, 570, 4
INK, SOFT, RED, PAPER = (18, 18, 18), (92, 92, 90), (214, 26, 33), (240, 240, 235)
picture = Image.new("RGB", (W * K, H * K), PAPER)
draw = ImageDraw.Draw(picture)


def font(size, weight):
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size * K)
    values = []
    for axis in f.get_variation_axes():
        name = axis["name"].decode().lower() if isinstance(axis["name"], bytes) else axis["name"].lower()
        values.append(weight if "weight" in name else 100 if "width" in name else
                      min(axis["maximum"], max(axis["minimum"], size)) if "optical" in name else axis["default"])
    f.set_variation_by_axes(values)
    return f


def text(x, y, words, size, color=INK, weight=400, anchor="lm"):
    draw.text((x * K, y * K), words, font=font(size, weight), fill=color, anchor=anchor)


def dot(x, y, r, color):
    draw.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=color)


text(W / 2, 52, "Drag Yapyrus onto Applications", 28, weight=350, anchor="mm")
for i in range(9):  # an arrow of dots, from one icon to the other
    dot(276 + i * 14, 178, 4, RED)
for n in (1, 2, 3):
    dot(388 - n * 10, 178 - n * 10, 4, RED)
    dot(388 - n * 10, 178 + n * 10, 4, RED)

draw.rounded_rectangle([28 * K, 292 * K, (W - 28) * K, 476 * K], 24 * K, fill=(255, 255, 252))
text(52, 322, "The first time you open it, macOS will say it can’t check it. That’s expected:", 15, weight=560)
steps = ["Click Done.", "Open System Settings, then Privacy & Security.", "Scroll down and click Open Anyway, next to Yapyrus."]
for n, step in enumerate(steps):
    y = 358 + n * 36
    dot(65, y, 12, INK)
    text(65, y, str(n + 1), 13, PAPER, 600, "mm")
    text(90, y, step, 15)

here = Path(__file__).parent
picture.resize((W, H), Image.LANCZOS).save(here / "disk.png", dpi=(72, 72))
picture.resize((W * 2, H * 2), Image.LANCZOS).save(here / "disk@2x.png", dpi=(144, 144))
