class_name MapLostCanopy
extends RefCounted
## Lost Canopy: from a village in the treetops, across giant leaves, along stone snakes and through a hollow
## tree, over a river gorge and round an overgrown temple, into the mouth of a stone god.
##
## JungleCourse holds the ramps, SurfCourse lays them out and gives them collision, JungleLook paints them,
## Blockers adds what stands in the way, and JungleScenery builds the landmarks. The land was carved to fit:
## after changing JungleCourse.RAMPS, bake it again (see README).

const DATA := "res://art/island/jungle.res"
const SUN := Vector3(-47.0, 34.0, 0.0)


## Builds the map under root. Returns the course data main.gd needs. Besides what the beach maps give it, that
## is "caps" (areas that throw you on, each with its ramp) and "jaws" (stones that move with the run clock).
static func build(root: Node3D) -> Dictionary:
	Island.use(DATA)
	var d := Island.load_data()
	var course := SurfCourse.layout(JungleCourse.RAMPS)
	var top := float(course["start_top"])
	Island._ground(root, d, _ground_material())
	Island._walkable_beach(root, course["finish"])
	Island._sea(root, d)
	Island._stream(root, d)
	for f in d.falls:
		Island._waterfall(root, f)
	course["boosts"] = []
	course["caps"] = []
	course["jaws"] = []
	for ramp in course["ramps"]:
		JungleLook.build(root, ramp)
		if ramp["kind"] == "cap":
			(course["caps"] as Array).append([JungleLook.bounce_area(root, ramp), ramp])
			continue
		SurfCourse.build_collision(root, ramp)
		if not (ramp["block"] as Dictionary).is_empty():
			var jaws := Blockers.build(root, ramp)
			if not jaws.is_empty():
				JungleLook.jaws(jaws, JungleLook.mark_of(ramp))
				(course["jaws"] as Array).append(jaws)
	SurfCourse.build_rail_collision(root, top)
	var finish := JungleScenery.build(root, course)
	_plants(root, d)
	_air(root, course)
	course["spawn"] = Vector3((SurfCourse.START_GATE.x + SurfCourse.START_GATE.y) * 0.5, top + 0.02, 4.0)
	course["start_area"] = MapKit.trigger(root, Vector3(10.0, 6.5, SurfCourse.START_TOP_DECK * 2.0), Vector3(0.0, top + 3.25, 0.0))
	course["finish_area"] = finish["area"]
	return course


static func _ground_material(green: float = 1.0) -> ShaderMaterial:
	var base := Island.ground_material(green)
	var key := "jungle_ground%.1f" % green
	if not JungleLook._mats.has(key):
		var m := base.duplicate() as ShaderMaterial
		for pair: Array in [["sand_light", Color(0.62, 0.47, 0.28)], ["sand_dark", Color(0.34, 0.24, 0.13)], ["rock_a", Color(0.42, 0.48, 0.31)], ["rock_b", Color(0.64, 0.64, 0.44)], ["rock_c", Color(0.25, 0.42, 0.17)], ["grass_tint", Color(0.20, 0.50, 0.09)], ["grass_edge", Vector2(0.42, 0.74)]]:
			m.set_shader_parameter(pair[0], pair[1])
		JungleLook._mats[key] = m
	return JungleLook._mats[key]


# ---- plants -----------------------------------------------------------------------------------------------

static func _plants(root: Node3D, d: IslandData) -> void:
	var home := Island._group(root, "Plants")
	var leaf := Island.foliage(0.12, 1.5, 0.5)
	var crown := JungleLook.canopy()
	var bark := JungleLook.bark(0.45)
	var giants := _away(d.plants["giants"], 9.0)
	Island._scatter(home, giants, d.meshes["giant_wood"], bark, 0.85, 1.15, 170.0, true, 0.0)
	Island._scatter(home, giants, d.meshes["giant_crown"], crown, 0.85, 1.15, 170.0, true, 0.0)
	Island._scatter(home, giants, d.meshes["giant_vines"], Island.foliage(0.30, 1.0, 0.5), 0.85, 1.15, 120.0, false, 0.0)
	Island._scatter(home, giants, d.meshes["giant_wood_far"], bark, 0.85, 1.15, 900.0, false, 0.0, 170.0)
	Island._scatter(home, giants, d.meshes["giant_crown_far"], crown, 0.85, 1.15, 900.0, false, 0.0, 170.0)
	var crowns := _away(d.plants["crowns"], 5.0)
	Island._scatter(home, crowns, d.meshes["crown_wood"], bark, 0.75, 1.35, 120.0, false, 0.0)
	Island._scatter(home, crowns, d.meshes["crown"], crown, 0.75, 1.35, 105.0, true, 0.0)
	Island._scatter(home, crowns, d.meshes["crown_far"], crown, 0.75, 1.35, 800.0, false, 0.0, 105.0)
	var palms := _away(d.plants["palms"], 3.0)
	Island._scatter(home, palms, d.meshes["palm"], Island.foliage(0.55, 1.2, 0.5), 0.8, 1.3, 55.0, true, 0.35)
	Island._scatter(home, palms, d.meshes["palm_far"], Island.foliage(0.55, 1.2, 0.5), 0.8, 1.3, 300.0, false, 0.35, 55.0)
	Island._scatter(home, _away(d.plants["ferns"], 1.0), d.meshes["fern"], leaf, 1.3, 2.9, 125.0, false)
	Island._scatter(home, _away(d.plants["leaves"], 1.0), d.meshes["leaf"], leaf, 1.3, 2.8, 210.0, true)
	Island._scatter(home, _away(d.plants["flowers"], 1.0), d.meshes["flower"], leaf, 1.1, 2.2, 190.0, false)
	Island._scatter(home, d.plants["grass"], d.meshes["grass"], Island.foliage(0.16, 2.0, 0.55), 1.1, 2.3, 80.0, false)
	Island._scatter(home, _away(d.plants["mushrooms"], 0.0), d.meshes["mushroom"], JungleLook._shader("cap", "glow_plant", {}), 0.9, 2.6, 230.0, false)
	Island._scatter(home, _away(d.plants["bushes"], 1.0), d.meshes["bush"], JungleLook.canopy(0.34), 1.0, 3.0, 330.0, true, 0.1)
	Island._scatter(home, _away(d.plants["hangs"], 1.0), d.meshes["hang"], Island.foliage(0.12, 1.5, 0.5), 1.2, 2.6, 230.0, false, 0.0)
	Island._scatter(home, _away(d.plants["rocks"], 2.0), d.meshes["rock"], JungleLook.stone(Vector2.ZERO, 0.62), 1.0, 4.2, 300.0, true, 0.25)


## Leaves out the plants that would grow through a temple or a hut.
static func _away(p: PackedFloat32Array, room: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, p.size(), 5):
		var ok := true
		for c: Vector3 in JungleScenery.clear:
			if Vector2(p[i] - c.x, p[i + 2] - c.y).length() < c.z + room:
				ok = false
				break
		if ok:
			out.append_array(p.slice(i, i + 5))
	return out


# ---- light in the air -----------------------------------------------------------------------------------------

## Sunbeams between the trees, mist over the valley floor, and fireflies.
static func _air(root: Node3D, course: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 64
	var beam := Basis.from_euler(Vector3(deg_to_rad(SUN.x), deg_to_rad(SUN.y), 0.0)).z      # towards the sun
	var shafts: Array = []
	var mists: Array = []
	var run := 0.0
	var prev: Vector3 = course["ramps"][0]["frames"][0]["ref"]
	for ramp in course["ramps"]:
		for f in ramp["frames"]:
			var ref: Vector3 = f["ref"]
			run += ref.distance_to(prev)
			prev = ref
			if run < 17.0:
				continue
			run = 0.0
			var right := SurfCourse.right_of(f["heading"])
			var s := 1.0 if rng.randf() < 0.5 else -1.0
			var foot := ref + right * s * rng.randf_range(9.0, 30.0)
			foot.y = Island.height_at(foot.x, foot.z)
			var long := rng.randf_range(44.0, 62.0)
			var up := beam * long
			var x := up.cross(Vector3.RIGHT).normalized()
			shafts.append(Transform3D(Basis(x * rng.randf_range(3.0, 8.0), up, x.cross(beam)), foot + up * 0.5))
			for k in 2:
				var m := ref + right * rng.randf_range(-34.0, 34.0) + SurfCourse.dir(f["heading"]) * rng.randf_range(-9.0, 9.0)
				m.y = Island.height_at(m.x, m.z) + rng.randf_range(1.5, 4.0)
				mists.append(Transform3D(Basis.from_scale(Vector3(rng.randf_range(30.0, 52.0), rng.randf_range(8.0, 13.0), 1.0)), m))
	_sheets(root, "Sunbeams", shafts, JungleLook._shader("shaft", "sunshaft", {}))
	_sheets(root, "Mist", mists, JungleLook._shader("mist", "mist", {}))
	for i: int in [0, 3, 6, 10, 13, 16, 20]:
		var frames: Array = course["ramps"][i]["frames"]
		_fireflies(root, (frames[frames.size() / 2]["ref"] as Vector3))


static func _sheets(root: Node3D, sheet_name: String, places: Array, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = QuadMesh.new()
	mm.instance_count = places.size()
	var box := AABB(places[0].origin, Vector3.ZERO)
	for i in places.size():
		mm.set_instance_transform(i, places[i])
		box = box.expand((places[i] as Transform3D).origin)
	mm.custom_aabb = box.grow(60.0)
	var mi := MultiMeshInstance3D.new()
	mi.name = sheet_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func _fireflies(root: Node3D, at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.name = "Fireflies"
	p.amount = 70
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.visibility_aabb = AABB(Vector3(-32.0, -12.0, -32.0), Vector3(64.0, 30.0, 64.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(28.0, 8.0, 28.0)
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(2.2, 1.9, 0.6)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _spot()
	q.material = m
	p.draw_pass_1 = q
	p.position = at
	root.add_child(p)


static func _spot() -> GradientTexture2D:
	if not JungleLook._mats.has("spot"):
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 32
		t.height = 32
		JungleLook._mats["spot"] = t
	return JungleLook._mats["spot"]


static func environment() -> Dictionary:
	return {
		# late morning under the trees: warm sun through green air
		"sky_zenith": Color(0.05, 0.38, 0.66),
		"sky_middle": Color(0.28, 0.68, 0.78),
		"sky_horizon": Color(0.80, 0.95, 0.80),
		"sun_rot": SUN,
		"sun_energy": 1.5,
		"sun_color": Color(1.0, 0.92, 0.70),
		"sun_angular": 0.6,
		"sun_specular": 0.35,
		"shadow_distance": 170.0,
		"ambient": 1.15,
		"ambient_color": Color(0.46, 0.66, 0.50),
		"ambient_sky": 0.55,
		"sdfgi_energy": 1.1,
		"fog_color": Color(0.56, 0.80, 0.66),
		"fog_density": 0.0034,
		"fog_aerial": 0.10,
		"fog_sun_scatter": 0.18,
		"glow": 0.36,
		"glow_threshold": 1.15,
		"exposure": 0.95,
		"white": 6.0,
		"contrast": 1.06,
		"saturation": 1.16,
	}
