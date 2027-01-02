class_name JungleFlora
extends RefCounted
## Builds the plants of Lost Canopy. Trees come in two parts, wood and crown, and as a light version for the
## distance. Crowns are for canopy.gdshader (alpha = light), the small plants for foliage.gdshader
## (alpha = sway), wood for bark.gdshader. Used by tools/bake_jungle.gd.

const GIANTS := 4
const TINTS := [Color(0.92, 1.0, 0.90), Color(1.0, 1.0, 0.80), Color(0.80, 0.98, 0.92), Color(1.0, 0.96, 0.72)]


static func all(rng: RandomNumberGenerator) -> Dictionary:
	var out := {"giant_wood": [], "giant_crown": [], "giant_wood_far": [], "giant_crown_far": [], "giant_vines": []}
	for i in GIANTS:
		for far in [false, true]:
			var t := giant(50.0 + i * 5.0, 2.1 + i * 0.35, 300 + i, far)
			out["giant_wood_far" if far else "giant_wood"].append(t["wood"])
			out["giant_crown_far" if far else "giant_crown"].append(t["crown"])
			if not far:
				out["giant_vines"].append(t["vines"])
	for key in ["crown_wood", "crown", "crown_far"]:
		out[key] = []
	for i in 5:
		var near := round_tree(13.0 + i * 2.2, 60 + i, false)
		out["crown_wood"].append(near["wood"])
		out["crown"].append(near["crown"])
		out["crown_far"].append(round_tree(13.0 + i * 2.2, 60 + i, true)["crown"])
	out["palm"] = [Flora.palm(8.0, 1, true), Flora.palm(11.0, 2, true), Flora.palm(13.5, 3, true)]
	out["palm_far"] = [Flora.palm(8.0, 1, false), Flora.palm(11.0, 2, false), Flora.palm(13.5, 3, false)]
	out["fern"] = [Flora.fern(rng), Flora.broadleaf(rng), Flora.fern(rng), Flora.shrub(rng)]
	out["leaf"] = [monstera(1), heliconia(2, Color(0.95, 0.14, 0.10)), monstera(3), banana(4), banana(5)]
	out["flower"] = [Flora.broadleaf(rng, Color(1.0, 0.25, 0.45)), heliconia(7, Color(0.95, 0.14, 0.10)), Flora.broadleaf(rng, Color(1.0, 0.55, 0.06)), Flora.shrub(rng, Color(0.70, 0.25, 1.0)), heliconia(9, Color(1.0, 0.45, 0.05))]
	out["grass"] = [Flora.grass(rng), Flora.grass(rng), Flora.grass(rng)]
	out["mushroom"] = [mushrooms(21), mushrooms(22), mushrooms(23)]
	out["bush"] = [bush(31), bush(32), bush(33), bush(34)]
	out["hang"] = [hanging(41), hanging(42), hanging(43)]
	out["rock"] = [Flora.rock(rng), Flora.rock(rng), Flora.rock(rng), Flora.rock(rng)]
	return out


## A tube along points. radius(i, angle) in metres. UV.x runs round it, UV.y along it in metres.
static func tube(st: SurfaceTool, pts: Array, sides: int, radius: Callable, color: Color = Color.WHITE) -> void:
	var side := Vector3.RIGHT
	var rings: Array = []
	var run := 0.0
	for i in pts.size():
		if i > 0:
			run += (pts[i] as Vector3).distance_to(pts[i - 1])
		var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		side -= d * side.dot(d)
		side = side.normalized() if side.length() > 0.01 else d.cross(Vector3.FORWARD).normalized()
		var up := d.cross(side)
		var ring: Array = []
		for s in sides:
			var a := TAU * s / sides
			ring.append((pts[i] as Vector3) + (side * cos(a) + up * sin(a)) * float(radius.call(i, a)))
		rings.append({"p": ring, "d": d, "c": pts[i], "v": run})
	for i in pts.size() - 1:
		for s in sides:
			var t := (s + 1) % sides
			# corners run clockwise seen from outside, which is the side Godot draws
			for k: Array in [[i, s], [i + 1, s], [i, t], [i, t], [i + 1, s], [i + 1, t]]:
				var r: Dictionary = rings[k[0]]
				var ring: Array = r["p"]
				var j: int = k[1]
				var n: Vector3 = ((ring[(j + 1) % sides] as Vector3) - ring[(j + sides - 1) % sides]).cross(r["d"]).normalized()
				if n.dot((ring[j] as Vector3) - (r["c"] as Vector3)) < 0.0:
					n = -n
				st.set_normal(n)
				st.set_color(color)
				st.set_uv(Vector2(float(j) / sides, r["v"]))
				st.add_vertex(ring[j])


static func curve(a: Vector3, b: Vector3, bend: Vector3, n: int) -> Array:
	var out: Array = []
	for i in n + 1:
		var t := float(i) / n
		out.append(a.lerp(b, t) + bend * 4.0 * t * (1.0 - t))
	return out


## A lump of leaves. whole is the middle of the entire crown: its under- and inside is darker.
static func lump(st: SurfaceTool, c: Vector3, size: Vector3, whole: Vector3, reach: float, seed_value: int, tint: Color, sides: int, rings: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.85
	var grid: Array = []
	for j in rings + 1:
		for i in sides + 1:
			var a := TAU * (i % sides) / sides
			var b := PI * j / rings
			var d := Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
			var flatten := 1.0 if d.y > 0.0 else 0.62
			var p := c + d * size * Vector3(1.0, flatten, 1.0) * (0.92 + 0.38 * noise.get_noise_3dv(d * 2.0 + Vector3.ONE * seed_value))
			var light := clampf(0.42 + 0.42 * d.y + 0.35 * ((p - whole).length() / reach - 0.45), 0.10, 1.0)
			grid.append([p, (d * 0.75 + (p - whole).normalized() * 0.4 + Vector3.UP * 0.1).normalized(), light])
	for j in rings:
		for i in sides:
			var q := j * (sides + 1) + i
			for k: int in [q, q + 1, q + sides + 1, q + 1, q + sides + 2, q + sides + 1]:
				var v: Array = grid[k]
				st.set_normal(v[1])
				st.set_color(Color(tint.r, tint.g, tint.b, v[2]))
				st.add_vertex(v[0])


## A giant kapok: buttress roots, a bare trunk, and a wide flat crown in layers, hung with vines.
static func giant(h: float, r: float, seed_value: int, far: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := Flora._start()
	var crown := Flora._start()
	var vines := Flora._start()
	var fins := rng.randi_range(5, 7)
	var turn := rng.randf() * TAU
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * h * 0.03
	var trunk: Array = []
	var cuts := 9 if far else 20
	for i in cuts + 1:
		var t := pow(float(i) / cuts, 1.7)
		trunk.append(Vector3(0.0, -2.5 + t * (h + 1.0), 0.0) + lean * sin(t * 3.0))
	tube(wood, trunk, 10 if far else fins * 6, func(i: int, a: float) -> float:
		var y: float = (trunk[i] as Vector3).y
		var fin := pow(maxf(cos((a + turn) * fins) * 0.5 + 0.5, 0.0), 3.0)
		return r * (1.0 - 0.45 * clampf(y / h, 0.0, 1.0)) + r * 2.2 * exp(-maxf(y, 0.0) / (r * 2.4)) * (0.25 if far else fin))
	var middle := Vector3(0.0, h * 0.94, 0.0) + lean * 0.3
	var reach := r * 7.4
	for b in 9:
		var a := TAU * b / 9.0 + rng.randf_range(-0.3, 0.3)
		var y := h * rng.randf_range(0.74, 0.97)
		var l := r * rng.randf_range(4.2, 7.4) * (1.1 - 0.25 * y / h)
		var root := Vector3(0.0, y, 0.0) + lean * sin(y / h * 3.0)
		var tip := root + Vector3(cos(a) * l, l * 0.34, sin(a) * l)
		var limb := curve(root, tip, Vector3(0.0, l * 0.07, 0.0), 2 if far else 5)
		tube(wood, limb, 4 if far else 7, func(i: int, _a: float) -> float: return r * 0.30 * (1.0 - float(i) / limb.size()) + 0.08)
		var tint: Color = TINTS[rng.randi() % TINTS.size()]
		for c in (1 if far else 2):
			var s := r * rng.randf_range(2.1, 3.1) * (1.25 if far else 1.0)
			var at := root.lerp(tip, 0.72 + 0.36 * c) + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.2, 0.8), rng.randf_range(-0.6, 0.6)) * r
			lump(crown, at, Vector3(s, s * 0.52, s), middle, reach, seed_value * 7 + b * 3 + c, tint, 7 if far else 13, 4 if far else 7)
		if not far:
			for k in 3:
				var hang := root.lerp(tip, rng.randf_range(0.35, 0.95))
				vine(vines, hang, hang + Vector3(rng.randf_range(-1.5, 1.5), -h * rng.randf_range(0.16, 0.42), rng.randf_range(-1.5, 1.5)), 0.0, rng)
	return {"wood": Flora._finish(wood, false), "crown": Flora._finish(crown, false), "vines": Flora._finish(vines, false)}


## The round trees that fill the slopes.
static func round_tree(h: float, seed_value: int, far: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := Flora._start()
	var crown := Flora._start()
	var trunk := curve(Vector3(0.0, -1.5, 0.0), Vector3(rng.randf_range(-1.0, 1.0), h * 0.72, rng.randf_range(-1.0, 1.0)), Vector3(rng.randf_range(-0.8, 0.8), 0.0, 0.0), 5)
	tube(wood, trunk, 7, func(i: int, _a: float) -> float: return h * 0.026 * (1.35 - 0.16 * i) + (0.25 if i == 0 else 0.0))
	var w := h * 0.30
	var middle := Vector3(0.0, h * 0.74, 0.0)
	var tint: Color = TINTS[seed_value % TINTS.size()]
	var lumps := 3 if far else 6
	lump(crown, middle + Vector3.UP * h * 0.10, Vector3(w, w * 0.8, w) * (1.15 if far else 1.0), middle, w * 1.9, seed_value, tint, 7 if far else 12, 4 if far else 7)
	for i in lumps:
		var a := TAU * i / lumps + rng.randf()
		var s := w * rng.randf_range(0.62, 0.90) * (1.15 if far else 1.0)
		lump(crown, middle + Vector3(cos(a) * w * 0.78, rng.randf_range(-0.16, 0.10) * h, sin(a) * w * 0.78), Vector3(s, s * 0.78, s), middle, w * 1.9, seed_value * 9 + i, tint, 6 if far else 10, 4 if far else 6)
	return {"wood": Flora._finish(wood, false), "crown": Flora._finish(crown, false)}


## A leafy bush that clings to a slope, two or three lumps.
static func bush(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Flora._start()
	for i in 3:
		var a := TAU * i / 3.0 + rng.randf()
		var s := rng.randf_range(0.8, 1.3)
		lump(st, Vector3(cos(a) * 0.9, 0.3 + rng.randf_range(-0.3, 0.4), sin(a) * 0.9), Vector3(s, s * 0.85, s), Vector3(0.0, -0.4, 0.0), 2.4, seed_value * 3 + i, TINTS[(seed_value + i) % 4], 9, 5)
	return Flora._finish(st, false)


## Vines that hang down a rock face from a tuft of leaves.
static func hanging(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Flora._start()
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var o := Vector3(cos(a), 0.0, sin(a))
		var top := o * rng.randf_range(0.4, 1.1) + Vector3.UP * 0.5
		vine(st, top, top + o * 0.9 - Vector3.UP * rng.randf_range(2.5, 6.5), 0.0, rng, Color(1.0, 0.42, 0.70) if seed_value % 3 == 0 and i % 3 == 0 else Color.TRANSPARENT, 0.05)
		Flora._blade(st, [Vector3.ZERO, o * 0.6 + Vector3.UP * 0.9, o * 1.5 + Vector3.UP * 0.6], [0.05, 0.28, 0.0], o.cross(Vector3.UP), (Vector3.UP + o * 0.5).normalized(), [Flora.LEAF_DARK, Flora.LEAF, Flora.LEAF_LIGHT], [0.0, 0.2, 0.4], 0.3)
	return Flora._finish(st, false)


## A hanging or slung vine with leaves, from a to b.
static func vine(st: SurfaceTool, a: Vector3, b: Vector3, sag: float, rng: RandomNumberGenerator, blossom: Color = Color.TRANSPARENT, thick: float = 0.07) -> void:
	var l := a.distance_to(b)
	var n := clampi(int(l / 1.6), 4, 24)
	var pts := curve(a, b, Vector3(0.0, -sag, 0.0), n)
	var loose := 0.12 if sag == 0.0 else 0.05
	for i in n:
		var side := Vector3.RIGHT if i % 2 == 0 else Vector3.BACK
		for s: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			Flora._blade(st, [pts[i], pts[i + 1]], [thick, thick], s, side, [Color(0.20, 0.30, 0.10), Color(0.20, 0.30, 0.10)], [loose * i, loose * (i + 1)])
		for j in 3:
			var q: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], rng.randf())
			var d := Vector3(rng.randfn(), rng.randf_range(-1.6, 0.0), rng.randfn()).normalized()
			var leaf := rng.randf_range(0.45, 0.95)
			Flora._blade(st, [q, q + d * leaf * 0.5, q + d * leaf], [0.03, leaf * 0.32, 0.0], d.cross(Vector3.UP).normalized(), Vector3.UP + d * 0.4, [Flora.LEAF_DARK, Flora.LEAF, Flora.LEAF_LIGHT], [loose * i, loose * i + 0.1, loose * i + 0.25])
		if blossom.a > 0.0 and rng.randf() < 0.5:
			Flora.hibiscus(st, (pts[i] as Vector3) + Vector3(0.0, -0.12, 0.1), Vector3(rng.randfn() * 0.5, 0.2, 1.0).normalized(), rng.randf_range(0.4, 0.7), blossom)


## Split leaves as big as a person, in a bunch.
static func monstera(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Flora._start()
	for k in 6:
		var size := rng.randf_range(1.0, 1.7)
		var b := Basis(Vector3.UP, TAU * k / 6.0 + rng.randf_range(-0.4, 0.4))
		var stem := b * Vector3(0.0, 0.9, 0.5) * size
		var fwd := (b * Vector3(0.0, -0.35, 1.0)).normalized()
		var across := b * Vector3.RIGHT
		var n := fwd.cross(across)
		if n.y < 0.0:
			n = -n
		Flora._blade(st, [Vector3.ZERO, stem], [size * 0.03, size * 0.02], across, b * Vector3(0.0, 0.3, 1.0), [Flora.LEAF_DARK, Flora.LEAF], [0.0, 0.2])
		for s: float in [-1.0, 1.0]:
			for i in 6:
				var t := i / 5.0
				var root := stem + fwd * size * (t * 1.05 - 0.15)
				var w := size * 0.62 * sin(PI * (0.14 + 0.80 * t))
				var tip := root + across * s * w + fwd * size * 0.16 * (0.3 + t) - Vector3(0.0, w * 0.28, 0.0)
				Flora._blade(st, [root, root.lerp(tip, 0.55) + n * w * 0.12, tip], [size * 0.14, size * 0.13, size * 0.05], fwd, (n + across * s * 0.25).normalized(), [Flora.LEAF_DARK, Flora.LEAF, Flora.LEAF_LIGHT], [0.2, 0.35, 0.5])
	return Flora._finish(st, false)


## Long paddle leaves with a flower that climbs in red and yellow beaks.
static func heliconia(seed_value: int, beak: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Flora._start()
	var h := 2.3
	_paddles(st, 7, h, 0.11, rng)
	for j in 2:
		var turn := Basis(Vector3.UP, 1.4 + j * 2.5)
		var base := turn * Vector3(0.22, 0.0, 0.1)
		for i in 6:
			var p := base + Vector3(sin(i * 0.5) * 0.06, h * (0.55 + 0.10 * i), 0.0)
			Flora._blade(st, [p - Vector3(0.0, h * (0.55 if i == 0 else 0.10), 0.0), p], [0.035, 0.03], turn * Vector3.RIGHT, turn * Vector3.BACK, [Flora.LEAF, beak], [0.0, 0.1])
			var s := 1.0 if i % 2 == 0 else -1.0
			var o := turn * Vector3(s, 0.45, 0.15)
			var l := h * 0.28 * (1.0 - i * 0.08)
			Flora._blade(st, [p, p + o * l * 0.45, p + o * l], [h * 0.045, h * 0.05, 0.0], turn * Vector3(-0.35 * s, 1.0, 0.0).normalized(), turn * Vector3(0.0, 0.3, 1.0), [beak.darkened(0.15), beak, Color(1.0, 0.80, 0.12)], [0.1, 0.15, 0.2], 0.35)
	return Flora._finish(st, false)


static func banana(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Flora._start()
	_paddles(st, 10, 4.2, 0.13, rng)
	return Flora._finish(st, false)


static func _paddles(st: SurfaceTool, count: int, h: float, wide: float, rng: RandomNumberGenerator) -> void:
	for i in count:
		var b := Basis(Vector3.UP, TAU * i / count + rng.randf() * 0.7)
		var o := b * Vector3.BACK
		var l := h * rng.randf_range(0.75, 1.15)
		Flora._blade(st, [Vector3.ZERO, o * l * 0.18 + Vector3.UP * l * 0.5, o * l * 0.42 + Vector3.UP * l * 0.85, o * l * 0.68 + Vector3.UP * l * 0.84, o * l * 0.86 + Vector3.UP * l * 0.66], [0.05, h * 0.05, h * wide, h * wide * 0.8, 0.0], b * Vector3.RIGHT, (o * 0.5 + Vector3.UP).normalized(), [Flora.LEAF_DARK, Flora.LEAF, Flora.LEAF, Flora.LEAF_LIGHT, Flora.LEAF_TIP], [0.0, 0.1, 0.3, 0.45, 0.6], 0.3)


## A small group of glowing mushrooms, for glow_plant.gdshader. Alpha is how strongly a point glows.
static func mushrooms(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := Flora._start()
	var hues := [Color(0.10, 0.95, 0.80), Color(1.0, 0.45, 0.20), Color(0.95, 0.30, 0.75)]
	var hue: Color = hues[seed_value % 3]
	for k in 5:
		var a := rng.randf() * TAU
		var far := 0.0 if k == 0 else rng.randf_range(0.35, 0.9)
		var at := Vector3(cos(a) * far, -0.1, sin(a) * far)
		var h := rng.randf_range(0.35, 0.6) if k > 0 else 1.1
		var cap := h * rng.randf_range(0.42, 0.62)
		tube(st, [at, at + Vector3(0.02, h * 0.6, 0.0), at + Vector3(0.0, h, 0.02)], 6, func(i: int, _a: float) -> float: return cap * (0.26 - 0.05 * i), Color(0.95, 0.90, 0.75, 0.15))
		dome(st, at + Vector3.UP * h, cap, 0.62, hue, 10, 4)
	return Flora._finish(st, false)


## A mushroom cap: a dome with a flat, glowing underside.
static func dome(st: SurfaceTool, at: Vector3, r: float, tall: float, hue: Color, sides: int, rings: int) -> void:
	for j in rings:
		for i in sides:
			for k: Array in [[i, j], [i, j + 1], [i + 1, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]:
				var b := PI * 0.5 * float(k[1]) / rings
				var a := TAU * float(k[0]) / sides
				var d := Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
				st.set_normal(d)
				st.set_color(Color(hue.r, hue.g, hue.b, 0.45 + 0.25 * sin(a * 3.0 + b * 7.0)))
				st.add_vertex(at + d * Vector3(r, r * tall, r))
	for i in sides:
		for k: int in [-1, i + 1, i]:
			var a := TAU * k / sides
			st.set_normal(Vector3.DOWN)
			st.set_color(Color(hue.r, hue.g, hue.b, 0.9))
			st.add_vertex(at if k < 0 else at + Vector3(cos(a) * r, 0.0, sin(a) * r))
