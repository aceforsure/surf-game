#!/usr/bin/env python3
"""Draws art/textures/leaves_albedo.png: a tile of overlapping jungle leaves. Alpha is how far out a leaf lies.

Usage: python3 tools/make_leaf_texture.py art/textures/leaves_albedo.png
"""
import sys
import numpy as np

N = 1024
rng = np.random.default_rng(12)
col = np.zeros((N, N, 3)) + np.array([0.035, 0.10, 0.045])
dep = np.zeros((N, N))
LAYERS = 1500
for k in range(LAYERS):
    t = k / LAYERS                                   # later leaves lie further out, and catch more light
    L = rng.uniform(46, 92) * (1.05 - 0.25 * t)
    wid = L * rng.uniform(0.17, 0.26)
    a = rng.uniform(0, 2 * np.pi)
    cx, cy = rng.uniform(0, N, 2)
    r = int(L) + 2
    gy, gx = np.mgrid[-r:r + 1, -r:r + 1]
    u = gx * np.cos(a) + gy * np.sin(a)
    v = -gx * np.sin(a) + gy * np.cos(a)
    s = np.clip(u / L * 0.5 + 0.5, 0, 1)
    half = wid * np.sin(np.pi * s ** 0.75) ** 0.85
    inside = (np.abs(v) < half) & (np.abs(u) < L)
    if not inside.any():
        continue
    hue = rng.uniform(0, 1)
    base = np.array([0.10, 0.36, 0.07]) * (1 - hue) + np.array([0.30, 0.56, 0.10]) * hue
    base = base * (0.42 + 0.75 * t) * rng.uniform(0.85, 1.15)
    side = np.where(v > 0, 1.12, 0.84)               # the fold down the middle
    edge = np.clip((half - np.abs(v)) / 3.0, 0, 1)
    vein = np.exp(-(v / 1.3) ** 2) * 0.35 + 0.10 * (np.sin((u + np.abs(v) * 0.9) / L * 42) > 0.75)
    shade = side * (0.72 + 0.28 * edge) * (0.80 + 0.35 * s)
    c = base[None, None] * shade[..., None] + vein[..., None] * np.array([0.16, 0.22, 0.05]) * (0.4 + 0.6 * t)
    iy = (gy + int(cy)) % N
    ix = (gx + int(cx)) % N
    # a soft shadow on what lies under the leaf
    sh = np.clip(1 - (np.abs(v) - half) / 7.0, 0, 1) * (np.abs(u) < L + 5) * ~inside
    col[iy, ix] *= (1 - 0.30 * sh)[..., None]
    col[iy[inside], ix[inside]] = c[inside]
    dep[iy[inside], ix[inside]] = 0.25 + 0.75 * t
from PIL import Image
out = np.dstack([np.clip(col, 0, 1) ** (1 / 1.6), dep])
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save(sys.argv[1])
print(out[..., :3].mean((0, 1)))
