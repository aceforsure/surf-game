class_name Scenery
extends RefCounted
## Dresses the course: the start deck with its gate, bunting strung across the canyon, beach life on the
## canyon floor, and the party beach at the finish. Visual only, except for the two decks.

const SEED := 4242
const FLAG_COLORS := [Color(1.0, 0.16, 0.22), Color(1.0, 0.80, 0.10), Color(0.05, 0.74, 0.72), Color(1.0, 0.42, 0.66), Color(1.0, 0.98, 0.94), Color(0.16, 0.46, 1.0)]
const BOARD_COLORS := [Color(1.0, 0.3, 0.12), Color(1.0, 0.82, 0.1), Color(0.0, 0.74, 0.74), Color(1.0, 0.4, 0.66)]

# what the evening lights hang on: each string of flags as [start, end, sag], and the top of each torch
static var strings: Array = []
static var torches: Array = []


static func build(root: Node3D, course: Dictionary) -> Dictionary:
	var home := Node3D.new()
	home.name = "Scenery"
	root.add_child(home)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	strings = []
	torches = []
	_start(root, home, float(course["start_top"]))
	var finish := _finish(root, home, course)
	_bunting_runs(home, course["ramps"])
	_canyon_floor(home, course["ramps"], rng)
	_beach(home, course, rng)
	MapKit.merge_meshes(home)
	_gulls(home, course)
	return finish


# ---- start and finish -----------------------------------------------------------------------------

static func _start(root: Node3D, home: Node3D, top: float) -> void:
	_deck(root, home, Transform3D(Basis.IDENTITY, Vector3(0.0, top, 0.0)), Vector3(10.0, 0.5, SurfCourse.START_TOP_DECK * 2.0))
	var gate := SurfCourse.START_GATE
	_gate(home, Transform3D(Basis.IDENTITY, Vector3((gate.x + gate.y) * 0.5, top, -SurfCourse.START_TOP_DECK + 0.15)), (gate.y - gate.x) * 0.5 + 0.3, 5.0, "SURFSIDE", Color(1.0, 0.84, 0.25))
	for rail in SurfCourse.start_rails(top):
		_rail(home, rail[0], rail[1])
	for sx in [-4.6, 4.6]:
		for z: float in [6.4, 1.0]:
			_torch(home, Vector3(sx, top, z))
	BeachProps.surfboard(home, Vector3(-3.9, top, 3.6), 0.4, BOARD_COLORS[0])
	BeachProps.surfboard(home, Vector3(-3.3, top, 4.8), 0.9, BOARD_COLORS[2])
	BeachProps.surfboard(home, Vector3(3.9, top, 4.4), -0.6, BOARD_COLORS[1])


static func _finish(root: Node3D, home: Node3D, course: Dictionary) -> Dictionary:
	var at: Vector3 = course["finish"]
	var heading: float = course["finish_heading"]
	var fwd := SurfCourse.dir(heading)
	var size: Vector3 = SurfCourse.FINISH_SIZE
	var mid := at + fwd * (size.z * 0.5 - SurfCourse.FINISH_LEAD)
	var basis := Basis(Vector3.UP, deg_to_rad(heading))
	_deck(root, home, Transform3D(basis, mid), size)
	_gate(home, Transform3D(basis, at + fwd * 15.0), 8.6, 8.0, "FINISH", Color(1.0, 0.98, 0.94))
	# a checkered mat under the gate
	for i in 20:
		for j in 3:
			var c := Color(0.06, 0.06, 0.08) if (i + j) % 2 == 0 else Color(0.98, 0.98, 0.96)
			var tile := PropKit.part(home, "Check", PropKit.box(Vector3(0.86, 0.03, 0.86)), Transform3D(basis, at + fwd * (14.1 + j * 0.86) + basis.x * (-8.17 + i * 0.86) + Vector3.UP * 0.015), PropKit.mat(c, 0.5))
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var area := MapKit.trigger(root, Vector3(size.x + 6.0, 9.0, size.z), mid + Vector3.UP * 4.0)
	area.basis = basis
	return {"area": area, "centre": mid}


## A timber deck you can stand on. xform's origin is the middle of its top.
static func _deck(root: Node3D, home: Node3D, xform: Transform3D, size: Vector3) -> void:
	var wood := Materials.wood(Color(0.86, 0.72, 0.56))
	MapKit.box(root, size, xform.origin - Vector3.UP * size.y * 0.5, wood, xform.basis)
	var dark := Materials.wood(Color(0.58, 0.42, 0.30))
	for s: float in [-1.0, 1.0]:
		var edge := PropKit.box(Vector3(0.28, size.y + 0.16, size.z + 0.3))
		PropKit.part(home, "Edge", edge, xform.translated_local(Vector3(s * (size.x * 0.5 + 0.12), -size.y * 0.5, 0.0)), dark)
		var rows := maxi(int(size.z / 5.0), 2)
		for k in rows + 1:
			var p := xform * Vector3(s * (size.x * 0.5 - 0.4), -size.y, lerpf(-size.z * 0.5 + 0.5, size.z * 0.5 - 0.5, float(k) / rows))
			var foot := Island.height_at(p.x, p.z) - 0.6
			if p.y - foot > 0.5:
				PropKit.part(home, "Post", PropKit.cylinder(0.24, 0.27, p.y - foot), Transform3D(Basis.IDENTITY, Vector3(p.x, (p.y + foot) * 0.5, p.z)), dark)


## A wooden railing with two bars.
static func _rail(home: Node3D, a: Vector3, b: Vector3) -> void:
	var wood := Materials.wood(Color(0.80, 0.50, 0.30))
	var n := maxi(int(round(a.distance_to(b) / 1.6)), 1)
	for k in n + 1:
		PropKit.part(home, "RailPost", PropKit.cylinder(0.07, 0.08, 1.15), Transform3D(Basis.IDENTITY, a.lerp(b, float(k) / n) + Vector3.UP * 0.575), wood)
	var along := (b - a).normalized()
	var turn := Basis(along.cross(Vector3.UP), along, Vector3.UP)
	for h: float in [0.55, 1.1]:
		PropKit.part(home, "RailBar", PropKit.cylinder(0.055, 0.055, a.distance_to(b)), Transform3D(turn, (a + b) * 0.5 + Vector3.UP * h), wood)


## A tall gate: two carved poles wrapped in colour, a beam, a sign board and a string of flags.
static func _gate(home: Node3D, xform: Transform3D, half: float, height: float, text: String, color: Color, face: Color = Color(0.02, 0.38, 0.62)) -> void:
	var wood := Materials.wood(Color(0.80, 0.50, 0.30))
	for s: float in [-1.0, 1.0]:
		PropKit.part(home, "GatePole", PropKit.cylinder(0.20, 0.28, height), xform.translated_local(Vector3(s * half, height * 0.5, 0.0)), wood)
		for k in 5:
			var band := PropKit.cylinder(0.27, 0.29, 0.34)
			PropKit.part(home, "GateBand", band, xform.translated_local(Vector3(s * half, height * (0.14 + 0.17 * k), 0.0)), PropKit.mat(FLAG_COLORS[k % FLAG_COLORS.size()], 0.45))
		PropKit.part(home, "GateCap", PropKit.sphere(0.36), xform.translated_local(Vector3(s * half, height + 0.1, 0.0)), PropKit.mat(Color(1.0, 0.82, 0.12), 0.35))
	# the board is as wide as its word needs, and hangs out past the poles if it must
	var letters := height * 0.17
	var word := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 256).x / 256.0 * letters
	var board := Vector3(maxf(half * 1.9, word * 1.25 + 0.6), height * 0.23, 0.22 if word < half * 1.7 else 0.74)   # thick enough to hide the poles if it is wider
	PropKit.part(home, "GateRim", PropKit.box(board + Vector3(0.3, 0.3, -0.06)), xform.translated_local(Vector3(0.0, height * 0.86, 0.0)), PropKit.mat(Color(1.0, 0.82, 0.12), 0.35))
	PropKit.part(home, "GateSign", PropKit.box(board), xform.translated_local(Vector3(0.0, height * 0.86, 0.0)), PropKit.mat(face, 0.35))
	for s: float in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 256
		label.pixel_size = letters / 256.0
		label.outline_size = 48
		label.modulate = color
		label.outline_modulate = Color(0.45, 0.06, 0.16)
		label.transform = xform.translated_local(Vector3(0.0, height * 0.86, s * (board.z * 0.5 + 0.015))) * Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3.ZERO)
		home.add_child(label)
	_bunting(home, xform * Vector3(-half, height * 0.72, 0.0), xform * Vector3(half, height * 0.72, 0.0), 0.45)


static func _torch(home: Node3D, at: Vector3) -> void:
	torches.append(at + Vector3.UP * 2.07)
	PropKit.part(home, "Torch", PropKit.cylinder(0.07, 0.09, 1.9), Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95), Materials.wood(Color(0.66, 0.42, 0.24)))
	PropKit.part(home, "TorchCup", PropKit.cylinder(0.17, 0.09, 0.28), Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.95), PropKit.mat(Color(0.42, 0.26, 0.14), 0.7))
	var flame := StandardMaterial3D.new()
	flame.albedo_color = Color(1.0, 0.6, 0.15)
	flame.emission_enabled = true
	flame.emission = Color(1.0, 0.45, 0.08)
	flame.emission_energy_multiplier = 3.5
	PropKit.part(home, "Flame", PropKit.cylinder(0.01, 0.12, 0.42), Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.28), flame)


# ---- bunting -----------------------------------------------------------------------------------------

## Strings of flags from cliff to cliff, high over the jumps.
static func _bunting_runs(home: Node3D, ramps: Array) -> void:
	for i in ramps.size():
		if i % 2 == 1 or i in SurfCourse.ARCHES or absi(i - SurfCourse.CAVE_RAMP) <= 1:
			continue
		var f: Dictionary = ramps[i]["frames"][-1]
		var c: Vector3 = (f["ref"] as Vector3) + SurfCourse.dir(f["heading"]) * 7.0
		var side := SurfCourse.right_of(f["heading"])
		for lift: float in [9.0, 11.5]:
			var ends: Array = []
			for s: float in [-1.0, 1.0]:
				var p := c + Vector3.UP * lift + SurfCourse.dir(f["heading"]) * (lift - 9.0) * 1.6
				for k in 60:
					p += side * s * 0.75
					if Island.height_at(p.x, p.z) > p.y - 0.3:
						break
				ends.append(p)
			if (ends[0] as Vector3).distance_to(ends[1]) < 70.0:
				_bunting(home, ends[0], ends[1], 2.4)


static func _bunting(home: Node3D, a: Vector3, b: Vector3, sag: float) -> void:
	strings.append([a, b, sag])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(int(a.distance_to(b) / 0.72), 6)
	var big := 0.30 if sag < 1.0 else 0.52
	var along := (b - a).normalized()
	var face := along.cross(Vector3.UP).normalized()
	var hang := func(t: float) -> Vector3:
		return a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
	for i in n:
		var p0: Vector3 = hang.call(float(i) / n)
		var p1: Vector3 = hang.call(float(i + 1) / n)
		for q in [p0, p1, p1 + Vector3.DOWN * 0.035, p0, p1 + Vector3.DOWN * 0.035, p0 + Vector3.DOWN * 0.035]:
			st.set_normal(face)
			st.set_color(Color(0.95, 0.93, 0.88, 0.0))
			st.add_vertex(q)
		var m := (p0 + p1) * 0.5
		var col: Color = FLAG_COLORS[i % FLAG_COLORS.size()]
		var tri := [m - along * big * 0.5, m + along * big * 0.5, m + Vector3.DOWN * big * 1.25]
		for k in 3:
			st.set_normal((face + Vector3.UP * 0.3).normalized())
			st.set_color(Color(col.r, col.g, col.b, 0.05 if k < 2 else 1.0))
			st.add_vertex(tri[k])
	var mi := MeshInstance3D.new()
	mi.name = "Bunting"
	mi.mesh = st.commit()
	mi.material_override = Island.foliage(0.14, 3.2, 0.5)
	home.add_child(mi)


# ---- the canyon floor ----------------------------------------------------------------------------------

## Sunbathers, boards and balls on the sand between the ramps, where the rider looks down at them.
static func _canyon_floor(home: Node3D, ramps: Array, rng: RandomNumberGenerator) -> void:
	for i in ramps.size():
		var frames: Array = ramps[i]["frames"]
		for pick: float in [0.35, 0.95]:
			var f: Dictionary = frames[int(pick * (frames.size() - 1))]
			# on the open side, where there is no ramp overhead
			var out := -(f["toward"] as Vector3)
			var p: Vector3 = (f["ref"] as Vector3) + out * rng.randf_range(7.5, 10.5)
			var ground := Island.on_ground(p.x, p.z)
			var kind := (i * 2 + (0 if pick < 0.5 else 1)) % 4
			if kind == 0 or kind == 2:
				var g := Node3D.new()
				g.name = "TowelGroup"
				g.transform = Transform3D(_lie(p, rng.randf_range(-PI, PI)), ground + Vector3.UP * 0.04)
				g.scale = Vector3.ONE * 1.15
				home.add_child(g)
				BeachProps.build_group(g, rng)
			elif kind == 1:
				for k in 3:
					var q := Island.on_ground(p.x + k * 0.9, p.z + k * 0.5)
					BeachProps.surfboard(home, q, rng.randf_range(-0.5, 0.5), BOARD_COLORS[(i + k) % BOARD_COLORS.size()])
			else:
				_ball(home, ground, 0.5)
				_ball(home, Island.on_ground(p.x + 2.0, p.z - 1.2), 0.5)


## A basis that lies on the slope of the ground at p, turned by yaw.
static func _lie(p: Vector3, yaw: float) -> Basis:
	var e := 1.5
	var n := Vector3(Island.height_at(p.x - e, p.z) - Island.height_at(p.x + e, p.z), 2.0 * e, Island.height_at(p.x, p.z - e) - Island.height_at(p.x, p.z + e)).normalized()
	var x := Vector3(cos(yaw), 0.0, sin(yaw))
	var z := x.cross(n).normalized()
	return Basis(n.cross(z).normalized(), n, z)


static func _ball(home: Node3D, at: Vector3, r: float) -> void:
	PropKit.part(home, "BeachBall", PropKit.sphere(r), Transform3D(Basis(Vector3(0.4, 0.8, 0.2).normalized(), 0.9), at + Vector3.UP * r), PropKit.textured_mat(PropKit.ball_texture(), Color.WHITE, 0.3))


# ---- the beach at the finish ------------------------------------------------------------------------------

static func _beach(home: Node3D, course: Dictionary, rng: RandomNumberGenerator) -> void:
	var at: Vector3 = course["finish"]
	var heading: float = course["finish_heading"]
	var fwd := SurfCourse.dir(heading)
	var side := SurfCourse.right_of(heading)
	var place := func(f: float, s: float) -> Vector3:
		var p := at + fwd * f + side * s
		return Island.on_ground(p.x, p.z)

	var spots: Array = []
	var tries := 0
	while spots.size() < 16 and tries < 600:
		tries += 1
		var q: Vector3 = place.call(rng.randf_range(-20.0, 62.0), rng.randf_range(-62.0, 62.0))
		var rel := q - at
		if q.y < 1.0 or q.y > 4.5 or (absf(rel.dot(side)) < 15.0 and rel.dot(fwd) < 52.0):
			continue
		if absf(Island.height_at(q.x + 2.0, q.z) - Island.height_at(q.x - 2.0, q.z)) > 0.9:
			continue
		var clear := true
		for o: Vector3 in spots:
			clear = clear and o.distance_to(q) > 9.0
		if not clear:
			continue
		spots.append(q)
		var g := Node3D.new()
		g.name = "TowelGroup"
		g.transform = Transform3D(_lie(q, rng.randf_range(-PI, PI)), q + Vector3.UP * 0.03)
		home.add_child(g)
		BeachProps.build_group(g, rng)
	for k in 5:
		BeachProps.surfboard(home, place.call(20.0 + k * 1.1, 13.5), deg_to_rad(heading) + rng.randf_range(-0.2, 0.2), BOARD_COLORS[k % BOARD_COLORS.size()])
	BeachProps.castle(home, place.call(40.0, -17.0))
	_ball(home, place.call(34.0, -15.0), 0.45)

	BeachSea.lifeguard_tower(home, place.call(36.0, 24.0))
	BeachSea.beach_hut(home, 1, place.call(-4.0, 36.0), Color(1.0, 0.45, 0.42), Color(0.95, 0.78, 0.42))
	BeachSea.beach_hut(home, 2, place.call(4.0, -36.0), Color(0.25, 0.80, 0.78), Color(0.95, 0.78, 0.42))
	BeachSea.beach_hut(home, 3, place.call(10.0, -44.0), Color(1.0, 0.80, 0.30), Color(0.95, 0.78, 0.42))
	_volleyball(home, place.call(26.0, -27.0), Basis(Vector3.UP, deg_to_rad(heading)))
	var pier_at: Vector3 = at + fwd * 64.0 + side * 34.0
	pier_at.y = 0.4
	BeachSea.pier(home, pier_at)
	(home.get_child(home.get_child_count() - 1) as Node3D).rotation_degrees.y = heading + 180.0
	var sails := [Color(1.0, 0.95, 0.9), Color(1.0, 0.8, 0.15), Color(1.0, 0.35, 0.5)]
	for k in 5:
		var b: Vector3 = at + fwd * (95.0 + 38.0 * (k % 3)) + side * (-90.0 + 46.0 * k)
		b.y = 0.55
		BeachSea.boat(home, k + 1, b, rng.randf_range(0.0, 360.0), BOARD_COLORS[k % BOARD_COLORS.size()], sails[k % sails.size()])


static func _volleyball(home: Node3D, at: Vector3, base: Basis) -> void:
	var post := PropKit.mat(Color(0.95, 0.95, 0.9), 0.4)
	for s: float in [-4.5, 4.5]:
		PropKit.part(home, "NetPole", PropKit.cylinder(0.05, 0.05, 2.6), Transform3D(base, at + base.x * s + Vector3.UP * 1.3), post)
	var quad := QuadMesh.new()
	quad.size = Vector2(9.0, 1.0)
	PropKit.part(home, "NetPanel", quad, Transform3D(base, at + Vector3.UP * 2.05), PropKit.net_material())
	PropKit.part(home, "NetTape", PropKit.box(Vector3(9.0, 0.07, 0.06)), Transform3D(base, at + Vector3.UP * 2.56), PropKit.mat(PropKit.WHITE_CLOTH, 0.5))
	_ball(home, at + base.z * 3.0 + base.x, 0.3)


## Gulls circling over the canyon and the beach.
static func _gulls(home: Node3D, course: Dictionary) -> void:
	var ramps: Array = course["ramps"]
	var spots: Array = [ramps[2]["exit_pos"], ramps[7]["exit_pos"], ramps[12]["exit_pos"], course["finish"]]
	for i in spots.size():
		var pivot := Node3D.new()
		pivot.name = "Gulls"
		pivot.position = (spots[i] as Vector3) + Vector3.UP * 24.0
		home.add_child(pivot)
		for k in 4:
			var a := TAU * k / 4.0 + i
			var r := 15.0 + 5.0 * (k % 3)
			BeachSea.gull(pivot, k, Vector3(cos(a) * r, 2.5 * sin(k * 2.1), sin(a) * r), rad_to_deg(-a))
			(pivot.get_child(k) as Node3D).scale = Vector3.ONE * 0.9
		pivot.tree_entered.connect(_circle.bind(pivot, 26.0 + i * 5.0), CONNECT_ONE_SHOT)
		if pivot.is_inside_tree():
			_circle(pivot, 26.0 + i * 5.0)


static func _circle(pivot: Node3D, seconds: float) -> void:
	var tw := pivot.create_tween().set_loops()
	tw.tween_property(pivot, "rotation:y", TAU, seconds).from(0.0)
