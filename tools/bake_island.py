#!/usr/bin/env python3
"""Step 2 of baking the island: carves the canyon along the course and scatters the plants.

Reads course.json (from dump_course.gd) and writes into the same folder:
  height.f32   heights, 1 m grid, row by row (x fastest)
  masks.u8     per point: sky light (baked ambient occlusion), sand, closeness to the stream
  meta.json    grid origin and size, the stream's points, waterfalls and every plant and rock

Usage: python3 tools/bake_island.py /tmp/island
"""
import json, sys
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d, distance_transform_edt, map_coordinates
from scipy.spatial import cKDTree

D = sys.argv[1]
course = json.load(open(f"{D}/course.json"))
rng = np.random.default_rng(7)
FLOOR_CLEAR = 2.6
MARGIN = 190


def fwd(h):
    h = np.radians(h)
    return np.array([-np.sin(h), -np.cos(h)])


# ---- the line the canyon follows: x, z, sand height ------------------------------------------
pts = []
top = course["start_top"]
for z in np.arange(46, -7, -2.0):
    pts.append([0.0, z, top - 5.5 + max(0, z - 8) * 0.25])
low = np.inf
for r in course["ramps"]:
    for f in r["frames"]:
        # the sand only ever goes down, so a stream can run along it; where ramps climb, they stand taller
        low = min(low, f["low"][1] - FLOOR_CLEAR)
        pts.append([f["ref"][0], f["ref"][2], low])
fin = np.array(course["finish"])
fdir = fwd(course["finish_heading"])
for s in np.arange(-6, 130, 2.0):
    y = np.interp(s, [-6, 34, 70, 130], [1.2, 1.2, -0.4, -5.0])
    pts.append([fin[0] + fdir[0] * s, fin[2] + fdir[1] * s, y])
pts = np.array(pts)
seg = np.r_[0, np.cumsum(np.hypot(*np.diff(pts[:, :2], axis=0).T))]
S = np.arange(0, seg[-1], 1.0)
P = np.stack([np.interp(S, seg, pts[:, k]) for k in range(3)], 1)
P[:, 0] = gaussian_filter1d(P[:, 0], 5, mode="nearest")
P[:, 1] = gaussian_filter1d(P[:, 1], 5, mode="nearest")
raw = P[:, 2].copy()
smooth = gaussian_filter1d(raw, 9, mode="nearest")
# never let the smoothing lift the sand to within a metre of a ramp
P[:, 2] = smooth - gaussian_filter1d(np.maximum(smooth - raw - 0.6, 0), 4, mode="nearest") * 1.6
S_FIN = S[np.argmin(np.hypot(P[:, 0] - fin[0], P[:, 1] - fin[2]))]
T = np.gradient(P[:, :2], axis=0)
T /= np.linalg.norm(T, axis=1, keepdims=True)
RIGHT = np.stack([-T[:, 1], T[:, 0]], 1)

x0 = int(P[:, 0].min()) - MARGIN
x1 = int(P[:, 0].max()) + MARGIN
z0 = int(P[:, 1].min()) - MARGIN
z1 = int(P[:, 1].max()) + MARGIN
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


tree = cKDTree(P[:, :2])
q = np.stack([X + noise(26, 1, 3) * 1.6, Z + noise(26, 2, 3) * 1.6], -1)
dist, idx = tree.query(q)
along = S[idx]
side = np.sign(((np.stack([X, Z], -1) - P[idx, :2]) * RIGHT[idx]).sum(-1))
# Away from the canyon the nearest path point jumps between bends, so blend to a smoothed version there.
far = np.clip((dist - 24) / 26, 0, 1)


def settle(a, soft=22):
    return gaussian_filter(a, 1.5) * (1 - far) + gaussian_filter(a, soft) * far


base = settle(P[idx, 2].astype(float))
along = settle(along.astype(float), 14)

# ---- cross-section: flat sand, a steep cliff with ledges, then a green plateau -------------------
open_beach = np.clip((along - (S_FIN - 45)) / 60, 0, 1)
open_beach = open_beach ** 2 * (3 - 2 * open_beach)
start_round = np.clip((18 - along) / 18, 0, 1)
half = 15.5 + noise(38, 3, 2) * 2.2 + settle(side * np.sin(along / 31.0)) + open_beach * 62 - start_round * 9
wall_h = 25 + noise(60, 4, 3) * 6 + 3 * settle(side * np.sin(along / 47.0))
wall_h = np.clip(wall_h, 15, 42) * (1 - open_beach * 0.93)
wall_w = 9 + noise(30, 5, 2) * 2.0 + open_beach * 30
t = np.clip((dist - half) / np.maximum(wall_w, 4), 0, 1)
rough = noise(11, 6, 4) * 0.16 + noise(5, 16, 3) * 0.05
prof = np.clip(t + rough * np.sin(np.pi * t), 0, 1)
steps = 4.0
k = prof * steps
ledge = (np.floor(k) + np.clip((k % 1 - 0.42) / 0.58, 0, 1) ** 1.5) / steps
prof = 0.22 * prof + 0.78 * ledge
plateau = np.clip((dist - half - wall_w) / 60, 0, 1)
h = base + prof * wall_h
h += prof * (noise(45, 7, 4) * 3.2 + plateau * noise(85, 8, 3) * 9)
# beyond the plateau the island falls away to the sea
fall = np.clip((dist - 62) / 128, 0, 1)
h = h * (1 - fall ** 1.6) + (-9) * fall ** 1.6
# sand: soft dunes, banked up against the foot of the cliff
floor = 1 - np.clip((dist - half + 2) / 5, 0, 1)
bank = np.clip((dist - 10) / np.maximum(half - 10, 1), 0, 1) ** 2
h += floor * (noise(9, 9, 3) * 0.16 + noise(24, 10, 2) * 0.3 + bank * 1.1)

# ---- a stream down the middle of the sand -----------------------------------------------------------
off = 5.0 * np.sin(S / 23.0) + 3.0 * np.sin(S / 11.0 + 1.3)
stream = P[:, :2] + RIGHT * off[:, None]
s_on = (S > 26) & (S < S_FIN + 18)
st = cKDTree(stream[s_on])
sd, si = st.query(np.stack([X, Z], -1))
carve = np.exp(-(sd / 2.3) ** 2)
h -= carve * 0.9 * (1 - open_beach * 0.5)
np.maximum(h, -14, out=h)
h = gaussian_filter(h, 0.55)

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
sand = np.clip(floor + np.clip((5.5 - h) / 2.5, 0, 1), 0, 1) * np.clip(1.6 - slope * 0.9, 0, 1)
wet = np.clip(np.exp(-(np.maximum(sd - 1.6, 0) / 1.5) ** 2), 0, 1)
masks = np.stack([vis, sand, wet], -1)
h.astype("<f4").tofile(f"{D}/height.f32")
(np.clip(masks, 0, 1) * 255).astype(np.uint8).tofile(f"{D}/masks.u8")


def at(a, x, z):
    return map_coordinates(a, [np.atleast_1d(z) - z0, np.atleast_1d(x) - x0], order=1, mode="nearest")


# ---- stream surface -----------------------------------------------------------------------------------------
line = stream[s_on]
sy = at(h, line[:, 0], line[:, 1])
sy = np.minimum.accumulate(gaussian_filter1d(sy, 2)) + 0.34
stream_pts = np.c_[line[:, 0], np.maximum(sy, 0.05), line[:, 1]][::2]

# ---- keep-out: nothing tall may stand in the rider's way ---------------------------------------------
occ = []
for r in course["ramps"]:
    for f in r["frames"]:
        a, b = np.array(f["low"]), np.array(f["high"])
        for u in (-0.5, 0, 0.5, 1, 1.5, 2.0):
            if (u >= 0 or r["kind"] in ("wave", "rock")) and (u <= 1 or r["kind"] not in ("bamboo", "board")):
                p = a + (b - a) * u
                occ.append([p[0], p[2]])
occ = cKDTree(np.array(occ))
# no trees or bushes where the cave and the rock arches stand
rock = cKDTree(np.array([[p[0], p[2]] for p in course["cave"] + course["arches"]]))
flight = cKDTree(P[:, :2])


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


def near(x, z):
    return tree.query(np.c_[x, z])[0]


def ramp_gap(x, z):
    return occ.query(np.c_[x, z])[0]


def clear_of_rock(x, z, m):
    return rock.query(np.c_[x, z])[0] > m


def info(x, z):
    return at(h, x, z), at(slope, x, z), at(sand, x, z), near(x, z), at(along, x, z), at(sd, x, z)


def palms_canyon(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (sa > 0.55) & (s < 0.5) & (d > 9) & (d < 19) & (ramp_gap(x, z) > 4.2) & (w > 2.5) & (al > 6) & (al < S_FIN - 25) & clear_of_rock(x, z, 21)


def palms_rim(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (sa < 0.3) & (s < 0.55) & (d > 17) & (d < 75) & (y > 4) & clear_of_rock(x, z, 30)


def palms_beach(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (al > S_FIN - 25) & (y > 1.6) & (s < 0.3) & (d > 17) & (d < 95)


def bushes(x, z):
    y, s, sa, d, al, w = info(x, z)
    foot = (sa < 0.8) & (d > 12) & (d < 30)
    return (foot | ((d < 70) & (sa < 0.3))) & (s < 0.9) & (ramp_gap(x, z) > 2.5) & (y > 2.2) & clear_of_rock(x, z, 24)


def grass(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (sa < 0.62) & (s < 1.0) & (d < 48) & (y > 2.0) & (ramp_gap(x, z) > 1.0)


def flowers(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (sa < 0.75) & (s < 0.7) & (d < 34) & (y > 2.0) & (ramp_gap(x, z) > 2)


def rocks(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (d > 7) & (d < 30) & (s < 1.2) & (ramp_gap(x, z) > 2.8) & (al < S_FIN + 20) & (al > 4)


def stream_rocks(x, z):
    y, s, sa, d, al, w = info(x, z)
    return (w > 1.6) & (w < 3.0) & (ramp_gap(x, z) > 0.5) & (al < S_FIN)


# ---- waterfalls: on the cliff a rider looks at when leaving a ramp into a bend -----------------
falls = []
for i, r in enumerate(course["ramps"]):
    f = r["frames"][-1]
    p = np.array([f["ref"][0], f["ref"][2]])
    dv = fwd(f["heading"])
    for s in np.arange(8, 95, 0.5):
        c = p + dv * s
        y = at(h, c[0], c[1])[0]
        fl = at(base, c[0], c[1])[0]
        if y > fl + 9:
            foot = c - dv * 5.0
            tk, ti = tree.query(c)
            n = P[ti, :2] - c
            n /= np.linalg.norm(n)
            prof_s = np.arange(-14, 16, 0.5)
            hh = at(h, c[0] - n[0] * prof_s, c[1] - n[1] * prof_s)
            if s > 20 and clear_of_rock(c[0], c[1], 34)[0] and all(np.hypot(*(c - np.array(q["at"])[[0, 2]])) > 70 for q in falls):
                falls.append({"at": [float(c[0]), float(fl), float(c[1])], "n": n.tolist(), "ramp": i,
                              "profile": [[float(a), float(b)] for a, b in zip(prof_s, hh)], "width": 5.5})
            break

meta = {
    "x0": x0, "z0": z0, "w": W, "h": H, "stream": np.round(stream_pts, 3).tolist(), "falls": falls,
    "path": np.round(P[::4], 2).tolist(), "s_fin": float(S_FIN),
    "palms_canyon": scatter(120, palms_canyon, 5.0, 11),
    "palms_rim": scatter(170, palms_rim, 8.0, 12),
    "palms_beach": scatter(46, palms_beach, 8.0, 13),
    "bushes": scatter(900, bushes, 2.6, 14),
    "grass": scatter(9000, grass, 0.9, 15),
    "flowers": scatter(700, flowers, 2.0, 16),
    "rocks": scatter(240, rocks, 4.0, 17) + scatter(160, stream_rocks, 2.5, 18),
}
json.dump(meta, open(f"{D}/meta.json", "w"))
print("grid", W, H, "height", h.min().round(1), h.max().round(1), "falls", len(falls), {k: len(v) for k, v in meta.items() if isinstance(v, list)})

# a quick look: shaded relief
from PIL import Image
n = np.dstack([-gx, np.ones_like(h), -gz]); n /= np.linalg.norm(n, axis=-1, keepdims=True)
sh = np.clip(n @ np.array([0.5, 0.7, 0.5]), 0, 1) * (0.35 + 0.65 * vis)
col = np.where(sand[..., None] > 0.5, [1, .85, .55], np.where(slope[..., None] > 1, [.8, .5, .35], [.35, .7, .3]))
col = np.where(h[..., None] < 0, [.1, .6, .8], col)
img = (np.clip(col * sh[..., None] * 1.25, 0, 1) * 255).astype(np.uint8)
for p in occ.data: img[int(p[1] - z0), int(p[0] - x0)] = [255, 40, 90]
Image.fromarray(img).save(f"{D}/relief.png")
