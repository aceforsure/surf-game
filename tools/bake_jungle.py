#!/usr/bin/env python3
"""Step 2 of baking the jungle of Lost Canopy: shapes the valley along the course and scatters the plants.

The same job as bake_island.py, for the other map: a winding valley well below the ramps, a deep river gorge
across it under the first long jump, a lagoon under the last one, and hills that close the view.

Usage: python3 tools/bake_jungle.py /tmp/jungle_bake
"""
import json, sys
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates
from scipy.spatial import cKDTree

D = sys.argv[1]
course = json.load(open(f"{D}/course.json"))
R = course["ramps"]
MARGIN = 240
CLEAR = 8.0          # m from a ramp's lower edge down to the forest floor
PLUNGE = 8           # index of the ramp before the gorge
LAST = len(R) - 1


def fwd(h):
    h = np.radians(h)
    return np.array([-np.sin(h), -np.cos(h)])


def xz(p):
    return np.array([p[0], p[2]])


# ---- the line the valley follows: x, z, height of its floor -----------------------------------
pts, top, low = [], course["start_top"], np.inf
for z in np.arange(70, -7, -2.0):
    pts.append([0.0, z, top - 20 + max(0, z - 12) * 0.3])
low = top - 20
for i, r in enumerate(R):
    for f in r["frames"]:
        clear = np.interp(i, [0, 1, LAST - 3, LAST - 1, LAST], [9, CLEAR, CLEAR, 5.0, 2.8])
        low = min(low, f["low"][1] - clear)
        pts.append([f["ref"][0], f["ref"][2], max(low, 1.4)])
fin = np.array(course["finish"])
fdir = fwd(course["finish_heading"])
for s in np.arange(-6, 150, 2.0):
    pts.append([fin[0] + fdir[0] * s, fin[2] + fdir[1] * s, np.interp(s, [-6, 60, 150], [1.2, 1.4, 9.0])])
pts = np.array(pts)
seg = np.r_[0, np.cumsum(np.hypot(*np.diff(pts[:, :2], axis=0).T))]
S = np.arange(0, seg[-1], 1.0)
P = np.stack([np.interp(S, seg, pts[:, k]) for k in range(3)], 1)
for k in (0, 1):
    P[:, k] = gaussian_filter1d(P[:, k], 5, mode="nearest")
raw = P[:, 2].copy()
smooth = gaussian_filter1d(raw, 11, mode="nearest")
P[:, 2] = smooth - gaussian_filter1d(np.maximum(smooth - raw - 1.5, 0), 5, mode="nearest") * 1.6
S_FIN = S[np.argmin(np.hypot(P[:, 0] - fin[0], P[:, 1] - fin[2]))]
T = np.gradient(P[:, :2], axis=0)
T /= np.linalg.norm(T, axis=1, keepdims=True)
RIGHT = np.stack([-T[:, 1], T[:, 0]], 1)

x0, x1 = int(P[:, 0].min()) - MARGIN, int(P[:, 0].max()) + MARGIN
z0, z1 = int(P[:, 1].min()) - MARGIN, int(P[:, 1].max()) + MARGIN
W = (x1 - x0) // 64 * 64 + 65
H = (z1 - z0) // 64 * 64 + 65
X, Z = np.meshgrid(np.arange(W) + x0, np.arange(H) + z0)


def noise(scale, seed, octaves=4, gain=0.5):
    """Smooth fractal noise, about -1 to 1, with features `scale` metres wide."""
    r = np.random.default_rng(seed)
    out = np.zeros((H, W))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = scale / 2 ** o
        g = r.standard_normal((int(H / c) + 4, int(W / c) + 4))
        out += amp * map_coordinates(g, [(Z - z0) / c + 1, (X - x0) / c + 1], order=3, mode="nearest")
        tot += amp * amp
        amp *= gain
    return out / np.sqrt(tot)


def ease(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


tree = cKDTree(P[:, :2])
q = np.stack([X + noise(30, 1, 3) * 2.2, Z + noise(30, 2, 3) * 2.2], -1)
dist, idx = tree.query(q)
along = S[idx].astype(float)
side = np.sign(((np.stack([X, Z], -1) - P[idx, :2]) * RIGHT[idx]).sum(-1))
far = np.clip((dist - 26) / 30, 0, 1)


def settle(a, soft=26):
    return gaussian_filter(a, 1.5) * (1 - far) + gaussian_filter(a, soft) * far


base = settle(P[idx, 2].astype(float))
along = settle(along, 16)

# ---- cross-section: a rolling floor, then slopes that are cliffs in places and hills in others -------
open_end = ease((along - (S_FIN - 70)) / 70)
half = 19 + noise(44, 3, 2) * 3.5 + settle(side * np.sin(along / 37.0)) * 2.5 + open_end * 26
cliff = ease((noise(95, 21, 2) + 0.25) * 1.6)                        # 1 where the slope is a rock wall
wall_h = np.clip(34 + noise(80, 4, 3) * 9, 20, 58)
wall_w = np.maximum(46 - 36 * cliff + noise(30, 5, 2) * 3, 8)
t = np.clip((dist - half) / wall_w, 0, 1)
prof = np.clip(t + (noise(13, 6, 4) * 0.15 + noise(5, 16, 3) * 0.05) * np.sin(np.pi * t), 0, 1)
k = prof * 3.0
ledge = (np.floor(k) + ease((k % 1 - 0.30) / 0.70)) / 3.0
prof = (1 - 0.7 * cliff) * ease(prof) + 0.7 * cliff * ledge
h = base + prof * wall_h
h += prof * (noise(50, 7, 4) * 4.5 + np.clip((dist - 60) / 70, 0, 1) * noise(110, 8, 3) * 13)
floor = 1 - np.clip((dist - half + 3) / 9, 0, 1)
h += floor * (noise(10, 9, 3) * 0.28 + noise(28, 10, 2) * 0.9)
fall = np.clip((dist - 105) / 130, 0, 1)
h = h * (1 - fall ** 2) + (-9) * fall ** 2


def cut(i, depth, width, level, reach):
    """Carves a river bed right across the valley under the jump after ramp i. Returns its middle line."""
    a, b = R[i]["frames"][-1], R[i + 1]["frames"][0]
    mid = (xz(a["ref"]) + xz(b["ref"])) / 2
    d = fwd(a["heading"])
    across = np.array([-d[1], d[0]])
    u = (X - mid[0]) * across[0] + (Z - mid[1]) * across[1]
    v = (X - mid[0]) * d[0] + (Z - mid[1]) * d[1] + 9 * np.sin(u / 46.0) + noise(20, 30 + i, 3) * 2.5
    global h
    keep = ease((np.abs(v) - width) / 15.0)
    on = ease((reach - np.abs(u)) / 60)
    bed = level - 2.2 + ease((np.abs(u) - 150) / 90) * 0
    h = h * (1 - on * (1 - keep)) + np.minimum(bed, h) * on * (1 - keep)
    us = np.arange(-reach, reach + 1, 4.0)
    return [[mid[0] + across[0] * s - d[0] * 9 * np.sin(s / 46.0), level, mid[1] + across[1] * s - d[1] * 9 * np.sin(s / 46.0)] for s in us], mid, across, d


a, b = R[PLUNGE]["frames"][-1], R[PLUNGE + 1]["frames"][0]
GORGE = min(a["low"][1], b["low"][1]) - 40
river, g_mid, g_across, g_dir = cut(PLUNGE, 40, 15, GORGE, 250)
lagoon, l_mid, l_across, l_dir = cut(LAST - 1, 10, 24, 0.0, 200)

# ---- a stream winding along the floor, above and below the gorge -------------------------------------------
off = 7.5 * np.sin(S / 27.0) + 4.0 * np.sin(S / 12.0 + 1.3)
stream = P[:, :2] + RIGHT * off[:, None]
sg = S[np.argmin(np.hypot(*(P[:, :2] - g_mid).T))]
sl = S[np.argmin(np.hypot(*(P[:, :2] - l_mid).T))]
parts = [(S > 40) & (S < sg - 30), (S > sg + 42) & (S < sl - 24)]
s_on = parts[0] | parts[1]
sd, si = cKDTree(stream[s_on]).query(np.stack([X, Z], -1))
h -= np.exp(-(sd / 2.8) ** 2) * 1.2
np.maximum(h, -14, out=h)
h = gaussian_filter(h, 0.6)

# ---- how much sky each point sees (soft baked shading in corners and under cliffs) ------------
vis = np.zeros_like(h)
dirs = 16
for a in range(dirs):
    dx, dz = np.cos(a * 2 * np.pi / dirs), np.sin(a * 2 * np.pi / dirs)
    hor = np.zeros_like(h)
    for d in (1.5, 3, 6, 11, 20, 36):
        s = map_coordinates(h, [Z - z0 + dz * d, X - x0 + dx * d], order=1, mode="nearest")
        hor = np.maximum(hor, (s - h) / d)
    vis += 1 - hor / np.sqrt(1 + hor ** 2)
vis /= dirs
gz, gx = np.gradient(h)
slope = np.hypot(gx, gz)
gv = np.abs((X - g_mid[0]) * g_dir[0] + (Z - g_mid[1]) * g_dir[1])
# bare earth and river sand: along the stream, in the gorge and round the lagoon
sand = np.exp(-(np.maximum(sd - 2.2, 0) / 2.4) ** 2) * 0.95
sand = np.maximum(sand, np.clip((2.6 - h) / 1.2, 0, 1))
sand = np.maximum(sand, np.clip((GORGE + 3.5 - h) / 2, 0, 1) * (gv < 45))
trail = np.exp(-(np.maximum(dist - 2.5, 0) / 2.5) ** 2) * (0.35 + 0.35 * noise(16, 40, 2))
sand = np.clip(np.maximum(sand, trail), 0, 1) * np.clip(1.6 - slope * 0.9, 0, 1)
wet = np.clip(np.exp(-(np.maximum(sd - 1.8, 0) / 1.8) ** 2), 0, 1)
masks = np.stack([vis, sand, wet], -1)
h.astype("<f4").tofile(f"{D}/height.f32")
(np.clip(masks, 0, 1) * 255).astype(np.uint8).tofile(f"{D}/masks.u8")


def at(a, x, z):
    return map_coordinates(a, [np.atleast_1d(z) - z0, np.atleast_1d(x) - x0], order=1, mode="nearest")


stream_pts = []
for part in parts:
    line = stream[part]
    sy = np.minimum.accumulate(gaussian_filter1d(at(h, line[:, 0], line[:, 1]), 2)) + 0.45
    stream_pts.append(np.round(np.c_[line[:, 0], sy, line[:, 1]][::2], 3).tolist())

# ---- keep-out: nothing tall may stand in the rider's way ------------------------------------------------------
occ, line = [], []
for r in R:
    for f in r["frames"]:
        a, b = np.array(f["low"]), np.array(f["high"])
        for u in (-0.6, 0, 0.5, 1, 1.6):
            occ.append(xz(a + (b - a) * u))
        line.append(xz(f["ref"]))
occ = cKDTree(np.array(occ))
flight = cKDTree(P[(S > 0)][:, :2])


def scatter(n, accept, spacing, seed):
    r = np.random.default_rng(seed)
    out, cells = [], {}
    tries = 0
    while len(out) < n and tries < 60:
        tries += 1
        m = 6000
        x = r.uniform(x0 + 20, x0 + W - 20, m)
        z = r.uniform(z0 + 20, z0 + H - 20, m)
        keep = accept(x, z)
        for px, pz in zip(x[keep], z[keep]):
            c = (int(px // spacing), int(pz // spacing))
            if any((px - ax) ** 2 + (pz - az) ** 2 < spacing ** 2 for i in (-1, 0, 1) for j in (-1, 0, 1) for ax, az in cells.get((c[0] + i, c[1] + j), ())):
                continue
            cells.setdefault(c, []).append((px, pz))
            out.append((px, pz))
            if len(out) >= n:
                break
    a = np.array(out)
    y = at(h, a[:, 0], a[:, 1])
    return np.round(np.c_[a[:, 0], y, a[:, 1], r.uniform(0, 2 * np.pi, len(a)), r.uniform(0, 1, len(a))], 3).tolist()


def info(x, z):
    return at(h, x, z), at(slope, x, z), at(sand, x, z), tree.query(np.c_[x, z])[0], at(along, x, z), at(sd, x, z)


def gap(x, z):
    return occ.query(np.c_[x, z])[0]


def dry(y, x, z):
    v = np.abs((x - g_mid[0]) * g_dir[0] + (z - g_mid[1]) * g_dir[1])
    u = np.abs((x - g_mid[0]) * g_across[0] + (z - g_mid[1]) * g_across[1])
    return (y > 2.2) & ~((v < 34) & (u < 250) & (y < GORGE + 8))


def trees(lo, hi, away, steep):
    def ok(x, z):
        y, s, sa, d, al, w = info(x, z)
        return (d > lo) & (d < hi) & (gap(x, z) > away) & (s < steep) & dry(y, x, z) & (sa < 0.7) & (w > 4) & (np.hypot(x, z - 2) > 13) & ~((al > S_FIN - 12) & (d < 24))
    return ok


def low_plants(hi, away, steep, lo=0.0, max_sand=0.55):
    def ok(x, z):
        y, s, sa, d, al, w = info(x, z)
        return (d >= lo) & (d < hi) & (gap(x, z) > away) & (s < steep) & dry(y, x, z) & (sa < max_sand) & (w > 2.0) & ~((al > S_FIN - 8) & (d < 13))
    return ok


def cliffs(hi, lo, steepest, away):
    def ok(x, z):
        y, s, sa, d, al, w = info(x, z)
        return (d < hi) & (s > lo) & (s < steepest) & (gap(x, z) > away) & (y > 2.5) & (w > 2.5) & ~((al > S_FIN - 14) & (d < 24))
    return ok


def rocks(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (d < 60) & (s < 1.4) & (gap(x, z) > 2.5) & ~((al > S_FIN - 14) & (d < 18))


# ---- waterfalls: on the rock wall a rider looks at when leaving a ramp into a bend -------------------------------
falls = []
for i, r in enumerate(R):
    f = r["frames"][-1]
    p, dv = xz(f["ref"]), fwd(f["heading"])
    for turn in (0, 14, -14, 26, -26):
        c0 = fwd(f["heading"] + turn)
        hit = False
        for s in np.arange(12, 130, 0.5):
            c = p + c0 * s
            y, fl, st = at(h, *c)[0], at(base, *c)[0], at(slope, *c)[0]
            if y > fl + 10 and st > 1.0:
                tk, ti = tree.query(c)
                if tk < 15 or any(np.hypot(*(c - xz(q["at"]))) < 75 for q in falls) or abs((c - g_mid) @ g_dir) < 60:
                    break
                n = P[ti, :2] - c
                n /= np.linalg.norm(n)
                ps = np.arange(-20, 24, 0.5)
                hh = at(h, c[0] - n[0] * ps, c[1] - n[1] * ps)
                falls.append({"at": [float(c[0]), float(fl), float(c[1])], "n": n.tolist(), "ramp": i,
                              "profile": [[float(a), float(b)] for a, b in zip(ps, hh)], "width": float(6 + (i * 37 % 5))})
                hit = True
                break
        if hit:
            break

meta = {
    "x0": x0, "z0": z0, "w": W, "h": H, "stream": stream_pts, "falls": falls,
    "path": np.round(P[::4], 2).tolist(), "s_fin": float(S_FIN),
    "river": np.round(river, 2).tolist(), "gorge": [float(g_mid[0]), float(GORGE), float(g_mid[1]), float(g_dir[0]), float(g_dir[1])],
    "giants": scatter(190, trees(13, 105, 9.5, 0.9), 17.0, 11),
    "crowns": scatter(1500, trees(20, 200, 9.0, 1.3), 8.5, 12),
    "palms": scatter(420, trees(9, 70, 5.5, 0.9), 6.0, 13),
    "ferns": scatter(5200, low_plants(62, 2.2, 1.1), 1.5, 14),
    "leaves": scatter(1900, low_plants(55, 3.2, 1.0), 2.6, 15),
    "flowers": scatter(900, low_plants(48, 2.6, 0.9), 2.4, 16),
    "grass": scatter(9000, low_plants(40, 0.8, 1.0, max_sand=0.7), 0.95, 17),
    "mushrooms": scatter(260, low_plants(42, 3.0, 0.8), 6.0, 18),
    "bushes": scatter(3400, cliffs(85, 0.5, 9.0, 5.0), 3.2, 20),
    "hangs": scatter(2000, cliffs(62, 1.1, 9.0, 3.5), 2.8, 21),
    "rocks": scatter(420, rocks, 5.0, 19),
}
json.dump(meta, open(f"{D}/meta.json", "w"))
print("grid", W, H, "height", h.min().round(1), h.max().round(1), "gorge", round(GORGE, 1), "falls", len(falls), {k: len(v) for k, v in meta.items() if isinstance(v, list)})

# a quick look: shaded relief
from PIL import Image
n = np.dstack([-gx, np.ones_like(h), -gz]); n /= np.linalg.norm(n, axis=-1, keepdims=True)
sh = np.clip(n @ np.array([0.5, 0.7, 0.5]), 0, 1) * (0.35 + 0.65 * vis)
col = np.where(sand[..., None] > 0.5, [.75, .6, .4], np.where(slope[..., None] > 1, [.55, .55, .5], [.25, .6, .25]))
col = np.where(h[..., None] < 0, [.1, .6, .8], col)
img = (np.clip(col * sh[..., None] * 1.25, 0, 1) * 255).astype(np.uint8)
def dot(px, pz, c, r=0):
    i, j = int(pz - z0), int(px - x0)
    img[max(i - r, 0):i + r + 1, max(j - r, 0):j + r + 1] = c
for p in occ.data: dot(*p, [255, 40, 90])
for g in meta["giants"]: dot(g[0], g[2], [255, 220, 0], 2)
for g in river: dot(g[0], g[2], [40, 160, 255], 2)
for f in falls: dot(f["at"][0], f["at"][2], [255, 255, 255], 4)
Image.fromarray(img).save(f"{D}/relief.png")
