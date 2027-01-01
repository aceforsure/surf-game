class_name Flora
extends RefCounted
## Builds the island's plants and rocks as single meshes with vertex colours, for the foliage shader.
## Alpha in the vertex colour is how far that point sways in the breeze. Used by tools/bake_island.gd.

const LEAF_DARK := Color(0.07, 0.30, 0.10)
const LEAF := Color(0.16, 0.52, 0.14)
const LEAF_LIGHT := Color(0.44, 0.74, 0.18)
const LEAF_TIP := Color(0.70, 0.84, 0.26)
const BARK := Color(0.66, 0.52, 0.38)
const BARK_DARK := Color(0.42, 0.31, 0.22)


static func _start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _v(st: SurfaceTool, p: Vector3, n: Vector3, c: Color, sway: float) -> void:
	st.set_normal(n.normalized())
	st.set_color(Color(c.r, c.g, c.b, sway))
	st.add_vertex(p)


static func _finish(st: SurfaceTool, lods: bool) -> ArrayMesh:
	st.index()
	var mesh := st.commit()
	if not lods:
		return mesh
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## A blade along a curve: pts are its centre line, w the half-widths, across the sideways direction.
static func _blade(st: SurfaceTool, pts: Array, w: Array, across: Vector3, normal: Vector3, cols: Array, sways: Array, fold: float = 0.0) -> void:
	for i in pts.size() - 1:
		for s: float in ([-1.0, 1.0] if fold != 0.0 else [0.0]):
			var q: Array = []
			if fold != 0.0:
				# two halves that meet at a raised rib
				var dip0 := normal * -fold * float(w[i])
				var dip1 := normal * -fold * float(w[i + 1])
				q = [pts[i], pts[i] + across * s * float(w[i]) + dip0, pts[i + 1] + across * s * float(w[i + 1]) + dip1, pts[i + 1]]
			else:
				q = [pts[i] - across * float(w[i]), pts[i] + across * float(w[i]), pts[i + 1] + across * float(w[i + 1]), pts[i + 1] - across * float(w[i + 1])]
			var n: Vector3 = normal + across * s * fold * 0.9
			var order := [0, 1, 2, 0, 2, 3]
			for k in order:
				var far: bool = k >= 2
				_v(st, q[k], n, cols[i + 1] if far else cols[i], sways[i + 1] if far else sways[i])


## A coconut palm about `height` metres tall, leaning, with long feathered fronds.
## detail false gives the same tree with about a fifth of the triangles, for the distance.
static func palm(height: float, seed_value: int, detail: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := _start()
	var lean_a := rng.randf_range(0.0, TAU)
	var lean := Vector3(cos(lean_a), 0.0, sin(lean_a)) * rng.randf_range(0.10, 0.28) * height
	var rings := 26 if detail else 7
	var sides := 9 if detail else 5
	var prev: Array = []
	for r in rings + 1:
		var t := float(r) / rings
		var c := Vector3(0.0, height * t, 0.0) + lean * t * t
		var ridge := 1.0 + 0.07 * (1.0 - fmod(t * 26.0, 1.0)) + 0.06 * sin(t * 90.0)
		var radius := (lerpf(0.21, 0.115, pow(t, 0.7)) + 0.20 * pow(1.0 - t, 9.0)) * ridge
		var ring: Array = []
		for s in sides:
			var a := TAU * s / sides
			var d := Vector3(cos(a), 0.0, sin(a))
			ring.append([c + d * radius, d, BARK.lerp(BARK_DARK, 0.5 + 0.5 * sin(t * 26.0 * TAU + a * 2.0) * 0.8), t * t * 0.55])
		if r > 0:
			for s in sides:
				var s2 := (s + 1) % sides
				for q in [prev[s], ring[s], ring[s2], prev[s], ring[s2], prev[s2]]:
					_v(st, q[0], q[1], q[2], q[3])
		prev = ring
	var top := Vector3(0.0, height, 0.0) + lean
	# fronds in three tiers: young ones stand up, old ones hang
	var count := 17
	for i in count:
		var tier := float(i) / count
		var yaw := i * 2.39996 + rng.randf_range(-0.15, 0.15)
		var rise := lerpf(0.95, -0.22, tier) + rng.randf_range(-0.08, 0.08)
		var length := rng.randf_range(3.5, 4.5) * lerpf(0.85, 1.05, tier)
		var leaf_rng := RandomNumberGenerator.new()
		leaf_rng.seed = seed_value * 100 + i
		_frond(st, top, Basis(Vector3.UP, yaw), length, rise, lerpf(1.05, 1.5, tier), leaf_rng, tier, detail)
	for i in (6 if detail else 0):
		var a := TAU * i / 6.0 + rng.randf_range(-0.3, 0.3)
		_ball(st, top + Vector3(cos(a) * 0.24, -0.26 - 0.10 * (i % 2), sin(a) * 0.24), 0.15, Color(0.40, 0.30, 0.10) if i % 2 == 0 else Color(0.38, 0.48, 0.12), 0.55)
	return _finish(st, true)


static func _frond(st: SurfaceTool, at: Vector3, yaw: Basis, length: float, rise: float, droop: float, rng: RandomNumberGenerator, age: float, detail: bool) -> void:
	var spine := func(s: float) -> Vector3:
		return at + yaw * Vector3(length * (s - 0.18 * s * s * s), length * (rise * s - droop * s * s * 0.62), 0.0)
	var n := 24 if detail else 8
	var wide := 1.0 if detail else 2.9
	var old := Color(0.60, 0.56, 0.14) if age > 0.9 else LEAF
	# the rib
	var pts: Array = []
	var ws: Array = []
	var cs: Array = []
	var ss: Array = []
	for k in (9 if detail else 0):
		var s := k / 8.0
		pts.append(spine.call(s))
		ws.append(lerpf(0.05, 0.012, s))
		cs.append(Color(0.50, 0.58, 0.16))
		ss.append(0.55 + 0.45 * s)
	if detail:
		_blade(st, pts, ws, yaw.z, Vector3.UP, cs, ss)
	for side: float in [-1.0, 1.0]:
		for k in n:
			var s := lerpf(0.10, 0.985, (k + rng.randf_range(-0.2, 0.2)) / (n - 1.0))
			s = clampf(s, 0.08, 0.99)
			var o: Vector3 = spine.call(s)
			var tan: Vector3 = ((spine.call(minf(s + 0.02, 1.0)) as Vector3) - (spine.call(s - 0.02) as Vector3)).normalized()
			var out: Vector3 = yaw.z * side
			var up := out.cross(tan).normalized() * side * -1.0
			if up.y < 0.0:
				up = -up
			var blade := length * 0.27 * pow(sin(PI * clampf(0.10 + 0.84 * s, 0.0, 1.0)), 0.75) * rng.randf_range(0.88, 1.1)
			var dir := (out * 0.85 + tan * lerpf(0.35, 0.95, s) + up * 0.25).normalized()
			var hang := Vector3.DOWN * blade
			var p0 := o
			var p1 := o + dir * blade * 0.5 + hang * 0.06
			var p2 := o + dir * blade * 0.92 + hang * 0.34
			var across := dir.cross(up).normalized()
			var nn := (up + Vector3.UP * 0.5 + out * 0.25).normalized()
			var c0 := LEAF_DARK.lerp(old, 0.45)
			var c1 := old.lerp(LEAF_LIGHT, rng.randf_range(0.25, 0.6))
			var c2 := LEAF_LIGHT.lerp(LEAF_TIP, rng.randf_range(0.2, 0.8))
			_blade(st, [p0, p1, p2], [0.028 * wide, 0.050 * wide, 0.006], across, nn, [c0, c1, c2], [0.55 + 0.4 * s, 0.7 + 0.4 * s, 0.85 + 0.45 * s])


static func _ball(st: SurfaceTool, c: Vector3, r: float, col: Color, sway: float) -> void:
	var la := 6
	var lo := 8
	for i in la:
		for j in lo:
			var q: Array = []
			for ij: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var th := PI * float(ij[0]) / la
				var ph := TAU * float(ij[1]) / lo
				q.append(Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)))
			for k in [0, 1, 2, 0, 2, 3]:
				_v(st, c + q[k] * r, q[k], col, sway)


## A fern: a rosette of arching, feathered fronds.
static func fern(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := _start()
	for i in 15:
		var yaw := Basis(Vector3.UP, i * 2.4 + rng.randf_range(-0.2, 0.2))
		var length := rng.randf_range(0.75, 1.25)
		var rise := rng.randf_range(0.7, 1.5)
		var spine := func(s: float) -> Vector3:
			return yaw * Vector3(length * s, length * (rise * s - rise * 0.95 * s * s), 0.0)
		for side: float in [-1.0, 1.0]:
			for k in 11:
				var s := lerpf(0.14, 0.98, k / 10.0)
				var o: Vector3 = spine.call(s)
				var w := length * 0.26 * sin(PI * clampf(0.2 + 0.76 * s, 0.0, 1.0))
				var d: Vector3 = (yaw.z * side + yaw.x * 0.45).normalized()
				_blade(st, [o, o + d * w * 0.55 + Vector3.UP * 0.02, o + d * w + Vector3.DOWN * 0.05], [0.022, 0.036, 0.004], yaw.x, (Vector3.UP + yaw.x * 0.3).normalized(), [LEAF_DARK.lerp(LEAF, 0.6), LEAF.lerp(LEAF_LIGHT, 0.4), LEAF_LIGHT], [0.25 * s, 0.35 * s + 0.1, 0.45 * s + 0.15])
	return _finish(st, true)


## A broad-leaved jungle plant, like a small banana or bird of paradise.
static func broadleaf(rng: RandomNumberGenerator, blossom: Color = Color.TRANSPARENT) -> ArrayMesh:
	var st := _start()
	for i in 11:
		var tier := i / 11.0
		var yaw := Basis(Vector3.UP, i * 2.4 + rng.randf_range(-0.3, 0.3))
		var length := rng.randf_range(1.3, 2.1)
		var rise := lerpf(1.5, 0.45, tier)
		var pts: Array = []
		var ws: Array = []
		var cs: Array = []
		var ss: Array = []
		for k in 8:
			var s := k / 7.0
			pts.append(yaw * Vector3(length * 0.75 * s, length * (rise * s - (0.55 + tier * 0.35) * s * s * rise), 0.0))
			ws.append(0.018 if s < 0.28 else 0.30 * length * 0.5 * pow(sin(PI * clampf((s - 0.26) / 0.76, 0.0, 1.0)), 0.7) + 0.006)
			cs.append(LEAF_DARK.lerp(LEAF, 0.5 + s).lerp(LEAF_LIGHT, s * s * 0.75))
			ss.append(0.55 * s)
		_blade(st, pts, ws, yaw.z, (Vector3.UP * 0.9 + yaw.x * 0.35).normalized(), cs, ss, 0.45)
	if blossom.a > 0.0:
		for i in 7:
			var a := i * 2.4 + 0.7
			hibiscus(st, Vector3(cos(a) * rng.randf_range(0.3, 0.75), rng.randf_range(0.75, 1.25), sin(a) * rng.randf_range(0.3, 0.75)), Vector3(cos(a), 0.9, sin(a)).normalized(), rng.randf_range(0.17, 0.25), blossom)
	return _finish(st, true)


## One hibiscus flower: five ruffled petals and a yellow stamen.
static func hibiscus(st: SurfaceTool, at: Vector3, face: Vector3, size: float, col: Color) -> void:
	var x := face.cross(Vector3.UP if absf(face.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := face.cross(x).normalized()
	for p in 5:
		var a := TAU * p / 5.0
		var d := x * cos(a) + y * sin(a)
		var e := x * -sin(a) + y * cos(a)
		_blade(st, [at, at + d * size * 0.55 + face * size * 0.18, at + d * size + face * size * 0.10], [size * 0.10, size * 0.42, size * 0.26], e, face, [col.darkened(0.55), col, col.lightened(0.25)], [0.4, 0.4, 0.45])
	_blade(st, [at, at + face * size * 0.5, at + face * size * 0.85], [0.016, 0.014, 0.022], x, y, [Color(1.0, 0.8, 0.2), Color(1.0, 0.85, 0.25), Color(1.0, 0.95, 0.4)], [0.4, 0.4, 0.4])


## A rounded shrub made of many small leaves.
static func shrub(rng: RandomNumberGenerator, blossom: Color = Color.TRANSPARENT) -> ArrayMesh:
	var st := _start()
	var n := 230
	for i in n:
		var y := 1.0 - 1.15 * (i + 0.5) / n
		var r := sqrt(maxf(1.0 - y * y, 0.0))
		var a := i * 2.39996
		var d := Vector3(cos(a) * r, y, sin(a) * r)
		var bump := 1.0 + 0.20 * sin(d.x * 5.0 + 1.0) * cos(d.z * 4.0) + rng.randf_range(-0.10, 0.10)
		var at := Vector3(d.x * 0.85, d.y * 0.72 + 0.32, d.z * 0.85) * bump
		var side := d.cross(Vector3.UP + Vector3(0.01, 0.0, 0.0)).normalized().rotated(d, rng.randf_range(-1.2, 1.2))
		var up := side.cross(d).normalized()
		var leaf := rng.randf_range(0.13, 0.20)
		var shade := clampf(0.25 + 0.75 * (at.y / 1.0), 0.0, 1.0)
		var c := LEAF_DARK.lerp(LEAF, shade).lerp(LEAF_LIGHT, maxf(shade - 0.45, 0.0) * rng.randf_range(0.5, 1.2))
		_blade(st, [at - up * leaf, at + d * leaf * 0.35, at + up * leaf * 1.1], [0.012, leaf * 0.55, 0.008], side, (d + Vector3.UP * 0.25).normalized(), [c.darkened(0.25), c, c.lightened(0.15)], [0.12, 0.18, 0.22])
		if blossom.a > 0.0 and i % 17 == 3:
			hibiscus(st, at + d * 0.10, d, rng.randf_range(0.13, 0.18), blossom)
	return _finish(st, true)


## A tuft of beach grass.
static func grass(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := _start()
	for i in 22:
		var a := rng.randf_range(0.0, TAU)
		var root := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.0, 0.28)
		var out := Vector3(cos(a), 0.0, sin(a)).rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
		var h := rng.randf_range(0.32, 0.72)
		var bend := rng.randf_range(0.10, 0.42)
		var c := LEAF.lerp(LEAF_LIGHT, rng.randf_range(0.0, 0.7))
		_blade(st, [root - Vector3.UP * 0.06, root + Vector3.UP * h * 0.55 + out * bend * 0.3, root + Vector3.UP * h + out * bend], [0.020, 0.015, 0.002], out.cross(Vector3.UP), (Vector3.UP + out * 0.25).normalized(), [LEAF_DARK.lerp(LEAF, 0.5), c, c.lerp(LEAF_TIP, 0.6)], [0.0, 0.25, 0.55])
	return _finish(st, false)


## A weathered boulder, about 1 m across. Vertex colour matches the ground shader: r = sky light.
static func rock(rng: RandomNumberGenerator) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.9
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 22
	sphere.rings = 12
	var arrays := sphere.surface_get_arrays(0)
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var planes: Array = []
	for i in 9:
		planes.append([Vector3(rng.randfn(), rng.randfn() * 0.7, rng.randfn()).normalized(), rng.randf_range(0.30, 0.44)])
	for i in pts.size():
		var p := pts[i]
		for pl in planes:       # chop flat facets off the ball
			var over := p.dot(pl[0]) - float(pl[1])
			if over > 0.0:
				p -= (pl[0] as Vector3) * over * 0.92
		p += p.normalized() * noise.get_noise_3dv(p * 3.0) * 0.07
		pts[i] = p
	var st := _start()
	st.set_smooth_group(0)
	for i in idx:
		st.set_color(Color(clampf(0.62 + pts[i].y * 0.9, 0.35, 1.0), 0.0, 0.0, 0.0))
		st.add_vertex(pts[i])
	st.index()
	st.generate_normals()
	return st.commit()
