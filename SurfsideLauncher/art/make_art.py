#!/usr/bin/env python3
"""Draws the Surfside launcher and game art. Run:  python3 make_art.py

Writes into this folder (the launcher's art/):
  surfer.png     1200x1800 cartoon surfer with a teal board, transparent background
  scene_bg.png   2400x1350 daytime beach: sky, clouds, sun, island, sea, sand and palms, no surfer
  logo.png       1200x360 the SURFSIDE title with a rising sun, a wave and a surfboard, transparent
  icon.png       512x512 app icon: a rounded sunset badge with a sun, a sea, a wave curl and a surfboard
  icon.ico       the same icon as a Windows icon (16, 32, 48 and 256 px)

All five files are also copied to GAME_ART, the game project's art folder.
Every picture is drawn larger than it is shown and shrunk at the end, so the edges are smooth.

Needs only Pillow and numpy. The title uses Poppins Bold (no rounded display font was installed).
"""

import math
import os
import random
import shutil

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GAME_ART = "/home/claude/Surfside/art"
FONT_PATH = "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf"
LANCZOS = Image.Resampling.LANCZOS
BILINEAR = Image.Resampling.BILINEAR
SURFER_SS = 4      # the surfer is drawn at 4x its design size (600x900), then shrunk to 1200x1800
SCENE_SS = 3       # the scene is drawn at 3x its design size (1600x900), then shrunk to 2400x1350

# Surfer colours. Flat fills with one dark ink for every outline, plus a shade for each main colour.
INK = (43, 27, 46)
SKIN = (246, 196, 150)
SKIN_SHADE = (230, 170, 124)
SKIN_LIGHT = (252, 220, 186)
HAIR = (250, 216, 104)
HAIR_SHADE = (222, 172, 64)
HAIR_LIGHT = (255, 245, 186)
RED = (226, 46, 36)
RED_SHADE = (176, 28, 26)
RED_LIGHT = (244, 84, 70)
COLLAR = (246, 98, 86)
ORANGE = (250, 143, 36)
ORANGE_SHADE = (222, 112, 22)
ORANGE_LIGHT = (255, 186, 92)
YELLOW = (255, 212, 60)
YELLOW_SHADE = (236, 166, 40)
HIBISCUS_CENTRE = (250, 143, 36)
LEAF_BUSH = (60, 170, 104)
FLIP = (255, 120, 170)
FLIP_SHADE = (226, 92, 140)
STRAP = (226, 46, 36)
CORD = (255, 242, 214)
FIN = (26, 36, 70)
FIN_LIGHT = (72, 90, 132)
WHITE = (255, 255, 255)
BUTTON = (255, 250, 236)
TEAL = (38, 199, 209)
BOARD_RAIL = (16, 128, 142)
BOARD_SHADE = (26, 176, 188)
BOARD_HIGHLIGHT = (158, 244, 242)

# Scene colours.
SCENE_INK = (34, 62, 104)
CLOUD_INK = (70, 120, 170)
CLOUD_SHADE = (196, 218, 242)
LEAF = (46, 168, 102)
LEAF_DARK = (26, 118, 74)
LEAF_LIGHT = (116, 216, 142)
LEAF_BACK = (86, 196, 120)
LEAF_BACK_DARK = (62, 156, 100)
TRUNK = (158, 106, 56)
TRUNK_SHADE = (118, 74, 38)
TRUNK_RING = (112, 72, 36)
COCONUT = (92, 56, 34)
COCONUT_LIGHT = (150, 104, 66)
ISLAND = (160, 156, 214)
ISLAND_LIGHT = (184, 180, 232)

# Logo and icon colours.
NAVY = (26, 14, 44)


def gradient(t, stops):
    """Colour for each t (0..1, any array shape) along stops [(position, (r, g, b)), ...]."""
    pos = [p for p, _ in stops]
    out = np.empty(np.shape(t) + (3,), dtype=np.float32)
    for c in range(3):
        out[..., c] = np.interp(t, pos, [col[c] for _, col in stops])
    return out


# ---------------------------------------------------------------- drawing helpers
# A shape is a function (draw, k) that fills the drawn area with 255 at k times the design size.

def poly(points):
    return lambda d, k: d.polygon([(float(x) * k, float(y) * k) for x, y in points], fill=255)


def ellipse(x0, y0, x1, y1):
    return lambda d, k: d.ellipse((x0 * k, y0 * k, x1 * k, y1 * k), fill=255)


def chord(x0, y0, x1, y1, start, end):
    return lambda d, k: d.chord((x0 * k, y0 * k, x1 * k, y1 * k), start, end, fill=255)


def stroke(points, width):
    """A thick line with round ends and joints."""
    def draw(d, k):
        pts = [(float(x) * k, float(y) * k) for x, y in points]
        r = width * k / 2
        d.line(pts, fill=255, width=int(round(width * k)), joint="curve")
        for x, y in pts:
            d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    return draw


def star(x, y, r):
    """A four-pointed sparkle."""
    pts = []
    for i in range(8):
        ang = i * math.pi / 4
        rad = r if i % 2 == 0 else r * 0.22
        pts.append((x + rad * math.cos(ang), y + rad * math.sin(ang)))
    return poly(pts)


def union(*shapes):
    def draw(d, k):
        for shape in shapes:
            shape(d, k)
    return draw


def _or_shifted(out, src, dx, dy):
    """out[y + dy, x + dx] |= src[y, x], for the pixels that stay inside out."""
    h, w = src.shape
    out[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)] |= \
        src[max(0, -dy):h - max(0, dy), max(0, -dx):w - max(0, dx)]


def dilate(mask, r):
    """Grows a white shape by r pixels with a round brush."""
    box = mask.getbbox()
    if box is None:
        return mask
    pad = r + 2
    x0, y0 = max(0, box[0] - pad), max(0, box[1] - pad)
    x1, y1 = min(mask.width, box[2] + pad), min(mask.height, box[3] + pad)
    src = np.asarray(mask.crop((x0, y0, x1, y1))) > 127
    out = np.zeros_like(src)
    for dx in range(-r, r + 1, 2):       # every other offset is enough at this size
        for dy in range(-r, r + 1, 2):
            if dx * dx + dy * dy <= r * r:
                _or_shifted(out, src, dx, dy)
    grown = Image.new("L", mask.size, 0)
    grown.paste(Image.fromarray((out * 255).astype(np.uint8)), (x0, y0))
    return grown


class Art:
    """A picture drawn at ss times its design size, then shrunk to the output size.

    part() adds a dark outline, plain() adds a detail with no outline, plain_in() paints a
    detail only inside another shape, blurred() adds a soft shadow or glow, and crescent()
    shades the lower edge of a shape.
    """

    def __init__(self, w, h, ss, base=None):
        self.w, self.h, self.ss = w, h, ss
        size = (w * ss, h * ss)
        self.img = base if base is not None else Image.new("RGBA", size, (0, 0, 0, 0))

    def _mask(self, shape):
        m = Image.new("L", self.img.size, 0)
        shape(ImageDraw.Draw(m), self.ss)
        return m

    def _paint(self, mask, colour):
        alpha = colour[3] if len(colour) == 4 else 255
        if alpha < 255:
            mask = mask.point(lambda v: v * alpha // 255)
        layer = Image.new("RGBA", self.img.size, tuple(colour[:3]) + (255,))
        layer.putalpha(mask)
        self.img = Image.alpha_composite(self.img, layer)

    def part(self, shape, colour, outline=INK, width=7):
        """A shape with a dark outline, painted over what is already there."""
        mask = self._mask(shape)
        if outline is not None and width > 0:
            self._paint(dilate(mask, int(round(width * self.ss))), outline)
        self._paint(mask, colour)

    def plain(self, shape, colour):
        """A detail with no outline: eyes, stripes, shading."""
        self._paint(self._mask(shape), colour)

    def plain_in(self, shape, clip, colour):
        """A detail painted only where it falls inside the clip shape."""
        self._paint(ImageChops.multiply(self._mask(shape), self._mask(clip)), colour)

    def blurred(self, shape, colour, radius):
        """A soft shadow or glow."""
        mask = self._mask(shape).filter(ImageFilter.GaussianBlur(radius * self.ss))
        self._paint(mask, colour)

    def crescent(self, shape, colour, lift):
        """Shades the lower edge of a shape: the part not covered once the shape is moved up by lift."""
        mask = self._mask(shape)
        up = Image.new("L", mask.size, 0)
        up.paste(mask, (0, -int(round(lift * self.ss))))
        self._paint(ImageChops.subtract(mask, up), colour)

    def finish(self, out_w, out_h):
        small = self.img.convert("RGBa").resize((out_w, out_h), LANCZOS)
        return small.convert("RGBA")


# ---------------------------------------------------------------- surfboard and palm geometry

def _board_half(s):
    """Half width at s (0 = nose, 1 = tail), as a fraction of the board's half width."""
    if s < 0.40:
        return (s / 0.40) ** 0.40
    u = (s - 0.40) / 0.60
    return (1 - u ** 2.4) ** 0.5


def board_outline(cx, top, length, hw):
    right, left = [], []
    for s in np.linspace(0, 1, 120):
        y = top + float(s) * length
        w = float(_board_half(s)) * hw
        right.append((cx + w, y))
        left.append((cx - w, y))
    return right + left[::-1]


def board_stripe(cx, top, length, hw):
    right, left = [], []
    for s in np.linspace(0.08, 0.93, 80):
        y = top + float(s) * length
        w = 0.07 * hw * (0.35 + 0.65 * float(_board_half(s)))
        right.append((cx + w, y))
        left.append((cx - w, y))
    return right + left[::-1]


def board_band(cx, top, length, hw, at, half):
    """A strip running down the board, centred at `at` (-1 = left rail, 1 = right rail),
    `half` wide as a fraction of the board width at that point."""
    near, far = [], []
    for s in np.linspace(0.08, 0.92, 80):
        y = top + float(s) * length
        w = float(_board_half(s)) * hw
        near.append((cx + at * w - half * w, y))
        far.append((cx + at * w + half * w, y))
    return near + far[::-1]


def frond_points(origin, angle, length, width):
    """One palm leaf: a blade that arcs down under its own weight, pointed at the tip, with a ragged edge."""
    a = math.radians(angle)
    ux, uy = math.cos(a), math.sin(a)
    sag = 0.4 * length
    left, right = [], []
    for t in np.linspace(0.0, 1.0, 60):
        t = float(t)
        x = origin[0] + ux * length * t
        y = origin[1] + uy * length * t + sag * t * t
        tx, ty = ux * length, uy * length + 2 * sag * t
        n = math.hypot(tx, ty) or 1.0
        half = width / 2 * math.sin(math.pi * t ** 0.8) ** 0.9 * (0.84 + 0.16 * abs(math.sin(t * 44)))
        nx, ny = -ty / n * half, tx / n * half
        left.append((x + nx, y + ny))
        right.append((x - nx, y - ny))
    return left + right[::-1]


def frond_centre(origin, angle, length):
    """The middle line of a leaf, for the lighter midrib."""
    a = math.radians(angle)
    ux, uy = math.cos(a), math.sin(a)
    sag = 0.4 * length
    return [(origin[0] + ux * length * t, origin[1] + uy * length * t + sag * t * t)
            for t in np.linspace(0.08, 0.86, 24)]


def _trunk_frame(base, ctrl, top, w0, w1, t):
    """Point on a curved trunk at t, with its unit normal and half width."""
    x = (1 - t) ** 2 * base[0] + 2 * (1 - t) * t * ctrl[0] + t * t * top[0]
    y = (1 - t) ** 2 * base[1] + 2 * (1 - t) * t * ctrl[1] + t * t * top[1]
    dx = 2 * (1 - t) * (ctrl[0] - base[0]) + 2 * t * (top[0] - ctrl[0])
    dy = 2 * (1 - t) * (ctrl[1] - base[1]) + 2 * t * (top[1] - ctrl[1])
    n = math.hypot(dx, dy) or 1.0
    half = (w0 * (1 - t) + w1 * t) / 2
    return x, y, -dy / n, dx / n, half


def trunk_points(base, ctrl, top, w0, w1):
    left, right = [], []
    for t in np.linspace(0.0, 1.0, 70):
        x, y, nx, ny, half = _trunk_frame(base, ctrl, top, w0, w1, float(t))
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    return left + right[::-1]


def trunk_shade(base, ctrl, top, w0, w1):
    """The right-hand half of the trunk, for shading."""
    centre, edge = [], []
    for t in np.linspace(0.0, 1.0, 70):
        x, y, nx, ny, half = _trunk_frame(base, ctrl, top, w0, w1, float(t))
        centre.append((x, y))
        edge.append((x - nx * half, y - ny * half))
    return centre + edge[::-1]


def palm(a, base, ctrl, top, fronds, trunk=(60, 30), leaf_w=60, leaves=(LEAF, LEAF_DARK), light=LEAF_LIGHT):
    """A cartoon palm: shaded curved trunk with rings, leaves in two greens with midribs,
    and a cluster of coconuts. Coordinates are in design pixels of the picture."""
    a.part(poly(trunk_points(base, ctrl, top, *trunk)), TRUNK, width=5)
    a.plain(poly(trunk_shade(base, ctrl, top, *trunk)), TRUNK_SHADE)
    for t in (0.18, 0.32, 0.46, 0.60, 0.74):
        x, y, nx, ny, half = _trunk_frame(base, ctrl, top, *trunk, t)
        a.plain(stroke([(x - nx * half, y - ny * half), (x + nx * half, y + ny * half)], 4), TRUNK_RING)
    for i, (angle, length) in enumerate(fronds):
        a.part(poly(frond_points(top, angle, length, leaf_w)), leaves[i % 2], width=4)
        a.plain(stroke(frond_centre(top, angle, length), 3.5), light)
    for dx, dy in ((-10, 12), (8, 14), (0, 24), (14, 28)):
        x, y = top[0] + dx, top[1] + dy
        a.part(ellipse(x - 11, y - 11, x + 11, y + 11), COCONUT, width=4)
        a.plain(ellipse(x - 6, y - 7, x - 1, y - 2), COCONUT_LIGHT)


# ---------------------------------------------------------------- the surfer

def make_surfer():
    """A childish cartoon surfer: long blonde hair with strands, red bandana with knot folds,
    red Hawaiian shirt with a collar, buttons and hibiscus flowers, orange boardshorts with a
    drawstring, flip flops. He holds a teal board upright beside him, nose up, with one hand on
    its edge. Each part has one shade darker on its lower side, from a light source at the top left."""
    W, H = 600, 900
    cx = 360
    a = Art(W, H, SURFER_SS)

    # Soft shadow on the sand, and a darker contact shadow under each flip flop.
    a.blurred(ellipse(cx - 175, 834, cx + 175, 870), (90, 56, 26, 140), 6)
    for fx in (cx - 55, cx + 55):
        a.blurred(ellipse(fx - 50, 832, fx + 50, 852), (60, 36, 18, 160), 3)

    # Long hair: the back mass with strands over the top, then the two locks with strands.
    hair_back = ellipse(cx - 142, 78, cx + 142, 352)
    a.part(hair_back, HAIR)
    for i in range(7):
        r = 0.60 + 0.055 * i
        arc = [(cx + 142 * r * math.cos(th), 215 + 137 * r * math.sin(th))
               for th in np.linspace(math.pi * 1.04, math.pi * 1.96, 30)]
        a.plain_in(stroke(arc, 3.2), hair_back, HAIR_SHADE)
    for r, width in ((0.93, 6.0), (0.80, 4.0)):
        arc = [(cx + 142 * r * math.cos(th), 215 + 137 * r * math.sin(th))
               for th in np.linspace(math.pi * 1.10, math.pi * 1.70, 30)]
        a.plain_in(stroke(arc, width), hair_back, HAIR_LIGHT)
    for s in (-1, 1):
        lock_pts = [(cx + s * 112, 200), (cx + s * 150, 300), (cx + s * 158, 430), (cx + s * 146, 500),
                    (cx + s * 126, 470), (cx + s * 116, 520), (cx + s * 100, 462), (cx + s * 94, 380),
                    (cx + s * 86, 280), (cx + s * 92, 220)]
        lock = poly(lock_pts)
        a.part(lock, HAIR)
        a.crescent(lock, HAIR_SHADE, 10)
        for i in range(4):
            x_top = cx + s * (104 + i * 11)
            a.plain_in(stroke([(x_top, 210), (x_top + s * 10, 290), (x_top + s * 2, 380), (x_top + s * 14, 468)], 3),
                       lock, HAIR_SHADE)
        for i in range(3):
            x_top = cx + s * (108 + i * 12)
            a.plain_in(stroke([(x_top - s * 4, 226), (x_top + s * 6, 300), (x_top - s * 2, 384), (x_top + s * 8, 460)], 4.5),
                       lock, HAIR_LIGHT)

    # The surfboard, standing on the sand to his left: fin with a highlight, a shaded rail,
    # a lighter strip, a white stripe and an orange pinstripe.
    bx, top, length, hw = 165, 110, 752, 74
    a.part(poly([(bx - 0.20 * hw, 800), (bx + 0.20 * hw, 800), (bx + 0.07 * hw, 884), (bx - 0.07 * hw, 884)]), FIN)
    a.plain(poly([(bx - 0.10 * hw, 812), (bx - 0.03 * hw, 812), (bx - 0.02 * hw, 866), (bx - 0.05 * hw, 874)]), FIN_LIGHT)
    inner = board_outline(bx, top, length, hw - 12)
    a.part(poly(board_outline(bx, top, length, hw)), TEAL, width=7)
    a.plain(poly(board_outline(bx, top, length, hw - 2)), BOARD_RAIL)
    a.plain(poly(inner), TEAL)
    clip = poly(inner)
    a.plain_in(poly(board_band(bx, top, length, hw, at=0.62, half=0.42)), clip, BOARD_SHADE)
    a.plain_in(poly(board_band(bx, top, length, hw, at=-0.52, half=0.07)), clip, BOARD_HIGHLIGHT)
    a.plain_in(poly(board_band(bx, top, length, hw, at=-0.22, half=0.025)), clip, (206, 250, 248))
    a.plain(poly(board_stripe(bx, top, length, hw)), WHITE)
    a.plain(poly(board_band(bx, top, length, hw, at=0.30, half=0.018)), ORANGE_LIGHT)

    # Legs with a light shin and a shaded side.
    for lx in (cx - 50, cx + 50):
        leg = [(lx, 600), (lx - 2 if lx < cx else lx + 2, 780)]
        a.part(stroke(leg, 72), SKIN)
        a.plain(stroke([(lx + 20, 630), (lx + 16 if lx < cx else lx + 20, 760)], 10), SKIN_SHADE)
        a.plain(stroke([(lx - 18, 640), (lx - 20 if lx < cx else lx - 16, 700)], 6), SKIN_LIGHT)

    # Flip flops: a sole, a shaded edge, a thong post and two side straps.
    for fx in (cx - 55, cx + 55):
        sole = ellipse(fx - 46, 806, fx + 46, 842)
        a.part(sole, FLIP)
        a.crescent(sole, FLIP_SHADE, 8)
        a.part(stroke([(fx - 26, 838), (fx - 5, 818)], 8), STRAP, width=2.5)
        a.part(stroke([(fx + 26, 838), (fx + 5, 818)], 8), STRAP, width=2.5)
        a.part(stroke([(fx, 826), (fx, 800)], 9), STRAP, width=2.5)

    # Boardshorts: shaded right side, a waistband, a drawstring, pocket lines and a hem.
    shorts = [(cx - 84, 512), (cx + 84, 512), (cx + 98, 654), (cx + 16, 654), (cx, 604),
              (cx - 16, 654), (cx - 98, 654)]
    a.part(poly(shorts), ORANGE)
    a.plain(poly([(cx + 28, 520), (cx + 84, 512), (cx + 98, 654), (cx + 16, 654), (cx + 22, 600)]), ORANGE_SHADE)
    a.plain(poly([(cx - 84, 512), (cx + 84, 512), (cx + 83, 528), (cx - 83, 528)]), ORANGE_LIGHT)
    a.plain(stroke([(cx - 84, 528), (cx + 84, 528)], 3), ORANGE_SHADE)
    for s in (-1, 1):
        a.part(stroke([(cx + s * 8, 528), (cx + s * 12, 584)], 4.5), CORD, width=2)
        a.part(ellipse(cx + s * 12 - 4, 580, cx + s * 12 + 4, 590), CORD, width=2)
        a.plain(stroke([(cx + s * 70, 552), (cx + s * 78, 604)], 4), ORANGE_SHADE)
        a.plain(stroke([(cx + s * 26, 642), (cx + s * 90, 640)], 4), ORANGE_SHADE)

    # Neck, forearms and hands. The left hand grips the board's edge.
    a.part(poly([(cx - 26, 290), (cx + 26, 290), (cx + 26, 350), (cx - 26, 350)]), SKIN)
    a.part(stroke([(cx - 98, 420), (cx - 110, 478)], 42), SKIN)
    a.part(ellipse(cx - 135, 459, cx - 85, 509), SKIN)
    a.plain(stroke([(cx - 122, 492), (cx - 100, 488)], 2.6), SKIN_SHADE)
    a.plain(stroke([(cx - 118, 502), (cx - 98, 499)], 2.6), SKIN_SHADE)
    a.part(stroke([(cx + 98, 420), (cx + 124, 500)], 42), SKIN)
    a.part(ellipse(cx + 99, 499, cx + 149, 549), SKIN)

    # Shirt: shaded right, a light left side, a hem shade, an open collar with flaps and a button line.
    shirt = [(cx - 76, 344), (cx + 76, 344), (cx + 92, 428), (cx + 80, 548), (cx - 80, 548), (cx - 92, 428)]
    a.part(poly(shirt), RED)
    a.plain(poly([(cx + 34, 352), (cx + 76, 344), (cx + 92, 428), (cx + 80, 548), (cx + 28, 548)]), RED_SHADE)
    a.plain(poly([(cx - 70, 352), (cx - 46, 348), (cx - 48, 420), (cx - 72, 436)]), RED_LIGHT)
    a.plain(poly([(cx - 80, 530), (cx + 80, 530), (cx + 80, 548), (cx - 80, 548)]), RED_SHADE)
    a.part(poly([(cx - 30, 338), (cx + 30, 338), (cx, 410)]), SKIN)
    a.part(poly([(cx - 36, 334), (cx - 8, 340), (cx - 12, 380), (cx - 30, 366)]), COLLAR, width=4)
    a.part(poly([(cx + 36, 334), (cx + 8, 340), (cx + 12, 380), (cx + 30, 366)]), COLLAR, width=4)
    a.plain(stroke([(cx - 30, 350), (cx - 14, 374)], 2), RED_SHADE)
    a.plain(stroke([(cx + 30, 350), (cx + 14, 374)], 2), RED_SHADE)
    for by in (440, 478, 516):
        a.part(ellipse(cx - 6, by - 6, cx + 6, by + 6), BUTTON, width=2.5)
        a.plain(ellipse(cx - 3, by - 4, cx + 0, by - 1), (226, 210, 180))

    # Hibiscus flowers with leaves underneath: five petals, a shaded inner ring and stamens.
    flowers = [(cx - 52, 414), (cx + 50, 436), (cx - 42, 494), (cx + 42, 512)]
    for fx, fy in flowers:
        for ang in (-150, -20, 120):
            a.part(poly(frond_points((fx, fy), ang, 40, 16)), LEAF_BUSH, width=2.5)
    for fx, fy in flowers:
        for k in range(5):
            ang = math.radians(-90 + 72 * k)
            px, py = fx + 17 * math.cos(ang), fy + 17 * math.sin(ang)
            a.part(ellipse(px - 14, py - 14, px + 14, py + 14), YELLOW, width=2.6)
            ix, iy = px - 6 * math.cos(ang), py - 6 * math.sin(ang)
            a.plain(ellipse(ix - 6, iy - 6, ix + 6, iy + 6), YELLOW_SHADE)
        a.plain(stroke([(fx, fy), (fx + 12, fy - 10)], 2.5), RED_SHADE)
        a.part(ellipse(fx - 8, fy - 8, fx + 8, fy + 8), HIBISCUS_CENTRE, width=2.2)
        for dx, dy in ((5, -4), (-4, 4), (1, -6)):
            a.plain(ellipse(fx + dx - 1.6, fy + dy - 1.6, fx + dx + 1.6, fy + dy + 1.6), RED_SHADE)

    # Short sleeves with a shaded underside and a light top.
    for s in (-1, 1):
        sleeve = stroke([(cx + s * 64, 366), (cx + s * 98, 420)], 58)
        a.part(sleeve, RED)
        a.crescent(sleeve, RED_SHADE, 8)
        a.plain_in(stroke([(cx + s * 74, 374), (cx + s * 96, 412)], 6), sleeve, RED_LIGHT)

    # Head with a shaded chin, fringe with strands and a shaded underside, bandana with knot folds.
    head = ellipse(cx - 105, 110, cx + 105, 320)
    a.part(head, SKIN)
    a.crescent(head, SKIN_SHADE, 12)
    fringe = [(-102, 215), (-98, 150), (-60, 118), (0, 108), (60, 118), (98, 150), (102, 200),
              (84, 176), (60, 196), (35, 168), (0, 188), (-30, 162), (-60, 194), (-84, 170)]
    fringe_poly = poly([(cx + dx, dy) for dx, dy in fringe])
    a.part(fringe_poly, HAIR)
    a.crescent(fringe_poly, HAIR_SHADE, 6)
    for x0 in (-70, -36, -4, 30, 62):
        a.plain_in(stroke([(cx + x0, 116), (cx + x0 + 6, 146), (cx + x0 - 2, 176)], 2.6), fringe_poly, HAIR_SHADE)
    a.plain(stroke([(cx - 84, 146), (cx - 30, 124)], 8), HAIR_LIGHT)
    a.plain(stroke([(cx + 36, 126), (cx + 84, 146)], 8), HAIR_LIGHT)
    a.plain(stroke([(cx - 50, 116), (cx - 10, 110)], 6), HAIR_LIGHT)
    for s in (-1, 1):
        a.plain(stroke([(cx + s * 132, 250), (cx + s * 144, 330)], 7), HAIR_LIGHT)
    band = poly([(cx - 106, 165), (cx, 150), (cx + 106, 165), (cx + 106, 198), (cx, 184), (cx - 106, 198)])
    a.part(band, RED)
    a.crescent(band, RED_SHADE, 5)
    a.plain(stroke([(cx - 60, 158), (cx - 52, 182)], 2.4), RED_SHADE)
    a.plain(stroke([(cx + 64, 160), (cx + 72, 182)], 2.4), RED_SHADE)
    for dx, dy in ((-52, 174), (0, 167), (52, 174)):
        a.plain(ellipse(cx + dx - 5, dy - 5, cx + dx + 5, dy + 5), WHITE)
    tail1 = poly([(cx + 100, 166), (cx + 150, 144), (cx + 164, 160), (cx + 178, 152), (cx + 170, 178),
                  (cx + 140, 176), (cx + 108, 192)])
    tail2 = poly([(cx + 100, 186), (cx + 150, 190), (cx + 142, 214), (cx + 156, 236), (cx + 128, 226), (cx + 104, 206)])
    a.part(tail1, RED)
    a.crescent(tail1, RED_SHADE, 4)
    a.plain(stroke([(cx + 120, 160), (cx + 136, 172)], 2.6), RED_SHADE)
    a.part(tail2, RED)
    a.crescent(tail2, RED_SHADE, 4)
    a.plain(stroke([(cx + 118, 200), (cx + 130, 220)], 2.6), RED_SHADE)

    # Face: tapered brows, lashes, shine in the eyes, a nose shadow, a smile with dimples, blush.
    for s in (-1, 1):
        ex = cx + s * 42
        a.plain(poly([(cx + s * 64, 222), (cx + s * 30, 208), (cx + s * 24, 213), (cx + s * 60, 228)]), INK)
        a.plain(ellipse(ex - 13, 236, ex + 13, 274), INK)
        a.plain(ellipse(ex - 7, 242, ex - 1, 252), WHITE)
        a.plain(ellipse(ex + 3, 262, ex + 7, 266), (255, 255, 255, 170))
        a.plain(stroke([(ex + s * 12, 244), (ex + s * 19, 237)], 2.8), INK)
        a.plain(stroke([(ex + s * 10, 238), (ex + s * 16, 229)], 2.6), INK)
        a.blurred(ellipse(cx + s * 74 - 16, 278, cx + s * 74 + 16, 294), (255, 110, 130, 170), 2.5)
        a.plain(stroke([(cx + s * 30, 286), (cx + s * 38, 300)], 3), (150, 90, 80, 200))
    a.blurred(ellipse(cx - 9, 266, cx + 9, 280), (180, 110, 90, 120), 2.5)
    a.plain(stroke([(cx - 5, 266), (cx - 1, 274), (cx + 5, 270)], 2.6), (43, 27, 46, 190))
    a.plain(chord(cx - 26, 278, cx + 26, 312, 0, 180), INK)
    a.plain(ellipse(cx - 11, 302, cx + 11, 312), (236, 96, 120))

    return a.finish(1200, 1800)


# ---------------------------------------------------------------- the daytime beach

def make_scene():
    """A blue sky with clouds and a sun, a lavender island on the horizon, a turquoise-to-teal
    sea with layered wave lines, sparkles and curling foam, golden sand with grain, footprints
    and ripples, and palms on both sides with soft shadows. No surfer, so the launcher can put one on top."""
    W, H = 1600, 900
    horizon, shore = 500, 690
    rng = random.Random(21)
    grain = np.random.default_rng(9)
    yy = np.mgrid[0:H, 0:W][0].astype(np.float32)
    xs = np.arange(W, dtype=np.float32)
    shore_y = (shore + 16 * np.sin(xs / W * 2 * math.pi * 1.6 + 0.4)
               + 6 * np.sin(xs / W * 2 * math.pi * 5.3))
    shore_map = shore_y[None, :]

    # Sky: deep blue at the top, pale at the horizon, with a soft glow round the sun.
    sky = gradient(np.clip(yy / horizon, 0, 1), [
        (0.00, (30, 96, 196)), (0.45, (72, 152, 226)), (0.80, (150, 206, 244)), (1.00, (214, 240, 255))])
    sun_x, sun_y = 1080, 150
    d = np.hypot(xs[None, :] - sun_x, yy - sun_y)
    for radius, strength in ((330, 0.28), (170, 0.35), (92, 0.45)):
        g = np.clip(1 - d / radius, 0, 1) ** 2 * strength
        sky = sky * (1 - g[..., None]) + np.array((255, 246, 206), np.float32) * g[..., None]
    # Sea: deeper teal far out, turquoise at the shore, with fine ripple grain.
    sea = gradient(np.clip((yy - horizon) / (shore - horizon), 0, 1), [
        (0.00, (64, 146, 176)), (0.35, (26, 158, 184)), (0.75, (34, 196, 206)), (1.00, (104, 228, 218))])
    sea = sea + grain.normal(0.0, 2.0, (H, W)).astype(np.float32)[..., None]
    # Sand: a pale wet band at the water, then warm golden sand with a coarse grain.
    sand = gradient(np.clip((yy - shore_map) / 110, 0, 1), [
        (0.00, (252, 242, 212)), (0.25, (246, 218, 164)), (0.60, (238, 196, 122)), (1.00, (226, 176, 100))])
    sand = sand + grain.normal(0.0, 5.0, (H, W)).astype(np.float32)[..., None]
    img = np.where((yy < horizon)[..., None], sky,
                   np.where((yy >= shore_map)[..., None], sand, sea))
    base = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).convert("RGBA")
    a = Art(W, H, SCENE_SS, base=base.resize((W * SCENE_SS, H * SCENE_SS), BILINEAR))

    # Distant island on the horizon, soft lavender-blue with a lighter crest.
    island = [(560, 500), (596, 488), (640, 478), (690, 470), (742, 466), (790, 470), (836, 480),
              (872, 490), (900, 500)]
    a.part(poly(island), ISLAND, outline=None)
    a.plain(stroke(island[1:-1], 4), ISLAND_LIGHT)

    # Clouds: white puffs with a lighter top and a shaded underside.
    def cloud(x, y, s):
        puffs = [(-60, 8, 38), (-18, -14, 52), (28, -6, 46), (64, 10, 34)]
        shapes = [ellipse(x + dx * s - r * s, y + dy * s - r * s, x + dx * s + r * s, y + dy * s + r * s)
                  for dx, dy, r in puffs]
        shapes.append(ellipse(x - 100 * s, y + 6 * s, x + 100 * s, y + 36 * s))
        shape = union(*shapes)
        a.part(shape, WHITE, outline=CLOUD_INK, width=5)
        a.crescent(shape, CLOUD_SHADE, 12 * s)

    cloud(330, 160, 1.0)
    cloud(700, 250, 0.8)
    cloud(1300, 330, 0.9)
    cloud(140, 340, 0.7)

    # Sun: rays, a disc with a shine, and a cartoon outline.
    for i in range(12):
        ang = 2 * math.pi * i / 12
        a.plain(stroke([(sun_x + 78 * math.cos(ang), sun_y + 78 * math.sin(ang)),
                        (sun_x + 104 * math.cos(ang), sun_y + 104 * math.sin(ang))], 12), (255, 226, 90))
    a.part(ellipse(sun_x - 62, sun_y - 62, sun_x + 62, sun_y + 62), (255, 214, 64),
           outline=(196, 120, 30), width=5)
    a.plain(ellipse(sun_x - 46, sun_y - 50, sun_x - 10, sun_y - 16), (255, 246, 180, 200))

    # A few gulls.
    for gx, gy in ((640, 120), (700, 90), (760, 130)):
        a.plain(stroke([(gx - 14, gy - 6), (gx - 5, gy - 14), (gx, gy - 6), (gx + 5, gy - 14), (gx + 14, gy - 6)], 5),
                SCENE_INK)

    # Layered wave lines: faint and small far out, bolder and with a double crest nearer the shore.
    for lo, hi, count, alpha, width in ((0.0, 0.35, 28, 120, 2.2), (0.35, 0.7, 26, 175, 3.0), (0.7, 1.0, 20, 225, 3.8)):
        for _ in range(count):
            depth = rng.uniform(lo, hi)
            y0 = horizon + 14 + depth * (shore - horizon - 70)
            x0 = rng.uniform(0, W - 120)
            length = 44 + 110 * depth
            amp = 3 + 8 * depth
            pts = [(x0 + length * t, y0 - amp * math.sin(math.pi * t) - 0.35 * amp * math.sin(2 * math.pi * t))
                   for t in np.linspace(0.0, 1.0, 24)]
            a.plain(stroke(pts, width), (236, 252, 255, alpha))
    # Sparkles on the water.
    for _ in range(60):
        x = rng.uniform(40, W - 40)
        y = rng.uniform(horizon + 20, shore - 40)
        a.plain(star(x, y, rng.uniform(5, 10)), (255, 255, 255, 235))

    # Foam: a white lip along the waterline, bubbles on it, and a lighter spill up the sand.
    a.plain(stroke([(x, float(shore_y[x]) - 16) for x in range(0, W, 6)], 4), (214, 246, 246, 200))
    a.plain(stroke([(x, float(shore_y[x]) - 6) for x in range(0, W, 4)], 10), (255, 255, 250, 210))
    for x in range(0, W, 12):
        for _ in range(2):
            fx = x + rng.uniform(-6, 6)
            fy = float(shore_y[x]) + rng.uniform(-12, 6)
            r = rng.uniform(3.5, 9)
            a.plain(ellipse(fx - r, fy - r * 0.6, fx + r, fy + r * 0.6), (255, 255, 250, 235))
    for x in range(0, W, 26):
        fx = x + rng.uniform(-8, 8)
        fy = float(shore_y[x]) + rng.uniform(6, 18)
        a.plain(ellipse(fx - 9, fy - 3, fx + 9, fy + 3), (255, 255, 250, 150))

    # Sand: ripples, footprints and speckles.
    for _ in range(18):
        x0 = rng.uniform(0, W - 120)
        y0 = rng.uniform(shore + 40, H - 30)
        a.plain(stroke([(x0 + 120 * t, y0 + 5 * math.sin(math.pi * t)) for t in np.linspace(0, 1, 16)], 3),
                (214, 170, 110, 170))
    for _ in range(6):
        fx, fy = rng.uniform(160, W - 160), rng.uniform(shore + 90, H - 80)
        for step in range(4):
            sx = fx + (-14 if step % 2 == 0 else 14)
            sy = fy + step * 34
            a.plain(ellipse(sx - 9, sy - 16, sx + 9, sy + 16), (196, 146, 86, 110))
    for _ in range(900):
        x, y = rng.uniform(0, W), rng.uniform(shore + 30, H)
        r = rng.uniform(0.9, 2.0)
        a.plain(ellipse(x - r, y - r, x + r, y + r), (170, 118, 60, 90))

    # Palms: two smaller ones behind, two big ones in front, one or two on each side.
    palm_bases = [(330, 760, 1.0), (1260, 800, 0.8), (110, 935, 1.3), (1520, 940, 1.3)]
    for bx, by, s in palm_bases:
        a.blurred(ellipse(bx + 30 * s - 120 * s, by - 14 * s - 26 * s, bx + 30 * s + 120 * s, by - 14 * s + 26 * s),
                  (120, 76, 30, 120), 9 * s)
    back = [(-178, 170), (-146, 190), (-112, 180), (-78, 170), (-44, 190), (-12, 180), (20, 150)]
    front = [(-178, 235), (-146, 255), (-112, 245), (-78, 236), (-44, 255), (-12, 245), (20, 200)]
    palm(a, (330, 760), (300, 610), (300, 470), back, trunk=(40, 22), leaf_w=42,
         leaves=(LEAF_BACK, LEAF_BACK_DARK), light=LEAF_LIGHT)
    palm(a, (1260, 800), (1290, 640), (1330, 480), [(180 - ang, ln * 0.7) for ang, ln in back],
         trunk=(40, 22), leaf_w=42, leaves=(LEAF_BACK, LEAF_BACK_DARK), light=LEAF_LIGHT)
    palm(a, (110, 935), (150, 640), (250, 350), front, trunk=(64, 34), leaf_w=64,
         leaves=(LEAF, LEAF_DARK))
    palm(a, (1520, 940), (1540, 640), (1470, 330), [(180 - ang, ln) for ang, ln in front],
         trunk=(64, 34), leaf_w=64, leaves=(LEAF, LEAF_DARK))

    return a.finish(2400, 1350)


# ---------------------------------------------------------------- title, icon

LOGO_W, LOGO_H = 1200, 360
LOGO_SS = 2          # the title is drawn at 2x (2400x720), then shrunk to 1200x360
ICON_SIZE = 512
ICO_SIZES = [(16, 16), (32, 32), (48, 48), (256, 256)]
NAVY_DEEP = (20, 22, 58)


def _solid(mask, rgb):
    """A layer of one colour, with the mask as its transparency."""
    img = Image.new("RGBA", mask.size, tuple(rgb) + (255,))
    img.putalpha(mask)
    return img


def _vertical(mask, stops, y_from, y_to):
    """A layer whose colour runs down the picture from y_from to y_to, with the mask as its transparency."""
    h, w = mask.height, mask.width
    t = np.clip((np.arange(h, dtype=np.float32) - y_from) / float(y_to - y_from), 0.0, 1.0)[:, None]
    arr = np.broadcast_to(gradient(t, stops), (h, w, 3))
    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert("RGBA")
    img.putalpha(mask)
    return img


def _wave_top(xs, offset=0.0):
    """Height of the wave band's top edge at each x, in the 2x title picture."""
    return 500 + 16 * np.sin(xs * 2 * math.pi / 760) - offset


def _wave_points(offset):
    """Outline of the wave band, grown outward by offset px."""
    xs = np.arange(-24, LOGO_W * LOGO_SS + 25, 8, dtype=np.float32)
    top = _wave_top(xs, offset)
    bottom = top + 96 + 10 * np.sin(xs * 2 * math.pi / 560 + 1.2) + 2 * offset
    return list(zip(xs.tolist(), top.tolist())) + list(zip(xs[::-1].tolist(), bottom[::-1].tolist()))


def make_logo():
    """The SURFSIDE title, 1200x360, transparent. A chunky outlined word with a retro sun rising
    behind it, a teal wave in front of the sun's lower edge, and a small surfboard at the top left."""
    W, H = LOGO_W * LOGO_SS, LOGO_H * LOGO_SS
    text = "SURFSIDE"
    probe = ImageFont.truetype(FONT_PATH, 100)
    font = ImageFont.truetype(FONT_PATH, int(round(100 * 1860 / probe.getlength(text))))
    stroke_w = max(10, font.size // 12)
    left, top, right, bottom = font.getbbox(text, stroke_width=stroke_w)
    x0 = (W - (right - left)) // 2 - left
    y0 = 236 - top
    glyph_top, glyph_bottom = y0 + top, y0 + bottom
    above_sea = Image.new("L", (W, H), 0)
    ImageDraw.Draw(above_sea).rectangle((0, 0, W, 520), fill=255)

    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # The sun: a soft glow, a navy rim, a gradient disc with retro stripes, cut off at the sea.
    cx, cy, r = W / 2, 440, 300
    sun = Image.new("L", (W, H), 0)
    sun_draw = ImageDraw.Draw(sun)
    sun_draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    for y, h in ((404, 8), (434, 12), (458, 16)):
        sun_draw.rectangle((0, y, W, y + h), fill=0)
    sun = ImageChops.multiply(sun, above_sea)
    rim = Image.new("L", (W, H), 0)
    ImageDraw.Draw(rim).ellipse((cx - r - 10, cy - r - 10, cx + r + 10, cy + r + 10), fill=255)
    glow = sun.filter(ImageFilter.GaussianBlur(30)).point(lambda v: int(v * 0.6))
    canvas = Image.alpha_composite(canvas, _solid(glow, (255, 214, 120)))
    canvas = Image.alpha_composite(canvas, _solid(ImageChops.multiply(rim, above_sea), NAVY))
    canvas = Image.alpha_composite(canvas, _vertical(
        sun, [(0.0, (255, 244, 170)), (0.55, (255, 206, 70)), (1.0, (255, 150, 50))], cy - r, cy + r))

    # The wave: a navy edge, a teal band and a white foam line along its top.
    band = Image.new("L", (W, H), 0)
    ImageDraw.Draw(band).polygon(_wave_points(0), fill=255)
    band_edge = Image.new("L", (W, H), 0)
    ImageDraw.Draw(band_edge).polygon(_wave_points(10), fill=255)
    canvas = Image.alpha_composite(canvas, _solid(band_edge, NAVY))
    canvas = Image.alpha_composite(canvas, _vertical(
        band, [(0.0, (150, 244, 242)), (0.25, (52, 208, 216)), (1.0, (16, 128, 142))], 500, 600))
    foam = Image.new("L", (W, H), 0)
    xs = np.arange(-24, W + 25, 8, dtype=np.float32)
    foam_line = [(float(x), float(_wave_top(x) + 12)) for x in xs]
    ImageDraw.Draw(foam).line(foam_line, fill=255, width=12, joint="curve")
    canvas = Image.alpha_composite(canvas, _solid(ImageChops.multiply(foam, band), WHITE))

    # The word: a navy extrusion and outline, a teal-to-sunset fill, and a gloss on the top half.
    text_mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(text_mask).text((x0, y0), text, font=font, fill=255)
    edge_mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(edge_mask).text((x0, y0), text, font=font, fill=255,
                                   stroke_width=stroke_w, stroke_fill=255)
    for dy in range(14, 0, -1):
        layer = Image.new("L", (W, H), 0)
        layer.paste(edge_mask, (0, dy))
        canvas = Image.alpha_composite(canvas, _solid(layer, NAVY_DEEP))
    canvas = Image.alpha_composite(canvas, _solid(edge_mask, NAVY))

    split = x0 + font.getlength("SURF")
    tt = np.clip((np.arange(H, dtype=np.float32) - glyph_top) / float(glyph_bottom - glyph_top), 0.0, 1.0)[:, None]
    teal = gradient(tt, [(0.0, (206, 250, 248)), (0.5, (64, 216, 224)), (1.0, (22, 150, 170))])
    sunset = gradient(tt, [(0.0, (255, 242, 170)), (0.45, (255, 168, 58)), (1.0, (232, 62, 40))])
    colour = np.where((np.arange(W) < split)[None, :, None], teal, sunset)
    fill = Image.fromarray(np.clip(colour, 0, 255).astype(np.uint8)).convert("RGBA")
    fill.putalpha(text_mask)
    canvas = Image.alpha_composite(canvas, fill)
    gloss = np.clip(1 - (np.arange(H, dtype=np.float32) - glyph_top) / (0.5 * (glyph_bottom - glyph_top)), 0, 1)[:, None]
    gloss_alpha = (np.asarray(text_mask, dtype=np.float32) * gloss * 0.6).astype(np.uint8)
    canvas = Image.alpha_composite(canvas, _solid(Image.fromarray(gloss_alpha), WHITE))

    # The small surfboard ornament, tucked at the top left above the S.
    canvas.alpha_composite(board_image(250, angle=-24, width=1.3), (92, 6))
    return canvas.resize((LOGO_W, LOGO_H), LANCZOS)


def board_image(size, angle=0.0, width=1.0):
    """A teal surfboard with a navy fin, for the window icon and the logo."""
    big = size * 4
    canvas = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    cx, top, length, hw = big / 2, big * 0.05, big * 0.82, big * 0.16 * width
    ImageDraw.Draw(canvas).polygon([(cx - 0.12 * hw, top + length * 0.86), (cx + 0.12 * hw, top + length * 0.86),
                                    (cx + 0.05 * hw, top + length * 1.06), (cx - 0.05 * hw, top + length * 1.06)],
                                   fill=FIN + (255,))
    ImageDraw.Draw(canvas).polygon(board_outline(cx, top, length, hw + big * 0.018), fill=(14, 112, 124, 255))
    body = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    bd.polygon(board_outline(cx, top, length, hw), fill=TEAL + (255,))
    bd.polygon(board_stripe(cx, top, length, hw), fill=(250, 252, 250, 245))
    arr = np.asarray(body, dtype=np.float32)
    t = np.linspace(0, 1, big, dtype=np.float32)[:, None, None]
    arr[..., :3] = np.clip(arr[..., :3] * (1.12 - 0.3 * t), 0, 255)
    canvas = Image.alpha_composite(canvas, Image.fromarray(arr.astype(np.uint8)))
    if angle:
        canvas = canvas.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
    side = max(canvas.size)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(canvas, ((side - canvas.width) // 2, (side - canvas.height) // 2))
    return square.resize((size, size), LANCZOS)


def _tapered(pts, n, extra):
    """Outline of a curl that is thick at its start and thin at its end, grown outward by extra px."""
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        t = i / (len(pts) - 1)
        half = n * (0.050 - 0.036 * t) + extra
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    return left + right[::-1]


def make_icon():
    """App icon, 512x512: a rounded sunset badge with a sun over a teal sea, a wave curl and a surfboard."""
    n = 1024
    yy = np.mgrid[0:n, 0:n].astype(np.float32)[0] / n
    base = gradient(yy, [
        (0.0, (255, 196, 120)),
        (0.38, (244, 116, 86)),
        (0.72, (150, 50, 110)),
        (1.0, (40, 24, 74)),
    ])
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8)).convert("RGBA")
    sun = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ImageDraw.Draw(sun).ellipse((n * 0.22, n * 0.18, n * 0.78, n * 0.74), fill=(255, 226, 140, 255))
    img = Image.alpha_composite(img, sun)

    horizon = int(n * 0.60)
    sea_mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(sea_mask).rectangle((0, horizon, n, n), fill=255)
    img = Image.alpha_composite(img, _vertical(sea_mask, [(0.0, (64, 216, 224)), (1.0, (22, 150, 170))], horizon, n))

    # A wave curl on the sea: a white lip that rolls over and down, with a navy edge.
    curl = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ccx, ccy = n * 0.68, n * 0.66
    pts = []
    for i in range(80):
        t = i / 79
        a = math.pi * 1.05 - t * math.pi * 1.6
        rad = n * (0.22 - 0.12 * t)
        pts.append((ccx + rad * math.cos(a), ccy - rad * math.sin(a) * 0.9))
    cd = ImageDraw.Draw(curl)
    cd.polygon(_tapered(pts, n, n * 0.014), fill=NAVY + (255,))
    cd.polygon(_tapered(pts, n, 0), fill=(250, 252, 250, 255))
    img = Image.alpha_composite(img, curl)

    rim = Image.new("L", (n, n), 0)
    ImageDraw.Draw(rim).rounded_rectangle((0, 0, n - 1, n - 1), radius=int(n * 0.22), fill=255)
    img.putalpha(rim)
    img.alpha_composite(board_image(int(n * 0.70), angle=-10, width=1.3), (int(n * 0.12), int(n * 0.10)))

    frame = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, n - 1, n - 1), radius=int(n * 0.22),
                                            outline=NAVY + (255,), width=int(n * 0.03))
    img = Image.alpha_composite(img, frame)
    return img.resize((ICON_SIZE, ICON_SIZE), LANCZOS)


def write_ico(icon, path):
    """A Windows icon with the small and large sizes the desktop uses."""
    icon.save(path, format="ICO", sizes=ICO_SIZES)


def main():
    os.makedirs(HERE, exist_ok=True)
    outputs = {
        "surfer.png": make_surfer(),
        "scene_bg.png": make_scene(),
        "logo.png": make_logo(),
        "icon.png": make_icon(),
    }
    for name, image in outputs.items():
        image.save(os.path.join(HERE, name), optimize=True)
    write_ico(outputs["icon.png"], os.path.join(HERE, "icon.ico"))
    shared = ("surfer.png", "scene_bg.png", "logo.png", "icon.png", "icon.ico")
    os.makedirs(GAME_ART, exist_ok=True)
    for name in shared:
        shutil.copy2(os.path.join(HERE, name), os.path.join(GAME_ART, name))
    print("wrote", ", ".join(shared), "to", HERE)
    print("copied", ", ".join(shared), "to", GAME_ART)


if __name__ == "__main__":
    main()
