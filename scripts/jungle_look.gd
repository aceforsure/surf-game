class_name JungleLook
extends RefCounted
## What the ramps of Lost Canopy look like: roots, giant leaves, stone snakes, logs, temple walls and bounce
## mushrooms, with what holds them up, and the things that stand in the way. Visual only.

const RIGHT_MARK := Color(1.0, 0.46, 0.06)     # hold D
const LEFT_MARK := Color(0.05, 0.85, 0.80)     # hold A
const STONE_DARK := Color(0.19, 0.21, 0.16)
const STONE_LIGHT := Color(0.64, 0.61, 0.46)

static var _mats: Dictionary = {}


# ---- materials ------------------------------------------------------------------------------------

static func _shader(key: String, file: String, params: Dictionary) -> ShaderMaterial:
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % file) as Shader
		m.set_shader_parameter("noise", Island.noise_tex())
		for k in params:
			m.set_shader_parameter(k, params[k])
		_mats[key] = m
	return _mats[key]


static func _tex(file: String) -> Texture2D:
	return load("res://art/textures/%s.png" % file) as Texture2D


static func stone(blocks: Vector2 = Vector2.ZERO, moss: float = 0.5) -> ShaderMaterial:
	return _shader("stone%s%.2f" % [blocks, moss], "jungle_stone", {"tex": _tex("cliff_albedo"), "nrm": _tex("cliff_normal"), "dark": STONE_DARK, "light": STONE_LIGHT, "moss_amount": moss, "blocks": blocks})


static func bark(moss: float = 0.35, tone: float = 1.0) -> ShaderMaterial:
	return _shader("bark%.2f%.2f" % [moss, tone], "jungle_stone", {"tex": _tex("wood_albedo"), "nrm": _tex("cliff_normal"), "dark": Color(0.16, 0.10, 0.06) * tone, "light": Color(0.52, 0.37, 0.23) * tone, "moss_amount": moss, "scale": 0.3, "stretch": Vector3(1.0, 0.25, 1.0)})


static func glow(color: Color, energy: float = 1.6) -> StandardMaterial3D:
	var key := "glow%s%.2f" % [color.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


static func canopy(size: float = 0.24) -> ShaderMaterial:
	return _shader("canopy%.2f" % size, "canopy", {"leaves": _tex("leaves_albedo"), "size": size})


static func mark_of(ramp: Dictionary) -> Color:
	return RIGHT_MARK if float(ramp["side"]) > 0.0 else LEFT_MARK


# ---- small builders -------------------------------------------------------------------------------------

static func add(home: Node3D, mesh: Mesh, mat: Material, xform: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xform
	home.add_child(mi)
	return mi


static func block(home: Node3D, size: Vector3, xform: Transform3D, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return add(home, box, mat, xform)


static func tube(home: Node3D, pts: Array, sides: int, radius: Callable, mat: Material) -> MeshInstance3D:
	var st := Flora._start()
	JungleFlora.tube(st, pts, sides, radius)
	return add(home, Flora._finish(st, false), mat)


# ---- ramps ----------------------------------------------------------------------------------------------------

static func build(root: Node3D, ramp: Dictionary) -> void:
	var home := Node3D.new()
	home.name = "RampLook%d" % (int(ramp["index"]) + 1)
	root.add_child(home)
	if ramp["kind"] == "cap":
		_mushroom(home, ramp)
		return
	var frames: Array = ramp["frames"]
	var rows: Array[PackedVector3Array] = []
	for f in frames:
		rows.append(SurfCourse.section(f, ramp))
	add(home, RampLook._sheet(frames, rows, 0, 1, ramp["face"]), _face(ramp))
	match ramp["kind"]:
		"leaf":
			_leaf(home, ramp, rows)
		"stone":
			_body(home, frames, rows, stone(Vector2(2.4, 1.3), 0.55))
			_pillars(home, ramp, rows)
		"snake":
			_body(home, frames, rows, stone(Vector2.ZERO, 0.35))
			_pillars(home, ramp, rows)
			_snake(home, ramp)
		_:
			_body(home, frames, rows, bark(0.5))
			_roots(home, ramp, rows)
	if not (ramp["block"] as Dictionary).is_empty():
		_blocker(home, ramp)
	MapKit.merge_meshes(home, 1000.0)


static func _face(ramp: Dictionary) -> ShaderMaterial:
	var kind: int = {"leaf": 0, "snake": 1, "stone": 2}.get(ramp["kind"], 3)
	var colors: Array = [
		[Color(0.13, 0.50, 0.13), Color(0.46, 0.80, 0.20)], [Color(0.10, 0.42, 0.20), Color(0.34, 0.62, 0.22)],
		[Color(0.24, 0.26, 0.20), Color(0.70, 0.67, 0.52)], [Color(0.20, 0.12, 0.07), Color(0.62, 0.44, 0.27)]][kind]
	return _shader("face%d%s%.1f%.1f" % [kind, mark_of(ramp).to_html(), ramp["face"], ramp["length"]], "jungle_ramp", {
		"kind": kind, "face": ramp["face"], "len": ramp["length"], "a": colors[0], "b": colors[1], "mark": mark_of(ramp),
		"tex": _tex("wood_albedo" if kind == 3 else "cliff_albedo")})


static func _body(home: Node3D, frames: Array, rows: Array[PackedVector3Array], mat: Material) -> void:
	add(home, RampLook._sheet(frames, rows, 2, 1, 0.5), mat)
	if rows[0].size() == 3 and rows[-1].size() == 3:
		add(home, RampLook._caps(rows), mat)


## A stalk from the ground that carries the leaf along its middle, like the rib of a banana leaf.
static func _leaf(home: Node3D, ramp: Dictionary, _rows: Array[PackedVector3Array]) -> void:
	var rib: Array = []
	var frames: Array = ramp["frames"]
	for f in frames:
		rib.append(SurfCourse.face_point(f, ramp["face"], SurfCourse.REF_UP, -0.85))
	var green := _shader("stalk", "jungle_stone", {"tex": _tex("cliff_albedo"), "nrm": _tex("cliff_normal"), "dark": Color(0.16, 0.34, 0.08), "light": Color(0.50, 0.72, 0.22), "moss_amount": 0.2, "scale": 0.05})
	tube(home, rib, 8, func(i: int, _a: float) -> float: return 0.55 * (1.15 - float(i) / rib.size()), green)
	var start: Vector3 = rib[0]
	var back := -SurfCourse.dir(frames[0]["heading"])
	var out := (frames[0]["toward"] as Vector3) * 3.0
	var foot := Island.on_ground(start.x + back.x * 2.0 + out.x, start.z + back.z * 2.0 + out.z) + Vector3.DOWN
	var stalk: Array = []
	for i in 11:
		var t := i / 10.0
		stalk.append(foot.lerp(start, t) + back * 3.2 * sin(PI * t) * t)
	tube(home, stalk, 9, func(i: int, _a: float) -> float: return 1.15 - 0.055 * i, green)
	# a ring of smaller leaves where it grows out of the ground
	var rng := RandomNumberGenerator.new()
	rng.seed = 70 + int(ramp["index"])
	add(home, JungleFlora.banana(rng.randi()), Island.foliage(0.12, 1.4, 0.5), Transform3D(Basis.from_scale(Vector3.ONE * 1.5), foot + Vector3.UP))


## Temple pillars of stacked blocks, standing on a stepped foot.
static func _pillars(home: Node3D, ramp: Dictionary, rows: Array[PackedVector3Array]) -> void:
	var frames: Array = ramp["frames"]
	var mat := stone(Vector2(2.2, 1.1), 0.55)
	var every := 6
	for i in range(2, rows.size() - 1, every):
		var row: PackedVector3Array = rows[i]
		var top := row[1].lerp(row[0], 0.55)
		top = top.lerp(row[1].lerp(row[2], 0.55), 0.5)
		var ground := Island.height_at(top.x, top.z) - 1.0
		var basis := Basis(Vector3.UP, deg_to_rad(float(frames[i]["heading"])))
		var h := top.y - ground
		if h < 2.0:
			continue
		block(home, Vector3(2.6, h, 2.2), Transform3D(basis, Vector3(top.x, ground + h * 0.5, top.z)), mat)
		block(home, Vector3(4.6, 1.1, 3.4), Transform3D(basis, top + Vector3.DOWN * 0.7), mat)
		block(home, Vector3(3.6, 0.9, 2.9), Transform3D(basis, top + Vector3.DOWN * 1.7), mat)
		block(home, Vector3(4.4, 2.6, 4.0), Transform3D(basis, Vector3(top.x, ground + 1.3, top.z)), mat)


## Living roots that wind from the ramp down to the ground.
static func _roots(home: Node3D, ramp: Dictionary, rows: Array[PackedVector3Array]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + int(ramp["index"])
	var mat := bark(0.55)
	# one thick root lies along the far side, under the ridge
	var ridge: Array = []
	for row in rows:
		ridge.append((row[1] as Vector3).lerp(row[2], 0.10) + Vector3.DOWN * 0.9)
	tube(home, ridge, 9, func(i: int, a: float) -> float: return 0.85 + 0.16 * sin(i * 0.9) + 0.10 * sin(a * 3.0 + i * 0.5), mat)
	for i in range(1, rows.size() - 1, 5):
		var row: PackedVector3Array = rows[i]
		for k in 2:
			var top := row[1].lerp(row[0] if k == 0 else row[2], 0.72) + Vector3.DOWN * 0.3
			var away := (row[2] - row[0]) * Vector3(1.0, 0.0, 1.0)
			away = away.normalized() * (-1.0 if k == 0 else 1.0)
			if k == 0:
				top -= away * 1.2
			var foot := top + away * (0.4 if k == 0 else 4.5) + Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0))
			foot = Island.on_ground(foot.x, foot.z) + Vector3.DOWN * 1.5
			if top.y - foot.y < 2.5:
				continue
			var pts: Array = []
			var bend := Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
			for j in 9:
				var t := j / 8.0
				pts.append(top.lerp(foot, t) + bend * sin(t * 5.0) * 0.6)
			var r := rng.randf_range(0.42, 0.70)
			tube(home, pts, 8, func(j: int, a: float) -> float: return r * (0.9 + 0.12 * j * j / 16.0) * (1.0 + 0.10 * sin(a * 3.0 + j)), mat)


## The stone snake's head, past the end of its back and well clear of the line you fly.
static func _snake(home: Node3D, ramp: Dictionary) -> void:
	var f: Dictionary = (ramp["frames"] as Array)[-1]
	var fwd := SurfCourse.dir(f["heading"])
	var out: Vector3 = f["toward"]
	var at := SurfCourse.face_point(f, ramp["face"], 1.0) + out * 5.2 + Vector3.DOWN * 2.2 - fwd * 2.0
	var h := Node3D.new()
	h.transform = Transform3D(Basis(fwd.cross(Vector3.UP).normalized(), Vector3.UP, -fwd), at)
	home.add_child(h)
	var skin := stone(Vector2.ZERO, 0.45)
	var neck: Array = []
	for i in 9:
		var t := i / 8.0
		neck.append(Vector3(0.0, -4.0 + 5.0 * sin(t * PI * 0.5), 13.0 - 13.0 * t))
	tube(h, neck, 12, func(i: int, _a: float) -> float: return 1.2 + 0.13 * i, skin)
	var st := Flora._start()
	for part: Array in [[Vector3(0.0, 1.5, -3.2), Vector3(2.5, 1.5, 4.0)], [Vector3(0.0, 1.3, -6.0), Vector3(1.9, 1.05, 2.3)], [Vector3(0.0, -0.3, -4.4), Vector3(1.9, 0.6, 3.6)], [Vector3(-1.5, 2.5, -2.8), Vector3(0.9, 0.7, 1.7)], [Vector3(1.5, 2.5, -2.8), Vector3(0.9, 0.7, 1.7)]]:
		_ellipsoid(st, part[0], part[1])
	add(h, Flora._finish(st, false), skin)
	for s: float in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		add(h, eye, glow(Color(1.0, 0.62, 0.08), 2.4), Transform3D(Basis.from_scale(Vector3(0.7, 0.9, 1.1)), Vector3(s * 2.1, 2.35, -4.2)))
		var fang := CylinderMesh.new()
		fang.top_radius = 0.24
		fang.bottom_radius = 0.02
		fang.height = 1.3
		add(h, fang, glow(Color(1.0, 0.95, 0.82), 0.1), Transform3D(Basis.IDENTITY, Vector3(s * 1.1, 0.35, -7.0)))


static func _ellipsoid(st: SurfaceTool, c: Vector3, r: Vector3, sides: int = 18, rings: int = 10) -> void:
	for j in rings:
		for i in sides:
			for k: Array in [[i, j], [i, j + 1], [i + 1, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]:
				var b := PI * float(k[1]) / rings
				var a := TAU * float(k[0]) / sides
				var d := Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
				st.set_normal((d / r).normalized())
				st.set_color(Color.WHITE)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(c + d * r)


# ---- the bounce mushroom ------------------------------------------------------------------------------------

const CAP_R := 6.2

## The mushroom stands so that its top is where the planned flight meets it.
static func _mushroom(home: Node3D, ramp: Dictionary) -> void:
	var top: Vector3 = ramp["exit_pos"] + Vector3.DOWN * 0.9
	var ground := Island.on_ground(top.x, top.z) + Vector3.DOWN
	var tall := CAP_R * 0.42
	var stem: Array = []
	for i in 11:
		var t := i / 10.0
		stem.append(ground.lerp(top - Vector3.UP * tall, t) + Vector3(1.0, 0.0, 0.6) * sin(t * PI) * 0.9)
	var pale := glow(Color(0.96, 0.88, 0.72), 0.12)
	tube(home, stem, 18, func(i: int, a: float) -> float: return 1.7 + 1.3 * exp(-i * 0.7) + 0.08 * sin(a * 8.0) + 0.5 * exp(-(10 - i) * 1.2), pale)
	var st := Flora._start()
	JungleFlora.dome(st, top - Vector3.UP * tall, CAP_R, 0.42, Color(1.0, 0.16, 0.34), 40, 9)
	add(home, Flora._finish(st, false), _shader("cap", "glow_plant", {}))
	var ring := TorusMesh.new()
	ring.inner_radius = CAP_R * 0.88
	ring.outer_radius = CAP_R * 1.03
	add(home, ring, glow(Color(0.10, 1.0, 0.85), 1.6), Transform3D(Basis.from_scale(Vector3(1.0, 0.5, 1.0)), top - Vector3.UP * tall))
	for i in 17:
		var a := i * 2.4
		var t := 0.16 + 0.74 * i / 17.0
		var d := Vector3(cos(a) * sin(t * PI * 0.5) * CAP_R, (cos(t * PI * 0.5) - 1.0) * tall, sin(a) * sin(t * PI * 0.5) * CAP_R)
		var n := Vector3(d.x / CAP_R * 0.42, cos(t * PI * 0.5), d.z / CAP_R * 0.42).normalized()
		var x := n.cross(Vector3.FORWARD).normalized()
		var z := 0.42 + 0.42 * fposmod(i * 0.37, 1.0)
		var dot := SphereMesh.new()
		dot.radial_segments = 16
		dot.rings = 6
		add(home, dot, glow(Color(1.0, 0.97, 0.84), 0.55), Transform3D(Basis(x * z * 2.0, n * 0.22, x.cross(n) * z * 2.0), top + d))
	var lamp := OmniLight3D.new()
	lamp.position = top - Vector3.UP * (tall + 2.5)
	lamp.light_color = Color(0.35, 1.0, 0.85)
	lamp.light_energy = 2.0
	lamp.omni_range = 15.0
	home.add_child(lamp)


## The area that throws you on. Generous, because you see the top from the side as you fly in.
static func bounce_area(root: Node3D, ramp: Dictionary) -> Area3D:
	return MapKit.trigger(root, Vector3(11.0, 3.4, 11.0), (ramp["exit_pos"] as Vector3) + Vector3.DOWN * 0.6)


# ---- what stands in the way -------------------------------------------------------------------------------------

static func _blocker(home: Node3D, ramp: Dictionary) -> void:
	var kind: String = ramp["block"]["kind"]
	var at := Blockers.place(ramp)
	var basis := Basis(at["up"], at["off"], (at["up"] as Vector3).cross(at["off"]))
	var h := Node3D.new()
	h.transform = Transform3D(basis, at["mid"])
	home.add_child(h)
	var mark := mark_of(ramp)
	match kind:
		"slit":
			for p: Array in Blockers.parts(kind, at):
				var size := Vector3(float(p[1]) - float(p[0]), float(p[3]) - float(p[2]), Blockers.DEPTH)
				block(h, size, Transform3D(Basis.IDENTITY, Vector3((float(p[0]) + float(p[1])) * 0.5, (float(p[2]) + float(p[3])) * 0.5, 0.0)), stone(Vector2(2.0, 1.0), 0.45))
			var o := Blockers.opening(Blockers.SLIT_ROOM, Blockers.AIM["slit"])
			for z: float in [-1.0, 1.0]:
				for side: float in [o.x - 0.18, o.y + 0.18]:
					block(h, Vector3(0.30, 3.9, 0.10), Transform3D(Basis.IDENTITY, Vector3(side, 1.95, z * (Blockers.DEPTH * 0.5 + 0.03))), glow(mark, 1.5))
				block(h, Vector3(o.y - o.x + 0.66, 0.30, 0.10), Transform3D(Basis.IDENTITY, Vector3((o.x + o.y) * 0.5, 4.05, z * (Blockers.DEPTH * 0.5 + 0.03))), glow(mark, 1.5))
				var sun := CylinderMesh.new()
				sun.top_radius = 0.95
				sun.bottom_radius = 0.95
				sun.height = 0.12
				add(h, sun, glow(Color(1.0, 0.78, 0.18), 1.0), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3((o.x + o.y) * 0.5, 5.9, z * (Blockers.DEPTH * 0.5 + 0.04))))
		"trunk":
			var from := Blockers.TRUNK_FROM
			var to: float = float(at["high"]) + 24.0
			_fallen(h, from, to, 1.3, 1.45, mark, 5)
		"stump":
			_fallen(h, Blockers.STUMP_TO, float(at["low"]) - 24.0, 1.3, 1.45, mark, 8)


## A fallen tree along the face's own up direction, with a painted ring at the end you pass.
static func _fallen(h: Node3D, from: float, to: float, off: float, r: float, mark: Color, seed_value: int) -> void:
	var pts: Array = []
	for i in 17:
		var t := i / 16.0
		pts.append(Vector3(lerpf(from, to, t), off + 0.25 * sin(t * 7.0) * t, 0.3 * sin(t * 5.0) * t))
	var sign_x := signf(to - from)
	tube(h, pts, 16, func(i: int, a: float) -> float: return r * (1.0 + 0.025 * i) * (1.0 + 0.05 * sin(a * 5.0 + i)), bark(0.6))
	var end := CylinderMesh.new()
	end.top_radius = r
	end.bottom_radius = r
	end.height = 0.06
	add(h, end, glow(Color(0.86, 0.64, 0.38), 0.10), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(from, off, 0.0)))
	var ring := TorusMesh.new()
	ring.inner_radius = r * 0.97
	ring.outer_radius = r * 1.14
	add(h, ring, glow(mark, 1.6), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(from + sign_x * 0.35, off, 0.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in 3:
		var fern := add(h, Flora.fern(rng), Island.foliage(0.12, 1.7), Transform3D(Basis.IDENTITY, Vector3(from + sign_x * (2.4 + i * 2.1), off + r * 0.9, rng.randf_range(-0.5, 0.5))))
		fern.basis = Basis(Vector3.BACK, 0.0)


## The two stone heads that close in. They hang on the areas that move, so they move along.
static func jaws(jaw: Dictionary, mark: Color) -> void:
	for i in 2:
		var area: Node3D = jaw["areas"][i]
		var s := 1.0 if i == 0 else -1.0          # towards the opening
		var mat := stone(Vector2(1.5, 1.25), 0.35)
		block(area, Vector3(4.5, 5.0, Blockers.DEPTH + 0.5), Transform3D.IDENTITY, mat)
		block(area, Vector3(5.2, 1.0, Blockers.DEPTH + 1.1), Transform3D(Basis.IDENTITY, Vector3(-s * 0.3, 2.7, 0.0)), mat)
		for z: float in [-1.0, 1.0]:
			var face := z * (Blockers.DEPTH * 0.5 + 0.28)
			# one eye under a heavy brow, and a broad nose, on each side you can see
			block(area, Vector3(1.5, 0.85, 0.14), Transform3D(Basis(Vector3.BACK, -s * 0.30), Vector3(s * 0.7, 1.05, face)), glow(Color(1.0, 0.25, 0.08), 2.4))
			block(area, Vector3(0.45, 0.45, 0.20), Transform3D(Basis.IDENTITY, Vector3(s * 0.95, 1.0, face)), glow(Color(0.10, 0.03, 0.02), 0.0))
			block(area, Vector3(2.6, 0.55, 0.50), Transform3D(Basis(Vector3.BACK, -s * 0.30), Vector3(s * 0.55, 1.78, face)), mat)
			block(area, Vector3(0.9, 1.3, 0.7), Transform3D(Basis.IDENTITY, Vector3(s * 1.8, -0.1, face * 0.95)), mat)
			block(area, Vector3(1.9, 0.35, 0.16), Transform3D(Basis.IDENTITY, Vector3(s * 0.7, -1.45, face)), glow(Color(1.0, 0.55, 0.12), 1.2))
		for k in 5:
			var tooth := PrismMesh.new()
			tooth.size = Vector3(0.8, 0.55, Blockers.DEPTH + 0.3)
			add(area, tooth, glow(mark, 0.9), Transform3D(Basis(Vector3.BACK, -s * PI * 0.5), Vector3(s * 2.45, -1.9 + k * 0.95, 0.0)))
