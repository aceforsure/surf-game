class_name MapSunnyShore
extends RefCounted
## Surfer's Paradise. Single ramps, waves, surfboards, rafts and rocks wind through a sandstone canyon,
## far left and far right, from a deck high on an island to a party on its beach. Orange ramps stand on the right (hold D), teal ones on the left (hold A).
##
## SurfCourse lays the ramps out and gives them collision, RampLook paints them, Island brings the world
## around them, and Scenery dresses it. The island was carved to fit this course: after changing
## SurfCourse.RAMPS, bake it again (see README).


## Builds the map under root. Returns the course data main.gd needs to run it. With sunset, the same map in
## the last light of the day: SunsetLook only adds lamps and colours, nothing solid.
static func build(root: Node3D, sunset: bool = false) -> Dictionary:
	var course := SurfCourse.layout()
	var top := float(course["start_top"])
	Island.build(root, course["finish"])
	var boosts: Array = []
	for ramp in course["ramps"]:
		SurfCourse.build_collision(root, ramp)
		RampLook.build(root, ramp)
		if ramp["boost"]:
			boosts.append(SurfCourse.build_boost(root, ramp))
			BoostLook.build(root, ramp)
	course["boosts"] = boosts
	Cave.tunnel(root, SurfCourse.cave_line(course["ramps"]), 11)
	for i: int in SurfCourse.ARCHES:
		var line := SurfCourse.jump_line(course["ramps"], i)
		var middle: Dictionary = line[line.size() / 2]
		Cave.arch(root, middle["pos"], middle["heading"], 20 + i)
	SurfCourse.build_rail_collision(root, top)
	var finish := Scenery.build(root, course)
	course["spawn"] = Vector3((SurfCourse.START_GATE.x + SurfCourse.START_GATE.y) * 0.5, top + 0.02, 4.0)
	course["start_area"] = MapKit.trigger(root, Vector3(10.0, 6.5, SurfCourse.START_TOP_DECK * 2.0), Vector3(0.0, top + 3.25, 0.0))
	course["finish_area"] = finish["area"]
	if sunset:
		SunsetLook.build(root, course)
	return course


static func environment(sunset: bool = false) -> Dictionary:
	if sunset:
		return SunsetLook.environment()
	return {
		# A clear tropical afternoon. The sun stands behind the rider's right shoulder, so the cliffs and
		# ramps ahead are lit, and the canyon wall still throws a shadow across the sand.
		"sky_zenith": Color(0.02, 0.26, 0.80),
		"sky_middle": Color(0.10, 0.54, 1.0),
		"sky_horizon": Color(0.70, 0.92, 1.0),
		"sun_rot": Vector3(-47.0, 38.0, 0.0),
		"sun_energy": 1.55,
		"sun_color": Color(1.0, 0.93, 0.80),
		"sun_angular": 0.6,
		"shadow_distance": 190.0,
		"ambient": 0.70,
		"sdfgi_energy": 1.0,
		"fog_color": Color(0.72, 0.90, 1.0),
		"fog_density": 0.0007,
		"glow": 0.30,
		"glow_threshold": 1.25,
		"exposure": 0.86,
		"white": 6.0,
		"contrast": 1.05,
		"saturation": 1.12,
	}
