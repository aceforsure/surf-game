class_name Island
extends RefCounted
## Puts the baked island in the world: ground, sea, stream, waterfalls, palms, plants and rocks.
## The ground has no collision while you race. height_at() says how high it is anywhere, which is how
## the game knows you have hit the sand. Around the finish there is real ground to walk on.

const DATA_PATH := "res://art/island/island.res"
const CELL := 72.0                 # m: plants are drawn in square groups this size, so unseen ones cost nothing
const PALM_NEAR := 52.0          # m: palms further off use the light version
const SEA_LEVEL := 0.0
const BEACH_RADIUS := 110.0        # m around the finish with walkable ground

static var data: IslandData
static var _mats: Dictionary = {}


## Chooses which baked land height_at() and the builders below work on.
static func use(path: String) -> void:
	if data == null or data.resource_path != path:
		data = load(path) as IslandData


static func load_data() -> IslandData:
	if data == null:
		data = load(DATA_PATH) as IslandData
	return data


## Height of the ground at a point, or well under the sea outside the island.
static func height_at(x: float, z: float) -> float:
	var d := load_data()
	var fx := x - d.origin.x
	var fz := z - d.origin.y
	var w := d.heights.get_width()
	var h := d.heights.get_height()
	if fx < 0.0 or fz < 0.0 or fx >= w - 1 or fz >= h - 1:
		return -14.0
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(d.heights.get_pixel(ix, iz).r, d.heights.get_pixel(ix + 1, iz).r, tx)
	var b := lerpf(d.heights.get_pixel(ix, iz + 1).r, d.heights.get_pixel(ix + 1, iz + 1).r, tx)
	return lerpf(a, b, tz)


static func on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


static func build(root: Node3D, finish: Vector3) -> void:
	use(DATA_PATH)
	var d := load_data()
	_ground(root, d, ground_material())
	_walkable_beach(root, finish)
	_sea(root, d)
	_stream(root, d)
	for f in d.falls:
		_waterfall(root, f)
	_plants(root, d)


static func _ground(root: Node3D, d: IslandData, gmat: Material) -> void:
	var ground := _group(root, "Ground")
	for mesh in d.ground:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = gmat
		# ground out on the far slopes never throws a shadow into the canyon
		if mesh.surface_get_array_len(0) < 1400:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground.add_child(mi)


static func _group(root: Node3D, node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	root.add_child(n)
	return n


static func _shader(path: String, params: Dictionary) -> ShaderMaterial:
	var key := path + str(params.keys()) + str(params.get("sway", "")) + str(params.get("green", ""))
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(path) as Shader
		for k in params:
			m.set_shader_parameter(k, params[k])
		_mats[key] = m
	return _mats[key]


static func noise_tex() -> Texture2D:
	return load("res://art/textures/noise.png") as Texture2D


static func ground_material(green: float = 1.0) -> ShaderMaterial:
	var t := "res://art/textures/"
	return _shader("res://shaders/island.gdshader", {
		"cliff_albedo": load(t + "cliff_albedo.png"), "cliff_normal": load(t + "cliff_normal.png"),
		"grass_albedo": load(t + "grass_albedo.png"), "grass_normal": load(t + "grass_normal.png"),
		"sand_ripple": load(t + "sand_ripple.png"), "noise": noise_tex(), "green": green,
	})


static func foliage(sway: float, speed: float, through: float = 0.45) -> ShaderMaterial:
	return _shader("res://shaders/foliage.gdshader", {"sway": sway, "speed": speed, "through": through})


static func _walkable_beach(root: Node3D, finish: Vector3) -> void:
	var faces := PackedVector3Array()
	var s := 2.0
	var n := int(BEACH_RADIUS / s)
	for j in range(-n, n):
		for i in range(-n, n):
			var x := finish.x + i * s
			var z := finish.z + j * s
			if Vector2(i * s, j * s).length() > BEACH_RADIUS:
				continue
			var a := on_ground(x, z)
			var b := on_ground(x + s, z)
			var c := on_ground(x, z + s)
			var e := on_ground(x + s, z + s)
			faces.append_array([a, b, c, b, e, c])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	var body := StaticBody3D.new()
	body.name = "Beach"
	body.add_child(col)
	root.add_child(body)


static func _sea(root: Node3D, d: IslandData) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(9000.0, 9000.0)
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _shader("res://shaders/ocean.gdshader", {
		"ground": ImageTexture.create_from_image(d.heights), "noise": noise_tex(),
		"ground_origin": d.origin, "ground_size": Vector2(d.heights.get_size()),
	})
	mi.position = Vector3(d.origin.x + 200.0, SEA_LEVEL, d.origin.y + 400.0)
	root.add_child(mi)


static func _stream(root: Node3D, d: IslandData) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Stream"
	mi.mesh = d.stream
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _shader("res://shaders/stream.gdshader", {"noise": noise_tex()})
	root.add_child(mi)


static func _waterfall(root: Node3D, f: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Waterfall"
	mi.mesh = f["mesh"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _shader("res://shaders/waterfall.gdshader", {"noise": noise_tex()})
	root.add_child(mi)
	# spray where it lands
	var foot: Vector3 = f["foot"]
	var mist := GPUParticles3D.new()
	mist.name = "Mist"
	mist.amount = 36
	mist.lifetime = 2.6
	mist.preprocess = 2.6
	mist.visibility_aabb = AABB(Vector3(-9.0, -2.0, -9.0), Vector3(18.0, 12.0, 18.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(float(f["width"]) * 0.5, 0.3, 1.2)
	pm.direction = (f["out"] as Vector3) + Vector3.UP * 1.1
	pm.spread = 38.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.0, -0.9, 0.0)
	pm.scale_min = 2.4
	pm.scale_max = 5.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.30), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	mist.process_material = pm
	mist.draw_pass_1 = _puff_quad()
	mist.position = foot + (f["out"] as Vector3) * 0.8
	root.add_child(mist)


static func _puff_quad() -> QuadMesh:
	if not _mats.has("puff"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.roughness = 1.0
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 1.2
		var q := QuadMesh.new()
		q.material = m
		_mats["puff"] = q
	return _mats["puff"]


# ---- plants ------------------------------------------------------------------------------------------

static func _plants(root: Node3D, d: IslandData) -> void:
	var home := _group(root, "Plants")
	var palm_mat := foliage(0.55, 1.2, 0.5)
	for kind in ["palms_canyon", "palms_rim", "palms_beach"]:
		var p: PackedFloat32Array = d.plants[kind]
		for i in range(0, p.size(), 5):
			var variant: int = (i / 5) % (d.meshes["palm"] as Array).size()
			for far in [false, true]:
				var mi := MeshInstance3D.new()
				mi.name = "PalmFar" if far else "Palm"
				mi.mesh = d.meshes["palm_far" if far else "palm"][variant]
				mi.material_override = palm_mat
				mi.transform = _place(p, i, 0.85, 1.2, 0.35)
				if far:
					mi.visibility_range_begin = PALM_NEAR
				else:
					mi.visibility_range_end = PALM_NEAR
				home.add_child(mi)
	_scatter(home, d.plants["bushes"], d.meshes["bush"], foliage(0.10, 1.9), 0.8, 1.7, 260.0, true)
	_scatter(home, d.plants["flowers"], d.meshes["flower"], foliage(0.10, 1.9), 0.8, 1.35, 220.0, true)
	_scatter(home, d.plants["grass"], d.meshes["grass"], foliage(0.16, 2.3, 0.55), 0.8, 1.6, 95.0, false)
	_scatter(home, d.plants["rocks"], d.meshes["rock"], ground_material(0.0), 0.7, 3.2, 320.0, true, 0.25)


static func _place(p: PackedFloat32Array, i: int, small: float, large: float, sink: float) -> Transform3D:
	var s := lerpf(small, large, p[i + 4])
	return Transform3D(Basis(Vector3.UP, p[i + 3]).scaled(Vector3.ONE * s), Vector3(p[i], p[i + 1] - sink * s, p[i + 2]))


static func _scatter(home: Node3D, p: PackedFloat32Array, meshes: Array, mat: Material, small: float, large: float, reach: float, shadows: bool, sink: float = 0.03, from: float = 0.0) -> void:
	var cells: Dictionary = {}
	for i in range(0, p.size(), 5):
		var key := Vector3i(floori(p[i] / CELL), floori(p[i + 2] / CELL), (i / 5) % meshes.size())
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(i)
	for key in cells:
		var list: Array = cells[key]
		var centre := Vector3((key.x + 0.5) * CELL, p[int(list[0]) + 1], (key.y + 0.5) * CELL)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = list.size()
		for k in list.size():
			var t := _place(p, list[k], small, large, sink)
			t.origin -= centre
			mm.set_instance_transform(k, t)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.position = centre
		mi.visibility_range_begin = from
		mi.visibility_range_end = reach
		mi.visibility_range_end_margin = 14.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		home.add_child(mi)
