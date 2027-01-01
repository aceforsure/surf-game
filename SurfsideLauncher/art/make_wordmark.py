#!/usr/bin/env python3
"""Draws the launcher's wordmark (art/wordmark.png): SURFSIDE in heavy slanted letters, cut by a wave.
White above the water line, a sunset below it. Needs Pillow, numpy and the Montserrat font (OFL)."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONT = "/usr/share/fonts/truetype/google-fonts/ofl/montserrat/Montserrat-Italic[wght].ttf"
W, H, S = 1500, 420, 2
w, h = W * S, H * S
font = ImageFont.truetype(FONT, 268 * S)
font.set_variation_by_axes([900])
mask = Image.new("L", (w, h), 0)
d = ImageDraw.Draw(mask)
x = 56 * S
for ch in "SURFSIDE":          # set by hand, a little tighter than the font
    d.text((x, 44 * S), ch, font=font, fill=255)
    x += font.getlength(ch) - 9 * S
end = x
m = np.asarray(mask, float) / 255
yy, xx = np.mgrid[0:h, 0:w].astype(float)
line = (238 + 15 * np.sin(xx / S / 118 + 0.4) + 6 * np.sin(xx / S / 47)) * S
gap = 6.5 * S
above = np.clip((line - gap - yy), 0, 1)
below = np.clip((yy - line - gap), 0, 1)
ys = np.where(m.max(1) > 0)[0]
t = np.clip((yy - ys[0]) / (ys[-1] - ys[0]), 0, 1)[..., None]
u = np.clip(xx / end, 0, 1)[..., None]
white = np.array([255, 255, 255]) * (1 - t) + np.array([214, 240, 250]) * t
stops = [np.array(c, float) for c in ([255, 204, 64], [255, 122, 48], [255, 46, 112])]
sun = np.where(u < .5, stops[0] + (stops[1] - stops[0]) * u * 2, stops[1] + (stops[2] - stops[1]) * (u * 2 - 1))
rgb = np.where(above[..., None] > 0.5, white, sun)
a = m * np.maximum(above, below)
# the water line runs on past the last letter and curls up into a small breaking wave
tail = Image.new("L", (w, h), 0)
td = ImageDraw.Draw(tail)
pts = []
for i in range(0, 4000):
    px = 22 * S + i / 3999 * (end - 22 * S + 62 * S)
    pts.append((px, (238 + 15 * np.sin(px / S / 118 + 0.4) + 6 * np.sin(px / S / 47)) * S))
for p, q in zip(pts, pts[1:]):
    k = min((p[0] - 22 * S) / (90 * S), (pts[-1][0] - p[0]) / (90 * S), 1)
    r = 3.2 * S * max(k, 0) ** .6
    td.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=255)
tl = np.asarray(tail.filter(ImageFilter.GaussianBlur(S * .5)), float) / 255
teal = np.array([60, 224, 226])
rgb = rgb * (1 - tl[..., None]) + teal * tl[..., None]
a = np.maximum(a, tl)
out = Image.fromarray(np.dstack([rgb, a * 255]).clip(0, 255).astype(np.uint8), "RGBA")
shadow = Image.new("RGBA", (w, h), (4, 18, 40, 0))
shadow.putalpha(Image.fromarray((a * 150).astype(np.uint8)).filter(ImageFilter.GaussianBlur(10 * S)))
base = Image.new("RGBA", (w, h), (0, 0, 0, 0))
base.alpha_composite(shadow, (0, 5 * S))
base.alpha_composite(out)
base = base.resize((W, H), Image.LANCZOS).crop((0, 20, int(end / S) + 90, 372))
base.save(sys.argv[1] if len(sys.argv) > 1 else "art/wordmark.png")
print(base.size)
