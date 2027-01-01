class_name SunsetLook
extends RefCounted
## Sunset Paradise: the same course in the last light before dusk. Nothing here is solid, so both maps ride the same.

const SUN_UP := 8.5              # degrees above the sea
const SUN_LEFT := 13.0           # degrees to the left of the way you arrive at the finish
const SEED := 777

# the light along a ramp's edges. Orange stands on the right, teal on the left, as by day
const ORANGE_LINE := Color(1.0, 0.36, 0.05)
const TEAL_LINE := Color(0.02, 0.85, 0.80)
const WARM := Color(1.0, 0.40, 0.10)
const BULB := Color(1.45, 0.64, 0.17)
const FIRE := Color(1.0, 0.32, 0.06)
const LANTERNS := [Color(1.0, 0.34, 0.10), Color(1.0, 0.22, 0.38), Color(1.0, 0.66, 0.16), Color(0.10, 0.75, 0.72)]

const BULB_GAP := 1.5            # m between the bulbs on a string
const LANTERN_EVERY := 7         # one bulb in so many is a paper lantern
const LAMP_RANGE := 19.0         # m
const CANYON_LAMPS := 11         # real lights along the course. Everything else only looks lit
const TORCH_TOP := 2.45          # m: where the flame sits on a canyon torch


## Everything that shines, gathered up while the map is dressed, then drawn with a handful of MultiMeshes.
class Lights:
	var halos: Array = []              # [position, size, colour, flicker]
	var bulbs: Array = []              # [position, radius, colour]
	var lanterns: Array = []           # [position, radius, colour]
	var flames: Array = []             # [foot, width, height]
	var torches: Array = []            # foot of each torch on the sand
	var pools: Array = []              # [middle, radius, colour]
	var lamps: Array = []              # [position, range, energy, colour]


static func build(root: Node3D, course: Dictionary) -> void:
	_repaint(root)
	var home := Node3D.new()
	home.name = "Evening"
	root.add_child(home)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var lights := Lights.new()
	_afterglow(home)
	for ramp: Dictionary in course["ramps"]:
		_edge_lines(home, ramp)
	for s: Array in Scenery.strings:
		_string(lights, s[0], s[1], s[2], rng)
	for top: Vector3 in Scenery.torches:
		_flame(lights, top, 0.55, 0.95)
	_canyon(lights, course["ramps"], rng)
	_party(home, lights, course, rng)
	_small_lamps(root, lights)
	_start_lamp(lights, course)
	_draw(home, lights, rng)
	_fireflies(home, course)


# ---- colours ---------------------------------------------------------------------------------------

## Gives the sea, the stream and the painted rails their evening colours. Some of those materials are shared with the
## day map, so the change is made on copies.
static func _repaint(root: Node3D) -> void:
	var copies: Dictionary = {}
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		var mat := g.material_override
		if mat == null:
			continue
		if not copies.has(mat):
			copies[mat] = _evening(mat)
		g.material_override = copies[mat]


static func _evening(mat: Material) -> Material:
	var change: Dictionary = {}
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		match (mat as ShaderMaterial).shader.resource_path.get_file():
			"ocean.gdshader":
				change = {"deep_color": Color(0.07, 0.09, 0.30), "mid_color": Color(0.20, 0.25, 0.48), "shallow_color": Color(0.62, 0.52, 0.62)}
			"stream.gdshader":
				change = {"deep": Color(0.08, 0.28, 0.50), "shallow": Color(0.52, 0.62, 0.78)}
			"ramp.gdshader", "board.gdshader", "bamboo.gdshader", "rock_ramp.gdshader":
				# violet light turns teal into plain blue. A greener paint keeps it teal
				for key: String in ["paint", "stripe", "light"]:
					var c: Variant = (mat as ShaderMaterial).get_shader_parameter(key)
					if c is Color and c.b > c.r:
						change[key] = Color(c.r, minf(c.g * 1.20, 1.0), c.b * 0.86)
		if change.is_empty():
			return mat
		var copy := mat.duplicate() as ShaderMaterial
		for key: String in change:
			copy.set_shader_parameter(key, change[key])
		return copy
	# the painted rails glow a little by day: let them shine
	var plain := mat as StandardMaterial3D
	if plain != null and plain.emission_enabled and plain.emission_energy_multiplier < 0.2:
		var shiny := plain.duplicate() as StandardMaterial3D
		shiny.emission_energy_multiplier = 0.55
		return shiny
	return mat


## The sky behind you still sends a soft violet light into the canyon. It throws no shadow, and keeps every
## ramp readable in the shade.
static func _afterglow(home: Node3D) -> void:
	var fill := DirectionalLight3D.new()
	fill.name = "Afterglow"
	fill.rotation_degrees = Vector3(-52.0, finish_heading() + SUN_LEFT + 25.0, 0.0)
	fill.light_color = Color(0.55, 0.58, 1.0)
	fill.light_energy = 0.55
	fill.light_specular = 0.25
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	home.add_child(fill)


# ---- the ramps -------------------------------------------------------------------------------------

## A line of light along the ridge and the bottom edge of a ramp. A wave's ridge is under its curl, so it has one
## line only.
static func _edge_lines(home: Node3D, ramp: Dictionary) -> void:
	var frames: Array = ramp["frames"]
	var face: float = ramp["face"]
	var tint := ORANGE_LINE if float(ramp["side"]) > 0.0 else TEAL_LINE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for line in (1 if ramp["kind"] == "wave" else 2):
		for i in frames.size():
			var f: Dictionary = frames[i]
			var u: float = float(f["low"]) + 0.22 / face if line == 0 else float(f["top"]) - 0.22 / face
			var p := SurfCourse.face_point(f, face, u, 0.05)
			var across := (SurfCourse.face_point(f, face, u + 0.02, 0.05) - p).normalized()
			var fade := smoothstep(0.0, 2.0, float(f["at"]) + 0.4) * smoothstep(0.0, 2.0, float(ramp["length"]) - float(f["at"]) + 0.4)
			for k: float in [-1.0, 1.0]:
				st.set_color(Color(tint.r, tint.g, tint.b, fade))
				st.set_normal(across)
				st.set_uv(Vector2(k, f["at"]))
				st.add_vertex(p)
			if i > 0:
				for q in [0, 1, 2, 1, 3, 2]:
					st.add_index(count - 2 + q)
			count += 2
	var mi := _mesh(home, "EdgeLight", st.commit(), _shader("glow_line"))
	mi.extra_cull_margin = 1.0


# ---- strings of bulbs --------------------------------------------------------------------------------

## Where a slack string hangs at t (0 to 1 along it). The flags hang the same way.
static func _hang(a: Vector3, b: Vector3, sag: float, t: float) -> Vector3:
	return a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)


static func _string(lights: Lights, a: Vector3, b: Vector3, sag: float, rng: RandomNumberGenerator) -> void:
	var small := sag < 1.0
	var n := maxi(int(a.distance_to(b) / (0.8 if small else BULB_GAP)), 4)
	for i in range(1, n):
		var p := _hang(a, b, sag, float(i) / n)
		if not small and i % LANTERN_EVERY == 3:
			var c: Color = (LANTERNS[rng.randi_range(0, LANTERNS.size() - 1)] as Color).srgb_to_linear() * 1.25
			lights.lanterns.append([p + Vector3.DOWN * 0.62, rng.randf_range(0.42, 0.56), c])
			lights.halos.append([p + Vector3.DOWN * 0.62, 2.2, c * 0.7, 0.1])
			continue
		lights.bulbs.append([p + Vector3.DOWN * 0.10, 0.075 if small else 0.10, BULB])
		lights.halos.append([p + Vector3.DOWN * 0.10, 0.45 if small else 0.75, WARM * 0.75, 0.05])


# ---- the canyon ----------------------------------------------------------------------------------------

static func _flame(lights: Lights, foot: Vector3, wide: float, tall: float) -> void:
	lights.flames.append([foot, wide, tall])
	lights.halos.append([foot + Vector3.UP * tall * 0.4, wide * 4.2, FIRE * 0.55, 0.35])


static func _torch(lights: Lights, at: Vector3) -> void:
	lights.torches.append(at)
	_flame(lights, at + Vector3.UP * TORCH_TOP, 0.62, 1.15)
	lights.pools.append([at, 6.5, Color(0.80, 0.34, 0.08)])


## Torches on the sand beside the ramps and under the jumps, and a few real lamps, spread evenly over the course.
static func _canyon(lights: Lights, ramps: Array, rng: RandomNumberGenerator) -> void:
	for i in ramps.size():
		var frames: Array = ramps[i]["frames"]
		for pick: float in [0.12, 0.62]:
			var f: Dictionary = frames[int(pick * (frames.size() - 1))]
			_torch_near(lights, f["ref"], -(f["toward"] as Vector3), rng.randf_range(5.0, 8.0))
		if i == SurfCourse.CAVE_RAMP or i == ramps.size() - 1:
			continue
		var line := SurfCourse.jump_line(ramps, i)
		var mid: Dictionary = line[line.size() / 2]
		_torch_near(lights, mid["pos"], SurfCourse.right_of(mid["heading"]) * (1.0 if i % 2 == 0 else -1.0), rng.randf_range(4.0, 7.0))
	# one lamp at the start of every second ramp, on its open side, where you need to see it coming
	for k in CANYON_LAMPS:
		var i := 1 + int(round(float(k) * (ramps.size() - 2) / (CANYON_LAMPS - 1)))
		if absi(i - SurfCourse.CAVE_RAMP) <= 0:
			i += 2                       # the cave has its own crystal lamps
		var ramp: Dictionary = ramps[i]
		var f: Dictionary = (ramp["frames"] as Array)[int((ramp["frames"] as Array).size() * 0.22)]
		var p: Vector3 = (f["ref"] as Vector3) - (f["toward"] as Vector3) * 6.5 + Vector3.UP * 4.5
		lights.lamps.append([p, LAMP_RANGE, 1.9, Color(1.0, 0.60, 0.32)])


## A torch on the sand, at most `far` metres to one side of p. Nearer if a cliff is in the way, none on rock or water.
static func _torch_near(lights: Lights, p: Vector3, way: Vector3, far: float) -> void:
	for k in 4:
		var q := p + way * far * (1.0 - 0.22 * k)
		var g := Island.on_ground(q.x, q.z)
		var slope := maxf(absf(Island.height_at(q.x + 1.0, q.z) - Island.height_at(q.x - 1.0, q.z)), absf(Island.height_at(q.x, q.z + 1.0) - Island.height_at(q.x, q.z - 1.0)))
		if g.y > 0.5 and slope < 1.3 and g.y < p.y - 4.5:
			_torch(lights, g + Vector3.DOWN * 0.1)
			return


static func _start_lamp(lights: Lights, course: Dictionary) -> void:
	var top: float = course["start_top"]
	lights.lamps.append([Vector3(0.0, top + 3.6, -2.0), 16.0, 3.0, Color(1.0, 0.62, 0.32)])


# ---- the beach party --------------------------------------------------------------------------------------

## Festoons on poles round the finish deck, torches down to the water, and a bonfire with logs to sit on.
static func _party(home: Node3D, lights: Lights, course: Dictionary, rng: RandomNumberGenerator) -> void:
	var at: Vector3 = course["finish"]
	var fwd := SurfCourse.dir(course["finish_heading"])
	var side := SurfCourse.right_of(course["finish_heading"])
	var wood := Materials.wood(Color(0.66, 0.44, 0.28))
	var half := SurfCourse.FINISH_SIZE.x * 0.5 + 0.7
	var tops: Array = [[], []]
	for s in 2:
		for k in 5:
			var p := at + fwd * (-9.0 + 13.0 * k) + side * half * (-1.0 if s == 0 else 1.0)
			var foot := Island.height_at(p.x, p.z) - 0.5
			var top := at.y + 6.4
			PropKit.part(home, "FestoonPole", PropKit.cylinder(0.08, 0.11, top - foot), Transform3D(Basis.IDENTITY, Vector3(p.x, (top + foot) * 0.5, p.z)), wood)
			(tops[s] as Array).append(Vector3(p.x, top - 0.1, p.z))
			lights.halos.append([Vector3(p.x, top, p.z), 1.2, WARM * 0.6, 0.0])
			if k > 0:
				_festoon(home, lights, tops[s][k - 1], tops[s][k], 1.5, rng)
	# criss-cross over the far half of the deck, past the finish gate
	for k in range(2, 4):
		_festoon(home, lights, tops[0][k], tops[1][k + 1], 1.3, rng)
		_festoon(home, lights, tops[1][k], tops[0][k + 1], 1.3, rng)
	lights.lamps.append([at + fwd * 15.0 + Vector3.UP * 5.0, LAMP_RANGE, 7.0, Color(1.0, 0.62, 0.30)])
	lights.lamps.append([at + fwd * 36.0 + Vector3.UP * 4.2, LAMP_RANGE, 7.0, Color(1.0, 0.60, 0.28)])

	# torches in pairs from the deck to the water
	for k in 5:
		for s: float in [-1.0, 1.0]:
			var q := at + fwd * (47.0 + 6.0 * k) + side * s * 4.5
			var g := Island.on_ground(q.x, q.z)
			if g.y > 0.35:
				_torch(lights, g + Vector3.DOWN * 0.1)
	_bonfire(home, lights, at, fwd, side, rng)


## A string of bulbs with its black cable.
static func _festoon(home: Node3D, lights: Lights, a: Vector3, b: Vector3, sag: float, rng: RandomNumberGenerator) -> void:
	_string(lights, a, b, sag, rng)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var p := _hang(a, b, sag, i / 16.0)
		var q := _hang(a, b, sag, (i + 1) / 16.0)
		for v: Vector3 in [p, q, q + Vector3.DOWN * 0.03, p, q + Vector3.DOWN * 0.03, p + Vector3.DOWN * 0.03]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(0.05, 0.03, 0.06))
			st.add_vertex(v)
	_mesh(home, "Cable", st.commit(), PropKit.vertex_mat(true, 0.9))


static func _bonfire(home: Node3D, lights: Lights, at: Vector3, fwd: Vector3, side: Vector3, rng: RandomNumberGenerator) -> void:
	var spot := Vector3.INF
	for f: float in [49.5, 48.0, 46.0]:
		var p := at + fwd * f + side * 10.5
		if Island.height_at(p.x, p.z) > 0.55:
			spot = Island.on_ground(p.x, p.z)
			break
	if spot == Vector3.INF:
		return
	var log_wood := Materials.wood(Color(0.42, 0.28, 0.20))
	var stone := PropKit.mat(Color(0.36, 0.30, 0.34), 0.9)
	for k in 7:
		var a := TAU * k / 7.0
		var out := Vector3(cos(a), 0.0, sin(a))
		_log(home, spot + out * 1.05, spot + Vector3.UP * 1.75 - out * 0.22, 0.13, log_wood)
	for k in 14:
		var a := TAU * k / 14.0
		var r := rng.randf_range(0.22, 0.32)
		PropKit.part(home, "Stone", PropKit.sphere(r), Transform3D(Basis.IDENTITY, spot + Vector3(cos(a) * 1.75, r * 0.4, sin(a) * 1.75)), stone)
	for k in 5:
		var a := TAU * (k + 0.5) / 5.0
		var mid := spot + Vector3(cos(a), 0.0, sin(a)) * 4.6
		var along := Vector3(-sin(a), 0.0, cos(a)) * 1.3
		var l := Island.on_ground(mid.x - along.x, mid.z - along.z) + Vector3.UP * 0.22
		var r := Island.on_ground(mid.x + along.x, mid.z + along.z) + Vector3.UP * 0.22
		_log(home, l, r, 0.30, log_wood)
	lights.flames.append([spot + Vector3.UP * 0.1, 3.4, 5.4])
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		lights.flames.append([spot + Vector3(cos(a) * 0.55, 0.1, sin(a) * 0.55), 1.9, rng.randf_range(2.8, 3.8)])
	lights.halos.append([spot + Vector3.UP * 1.6, 6.0, FIRE * 0.5, 0.25])
	lights.pools.append([spot, 15.0, Color(1.0, 0.42, 0.10)])
	lights.lamps.append([spot + Vector3.UP * 2.4, 19.5, 5.0, Color(1.0, 0.50, 0.18)])
	_embers(home, spot)


static func _log(home: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var up := (b - a).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	PropKit.part(home, "Log", PropKit.cylinder(radius, radius, a.distance_to(b)), Transform3D(Basis(x, up, x.cross(up)), (a + b) * 0.5), mat)


## Lamps in the huts' windows, along the pier and on the boats.
static func _small_lamps(root: Node3D, lights: Lights) -> void:
	for hut: Node3D in root.find_children("BeachSea_Hut*", "Node3D", true, false):
		for s: float in [-1.9, 1.9]:
			var p := hut.transform * Vector3(s, 2.15, 2.25)
			lights.lanterns.append([p, 0.20, (LANTERNS[0 if s < 0.0 else 2] as Color).srgb_to_linear() * 1.25])
			lights.halos.append([p, 1.5, WARM * 0.6, 0.1])
		lights.halos.append([hut.transform * Vector3(0.9, 1.7, 1.75), 1.5, WARM * 0.8, 0.0])
	for pier: Node3D in root.find_children("BeachSea_Pier", "Node3D", true, false):
		for k in 6:
			for s: float in [-1.45, 1.45]:
				var p := pier.transform * Vector3(s, 1.28, 0.3 + 3.9 * k)
				lights.bulbs.append([p, 0.13, BULB])
				lights.halos.append([p, 1.3, WARM * 0.7, 0.1])
	for boat: Node3D in root.find_children("BeachSea_Boat*", "Node3D", true, false):
		lights.bulbs.append([boat.transform * Vector3(0.0, 3.2, -0.6), 0.14, BULB])
		lights.halos.append([boat.transform * Vector3(0.0, 3.2, -0.6), 2.0, WARM * 0.8, 0.0])
		lights.halos.append([boat.transform * Vector3(0.0, 0.6, 0.6), 1.8, WARM * 0.5, 0.0])


# ---- drawing them all -----------------------------------------------------------------------------------------

static func _draw(home: Node3D, lights: Lights, rng: RandomNumberGenerator) -> void:
	_pools(home, lights.pools)
	MapKit.merge_meshes(home, 1000.0)          # poles, logs and cables. Before the rest, which must stay as it is

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_many(home, "Halos", quad, _shader("glow_sprite"), lights.halos.map(func(h: Array) -> Array:
		return [Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(h[1])), h[0]), h[2], Color(rng.randf(), h[3], 0.0)]))

	var tongue := QuadMesh.new()
	tongue.center_offset = Vector3(0.0, 0.5, 0.0)
	_many(home, "Flames", tongue, _shader("flame", {"noise": Island.noise_tex()}), lights.flames.map(func(f: Array) -> Array:
		return [Transform3D(Basis.IDENTITY.scaled(Vector3(f[1], f[2], f[1])), f[0]), Color.WHITE, Color(rng.randf(), 0.0, 0.0)]))

	var ball := func(b: Array) -> Array:
		return [Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(b[1])), b[0]), b[2], Color.BLACK]
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.vertex_color_use_as_albedo = true
	_many(home, "Bulbs", _globe(8, 4, 1.15), lit, lights.bulbs.map(ball))
	_many(home, "Lanterns", _globe(14, 9, 0.85), _shader("paper_lantern"), lights.lanterns.map(ball))

	var torch := _torch_mesh()
	_many(home, "Torches", torch, PropKit.vertex_mat(false, 0.8), lights.torches.map(func(p: Vector3) -> Array:
		return [Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p), Color.WHITE, Color.BLACK]))

	for l: Array in lights.lamps:
		var lamp := OmniLight3D.new()
		lamp.name = "EveningLamp"
		lamp.position = l[0]
		lamp.omni_range = l[1]
		lamp.light_energy = l[2]
		lamp.light_color = l[3]
		lamp.omni_attenuation = 1.0
		lamp.light_specular = 0.3
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 110.0
		lamp.distance_fade_length = 40.0
		home.add_child(lamp)


static func _mesh(home: Node3D, node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := PropKit.part(home, node_name, mesh, Transform3D.IDENTITY, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mat is ShaderMaterial:
		mi.set_meta("keep", true)                # its shader reads the strip itself, so it is not merged
	return mi


## Draws one mesh in many places at once. Each item is [transform, colour, custom data].
static func _many(home: Node3D, node_name: String, mesh: Mesh, mat: Material, items: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
		mm.set_instance_custom_data(i, items[i][2])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(mi)


static func _shader(file: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file) as Shader
	m.render_priority = 1 if file == "flame" else 0        # flames are drawn over their own halo
	for key: String in params:
		m.set_shader_parameter(key, params[key])
	return m


static func _globe(around: int, rings: int, tall: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0 * tall
	s.radial_segments = around
	s.rings = rings
	return s


## A bamboo torch: a pole with two bindings and a woven cup for the flame. Its foot is at the origin.
static func _torch_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[0.055, 0.075, 0.0, 2.3, Color(0.62, 0.44, 0.22)], [0.095, 0.095, 1.5, 1.62, Color(0.30, 0.18, 0.10)],
			[0.10, 0.10, 2.0, 2.1, Color(0.30, 0.18, 0.10)], [0.20, 0.08, 2.1, 2.5, Color(0.40, 0.24, 0.12)]]:
		var tall: float = float(part[3]) - float(part[2])
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[1]
		c.height = tall
		c.radial_segments = 8
		c.rings = 1
		var a := c.get_mesh_arrays()
		var tint := PackedColorArray()
		tint.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		tint.fill(part[4])
		a[Mesh.ARRAY_COLOR] = tint
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		st.append_from(one, 0, Transform3D(Basis.IDENTITY, Vector3.UP * (float(part[2]) + tall * 0.5)))
	return st.commit()


## Firelight on the ground: one mesh of round patches that follow the sand.
static func _pools(home: Node3D, pools: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 10
	var count := 0
	for pool: Array in pools:
		var mid: Vector3 = pool[0]
		var r: float = pool[1]
		var c: Color = pool[2]
		var phase := fposmod(mid.x * 0.37 + mid.z * 0.21, 1.0)
		for j in N + 1:
			for i in N + 1:
				var uv := Vector2(i, j) / N * 2.0 - Vector2.ONE
				st.set_uv(uv)
				st.set_color(Color(c.r, c.g, c.b, phase))
				st.add_vertex(Island.on_ground(mid.x + uv.x * r, mid.z + uv.y * r) + Vector3.UP * 0.05)
		for j in N:
			for i in N:
				var q := count + j * (N + 1) + i
				for k in [q, q + 1, q + N + 1, q + 1, q + N + 2, q + N + 1]:
					st.add_index(k)
		count += (N + 1) * (N + 1)
	_mesh(home, "LightPools", st.commit(), _shader("light_pool")).extra_cull_margin = 1.0


# ---- fireflies and embers ----------------------------------------------------------------------------------------

static func _fireflies(home: Node3D, course: Dictionary) -> void:
	var ramps: Array = course["ramps"]
	var spots: Array = []
	for i: int in [0, 5, 8, 15]:
		var f: Dictionary = (ramps[i]["frames"] as Array)[-1]
		spots.append((f["ref"] as Vector3) + SurfCourse.dir(f["heading"]) * 8.0)
	spots.append((course["finish"] as Vector3) + SurfCourse.dir(course["finish_heading"]) * 30.0)
	for p: Vector3 in spots:
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(20.0, 3.5, 20.0)
		pm.gravity = Vector3.ZERO
		pm.initial_velocity_min = 0.2
		pm.initial_velocity_max = 0.7
		pm.spread = 180.0
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.6
		pm.turbulence_noise_scale = 3.0
		pm.color_ramp = _blink([0.0, 0.15, 0.3, 0.45, 0.6, 0.8, 1.0], [0.0, 1.0, 0.15, 1.0, 0.2, 0.9, 0.0], Color(0.85, 1.0, 0.25))
		var swarm := _particles(home, "Fireflies", pm, 60, 7.0, 0.17, 1.3)
		swarm.position = Vector3(p.x, maxf(Island.height_at(p.x, p.z), 0.0) + 4.0, p.z)
		swarm.visibility_aabb = AABB(Vector3(-24.0, -6.0, -24.0), Vector3(48.0, 13.0, 48.0))


## Sparks rising from the bonfire.
static func _embers(home: Node3D, at: Vector3) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.7
	pm.direction = Vector3.UP
	pm.spread = 16.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.25, 0.5, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.6
	pm.turbulence_noise_scale = 2.0
	pm.color_ramp = _blink([0.0, 0.1, 0.6, 1.0], [0.0, 1.0, 0.7, 0.0], Color(1.0, 0.38, 0.08))
	var sparks := _particles(home, "Embers", pm, 48, 3.2, 0.10, 2.4)
	sparks.position = at + Vector3.UP * 0.8
	sparks.visibility_aabb = AABB(Vector3(-5.0, -1.0, -5.0), Vector3(10.0, 16.0, 10.0))


static func _blink(at: Array, strength: Array, color: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(at)
	g.colors = PackedColorArray(strength.map(func(s: float) -> Color: return Color(color.r, color.g, color.b, s)))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _particles(home: Node3D, node_name: String, pm: ParticleProcessMaterial, amount: int, life: float, size: float, energy: float) -> GPUParticles3D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = dot
	m.albedo_color = Color(energy, energy, energy)
	m.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = m
	var ps := GPUParticles3D.new()
	ps.name = node_name
	ps.amount = amount
	ps.lifetime = life
	ps.preprocess = life
	ps.process_material = pm
	ps.draw_pass_1 = quad
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(ps)
	return ps


## The heading at which the course ends, added up from the ramps' bends, so the sun stays ahead of the finish.
static func finish_heading() -> float:
	var heading := 0.0
	for spec: Dictionary in SurfCourse.RAMPS:
		heading += float(spec["side"]) * (SurfCourse.INCIDENCE + float(spec["curve"]))
	return heading


static func environment() -> Dictionary:
	return {
		"sky_shader": "res://shaders/sky_sunset.gdshader",
		"sky_zenith": Color(0.13, 0.10, 0.42),
		"sky_middle": Color(0.50, 0.19, 0.56),
		"sky_horizon": Color(1.0, 0.66, 0.26),
		"sun_rot": Vector3(-SUN_UP, finish_heading() + SUN_LEFT + 180.0, 0.0),
		"sun_energy": 2.3,
		"sun_color": Color(1.0, 0.58, 0.28),
		"sun_angular": 1.2,
		"shadow_distance": 200.0,
		"ambient": 1.0,
		"ambient_color": Color(0.30, 0.30, 0.95),
		"ambient_sky": 0.60,
		"sun_specular": 0.28,
		"sdfgi_energy": 1.0,
		"fog_color": Color(0.62, 0.34, 0.52),
		"fog_density": 0.0010,
		"fog_aerial": 0.55,
		"fog_sun_scatter": 0.25,
		"glow": 0.50,
		"glow_threshold": 1.05,
		"exposure": 0.76,
		"white": 6.0,
		"contrast": 1.05,
		"saturation": 1.06,
	}
