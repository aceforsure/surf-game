class_name RampKinds
extends RefCounted
## What the surfboard, bamboo and rock ramps look like. Visual only: SurfCourse holds the collision.
## The surface you ride is always the flat sheet between "low" and "top". Everything with real depth
## (rails, poles, rock) lies behind that sheet or outside its edges.

const ORANGE := {
	"paint": Color(1.0, 0.36, 0.05), "deep": Color(0.90, 0.06, 0.20), "light": Color(1.0, 0.72, 0.16),
	"pale": Color(1.0, 0.92, 0.70), "pop": Color(1.0, 0.98, 0.94), "heart": Color(0.86, 0.04, 0.30),
}
const TEAL := {
	"paint": Color(0.0, 0.62, 0.68), "deep": Color(0.02, 0.22, 0.60), "light": Color(0.16, 0.86, 0.76),
	"pale": Color(0.78, 1.0, 0.92), "pop": Color(1.0, 0.98, 0.94), "heart": Color(1.0, 0.24, 0.42),
}
const WHITE := Color(1.0, 0.98, 0.94)
const ROLL := deg_to_rad(SurfCourse.ROLL)

# what a vertex belongs to, kept in the alpha of its colour. The shaders read it back.
const FACE := 1.0
const EDGE := 0.66
const BACK := 0.33
const PART := 0.0

const BAMBOO := Color(0.80, 0.74, 0.28)
const BAMBOO_GOLD := Color(0.90, 0.68, 0.30)
const POLE := 0.36               # m: about how thick the raft's poles are
const LASH := 5.5                # m: about how far apart the ropes are


static func build(home: Node3D, ramp: Dictionary) -> void:
	match ramp["kind"]:
		"board":
			_board(home, ramp)
		"bamboo":
			_bamboo(home, ramp)
		"rock":
			_rock(home, ramp)


static func _colors(ramp: Dictionary) -> Dictionary:
	return ORANGE if float(ramp["side"]) > 0.0 else TEAL


static func _material(path: String, ramp: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path) as Shader
	m.set_shader_parameter("noise", Island.noise_tex())
	m.set_shader_parameter("face_m", ramp["face"])
	m.set_shader_parameter("length_m", ramp["length"])
	var c := _colors(ramp)
	for k in ["paint", "deep", "light", "pale", "pop", "heart"]:
		m.set_shader_parameter(k, c[k])
	return m


static func _add(home: Node3D, mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	home.add_child(mi)


# ---- shared building blocks ----------------------------------------------------------------------------

## Collects points and triangles for one mesh. Triangles turn to face the way their normals point.
class Mould:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	## Adds a point. tangent runs the way UV.x grows, along the way UV.y grows.
	func put(p: Vector3, normal: Vector3, tex: Vector2, color: Color, tangent := Vector3.RIGHT, along := Vector3.ZERO, tex2 := Vector2.ZERO) -> int:
		v.append(p)
		n.append(normal)
		var w := -1.0 if normal.cross(tangent).dot(along) < 0.0 else 1.0
		t.append_array([tangent.x, tangent.y, tangent.z, w])
		uv.append(tex)
		uv2.append(tex2)
		c.append(color)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		var turn := (v[b] - v[a]).cross(v[d] - v[a]).dot(n[a] + n[b] + n[d])
		idx.append_array([a, d, b] if turn > 0.0 else [a, b, d])

	func quad(a: int, b: int, d: int, e: int) -> void:
		tri(a, b, d)
		tri(a, d, e)

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TANGENT] = t
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = idx
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


## The ramp's frames with `cut` steps in place of each one, on a smooth curve through them. The steps are
## so short that this stays within about a centimetre of the collision.
static func _smooth(ramp: Dictionary, cut: int) -> Array:
	var frames: Array = ramp["frames"]
	var side: float = ramp["side"]
	var last := frames.size() - 1
	var out: Array = []
	for i in last:
		var a: Dictionary = frames[i]
		var b: Dictionary = frames[i + 1]
		for s in cut:
			var k := float(s) / cut
			var f := a.duplicate()
			for key in ["ref", "low", "top", "dip"]:
				var pre: Variant = frames[i - 1][key] if i > 0 else a[key] * 2.0 - b[key]
				var post: Variant = frames[i + 2][key] if i + 2 <= last else b[key] * 2.0 - a[key]
				f[key] = a[key].cubic_interpolate(b[key], pre, post, k) if key == "ref" else cubic_interpolate(a[key], b[key], pre, post, k)
			for key in ["at", "pitch", "heading"]:
				f[key] = lerpf(a[key], b[key], k)
			f["toward"] = SurfCourse.right_of(f["heading"]) * side
			out.append(f)
	out.append(frames[last])
	return out


## Square to the face, out towards the rider.
static func _out(f: Dictionary) -> Vector3:
	return -(f["toward"] as Vector3) * sin(ROLL) + Vector3.UP * cos(ROLL)


## Up the face, from the bottom edge towards the ridge.
static func _up(f: Dictionary) -> Vector3:
	return (f["toward"] as Vector3) * cos(ROLL) + Vector3.UP * sin(ROLL)


## Which way the ramp runs at row i, measured at a share u of the face.
static func _ahead(rows: Array, i: int, face: float, u: float) -> Vector3:
	return (SurfCourse.face_point(rows[mini(i + 1, rows.size() - 1)], face, u) - SurfCourse.face_point(rows[maxi(i - 1, 0)], face, u)).normalized()


## The flat sheet you ride: exactly the collision surface. UV.x is the share of the face, UV.y metres along.
static func _face(m: Mould, rows: Array, face: float, color: Color, across: int = 2, out: float = 0.0) -> void:
	for i in rows.size():
		var f: Dictionary = rows[i]
		for k in across + 1:
			var u := lerpf(f["low"], f["top"], float(k) / across)
			var along := _ahead(rows, i, face, u)
			var nrm := _up(f).cross(along).normalized()
			nrm *= signf(nrm.dot(_out(f))) * (1.0 if out >= 0.0 else -1.0)
			m.put(SurfCourse.face_point(f, face, u, out), nrm, Vector2(u, f["at"]), color, _up(f), along, Vector2(f["low"], f["top"]))
			if i > 0 and k > 0:
				var q := m.v.size() - 1
				m.quad(q, q - 1, q - across - 2, q - across - 1)


## A round tube through pts. UV is (round it, metres along it). lid closes both ends.
static func _tube(m: Mould, pts: PackedVector3Array, r0: float, r1: float, sides: int, color: Color, lid: bool = false, lid_color: Color = Color.BLACK, shift: float = 0.0) -> void:
	var x := Vector3.ZERO
	var run := shift
	var first := m.v.size()
	for i in pts.size():
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0:
			x = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
		else:
			run += pts[i].distance_to(pts[i - 1])
		x = (x - dir * x.dot(dir)).normalized()
		var y := dir.cross(x)
		var r := lerpf(r0, r1, float(i) / (pts.size() - 1))
		for s in sides + 1:
			var a := TAU * s / sides
			var d := x * cos(a) + y * sin(a)
			m.put(pts[i] + d * r, d, Vector2(float(s) / sides, run), color, y * cos(a) - x * sin(a), dir)
			if i > 0 and s > 0:
				var q := m.v.size() - 1
				m.quad(q, q - 1, q - sides - 2, q - sides - 1)
	if lid:
		for e in 2:
			var start: int = first if e == 0 else m.v.size() - sides - 1 - (sides + 2)
			var end: Vector3 = pts[0] if e == 0 else pts[-1]
			var nrm := (pts[0] - pts[1]).normalized() if e == 0 else (pts[-1] - pts[-2]).normalized()
			var mid := m.put(end, nrm, Vector2(0.0, -100.0), lid_color)
			for s in sides + 1:
				m.put(m.v[start + s], nrm, Vector2(1.0, -100.0), color)
				if s > 0:
					m.tri(mid, mid + s, mid + s + 1)


## Rings of rope round a pole: a few loops side by side along dir.
static func _wrap(m: Mould, at: Vector3, dir: Vector3, radius: float, loops: int, thick: float = 0.045) -> void:
	dir = dir.normalized()
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := dir.cross(x)
	var pts := PackedVector3Array()
	var steps := loops * 7
	for i in steps + 1:
		var a := TAU * i / 7.0
		pts.append(at + (x * cos(a) + y * sin(a)) * (radius + thick * 0.5) + dir * (float(i) / steps - 0.5) * loops * thick * 1.9)
	_tube(m, pts, thick, thick, 4, Color(0.93, 0.80, 0.55, BACK))


## Height of the sand under a point. Where the baked island doesn't fit the course, a fair guess.
static func _ground(p: Vector3, edge_y: float) -> float:
	var y := Island.height_at(p.x, p.z)
	return edge_y - 6.0 if y > edge_y or edge_y - y > 14.0 else y


## The same point, down on the sand.
static func _foot(p: Vector3, edge_y: float, sink: float = 0.6) -> Vector3:
	return Vector3(p.x, _ground(p, edge_y) - sink, p.z)


static func _row_at(rows: Array, share: float) -> int:
	return clampi(int(round(share * (rows.size() - 1))), 0, rows.size() - 1)


# ---- a giant surfboard -----------------------------------------------------------------------------------

const RAIL_R := 0.21             # m: half the thickness of the board's rounded rail
const BELLY := 0.24              # m the underside domes out below the rails
const NOSE_LEN := 2.1            # m the rounded tip reaches past the first frame, falling away with the nose
const TAIL_LEN := 0.6

static func _board(home: Node3D, ramp: Dictionary) -> void:
	var c := _colors(ramp)
	var face: float = ramp["face"]
	var rows := _board_rows(ramp)
	var m := Mould.new()
	_hull(m, rows, face)
	# three fins under the tail
	var n := rows.size()
	for spec: Array in [[0.90, 0.53, 1.9], [0.82, 0.26, 1.45], [0.82, 0.80, 1.45]]:
		var i := _row_at(rows, spec[0])
		_fin(m, rows[i], face, _ahead(rows, i, face, 0.5), spec[1], spec[2], c["light"] if spec[1] == 0.53 else c["pop"])
	# striped posts under the low side, and crossed oars that lean over the ridge from behind
	for share: float in [0.24, 0.50, 0.76]:
		var f: Dictionary = rows[_row_at(rows, share)]
		var edge := SurfCourse.bottom_y(f, face)
		var top := SurfCourse.face_point(f, face, 0.30, -0.5)
		_striped(m, top, _foot(top + (f["toward"] as Vector3) * -0.5, edge), 0.27, c["paint"])
		top = SurfCourse.face_point(f, face, 0.72, -0.5)
		_striped(m, top, _foot(top + (f["toward"] as Vector3) * 0.6, edge), 0.27, c["paint"])
	for share: float in [0.34, 0.66]:
		var i := _row_at(rows, share)
		var f: Dictionary = rows[i]
		var level := SurfCourse.dir(f["heading"])
		var cross := SurfCourse.face_point(f, face, float(f["top"]) - 0.03, -1.35)
		# the cross is turned a little towards riders coming in, so they see it as an X
		var spread := (level - (f["toward"] as Vector3) * 0.75).normalized()
		var depth := spread.cross(Vector3.UP).normalized()
		for s: float in [-1.0, 1.0]:
			var lean := (Vector3.UP + spread * s * 0.40).normalized()
			var at := cross + depth * 0.20 * s
			_oar(m, at, lean, depth, _ground(at, SurfCourse.bottom_y(f, face)) - 0.6, c["light"] if s > 0.0 else c["pop"], c["paint"] if s > 0.0 else c["deep"])
		_wrap(m, cross - Vector3.UP * 0.1, Vector3.UP, 0.42, 5, 0.06)
	_add(home, m.mesh(), _material("res://shaders/board.gdshader", ramp))


## The board's rows: the ramp's own frames, plus a rounded nose tip and squash tail beyond them.
static func _board_rows(ramp: Dictionary) -> Array:
	var rows := _smooth(ramp, 2)
	var out: Array = []
	for e: float in [1.0, 0.985, 0.94, 0.86, 0.74, 0.58, 0.40, 0.20]:
		out.append(_beyond(rows[0], rows[1], e * NOSE_LEN, pow(1.0 - e, 0.5) * (1.0 + 0.12 * e * (1.0 - e))))
	out.append_array(rows)
	for e: float in [0.3, 0.55, 0.75, 0.9, 0.97, 1.0]:
		out.append(_beyond(rows[-1], rows[-2], e * TAIL_LEN, pow(1.0 - e * e * e, 0.34)))
	return out


## A frame d metres outside the end frame a, whose neighbour is b, with its width scaled by k.
static func _beyond(a: Dictionary, b: Dictionary, d: float, k: float) -> Dictionary:
	var f := a.duplicate()
	var step := d / absf(float(a["at"]) - float(b["at"]))
	f["ref"] = (a["ref"] as Vector3) + ((a["ref"] as Vector3) - b["ref"]) * step
	f["at"] = lerpf(a["at"], b["at"], -step)
	f["dip"] = lerpf(a["dip"], b["dip"], -step)
	var mid := (float(a["low"]) + float(a["top"])) * 0.5
	f["low"] = lerpf(mid, a["low"], k)
	f["top"] = lerpf(mid, a["top"], k)
	return f


## The board's whole skin: flat deck, half-round rails, and a domed underside.
## Colour r and g hold how square the outline runs (1 = straight ahead), so lines can follow it evenly.
static func _hull(m: Mould, rows: Array, face: float) -> void:
	var deck := 4
	var round_n := 7
	var under := 8
	var ring := (deck + 1) + 2 * (round_n + 1) + (under + 1)
	for i in rows.size():
		var f: Dictionary = rows[i]
		var g: Dictionary = rows[maxi(i - 1, 0)]
		var h: Dictionary = rows[mini(i + 1, rows.size() - 1)]
		var low: float = f["low"]
		var top: float = f["top"]
		var ds := maxf(float(h["at"]) - float(g["at"]), 0.001)
		var up := _up(f)
		var out := _out(f)
		var along := _ahead(rows, i, face, (low + top) * 0.5)
		var tip := 0.0 if i > 0 and i < rows.size() - 1 else (-1.0 if i == 0 else 1.0)
		# the way each edge faces, in the plane of the board
		var s_low := (float(h["low"]) - float(g["low"])) * face / ds
		var s_top := (float(h["top"]) - float(g["top"])) * face / ds
		var n_low := (-up + along * s_low).normalized() if tip == 0.0 else along * tip
		var n_top := (up - along * s_top).normalized() if tip == 0.0 else along * tip
		var q_low := absf(n_low.dot(up))
		var q_top := absf(n_top.dot(up))
		var nrm := up.cross(along).normalized()
		nrm *= signf(nrm.dot(out))
		var edges := Vector2(low, top)
		for k in deck + 1:
			var u := lerpf(low, top, float(k) / deck)
			m.put(SurfCourse.face_point(f, face, u), nrm, Vector2(u, f["at"]), Color(q_low, q_top, 0.0, FACE), up, along, edges)
		for s in 2:
			var u := low if s == 0 else top
			var e := SurfCourse.face_point(f, face, u)
			var side := n_low if s == 0 else n_top
			for k in round_n + 1:
				var a := PI * k / round_n
				var d := side * sin(a) + nrm * cos(a)
				m.put(e - nrm * RAIL_R + d * RAIL_R, d, Vector2(u, f["at"]), Color(float(s), 0.0, 0.0, EDGE), up, along, edges)
		var w := (top - low) * face * 0.5
		var dome := BELLY * clampf(w / 2.0, 0.0, 1.0)
		for k in under + 1:
			var x := lerpf(-1.0, 1.0, float(k) / under)
			var u := lerpf(low, top, float(k) / under)
			var tilt := -2.0 * x * dome / maxf(w, 0.4)
			m.put(SurfCourse.face_point(f, face, u, -2.0 * RAIL_R - dome * (1.0 - x * x)), (-nrm - up * tilt * 1.0).normalized(), Vector2(u, f["at"]), Color(q_low, q_top, 0.0, BACK), up, along, edges)
		if i == 0:
			continue
		var b := m.v.size() - ring
		var span := [[0, deck], [deck + 1, round_n], [deck + 2 + round_n, round_n], [deck + 3 + 2 * round_n, under]]
		for part: Array in span:
			for k in int(part[1]):
				var q: int = b + int(part[0]) + k
				m.quad(q, q + 1, q + 1 - ring, q - ring)


## One swept fin, standing on the underside.
static func _fin(m: Mould, f: Dictionary, face: float, ahead: Vector3, u: float, size: float, col: Color) -> void:
	var root := SurfCourse.face_point(f, face, u, -0.5)
	var down := -_out(f)
	var shape: Array[Vector2] = []             # x back along the board, y away from it
	for k in 7:
		var t := k / 6.0
		shape.append(Vector2(-0.75 + 1.75 * t * t * 0.55 + 0.85 * t, 1.15 * sin(t * PI * 0.5)))
	for k in range(1, 6):
		var t := k / 5.0
		shape.append(Vector2(lerpf(1.06, 0.55, sqrt(t)), 1.15 * (1.0 - t) * (1.0 - 0.12 * sin(PI * t))))
	col.a = PART
	var side := down.cross(ahead).normalized()
	var hub := Vector2(0.15, 0.35)
	for s: float in [-1.0, 1.0]:
		var mid := m.put(root + (ahead * hub.x + down * hub.y) * size + side * s * 0.13 * size, side * s, Vector2.ZERO, col)
		for k in shape.size() + 1:
			var p: Vector2 = shape[k % shape.size()]
			var d := p - hub
			m.put(root + (ahead * p.x + down * p.y) * size, (side * s + (ahead * d.x + down * d.y).normalized() * 0.35).normalized(), Vector2.ONE, col)
			if k > 0:
				m.tri(mid, mid + k, mid + k + 1)


## A stout post, painted in rings of colour and white.
static func _striped(m: Mould, top: Vector3, foot: Vector3, radius: float, col: Color) -> void:
	var length := top.distance_to(foot)
	var n := maxi(int(round(length / 0.9)), 2)
	for k in n:
		var c := col if k % 2 == 0 else WHITE
		c.a = PART
		_tube(m, PackedVector3Array([top.lerp(foot, float(k) / n), top.lerp(foot, float(k + 1) / n)]), radius, radius, 12, c)


## An oar through `at`, leaning along lean, its blade high above the ridge and its grip in the sand.
static func _oar(m: Mould, at: Vector3, lean: Vector3, flat: Vector3, ground: float, blade: Color, tip: Color) -> void:
	var foot := at - lean * ((at.y - ground) / lean.y)
	var neck := at + lean * 2.0
	var wood := Color(0.86, 0.60, 0.34, PART)
	_tube(m, PackedVector3Array([foot, at, neck + lean * 1.8]), 0.22, 0.15, 10, wood)
	var band := tip
	band.a = PART
	for k in 3:
		_tube(m, PackedVector3Array([neck - lean * (0.15 + k * 0.32), neck - lean * (0.32 + k * 0.32)]), 0.20, 0.20, 10, band)
	var wide := lean.cross(flat).normalized()
	flat = wide.cross(lean).normalized()
	var steps := 11
	for s: float in [-1.0, 1.0]:
		for k in steps + 1:
			var t := float(k) / steps
			var w := 0.82 * pow(maxf(1.0 - pow(absf(2.0 * t - 1.08), 3.2), 0.0), 0.5) + 0.03
			w *= lerpf(0.72, 1.0, smoothstep(0.0, 0.7, t))
			var c := blade if t < 0.64 else tip
			c.a = PART
			var mid := neck + lean * (t * 3.2)
			for x: float in [-1.0, 0.0, 1.0]:
				m.put(mid + wide * w * x + flat * s * (0.14 if x == 0.0 else 0.0), (flat * s + wide * x * 0.5).normalized(), Vector2(x, t), c)
			if k > 0:
				var q := m.v.size() - 1
				m.quad(q, q - 1, q - 4, q - 3)
				m.quad(q - 1, q - 2, q - 5, q - 4)


# ---- a raft of bamboo --------------------------------------------------------------------------------------

static func _bamboo(home: Node3D, ramp: Dictionary) -> void:
	var c := _colors(ramp)
	var face: float = ramp["face"]
	var length: float = ramp["length"]
	var rows := _smooth(ramp, 2)
	var poles := int(round(face / POLE))
	var r := face / poles * 0.5
	var lashes := int(round(length / LASH))
	var gap := length / lashes
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + int(ramp["index"])
	var m := Mould.new()
	_face(m, rows, face, Color(1, 1, 1, FACE))
	_face(m, rows, face, Color(1, 1, 1, EDGE), 1, -r * 1.7)

	# every pole's own round ends
	for id in poles:
		var u := (id + 0.5) / poles
		var col := _pole_color(id, poles, c)
		for e in 2:
			var a: Dictionary = rows[0 if e == 0 else rows.size() - 1]
			var b: Dictionary = rows[1 if e == 0 else rows.size() - 2]
			var p := SurfCourse.face_point(a, face, u, -r - 0.015)
			var q := SurfCourse.face_point(b, face, u, -r - 0.015)
			var dir := (p - q).normalized()
			var reach := rng.randf_range(0.10, 0.42) if e == 0 else rng.randf_range(0.15, 0.75)
			_tube(m, PackedVector3Array([p - dir * 0.5, p + dir * reach]), r * 0.97, r * 0.97, 9, col, true, Color(0.25, 0.15, 0.06, PART), rng.randf_range(0.0, 1.0))
	# a thicker pole along each edge, set back so it never stands proud of the face
	var big := r * 1.25
	for e in 2:
		var pts := PackedVector3Array()
		for i in range(0, rows.size(), 2):
			var f: Dictionary = rows[i]
			pts.append(SurfCourse.face_point(f, face, float(e), -big - 0.05) + _up(f) * big * (0.75 if e == 1 else -0.75))
		var col: Color = WHITE if e == 0 else c["paint"]
		col.a = PART
		_tube(m, pts, big, big, 10, col, true, Color(0.25, 0.15, 0.06, PART))

	# at every lashing: ropes round the edge poles, a beam underneath, and a scaffold down to the sand
	var tops: Array = []
	var feet: Array = []
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in lashes:
		var at := (k + 0.5) * gap
		var i := _row_at(rows, at / length)
		var f: Dictionary = rows[i]
		var ahead := _ahead(rows, i, face, 0.5)
		var level := SurfCourse.dir(f["heading"])
		var toward: Vector3 = f["toward"]
		var edge := SurfCourse.bottom_y(f, face)
		for e in 2:
			var p := SurfCourse.face_point(f, face, float(e), -big - 0.05) + _up(f) * big * (0.75 if e == 1 else -0.75)
			_wrap(m, p, ahead, big, 4, 0.05)
		var deep := -r * 2.0 - 0.13
		_pole(m, SurfCourse.face_point(f, face, -0.07, deep - 0.12), SurfCourse.face_point(f, face, 1.06, deep - 0.12), 0.17, rng, true)
		# legs: one pair on each side of the raft
		var front := SurfCourse.face_point(f, face, 0.10, deep - 0.30)
		var back := SurfCourse.face_point(f, face, 0.94, deep - 0.30)
		var front_foot := _foot(front + toward * 0.25, edge)
		var back_foot := _foot(back + toward * 0.9, edge)
		_pole(m, front + Vector3.UP * 0.25, front_foot, 0.19, rng)
		_pole(m, back + Vector3.UP * 0.45, back_foot, 0.19, rng, true)
		_wrap(m, front, front - front_foot, 0.19, 4, 0.05)
		_wrap(m, back, back - back_foot, 0.19, 4, 0.05)
		# a cross in each frame
		_pole(m, front.lerp(front_foot, 0.15), back.lerp(back_foot, 0.80), 0.10, rng, true)
		_pole(m, front.lerp(front_foot, 0.80), back.lerp(back_foot, 0.35), 0.10, rng, true)
		_wrap(m, back.lerp(back_foot, 0.35), back - back_foot, 0.20, 3, 0.045)
		if k > 0:
			# and crosses from frame to frame, along the low side and the high side
			var a0: Vector3 = tops[k - 1][0]
			var a1: Vector3 = feet[k - 1][0]
			var b0: Vector3 = tops[k - 1][1]
			var b1: Vector3 = feet[k - 1][1]
			if k % 2 == 1:
				_pole(m, a0.lerp(a1, 0.1), front.lerp(front_foot, 0.85), 0.10, rng, true)
			else:
				_pole(m, a0.lerp(a1, 0.85), front.lerp(front_foot, 0.1), 0.10, rng, true)
			_pole(m, b0.lerp(b1, 0.1), back.lerp(back_foot, 0.6), 0.10, rng, true)
			_pole(m, b0.lerp(b1, 0.6), back.lerp(back_foot, 0.1), 0.10, rng, true)
		tops.append([front, back])
		feet.append([front_foot, back_foot])
		# palm leaves tied to the legs, well below the face
		for e in 2:
			if (k + e) % 2 == 1:
				continue
			var leg: Vector3 = front.lerp(front_foot, 0.16) if e == 0 else back.lerp(back_foot, 0.06)
			for j in 6:
				var yaw := Basis(Vector3.UP, TAU * j / 6.0 + rng.randf_range(-0.3, 0.3))
				# nothing may reach up through the raft, so leaves under it hang
				Flora._frond(leaves, leg, yaw, rng.randf_range(1.3, 1.9), rng.randf_range(-0.55, -0.15), 1.1, rng, rng.randf_range(0.2, 0.95), false)
			_wrap(m, leg, Vector3.UP, 0.22, 3, 0.05)

	# sticks along the ridge with a string of pennants
	var masts: Array = []
	for k in lashes + 1:
		var i := _row_at(rows, lerpf(0.06, 0.97, float(k) / lashes))
		var f: Dictionary = rows[i]
		var foot := SurfCourse.face_point(f, face, 1.0, -0.55) + _up(f) * 0.1
		var tip := foot + Vector3.UP * 2.3 + (f["toward"] as Vector3) * 0.25
		_pole(m, foot - Vector3.UP * 0.7, tip, 0.075, rng, true)
		masts.append(tip - Vector3.UP * 0.15)
	var flags := [c["paint"], WHITE, c["light"], c["deep"]]
	for k in lashes:
		var a: Vector3 = masts[k]
		var b: Vector3 = masts[k + 1]
		var line := PackedVector3Array()
		for j in 9:
			var t := j / 8.0
			line.append(a.lerp(b, t) + Vector3.DOWN * 0.55 * 4.0 * t * (1.0 - t))
		_tube(m, line, 0.022, 0.022, 4, Color(0.96, 0.88, 0.70, BACK))
		var wide := (b - a).normalized()
		var nrm := wide.cross(Vector3.UP).normalized()
		for j in 8:
			var p := line[j].lerp(line[j + 1], 0.5)
			var col: Color = flags[(j + k * 8) % 4]
			Flora._blade(leaves, [p, p + Vector3.DOWN * 0.34, p + Vector3.DOWN * 0.68], [0.27, 0.135, 0.004], wide, nrm, [col, col, col], [0.0, 0.25, 0.5])
	leaves.index()
	var mat := _material("res://shaders/bamboo.gdshader", ramp)
	mat.set_shader_parameter("poles", float(poles))
	mat.set_shader_parameter("lash", gap)
	_add(home, m.mesh(), mat)
	_add(home, leaves.commit(), Island.foliage(0.10, 1.9))


## The colour of one of the raft's poles. Kept in step with pole_paint() in the shader.
static func _pole_color(id: int, poles: int, c: Dictionary) -> Color:
	var u := (id + 0.5) / poles
	var col := BAMBOO.lerp(BAMBOO_GOLD, fmod(id * 0.618034, 1.0))
	if u < 0.085:
		col = WHITE
	elif absf(u - 0.60) < 0.17:
		col = c["light"]
	elif absf(u - 0.60) < 0.17 + 1.0 / poles or id % 3 == 0:
		col = c["paint"]
	return Color(col.r, col.g, col.b, PART)


## A loose bamboo pole from a to b.
static func _pole(m: Mould, a: Vector3, b: Vector3, radius: float, rng: RandomNumberGenerator, lid: bool = false) -> void:
	var col := BAMBOO.lerp(BAMBOO_GOLD, rng.randf())
	col.a = PART
	_tube(m, PackedVector3Array([a, b]), radius, radius * 1.06, 9, col, lid, Color(0.25, 0.15, 0.06, PART), rng.randf_range(0.0, 1.5))


# ---- a slab of sandstone --------------------------------------------------------------------------------------

static func _rock(home: Node3D, ramp: Dictionary) -> void:
	var face: float = ramp["face"]
	var rows := _smooth(ramp, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + int(ramp["index"])
	var rough := FastNoiseLite.new()
	rough.seed = 40 + int(ramp["index"])
	rough.frequency = 0.16
	rough.fractal_octaves = 2

	var deck := Mould.new()
	_face(deck, rows, face, Color(1, 1, 1, FACE))
	var mat := _material("res://shaders/rock_ramp.gdshader", ramp)
	mat.set_shader_parameter("cliff_albedo", load("res://art/textures/cliff_albedo.png"))
	mat.set_shader_parameter("cliff_normal", load("res://art/textures/cliff_normal.png"))
	_add(home, deck.mesh(), mat)

	# the body: from the sand on the far side, up over the ridge, and from the bottom edge down to the sand
	var far: Array[PackedVector3Array] = []
	var near: Array[PackedVector3Array] = []
	for f in rows:
		far.append(_far_side(f, ramp, rough))
		near.append(_near_side(f, ramp, rough))
	var body := Mould.new()
	_stone(body, far, rows, face)
	_stone(body, near, rows, face)
	for e in 2:
		_end_wall(body, rows, far, near, face, e, rough)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(body.mesh(), 0, Transform3D.IDENTITY)

	var green := SurfaceTool.new()
	green.begin(Mesh.PRIMITIVE_TRIANGLES)
	# boulders on the ridge, sunk into the back so none stands in front of the face
	var count := int(float(ramp["length"]) / 5.0)
	for k in count:
		var f: Dictionary = rows[_row_at(rows, lerpf(0.10, 0.93, (k + rng.randf_range(0.2, 0.8)) / count))]
		var size := rng.randf_range(1.3, 2.7)
		var at := SurfCourse.face_point(f, face, 1.0, -size * 0.62) + _up(f) * size * rng.randf_range(0.05, 0.30)
		var turn := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(1.0, rng.randf_range(0.7, 1.0), 1.0) * size)
		st.append_from(Flora.rock(rng), 0, Transform3D(turn, at))
		for j in 2:
			green.append_from(Flora.grass(rng), 0, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.5)), at + Vector3(rng.randf_range(-0.3, 0.3), 0.40, rng.randf_range(-0.3, 0.3)) * size - _out(f) * 0.2))
	# and a few at the foot of the slab
	for k in 4:
		var i := _row_at(rows, lerpf(0.12, 0.92, (k + rng.randf()) / 4.0))
		var size := rng.randf_range(1.0, 2.2)
		st.append_from(Flora.rock(rng), 0, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size), near[i][-1] + Vector3.UP * 0.9))
	_add(home, st.commit(), Island.ground_material(0.0))

	_growth(green, rows, far, near, face, rng)
	green.index()
	_add(home, green.commit(), Island.foliage(0.10, 1.9))


## Ridge, ragged crown and far side of the slab at one frame, down into the sand.
static func _far_side(f: Dictionary, ramp: Dictionary, rough: FastNoiseLite) -> PackedVector3Array:
	var face: float = ramp["face"]
	var at: float = f["at"]
	var toward: Vector3 = f["toward"]
	var ridge := SurfCourse.face_point(f, face, f["top"])
	var up := _up(f)
	var out := _out(f)
	var ends := smoothstep(0.0, 6.0, at) * smoothstep(0.0, 4.0, float(ramp["length"]) - at)
	var peak := clampf(0.95 + 2.6 * rough.get_noise_1d(at * 2.2) + 2.0 * rough.get_noise_1d(at * 5.0 + 50.0), 0.15, 2.5) * lerpf(0.35, 1.0, ends)
	var pts := PackedVector3Array([ridge])
	for p: Array in [[0.45, 0.08], [0.95, 0.30], [1.0, 0.62], [0.45, 1.25]]:
		pts.append(ridge + up * peak * float(p[0]) - out * (float(p[1]) + 0.25 * absf(rough.get_noise_2d(at * 3.0, float(p[1]) * 20.0))))
	var start := pts[-1]
	var edge := SurfCourse.bottom_y(f, face)
	var ground := _ground(ridge + toward * 4.0, edge) - 0.9
	var n := 13
	for k in range(1, n + 1):
		var t := float(k) / n
		var y := lerpf(start.y, ground, t)
		var run := (start.y - y) * 0.40
		run += _ledges(at, y, rough) * smoothstep(0.0, 0.15, t)
		pts.append(Vector3(start.x, y, start.z) + toward * run)
	return pts


## From the bottom edge down: a worn lip, an undercut in its shade, and a steep wall into the sand.
static func _near_side(f: Dictionary, ramp: Dictionary, rough: FastNoiseLite) -> PackedVector3Array:
	var face: float = ramp["face"]
	var at: float = f["at"]
	var toward: Vector3 = f["toward"]
	var lip := SurfCourse.face_point(f, face, f["low"])
	var edge := lip.y
	var ground := _ground(lip, edge) - 0.9
	var pts := PackedVector3Array([lip, lip - _up(f) * 0.16 - _out(f) * 0.07, lip - _up(f) * 0.20 - _out(f) * 0.38])
	var start := pts[-1]
	var n := 10
	for k in range(1, n + 1):
		var t := float(k) / n
		var y := lerpf(start.y, ground, t)
		# hollow near the top, flaring a little at the foot
		var run := 0.75 * sin(PI * minf(t * 1.25, 1.0)) - 0.9 * t * t
		run -= _ledges(at + 90.0, y, rough) * 0.55 * smoothstep(0.0, 0.25, t)
		pts.append(Vector3(start.x, y, start.z) + toward * run)
	return pts


## How far the rock sticks out at a height: harder layers stand out as ledges, and the whole face is lumpy.
static func _ledges(at: float, y: float, rough: FastNoiseLite) -> float:
	var layer := y * 0.62 + rough.get_noise_2d(at * 0.5, y * 0.5) * 1.1
	var step := smoothstep(0.30, 0.52, fposmod(layer, 1.0)) * (1.0 - smoothstep(0.80, 1.0, fposmod(layer, 1.0)))
	return step * 0.55 + rough.get_noise_2d(at * 1.3, y * 1.1) * 1.5 + rough.get_noise_2d(at * 4.0, y * 3.0 + 70.0) * 0.30


## Skins rows of points with stone. Colour r is how much sky a point sees, g is sand, as on the island.
static func _stone(m: Mould, lines: Array[PackedVector3Array], rows: Array, face: float) -> void:
	var wide := lines[0].size()
	var first := m.v.size()
	for i in lines.size():
		var middle := SurfCourse.face_point(rows[i], face, 0.55, -2.0)
		for k in wide:
			var p := lines[i][k]
			var a := lines[mini(i + 1, lines.size() - 1)][k] - lines[maxi(i - 1, 0)][k]
			var b := lines[i][mini(k + 1, wide - 1)] - lines[i][maxi(k - 1, 0)]
			var nrm := a.cross(b).normalized()
			var away := p - middle
			away.y *= 0.3
			if nrm.dot(away) < 0.0:
				nrm = -nrm
			var t := float(k) / (wide - 1)
			m.put(p, nrm, Vector2.ZERO, Color(lerpf(0.72, 0.42, t) + 0.15 * nrm.y, 0.9 if k == wide - 1 else 0.0, 0.0, 1.0))
			if i > 0 and k > 0:
				var q := first + i * wide + k
				m.quad(q, q - 1, q - wide - 1, q - wide)


## Closes one end of the slab: a rough wall between the near side and the far side, level by level.
static func _end_wall(m: Mould, rows: Array, far: Array[PackedVector3Array], near: Array[PackedVector3Array], face: float, e: int, rough: FastNoiseLite) -> void:
	var i := 0 if e == 0 else rows.size() - 1
	var f: Dictionary = rows[i]
	var away := SurfCourse.dir(f["heading"]) * (-1.0 if e == 0 else 1.0)
	# both outlines run from the crown down to the sand
	var crown := 0
	for k in far[i].size():
		if far[i][k].y > far[i][crown].y:
			crown = k
	var left := PackedVector3Array()
	for k in range(crown, 0, -1):
		left.append(far[i][k])
	left.append(far[i][0])
	left.append_array(near[i])
	var right := far[i].slice(crown)
	var lip := near[i][0].y
	var top := right[0].y
	var bottom := minf(left[-1].y, right[-1].y)
	# a level at every point of both outlines, so the wall meets its neighbours without a crack
	var levels := PackedFloat32Array()
	for p in left:
		levels.append(maxf(p.y, bottom))
	for p in right:
		levels.append(maxf(p.y, bottom))
	for k in range(1, 7):
		levels.append(lerpf(far[i][0].y, lip, k / 7.0))
	levels.sort()
	levels.reverse()
	var wide := 9
	var sheet: Array[PackedVector3Array] = []
	for y in levels:
		var a := _at_height(left, y)
		var b := _at_height(right, y)
		var line := PackedVector3Array()
		for k in wide + 1:
			var t := float(k) / wide
			var p := a.lerp(b, t)
			# the wall bulges in the middle and leans back a little at the top, clear of landing riders
			var bulge := (_ledges(t * 6.0 + i, y, rough) - 0.15) * 0.8 - 0.5 * smoothstep(bottom, top, y) * (1.0 if e == 0 else 0.0)
			line.append(p + away * bulge * minf(smoothstep(0.0, 0.25, t), smoothstep(1.0, 0.8, t)) * minf(a.distance_to(b) * 0.3, 1.0))
		sheet.append(line)
	for k in sheet.size():
		for j in wide + 1:
			var x := sheet[k][mini(j + 1, wide)] - sheet[k][maxi(j - 1, 0)]
			var y := sheet[mini(k + 1, sheet.size() - 1)][j] - sheet[maxi(k - 1, 0)][j]
			var nrm := x.cross(y)
			nrm = nrm.normalized() if nrm.length() > 0.0001 else away
			if nrm.dot(away) < 0.0:
				nrm = -nrm
			m.put(sheet[k][j], nrm, Vector2.ZERO, Color(lerpf(0.72, 0.45, float(k) / sheet.size()), 0.9 if k == sheet.size() - 1 else 0.0, 0.0, 1.0))
			if k > 0 and j > 0:
				var q := m.v.size() - 1
				m.quad(q, q - 1, q - wide - 2, q - wide - 1)


## Where a line that runs downwards passes a height. Beyond its ends, the end itself.
static func _at_height(line: PackedVector3Array, y: float) -> Vector3:
	if y >= line[0].y:
		return line[0]
	for k in line.size() - 1:
		if y >= line[k + 1].y:
			return line[k].lerp(line[k + 1], clampf((line[k].y - y) / maxf(line[k].y - line[k + 1].y, 0.001), 0.0, 1.0))
	return line[-1]


## Grass on the ridge and ledges, vines over the lip and down the back, and flowers among them.
static func _growth(st: SurfaceTool, rows: Array, far: Array[PackedVector3Array], near: Array[PackedVector3Array], face: float, rng: RandomNumberGenerator) -> void:
	var blooms := [Color(1.0, 0.25, 0.45), Color(1.0, 0.80, 0.15), Color(1.0, 0.45, 0.70), Color(1.0, 0.97, 0.92)]
	var n := rows.size()
	for k in 14:
		var i := rng.randi_range(2, n - 3)
		var f: Dictionary = rows[i]
		var at := far[i][rng.randi_range(2, 4)] - _out(f) * 0.12
		st.append_from(Flora.grass(rng), 0, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.4)), at))
	var vines := SurfaceTool.new()
	vines.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 12:
		_vine(vines, far[rng.randi_range(2, n - 3)], 3, rng.randi_range(5, 9), 1.0, rng, blooms[rng.randi() % 4])
	for k in 11:
		var i := clampi(int((k + rng.randf()) / 11.0 * n), 2, n - 3)
		_vine(vines, near[i], 1, rng.randi_range(4, 8), 1.0, rng, blooms[rng.randi() % 4])
	vines.index()
	st.append_from(vines.commit(), 0, Transform3D.IDENTITY)


## A leafy vine that hangs down a column of the rock, from point a, `drop` points long.
static func _vine(st: SurfaceTool, col: PackedVector3Array, a: int, drop: int, size: float, rng: RandomNumberGenerator, bloom: Color) -> void:
	var path := PackedVector3Array()
	var last := mini(a + drop, col.size() - 2)
	var outward := Vector3(col[-1].x - col[0].x, 0.0, col[-1].z - col[0].z).normalized()
	if a == 1:       # the near side faces back towards the rider
		outward = -Vector3(col[2].x - col[0].x, 0.0, col[2].z - col[0].z).normalized()
	var hang := col[a]
	for k in range(a, last + 1):
		# it hangs straight, except where the rock pushes it out
		var p := col[k]
		if (p - hang).dot(outward) > 0.0:
			hang = p
		path.append(Vector3(hang.x, p.y, hang.z) + outward * (0.10 if a == 1 else 0.28))
	var across := outward.cross(Vector3.UP)
	for k in path.size() - 1:
		var seg := path[k].distance_to(path[k + 1])
		Flora._blade(st, [path[k], path[k + 1]], [0.025, 0.025], across, outward, [Flora.LEAF_DARK, Flora.LEAF_DARK], [0.1, 0.1])
		var leaves := maxi(int(seg / 0.14), 1)
		for j in leaves:
			var p := path[k].lerp(path[k + 1], (j + 0.5) / leaves)
			var s := 1.0 if (j + k) % 2 == 0 else -1.0
			var dir := (across * s * rng.randf_range(0.5, 1.0) + Vector3.DOWN * 0.7 + outward * rng.randf_range(0.2, 0.6)).normalized()
			var len := rng.randf_range(0.22, 0.36) * size
			var c := Flora.LEAF.lerp(Flora.LEAF_LIGHT, rng.randf())
			Flora._blade(st, [p, p + dir * len * 0.5, p + dir * len], [0.02, len * 0.36, 0.004], dir.cross(outward).normalized(), (outward + Vector3.UP * 0.5).normalized(), [c.darkened(0.3), c, c.lightened(0.12)], [0.1, 0.2, 0.3])
		if rng.randf() < 0.45:
			Flora.hibiscus(st, path[k] + outward * 0.10 + across * rng.randf_range(-0.15, 0.15), (outward + Vector3.UP * 0.3).normalized(), rng.randf_range(0.20, 0.30) * size, bloom)
