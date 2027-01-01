class_name MapSunnyShore
extends RefCounted
## Sunny Shore, the first map. A narrow, steep surf lane of ramps, each one jumping to the next
## with only a short landing in between: almost no running. Every second ramp has a sandstone
## sideways wall on one side of the lane, so you can ride it with A or D. Every second landing is
## covered. A checkpoint at every landing. Warm golden-hour beach look.

const MODULES := 36

static func spec() -> Dictionary:
	var segments: Array = []
	for i in MODULES:
		# The lane wanders gently, never more than a few degrees per module.
		var turn := 0.0 if i == 0 else 7.0 * sin(float(i) * 0.8)
		segments.append({"kind": "ramp", "pitch": 47.0 + float(i % 3), "length": 22.0, "width": 8.0, "gap": 3.0, "turn": turn})
		if i % 2 == 1:
			# Sideways walls on every other ramp, alternating sides: ride them with A or D.
			segments.append({"kind": "wall", "side": 1.0 if i % 4 == 1 else -1.0, "height": 9.0, "length_frac": 0.9})
		# A short walkable landing between surf ramps. Every second one is covered.
		segments.append({"kind": "flat", "length": 4.0, "width": 8.0, "gap": 2.0, "tunnel": i % 2 == 1})
	segments.append({"kind": "finish", "size": 12.0})

	return {
		"name": "Sunny Shore",
		"auto_checkpoints": true,    # a checkpoint at the start of every landing
		"tunnel_sideways": true,     # the covered landings have sideways walls too
		"tunnel_lights": true,       # a warm lantern in each covered landing
		"start_top": 150.0,          # replaced by auto_height
		"start_width": 10.0,
		"start_length": 8.0,
		"finish_y": 0.02,
		"colors": {
			"platform": Materials.mauve_stone(Color(0.56, 0.46, 0.48)),
			"column": Materials.mauve_stone(Color(0.52, 0.44, 0.46)),
			"ramp": Materials.mauve_stone(Color(0.37, 0.29, 0.37)),
			"flat": Materials.mauve_stone(Color(0.42, 0.33, 0.41), 0.2),   # a little self-light under the roofs
			"stone": Materials.mauve_stone(Color(0.4, 0.32, 0.4)),
			"wall": Materials.trim_stripe(),          # cream stone with red-orange bands and blue-grey panels
			"plate": Materials.lattice_trim(),        # the lattice keeps its pattern, with a red-orange frame
			"roof": Materials.mauve_stone(Color(0.46, 0.37, 0.4)),
			"finish": Color(0.98, 0.85, 0.35),
		},
		"segments": segments,
	}


static func environment() -> Dictionary:
	return {
		"sky_top": Color(0.3, 0.56, 0.92),          # light blue sky
		"sky_horizon": Color(0.8, 0.87, 0.94),      # pale blue haze at the horizon
		"ground_horizon": Color(0.92, 0.86, 0.8),
		"ground_bottom": Color(0.5, 0.58, 0.66),
		"ambient": 0.8,
		"fog_color": Color(0.86, 0.89, 0.92),
		"fog_density": 0.0009,
		"glow": 0.6,
		"tonemap_white": 6.0,
		"contrast": 1.05,
		"saturation": 1.1,                          # keeps the stone's mauve tint through the tonemap
		"sun_rot": Vector3(-28.0, 35.0, 0.0),
		"sun_energy": 1.3,
		"sun_color": Color(1.0, 0.94, 0.85),        # bright, slightly warm sunlight
		"water_deep": Color(0.04, 0.32, 0.5),
		"water_shallow": Color(0.12, 0.6, 0.66),
		"water_foam": Color(1.0, 0.97, 0.9),
	}


## Builds the whole map under root. Returns the course parts plus the water material.
static func build(root: Node3D) -> Dictionary:
	MapKit.box(root, Vector3(300, 1, 260), Vector3(0, -0.5, -100), Color(0.93, 0.85, 0.66), Basis.IDENTITY,
		MapKit.shader_material("res://shaders/sand.gdshader"))
	var water_mat := MapKit.shader_material("res://shaders/water.gdshader")
	MapKit.water(root, -0.8, water_mat)

	var course := MapKit.build_course(root, spec())

	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in 14:
		var side := 1.0 if i % 2 == 0 else -1.0
		var base := Vector3(side * rng.randf_range(70.0, 140.0), 0.0, rng.randf_range(-200.0, 20.0))
		PalmTree.build(root, base, rng.randf_range(6.0, 9.0), rng)

	course["water_material"] = water_mat
	return course
