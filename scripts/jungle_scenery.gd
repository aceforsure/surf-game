class_name JungleScenery
extends RefCounted
## The big things of Lost Canopy: the tree village at the start, the hollow log you fly through, the temple,
## and the stone god whose mouth is the finish. Visual only, except for the two decks.

const IDOL_SIZE := 1.75
const IDOL_AT := 38.0              # m past the planned landing
const HOLLOW := [6, 7]             # indices of the two ramps inside the hollow log
const HOLLOW_R := 14.5

# circles no tree may stand in: Vector3(x, z, radius)
static var clear: Array = []


static func build(root: Node3D, course: Dictionary) -> Dictionary:
	var home := Node3D.new()
	home.name = "Scenery"
	root.add_child(home)
	clear = []
	_village(root, home, float(course["start_top"]))
	_hollow_log(home, course["ramps"])
	_temples(home, course["ramps"])
	var finish := _finish(root, home, course)
	MapKit.merge_meshes(home, 120.0)
	return finish


# ---- start ------------------------------------------------------------------------------------------------

static func _village(root: Node3D, home: Node3D, top: float) -> void:
	Scenery._deck(root, home, Transform3D(Basis.IDENTITY, Vector3(0.0, top, 0.0)), Vector3(10.0, 0.5, SurfCourse.START_TOP_DECK * 2.0))
	var gate := SurfCourse.START_GATE
	Scenery._gate(home, Transform3D(Basis.IDENTITY, Vector3((gate.x + gate.y) * 0.5, top, -SurfCourse.START_TOP_DECK + 0.15)), (gate.y - gate.x) * 0.5 + 0.3, 5.0, "LOST CANOPY", Color(1.0, 0.84, 0.25), Color(0.10, 0.36, 0.14))
	for rail in SurfCourse.start_rails(top):
		Scenery._rail(home, rail[0], rail[1])
	for sx: float in [-4.6, 4.6]:
		for z: float in [6.4, 1.0]:
			_lantern(home, Vector3(sx, top + 1.5, z))
	BeachProps.surfboard(home, Vector3(-3.9, top, 3.6), 0.4, Color(0.35, 0.75, 0.15))
	BeachProps.surfboard(home, Vector3(3.9, top, 4.4), -0.6, Color(1.0, 0.75, 0.10))
	# the village hangs in the trees round the deck: [trunk x, z, radius, platform heights]
	var posts: Array = [[0.0, 16.5, 3.4, [0.0]], [-23.0, 9.0, 2.6, [1.5, -7.0]], [22.0, 6.0, 2.8, [-1.5, 6.5]], [-25.0, -24.0, 2.5, [-4.0]], [27.0, -26.0, 2.6, [-6.0, 2.0]]]
	var spots: Array = []
	for i in posts.size():
		var p: Array = posts[i]
		var foot := Island.on_ground(p[0], p[1])
		clear.append(Vector3(p[0], p[1], 15.0))
		_trunk(home, foot, top + 26.0 + i * 3.0, p[2], 500 + i)
		for k in (p[3] as Array).size():
			var at := Vector3(p[0], top + float(p[3][k]), p[1])
			_platform(home, at, float(p[2]) + 4.0)
			spots.append(at)
			if i > 0:
				var turn := atan2(-at.x, -at.z) + (0.9 if k == 0 else -0.9)
				var hut := at + Basis(Vector3.UP, turn) * Vector3(0.0, 0.0, -(float(p[2]) + 1.9))
				_hut(home, hut, 2.3 - k * 0.3, atan2(-hut.x, -hut.z))
			for a in 5:
				var q := Basis(Vector3.UP, TAU * a / 5.0) * Vector3(0.0, 0.0, float(p[2]) + 3.6)
				_lantern(home, at + q + Vector3.UP * 1.3)
	for pair: Array in [[0, 1], [0, 3], [1, 5], [3, 6]]:
		_bridge(home, spots[pair[0]], spots[pair[1]])


static func _trunk(home: Node3D, foot: Vector3, top: float, r: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var h := top - foot.y
	var turn := rng.randf() * TAU
	var pts: Array = []
	for i in 23:
		var t := pow(i / 22.0, 1.6)
		pts.append(foot + Vector3(0.0, -2.0 + t * (h + 2.0), 0.0))
	JungleLook.tube(home, pts, 36, func(i: int, a: float) -> float:
		var y: float = (pts[i] as Vector3).y - foot.y
		return r * (1.0 - 0.25 * y / h) * (1.0 + 0.04 * sin(a * 9.0)) + r * 2.0 * exp(-maxf(y, 0.0) / (r * 2.2)) * pow(cos((a + turn) * 6.0) * 0.5 + 0.5, 3.0), JungleLook.bark(0.4))
	var crown := Flora._start()
	var vines := Flora._start()
	var middle := Vector3(foot.x, top, foot.z)
	for b in 8:
		var a := TAU * b / 8.0 + rng.randf_range(-0.3, 0.3)
		var l := r * rng.randf_range(3.6, 5.6)
		var tip := middle + Vector3(cos(a) * l, l * 0.30, sin(a) * l)
		var limb := JungleFlora.curve(middle, tip, Vector3.UP * l * 0.08, 5)
		JungleLook.tube(home, limb, 7, func(i: int, _a: float) -> float: return r * 0.30 * (1.0 - i / 6.0) + 0.1, JungleLook.bark(0.5))
		var s := r * rng.randf_range(2.2, 3.0)
		JungleFlora.lump(crown, tip, Vector3(s, s * 0.55, s), middle, r * 7.0, seed_value * 5 + b, JungleFlora.TINTS[b % 4], 14, 8)
		for k in 3:
			var hang := middle.lerp(tip, rng.randf_range(0.5, 1.0))
			JungleFlora.vine(vines, hang, hang - Vector3.UP * rng.randf_range(6.0, 17.0), 0.0, rng)
	JungleLook.add(home, Flora._finish(crown, false), JungleLook.canopy())
	JungleLook.add(home, Flora._finish(vines, false), Island.foliage(0.30, 1.0, 0.5))


static func _platform(home: Node3D, at: Vector3, r: float) -> void:
	var wood := Materials.wood(Color(0.70, 0.52, 0.36))
	PropKit.part(home, "Floor", _round(r, 0.35), Transform3D(Basis.IDENTITY, at - Vector3.UP * 0.18), wood)
	PropKit.part(home, "Rim", _round(r + 0.18, 0.16), Transform3D(Basis.IDENTITY, at - Vector3.UP * 0.42), Materials.wood(Color(0.42, 0.28, 0.18)))
	for k in 16:
		var d := Basis(Vector3.UP, TAU * k / 16.0) * Vector3(0.0, 0.0, 1.0)
		if k % 2 == 0:
			PropKit.part(home, "Post", PropKit.cylinder(0.07, 0.08, 1.1), Transform3D(Basis.IDENTITY, at + d * (r - 0.2) + Vector3.UP * 0.5), wood)
			RampLook._beam(home, at + d * (r - 0.6) - Vector3.UP * 0.4, at + d * (r - 4.0) - Vector3.UP * 3.6, 0.17, JungleLook.bark(0.3))


static func _round(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 28
	return c


static func _hut(home: Node3D, at: Vector3, r: float, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	PropKit.part(home, "Wall", PropKit.cylinder(r, r, 2.3), Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.15), Materials.wood(Color(0.78, 0.58, 0.38)))
	var straw := PropKit.textured_mat(PropKit.thatch_texture(), Color(0.86, 0.68, 0.34), 0.95)
	for k in 3:
		var roof := CylinderMesh.new()
		roof.top_radius = r * (0.95 - 0.42 * k) if k < 2 else 0.05
		roof.bottom_radius = r * (1.45 - 0.42 * k)
		roof.height = 1.05
		roof.radial_segments = 20
		PropKit.part(home, "Roof", roof, Transform3D(Basis.IDENTITY, at + Vector3.UP * (2.5 + 0.75 * k)), straw)
	PropKit.part(home, "Door", PropKit.box(Vector3(0.9, 1.7, 0.1)), Transform3D(basis, at + basis * Vector3(0.0, 0.9, -r)), JungleLook.glow(Color(1.0, 0.66, 0.24), 1.6))
	for s: float in [-1.0, 1.0]:
		var side := basis * Basis(Vector3.UP, s * 0.95)
		PropKit.part(home, "Window", PropKit.box(Vector3(0.6, 0.6, 0.1)), Transform3D(side, at + side * Vector3(0.0, 1.35, -r)), JungleLook.glow(Color(1.0, 0.66, 0.24), 1.6))


static func _lantern(home: Node3D, at: Vector3) -> void:
	PropKit.part(home, "Lantern", PropKit.sphere(0.24), Transform3D(Basis.from_scale(Vector3(1.0, 1.25, 1.0)), at), JungleLook.glow(Color(1.0, 0.70, 0.25), 2.6))
	PropKit.part(home, "LanternPole", PropKit.cylinder(0.04, 0.05, 1.5), Transform3D(Basis.IDENTITY, at - Vector3.UP * 0.75), JungleLook.bark(0.2))


## A rope bridge that sags between two platforms.
static func _bridge(home: Node3D, a: Vector3, b: Vector3) -> void:
	var d: Vector3 = ((b - a) * Vector3(1.0, 0.0, 1.0)).normalized()
	var from := a + d * 6.6
	var to := b - d * 6.2
	var line := JungleFlora.curve(from, to, Vector3.DOWN * from.distance_to(to) * 0.06, int(from.distance_to(to) / 0.75))
	var side: Vector3 = d.cross(Vector3.UP)
	var wood := Materials.wood(Color(0.74, 0.55, 0.36))
	for p: Vector3 in line:
		PropKit.part(home, "Plank", PropKit.box(Vector3(1.9, 0.09, 0.52)), Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), p), wood)
	for s: float in [-1.0, 1.0]:
		var rope: Array = []
		for p: Vector3 in line:
			rope.append(p + side * s * 0.95 + Vector3.UP * 1.0)
		JungleLook.tube(home, rope, 5, func(_i: int, _a: float) -> float: return 0.05, JungleLook.bark(0.1, 1.4))


# ---- the hollow log ------------------------------------------------------------------------------------------

## A giant fallen tree, rotted open along its underside and with holes in its roof where the sun comes in.
static func _hollow_log(home: Node3D, ramps: Array) -> void:
	var raw: Array = []
	for i: int in HOLLOW:
		for f in ramps[i]["frames"]:
			raw.append((f["ref"] as Vector3) + Vector3.UP * 4.0)
		for p in SurfCourse.jump_line(ramps, i).slice(0, 100 if i == HOLLOW[0] else 3):
			raw.append((p["pos"] as Vector3) + Vector3.UP * 3.0)
	# evenly spaced, and smooth
	var line: Array = [raw[0] + ((raw[0] as Vector3) - raw[4]).normalized() * 7.0]
	for p: Vector3 in raw:
		if p.distance_to(line[-1]) > 2.4:
			line.append(p)
	for pass_no in 14:
		for i in range(1, line.size() - 1):
			line[i] = (line[i - 1] + line[i] * 2.0 + line[i + 1]) * 0.25
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.055
	var sides := 44
	var from := deg_to_rad(-38.0)
	var to := deg_to_rad(218.0)
	for shell in 2:
		var st := Flora._start()
		var grid: Array = []
		for i in line.size():
			var d: Vector3 = ((line[mini(i + 1, line.size() - 1)] as Vector3) - line[maxi(i - 1, 0)]).normalized()
			var side: Vector3 = d.cross(Vector3.UP).normalized()
			var up: Vector3 = side.cross(d).normalized()
			var flare := 1.0 + 0.10 * exp(-i * 0.5) + 0.10 * exp(-(line.size() - 1 - i) * 0.5)
			for s in sides + 1:
				var a := lerpf(from, to, float(s) / sides)
				var out: Vector3 = side * cos(a) + up * sin(a)
				var rough := 1.0 + 0.05 * sin(a * 13.0 + i * 0.12) + 0.07 * noise.get_noise_2d(i * 3.0, a * 30.0)
				grid.append([(line[i] as Vector3) + out * HOLLOW_R * flare * rough * (1.0 if shell == 0 else 1.085), -out if shell == 0 else out, a, i])
		for i in line.size() - 1:
			for s in sides:
				var q := i * (sides + 1) + s
				var mid_a: float = grid[q][2]
				# holes: rotten patches in the roof
				if noise.get_noise_2d(i * 5.5 + 300.0, mid_a * 26.0) > 0.20 and mid_a > 0.55 and mid_a < 2.6 and i > 2 and i < line.size() - 4:
					continue
				var order: Array = [q, q + sides + 1, q + 1, q + 1, q + sides + 1, q + sides + 2] if shell == 0 else [q, q + 1, q + sides + 1, q + 1, q + sides + 2, q + sides + 1]
				for k: int in order:
					st.set_normal(grid[k][1])
					st.set_color(Color.WHITE)
					st.set_uv(Vector2.ZERO)
					st.add_vertex(grid[k][0])
		st.index()
		st.generate_normals()
		var mat := JungleLook.bark(0.30, 1.25) if shell == 0 else JungleLook.bark(0.7)
		JungleLook.add(home, RampLook._face_outward(st.commit()), mat)
	# broken rims, so the log reads as thick wood
	for end in [0, line.size() - 1]:
		var d: Vector3 = ((line[mini(end + 1, line.size() - 1)] as Vector3) - line[maxi(end - 1, 0)]).normalized()
		var side: Vector3 = d.cross(Vector3.UP).normalized()
		var up: Vector3 = side.cross(d).normalized()
		var rim: Array = []
		for s in 37:
			var a := lerpf(from, to, s / 36.0)
			rim.append((line[end] as Vector3) + (side * cos(a) + up * sin(a)) * HOLLOW_R * 1.16 + d * 0.7 * sin(a * 9.0))
		JungleLook.tube(home, rim, 7, func(i: int, _a: float) -> float: return 1.05 + 0.3 * sin(i * 1.9), JungleLook.bark(0.65))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var vines := Flora._start()
	for k in 46:
		var i := rng.randi_range(0, line.size() - 1)
		var a := rng.randf_range(0.35, 2.8)
		var d: Vector3 = ((line[mini(i + 1, line.size() - 1)] as Vector3) - line[maxi(i - 1, 0)]).normalized()
		var side: Vector3 = d.cross(Vector3.UP).normalized()
		var p: Vector3 = (line[i] as Vector3) + (side * cos(a) + side.cross(d) * sin(a)) * HOLLOW_R * 0.99
		JungleFlora.vine(vines, p, p - Vector3.UP * rng.randf_range(1.5, 4.5), 0.0, rng, Color(1.0, 0.45, 0.75) if k % 4 == 0 else Color.TRANSPARENT)
	JungleLook.add(home, Flora._finish(vines, false), Island.foliage(0.20, 1.1, 0.5))
	for k in 7:
		var i := 3 + k * (line.size() - 7) / 6
		var d: Vector3 = ((line[i + 1] as Vector3) - line[i - 1]).normalized()
		var side: Vector3 = d.cross(Vector3.UP).normalized() * (1.0 if k % 2 == 0 else -1.0)
		var p: Vector3 = (line[i] as Vector3) + (side * 0.97 - Vector3.UP * 0.22) * HOLLOW_R
		JungleLook.add(home, JungleFlora.mushrooms(20 + k), JungleLook._shader("cap", "glow_plant", {}), Transform3D(Basis.from_scale(Vector3.ONE * 2.6), p))
		if k % 2 == 0:
			var lamp := OmniLight3D.new()
			lamp.position = p - side * 2.0 + Vector3.UP * 2.0
			lamp.light_color = [Color(0.3, 1.0, 0.85), Color(1.0, 0.6, 0.3)][(k / 2) % 2]
			lamp.light_energy = 2.4
			lamp.omni_range = 17.0
			home.add_child(lamp)


# ---- the temple ------------------------------------------------------------------------------------------------

static func _temples(home: Node3D, ramps: Array) -> void:
	# [ramp it is seen from, degrees off that ramp's heading, metres away, width, steps, step height]
	for t: Array in [[12, -32.0, 110.0, 62.0, 7, 6.2], [9, 20.0, 120.0, 40.0, 5, 5.0], [17, 20.0, 110.0, 46.0, 6, 5.4]]:
		var f: Dictionary = (ramps[t[0]]["frames"] as Array)[-1]
		var ref: Vector3 = f["ref"]
		var at := _clear_spot(ramps, ref, float(f["heading"]) + float(t[1]), t[2], float(t[3]) * 0.71 + 14.0)
		at.y = Island.height_at(at.x, at.z) - 5.0
		var yaw := atan2(ref.x - at.x, ref.z - at.z)
		_pyramid(home, at, t[3], t[4], t[5], yaw)
		clear.append(Vector3(at.x, at.z, float(t[3]) * 0.80))
	# broken columns along the way
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	var mat := JungleLook.stone(Vector2(1.6, 1.3), 0.5)
	for i in range(9, 18):
		var frames: Array = ramps[i]["frames"]
		for k in 3:
			var f: Dictionary = frames[int(frames.size() * (0.15 + 0.35 * k))]
			var s := 1.0 if (i + k) % 2 == 0 else -1.0
			var p: Vector3 = (f["ref"] as Vector3) + SurfCourse.right_of(f["heading"]) * s * rng.randf_range(16.0, 21.0)
			var g := Island.height_at(p.x, p.z)
			if g > float((f["ref"] as Vector3).y) + 4.0 or g < 1.5:
				continue
			var h := rng.randf_range(7.0, 22.0)
			clear.append(Vector3(p.x, p.z, 5.0))
			var basis := Basis(Vector3.UP, deg_to_rad(float(f["heading"])) + rng.randf_range(-0.2, 0.2)) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05))
			PropKit.part(home, "Column", PropKit.cylinder(1.25, 1.45, h + 2.0), Transform3D(basis, Vector3(p.x, g + h * 0.5 - 1.0, p.z)), mat)
			JungleLook.block(home, Vector3(3.6, 1.0, 3.6), Transform3D(basis, Vector3(p.x, g + h, p.z)), mat)
			JungleLook.block(home, Vector3(4.2, 1.6, 4.2), Transform3D(basis, Vector3(p.x, g + 0.4, p.z)), mat)


## The place nearest to the wanted one that keeps `room` metres from every ramp and flight.
static func _clear_spot(ramps: Array, from: Vector3, heading: float, away: float, room: float) -> Vector3:
	for k in 60:
		var turn := (k % 9 - 4) * 9.0
		var at := from + SurfCourse.dir(heading + turn) * (away + (k / 9) * 9.0)
		var free := INF
		for i in ramps.size():
			for f in ramps[i]["frames"]:
				free = minf(free, Vector2(at.x - f["ref"].x, at.z - f["ref"].z).length())
			for p in SurfCourse.jump_line(ramps, i):
				free = minf(free, Vector2(at.x - p["pos"].x, at.z - p["pos"].z).length())
		if free >= room and Island.height_at(at.x, at.z) > 6.0:
			return at
	return from + SurfCourse.dir(heading) * (away + 90.0)


static func _pyramid(home: Node3D, at: Vector3, w: float, steps: int, step_h: float, yaw: float) -> void:
	var mat := JungleLook.stone(Vector2(2.2, step_h * 0.25), 0.5)
	var here := Transform3D(Basis(Vector3.UP, yaw), at)
	# its foundation reaches down past the edge of any cliff it stands on
	JungleLook.block(home, Vector3(w, 46.0, w), here.translated_local(Vector3(0.0, -22.9, 0.0)), mat)
	for i in steps:
		var s := w * (1.0 - 0.72 * i / steps)
		JungleLook.block(home, Vector3(s, step_h, s), here.translated_local(Vector3(0.0, step_h * (i + 0.5), 0.0)), mat)
		JungleLook.block(home, Vector3(s + 0.8, step_h * 0.14, s + 0.8), here.translated_local(Vector3(0.0, step_h * (i + 0.96), 0.0)), mat)
	for i in steps * 6:
		var y := step_h * i / 6.0
		var z := w * 0.5 * (1.0 - 0.72 * (i / 6.0) / steps) + 1.4
		JungleLook.block(home, Vector3(w * 0.18, y + step_h * 0.17, z), here.translated_local(Vector3(0.0, (y + step_h * 0.17) * 0.5, z * 0.5)), mat)
	var top := step_h * steps
	var tw := w * 0.24
	for s: float in [-1.0, 1.0]:
		JungleLook.block(home, Vector3(tw * 0.28, 5.0, tw), here.translated_local(Vector3(s * tw * 0.36, top + 2.5, 0.0)), mat)
	JungleLook.block(home, Vector3(tw * 0.5, 5.0, tw * 0.3), here.translated_local(Vector3(0.0, top + 2.5, -tw * 0.3)), mat)
	JungleLook.block(home, Vector3(tw * 1.25, 1.3, tw * 1.25), here.translated_local(Vector3(0.0, top + 5.6, 0.0)), mat)
	JungleLook.block(home, Vector3(tw * 0.95, 2.6, tw * 0.5), here.translated_local(Vector3(0.0, top + 7.5, 0.0)), mat)
	JungleLook.block(home, Vector3(tw * 0.44, 3.6, 0.2), here.translated_local(Vector3(0.0, top + 1.8, tw * 0.05)), JungleLook.glow(Color(1.0, 0.62, 0.15), 2.2))
	JungleLook.block(home, Vector3(1.6, 1.6, 0.2), here.translated_local(Vector3(0.0, top + 7.6, tw * 0.25 + 0.06)), JungleLook.glow(Color(0.10, 0.95, 0.80), 2.0))


# ---- the finish ------------------------------------------------------------------------------------------------------

static func _finish(root: Node3D, home: Node3D, course: Dictionary) -> Dictionary:
	var at: Vector3 = course["finish"]
	var heading: float = course["finish_heading"]
	var fwd := SurfCourse.dir(heading)
	var size: Vector3 = SurfCourse.FINISH_SIZE
	var mid := at + fwd * (size.z * 0.5 - SurfCourse.FINISH_LEAD)
	var basis := Basis(Vector3.UP, deg_to_rad(heading))
	var mat := JungleLook.stone(Vector2(2.4, 2.4), 0.30)
	MapKit.box(root, Vector3(size.x, 3.0, size.z + 12.0), mid + fwd * 6.0 - Vector3.UP * 1.5, mat, basis)
	# a trail of light to the mouth
	for s: float in [-1.0, 1.0]:
		JungleLook.block(home, Vector3(0.5, 0.06, size.z), Transform3D(basis, mid + basis.x * s * 8.6 + Vector3.UP * 0.03), JungleLook.glow(Color(1.0, 0.70, 0.18), 1.6))
		for k in 5:
			var p := at + fwd * (-9.0 + k * 10.0) + basis.x * s * 10.2
			JungleLook.block(home, Vector3(1.5, 2.2, 1.5), Transform3D(basis, p + Vector3.UP * 1.1), mat)
			PropKit.part(home, "Fire", PropKit.sphere(0.55), Transform3D(Basis.from_scale(Vector3(1.0, 1.5, 1.0)), p + Vector3.UP * 2.8), JungleLook.glow(Color(1.0, 0.50, 0.10), 3.2))
	_idol(home, at + fwd * IDOL_AT - Vector3.UP * 1.0, basis)
	clear.append(Vector3(mid.x, mid.z, 24.0))
	var behind := at + fwd * (IDOL_AT + 14.0)
	clear.append(Vector3(behind.x, behind.z, 30.0))
	var area := MapKit.trigger(root, Vector3(size.x + 6.0, 9.0, size.z), mid + Vector3.UP * 4.0)
	area.basis = basis
	return {"area": area, "centre": mid}


static func _bump(x: float, y: float, cx: float, cy: float, rx: float, ry: float) -> float:
	return smoothstep(1.25, 0.75, pow(absf((x - cx) / rx), 3.0) + pow(absf((y - cy) / ry), 3.0))


static func _mouth(x: float, y: float) -> float:
	return pow(absf(x / 5.6), 4.0) + pow(absf((y - 4.6) / 3.9), 4.0)


## How far the face stands out at a point: brows, nose, cheeks and lips.
static func _relief(x: float, y: float) -> float:
	var d := 3.2 * (1.0 - pow(absf(x / 8.6), 4.0) * 0.9)
	d += 1.7 * _bump(absf(x), y, 3.5, 14.9, 3.4, 0.95) + 0.8 * _bump(x, y, 0.0, 15.2, 1.2, 1.3) - 1.5 * _bump(absf(x), y, 3.5, 12.4, 2.0, 1.35)
	d += 2.5 * _bump(x, y, 0.0, 11.3, 1.35 + 0.15 * (14.0 - y), 2.9) * clampf((14.6 - y) / 4.0, 0.25, 1.0) + 1.2 * _bump(absf(x), y, 5.2, 9.4, 1.7, 1.6)
	var m := _mouth(x, y)
	return d + 1.5 * smoothstep(1.9, 1.35, m) * smoothstep(0.7, 1.0, m) + _bump(x, y, 0.0, 17.8, 1.6, 1.1)


## The stone god: a face as tall as a house, with an open mouth to fly into.
static func _idol(home: Node3D, at: Vector3, basis: Basis) -> void:
	var h := Node3D.new()
	h.transform = Transform3D(basis.scaled(Vector3.ONE * IDOL_SIZE), at)
	home.add_child(h)
	var st := Flora._start()
	var nx := 100
	var ny := 116
	for j in ny:
		for i in nx:
			var q: Array = []
			for k: Array in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var x := -8.5 + 17.0 * (i + int(k[0])) / nx
				var y := 19.6 * (j + int(k[1])) / ny - 0.6
				q.append(Vector3(x, y, _relief(x, y)))
			var c: Vector3 = (q[0] + q[2]) * 0.5
			if _mouth(c.x, c.y) < 0.86:
				continue
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color.WHITE)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(q[k])
	st.index()
	st.generate_normals()
	var mat := JungleLook.stone(Vector2(5.4, 3.6), 0.42)
	JungleLook.add(h, st.commit(), mat)
	var word := Label3D.new()
	word.text = "FINISH"
	word.font_size = 200
	word.pixel_size = 0.0085
	word.outline_size = 40
	word.modulate = Color(1.0, 0.86, 0.35)
	word.outline_modulate = Color(0.10, 0.16, 0.06)
	word.position = Vector3(0.0, 17.4, 5.2)
	h.add_child(word)
	var amber := Color(1.0, 0.62, 0.16)
	for s: float in [-1.0, 1.0]:
		JungleLook.block(h, Vector3(3.4, 20.0, 6.5), Transform3D(Basis.IDENTITY, Vector3(s * 7.6, 9.0, -2.6)), mat)
		JungleLook.block(h, Vector3(2.0, 6.5, 2.6), Transform3D(Basis.IDENTITY, Vector3(s * 9.9, 11.5, -1.2)), mat)
		JungleLook.block(h, Vector3(1.3, 1.6, 1.8), Transform3D(Basis.IDENTITY, Vector3(s * 9.9, 7.6, -0.9)), JungleLook.glow(amber, 0.9))
		var eye := SphereMesh.new()
		JungleLook.add(h, eye, JungleLook.glow(Color(0.15, 1.0, 0.75), 2.6), Transform3D(Basis.from_scale(Vector3(2.9, 1.7, 1.4)), Vector3(s * 3.5, 12.35, 1.9)))
	JungleLook.block(h, Vector3(13.0, 9.5, 5.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 14.7, -3.0)), mat)
	# behind the teeth: a hall lit by fire
	JungleLook.block(h, Vector3(13.0, 11.0, 0.6), Transform3D(Basis.IDENTITY, Vector3(0.0, 5.0, -13.0)), mat)
	JungleLook.block(h, Vector3(13.0, 0.8, 11.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 9.7, -8.0)), mat)
	for s: float in [-1.0, 1.0]:
		JungleLook.block(h, Vector3(0.8, 11.0, 11.0), Transform3D(Basis.IDENTITY, Vector3(s * 6.4, 5.0, -8.0)), mat)
	var sun := _round(2.6, 0.3)
	JungleLook.add(h, sun, JungleLook.glow(Color(1.0, 0.74, 0.20), 2.6), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 5.0, -12.5)))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 5.0, -6.0)
	lamp.light_color = Color(1.0, 0.62, 0.22)
	lamp.light_energy = 6.0
	lamp.omni_range = 26.0
	h.add_child(lamp)
	for i in 7:
		var x := (i - 3) * 2.55
		var tall := 7.0 - absf(i - 3) * 1.1
		var z := -absf(i - 3) * 0.3
		JungleLook.block(h, Vector3(2.2, tall, 2.2), Transform3D(Basis.IDENTITY, Vector3(x, 19.0 + tall * 0.5, 0.4 + z)), mat)
		JungleLook.block(h, Vector3(0.9, tall * 0.45, 0.15), Transform3D(Basis.IDENTITY, Vector3(x, 19.6 + tall * 0.55, 1.55 + z)), JungleLook.glow(Color(1.0, 0.45, 0.12) if i % 2 == 1 else Color(0.1, 0.9, 0.75), 0.9))
	for i in 6:
		var long := 2.9 if i % 5 == 0 else 1.7
		JungleLook.block(h, Vector3(1.35, long, 1.2), Transform3D(Basis.IDENTITY, Vector3((i - 2.5) * 1.7, 8.7 - long * 0.5, 2.5)), mat)
