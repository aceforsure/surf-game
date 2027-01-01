class_name MapJungle
extends RefCounted
## Jungle Run, the second map. A treehouse start over a river, then a long course of steep
## moss-green surf ramps. Each ramp ends in a kicker lip that throws you across a gap to the top
## of the next ramp, so you surf most of the way and barely run. Every module ends in a short
## log-bridge landing, covered on alternate ones. Stone columns stand beside the lanes. Warm
## late-afternoon light through a soft golden mist, dark river water, rounded trees and bushes
## on the banks.



const MODULES := 32

static func spec() -> Dictionary:
	var segments: Array = []
	var turns := [0.0, -10.0, 12.0, -8.0, 10.0, -12.0, 8.0, -10.0, 12.0, -14.0, 10.0, -8.0]
	for i in MODULES:
		var j := i % 12
		var ramp := {"kind": "ramp", "pitch": 50.0 + float(i % 4), "length": 24.0, "width": 12.0, "gap": 3.0, "turn": turns[j]}
		if j == 2:
			ramp["curve"] = 35.0       # a bowl that turns the course 35 degrees
			ramp["segs"] = 7
		if j == 6:
			ramp["curve"] = -35.0      # and a bowl back the other way
			ramp["segs"] = 7
		segments.append(ramp)
		if j == 1 or j == 4 or j == 7 or j == 10:
			var side := -3.0 if j % 2 == 0 else 3.0
			segments.append({"kind": "pillar", "f": 0.4, "offset": side, "radius": 1.2, "height": 3.0})
		segments.append({"kind": "flat", "length": 4.0, "width": 12.0, "gap": 2.0, "tunnel": i % 2 == 0})
	segments.append({"kind": "finish", "size": 12.0})

	return {
		"name": "Jungle Run",
		"auto_checkpoints": true,    # a checkpoint at the start of every landing
		"tunnel_lights": true,       # a warm lantern in each covered log bridge
		"start_top": 150.0,          # replaced by auto_height
		"start_width": 10.0,
		"start_length": 8.0,
		"finish_y": 0.02,
		"colors": {
			"platform": Color(0.6, 0.42, 0.25),    # wooden treehouse deck
			"column": Color(0.42, 0.3, 0.18),
			"ramp": Color(0.46, 0.66, 0.3),        # moss-green slabs
			"flat": Color(0.56, 0.38, 0.22),       # log bridges
			"stone": Color(0.66, 0.63, 0.55),      # ruin columns
			"wall": Color(0.44, 0.47, 0.38),       # mossy stone walls over the bridges
			"roof": Color(0.3, 0.4, 0.2),          # leafy canopy roof
			"finish": Color(0.96, 0.82, 0.36),
		},
		"segments": segments,
	}


static func environment() -> Dictionary:
	return {
		"sky_top": Color(0.22, 0.46, 0.42),
		"sky_horizon": Color(0.98, 0.86, 0.62),
		"ground_horizon": Color(0.7, 0.72, 0.5),
		"ground_bottom": Color(0.16, 0.3, 0.18),
		"ambient": 0.7,
		"fog_color": Color(0.7, 0.78, 0.6),
		"fog_density": 0.0012,
		"glow": 0.75,
		"tonemap_white": 6.0,
		"contrast": 1.1,
		"saturation": 1.15,
		"sun_rot": Vector3(-22.0, -55.0, 0.0),
		"sun_energy": 1.05,
		"sun_color": Color(1.0, 0.84, 0.62),
		"water_deep": Color(0.03, 0.2, 0.18),
		"water_shallow": Color(0.1, 0.42, 0.34),
		"water_foam": Color(0.85, 0.95, 0.8),
	}


## Builds the whole map under root. Returns the course parts plus the water material.
static func build(root: Node3D) -> Dictionary:
	var water_mat := MapKit.shader_material("res://shaders/water.gdshader")
	MapKit.water(root, -0.8, water_mat)

	# Two banks either side of the river: solid ground the player can land on.
	var bank := Color(0.2, 0.36, 0.18)
	MapKit.box(root, Vector3(120, 1, 500), Vector3(-75, -0.5, -150), bank, Basis.IDENTITY)
	MapKit.box(root, Vector3(120, 1, 500), Vector3(75, -0.5, -150), bank, Basis.IDENTITY)

	var course := MapKit.build_course(root, spec())
	_scatter_trees(root)
	_scatter_bushes(root)

	course["water_material"] = water_mat
	return course


static func _scatter_trees(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var trunk_color := Color(0.36, 0.24, 0.14)
	var leaves := [Color(0.16, 0.46, 0.2), Color(0.24, 0.56, 0.24), Color(0.12, 0.36, 0.18)]
	for i in 110:
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := side * rng.randf_range(22.0, 120.0)
		var z := rng.randf_range(-390.0, 90.0)
		var h := rng.randf_range(14.0, 22.0)

		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.7
		trunk.bottom_radius = 1.1
		trunk.height = h
		MapKit.deco(root, trunk, Vector3(x, h * 0.5, z), trunk_color)

		var crown := SphereMesh.new()
		var r := rng.randf_range(5.0, 8.0)
		crown.radius = r
		crown.height = r * 1.6
		MapKit.deco(root, crown, Vector3(x, h + r * 0.3, z), leaves[i % leaves.size()])


## Low bushes along the banks. They sit on the ground, so they add life without blocking a lane.
static func _scatter_bushes(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4096
	var leaves := [Color(0.2, 0.5, 0.22), Color(0.3, 0.6, 0.26), Color(0.14, 0.4, 0.2)]
	for i in 90:
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := side * rng.randf_range(16.0, 130.0)
		var z := rng.randf_range(-390.0, 90.0)
		var r := rng.randf_range(1.2, 2.4)
		var bush := SphereMesh.new()
		bush.radius = r
		bush.height = r * 1.4
		MapKit.deco(root, bush, Vector3(x, r * 0.5, z), leaves[i % leaves.size()])
