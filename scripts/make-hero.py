#!/usr/bin/env python3
"""Composes assets/hero.png and assets/settings.png from the app's own renders (generic demo items, no personal data).

    spill render panel.png    --panel    --light --demo
    spill render settings.png --settings --light --demo --height 800
    spill art glyph glyph.png
    scripts/make-hero.py panel.png settings.png glyph.png assets
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

panel_p, settings_p, glyph_p, out_dir = sys.argv[1:5]
PAPER_TOP, PAPER_BOT = (0xF3, 0xF0, 0xEA), (0xE9, 0xE4, 0xDB)


def paper(w, h):
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(PAPER_TOP[i] + (PAPER_BOT[i] - PAPER_TOP[i]) * t) for i in range(3)))
    return img.convert("RGBA")


def shadowed(canvas, img, xy, offset=22, blur=34, alpha=80):
    pad = blur * 3
    sh = Image.new("RGBA", (img.width + pad * 2, img.height + pad * 2), (0, 0, 0, 0))
    mask = img.split()[3].point(lambda a: int(a * alpha / 255))
    sh.paste((0, 0, 0, 255), (pad, pad), mask)
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)), (xy[0] - pad, xy[1] - pad + offset))
    canvas.alpha_composite(img, xy)


def font(size, weight="Regular"):
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def white_glyph(height):
    sheet = Image.open(glyph_p).convert("RGBA").crop((320, 0, 640, 230))  # the dark half: white glyph on ink
    lum = sheet.convert("L")
    bg = lum.getpixel((2, 2))
    alpha = lum.point(lambda v: max(0, min(255, round((v - bg) * 255 / max(1, 255 - bg)))))
    box = alpha.point(lambda v: 255 if v > 60 else 0).getbbox()
    g = Image.new("RGBA", sheet.size, (255, 255, 255, 0))
    g.putalpha(alpha)
    g = g.crop(box)
    return g.resize((round(g.width * height / g.height), height), Image.LANCZOS)


# ---- hero: the menu bar, the notch, Spill's icon in the last slot before it, and the panel under it
W, H = 1520, 540
hero = paper(W, H)
bar_h = 54
bar = Image.new("RGBA", (W, bar_h), (0x2B, 0x28, 0x26, 255))
bd = ImageDraw.Draw(bar)
notch_w = 236
nx0, nx1 = (W - notch_w) // 2, (W + notch_w) // 2
bd.rounded_rectangle([nx0, -30, nx1, 38], radius=22, fill=(0, 0, 0, 255))
f = font(25)
x = 34
for i, word in enumerate(["Finder", "File", "Edit", "View", "Go", "Window", "Help"]):
    bd.text((x, 13), word, font=font(25, "Semibold" if i == 0 else "Regular"), fill=(0xF2, 0xEF, 0xEA, 255))
    x += int(bd.textlength(word, font=font(25))) + 30
g = white_glyph(30)
gx = nx1 + 58
gcx = gx + g.width // 2
bar.alpha_composite(g, (gx, (bar_h - g.height) // 2))
for i, x in enumerate([gx + 70, gx + 130, gx + 190, gx + 250, gx + 310]):
    bd.rounded_rectangle([x, 17, x + 34, 38], radius=6, fill=(0xCF, 0xCB, 0xC4, 140))
hero.alpha_composite(bar, (0, 0))

panel = Image.open(panel_p).convert("RGBA")  # 2x render with 24 pt of padding
arrow_x = (372 - 60 + 24) * 2
shadowed(hero, panel, (gcx - arrow_x, bar_h - 34))
hero.convert("RGB").save(f"{out_dir}/hero.png", optimize=True)
print(f"{out_dir}/hero.png", hero.size)

# ---- settings
settings = Image.open(settings_p).convert("RGBA")
m = Image.new("L", settings.size, 0)
ImageDraw.Draw(m).rounded_rectangle([0, 0, settings.width - 1, settings.height - 1], radius=28, fill=255)
settings.putalpha(m)
pad = 90
canvas = paper(settings.width + pad * 2, settings.height + pad * 2)
shadowed(canvas, settings, (pad, pad))
canvas.convert("RGB").save(f"{out_dir}/settings.png", optimize=True)
print(f"{out_dir}/settings.png", canvas.size)
