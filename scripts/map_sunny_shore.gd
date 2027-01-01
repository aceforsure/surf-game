class_name MapSunnyShore
extends RefCounted
## Surfer's Paradise, the one course. No running and no jumping: the whole course is glided.
## The main obstacles are triangular channels (vees). Each one is two steep slabs that meet at a
## floor, so the rider slides down the inside of the V and can lean on either side to keep speed.
## The floor carries straight on into the next vee, so there are no flats to walk on and no gaps
## to jump. The rider only needs the mouse and the surf. A and D pump speed, but the route does not
## need them. The finish pad sits at the end of the last, gentlest vee.
##
## The course is a closed tunnel, like a surf map. Its walls run down to a floor plate under the
## channels and up to a roof, and both show a beach backdrop, so the drop below is never seen. Inside
## the room the plate carries palms, towel groups, umbrellas, beach balls, surfboards and a volleyball
## net (RoomProps). A checkpoint sits at the top of every vee, so a respawn has a run-up.
##
## Outside the room: a warm sand ground under everything, a turquoise sea past the shore with a foam
## line where the sand ends, palm trees outside the walls and a few clouds.

const VEES := 10              # triangular channels in the course
const VEE_LENGTH := 30.0      # m along the floor of each vee
const VEE_PITCH := 3.5        # degrees: a gentle descent, so the course sits close to the beach
const VEE_PITCH_END := 1.5    # degrees: the last two vees ease off, so the finish pad catches the rider
const VEE_WIDTH := 6.0        # m across each slab's face
const VEE_ROLL := 50.0        # degrees each slab is tipped out from the floor: steep, never walkable
const VEE_TURN := 5.0         # degrees: the most the lane bends before a vee

const SAND_SIZE := Vector3(900.0, 1.0, 900.0)
const SAND_CENTER := Vector3(0.0, -0.5, -150.0)   # top face at y = 0
const SAND_COLOR := Color(1.0, 0.76, 0.46)     # golden sand
const SAND_GRAIN := Color(0.9, 0.66, 0.38)     # the darker speckle in the sand
const FOAM_COLOR := Color(0.98, 0.98, 0.95)
const FOAM_WIDTH := 3.0
const PALM_COUNT := 16
const PALM_MIN_X := 70.0      # m from the centreline: outside the outer walls
const PALM_MAX_X := 140.0
const PALM_HEIGHT := Vector2(9.0, 13.0)
const CLOUD_COUNT := 6


static func spec() -> Dictionary:
	var segments: Array = []
	for i in VEES:
		# A long descent of triangular channels. The lane bends a few degrees at a time, and the
		# floor eases off at the end so the rider comes to rest on the finish pad.
		var turn := 0.0 if i < 2 else VEE_TURN * sin(float(i) * 0.7)
		var pitch := VEE_PITCH_END if i >= VEES - 2 else VEE_PITCH
		# The first channel starts 1.2 m below the start platform, so the rider steps down into it.
		var drop := 1.2 if i == 0 else 0.0
		segments.append({"kind": "vee", "pitch": pitch, "length": VEE_LENGTH, "width": VEE_WIDTH, "roll": VEE_ROLL, "turn": turn, "drop": drop})
	segments.append({"kind": "finish", "size": 14.0})

	return {
		"name": "Surfer's Paradise",
		"auto_checkpoints": true,
		"enclosed": true,             # the room: walls, roof and a floor plate, so the drop below is hidden
		"tunnel_lights": true,
		"start_top": 150.0,
		"start_width": 10.0,
		"start_length": 8.0,
		"finish_y": 0.02,
		"colors": {
			# Warm sandstone tints, saturated enough to read as sand through the tonemap.
			"platform": Materials.sandstone(Color(1.0, 0.74, 0.46)),
			"column": Materials.sandstone(Color(1.0, 0.72, 0.44)),
			"ramp": Materials.sandstone(Color(1.0, 0.7, 0.42)),
			"flat": Materials.sandstone_glow(Color(1.0, 0.8, 0.56), 0.2),
			"stone": Materials.sandstone(Color(1.0, 0.8, 0.56)),
			# The room's walls and roof carry the beach backdrop: palms, sea and sky from the scene art.
			"wall": Materials.backdrop_material(),
			"plate": Materials.lattice_trim(),
			"floor": Materials.sandstone(Color(1.0, 0.84, 0.58)),   # the room's sand floor under the channels
			"roof": Materials.backdrop_material(),
			"finish": Color(0.98, 0.85, 0.35),
		},
		"segments": segments,
	}


static func environment() -> Dictionary:
	return {
		# Sunny golden-hour Hawaii in the Mario Kart style: a bright candy-blue sky, warm sand, turquoise sea.
		# Sky: seen from outside the room, and it lights the room through the ambient term.
		"sky_top": Color(0.08, 0.5, 1.0),           # bright sunny blue overhead
		"sky_horizon": Color(0.62, 0.93, 1.0),      # pale haze at the horizon; the fog uses this colour too
		"ground_horizon": Color(1.0, 0.9, 0.66),    # golden sand at the horizon
		"ground_bottom": Color(0.9, 0.74, 0.46),
		# Sun: a low golden-hour sun, about 24 degrees up, with soft shadows and a visible disc.
		"sun_rot": Vector3(-24.0, 35.0, 0.0),
		"sun_energy": 1.7,                          # raised from 1.5 to offset the lower sun angle (less light on the ground)
		"sun_color": Color(1.0, 0.88, 0.68),        # warm gold
		"sun_angular": 1.2,                         # degrees: the sun's apparent size, which softens shadow edges
		"sun_shadows": true,                        # the sealed roof hides the sun indoors; these shadows show outside
		"shadow_distance": 300.0,                   # m: covers the whole course; two cascades, the near one sharp
		"sun_shaft": 1.5,                           # how strongly the sun lights the haze (light shafts)
		# Fill: an unshadowed warm light that stands in for sunlight getting into the sealed room.
		# It ignores the roof, so lower fill_energy if the tunnel looks flat or too bright.
		"fill_rot": Vector3(-40.0, 0.0, 0.0),
		"fill_energy": 0.3,
		"fill_color": Color(1.0, 0.9, 0.74),
		# Ambient light and global illumination.
		"ambient": 0.9,
		"sdfgi_energy": 1.2,                        # realtime bounce light (Forward+ only); G turns it off
		"sdfgi_cascades": 4,                        # four cascades reach about 200 m around the camera
		"ssao_radius": 1.6,                         # m: contact shadows under palms and props, and in the room's corners
		"ssao_intensity": 1.4,
		# Atmosphere: a light volumetric haze in the horizon colour. Lanterns glow inside it.
		"fog_color": Color(0.62, 0.93, 1.0),
		"fog_density": 0.002,                       # per metre: light haze over the course's length
		"fog_length": 200.0,                        # m: how far the haze volume reaches from the camera
		"fog_anisotropy": 0.6,                      # forward scatter: the haze brightens toward the sun
		"fog_ambient": 0.2,                         # a little sky light in the haze; more would wash out the far walls
		# Post: Filmic with the previous white point, so the overall brightness stays where it was.
		# A test render with ACES at a lower white point came out pale, so ACES was dropped.
		"exposure": 1.0,
		"tonemap_white": 6.0,                       # the scene level that maps to full white
		"glow": 0.7,
		"glow_bloom": 0.04,
		"glow_threshold": 1.0,                      # only values above 1.0 bloom: the sun, lanterns, sun glints
		"contrast": 1.1,
		"saturation": 1.5,                          # vivid, a little under the previous 1.6 to limit the colour clipping
		"water_deep": Color(0.02, 0.5, 0.88),
		"water_shallow": Color(0.15, 0.95, 0.9),    # bright turquoise
		"water_foam": Color(1.0, 1.0, 0.97),
	}


## The beach backdrop for the room's walls and roof: the scene art (sky, sea, palms), projected from
## three axes so it covers the boxes without UVs. It is lit from within, since the room has no sun.
## Builds the whole map under root. Returns the course parts plus the water material.
static func build(root: Node3D) -> Dictionary:
	# Sand under everything: a large slab whose top is at y = 0. The sea (y = -0.8) shows past its edge.
	# The sand shader takes its colours from uniforms, so they are set here (the box's colour is unused).
	var sand_mat := MapKit.shader_material("res://shaders/sand.gdshader")
	sand_mat.set_shader_parameter("base_color", SAND_COLOR)
	sand_mat.set_shader_parameter("dark_grain", SAND_GRAIN)
	MapKit.box(root, SAND_SIZE, SAND_CENTER, SAND_COLOR, Basis.IDENTITY,
		sand_mat)
	_foam_line(root)
	var water_mat := MapKit.shader_material("res://shaders/water.gdshader")
	MapKit.water(root, -0.8, water_mat)

	var course := MapKit.build_course(root, spec())

	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in PALM_COUNT:
		var side := 1.0 if i % 2 == 0 else -1.0
		var base := Vector3(side * rng.randf_range(PALM_MIN_X, PALM_MAX_X), 0.0, rng.randf_range(-200.0, 20.0))
		PalmTree.build(root, base, rng.randf_range(PALM_HEIGHT.x, PALM_HEIGHT.y), rng)

	var cloud_rng := RandomNumberGenerator.new()
	cloud_rng.seed = 2024
	for i in CLOUD_COUNT:
		var side := 1.0 if i % 2 == 0 else -1.0
		var c := Vector3(side * cloud_rng.randf_range(90.0, 220.0), cloud_rng.randf_range(115.0, 150.0), cloud_rng.randf_range(-240.0, 40.0))
		_cloud(root, c, cloud_rng)

	# The room's beach life: palms, towels, umbrellas, balls, boards and a volleyball net on its floor.
	RoomProps.build(root, course["vees"])
	course["water_material"] = water_mat
	return course


## A white foam band just inside each edge of the sand, where it meets the sea. Visual only.
static func _foam_line(root: Node3D) -> void:
	var half := SAND_SIZE * 0.5
	var x0 := SAND_CENTER.x - half.x
	var x1 := SAND_CENTER.x + half.x
	var z0 := SAND_CENTER.z - half.z
	var z1 := SAND_CENTER.z + half.z
	var bands := [
		[Vector3(SAND_SIZE.x, 0.15, FOAM_WIDTH), Vector3(SAND_CENTER.x, 0.08, z1 - FOAM_WIDTH * 0.5)],
		[Vector3(SAND_SIZE.x, 0.15, FOAM_WIDTH), Vector3(SAND_CENTER.x, 0.08, z0 + FOAM_WIDTH * 0.5)],
		[Vector3(FOAM_WIDTH, 0.15, SAND_SIZE.z), Vector3(x1 - FOAM_WIDTH * 0.5, 0.08, SAND_CENTER.z)],
		[Vector3(FOAM_WIDTH, 0.15, SAND_SIZE.z), Vector3(x0 + FOAM_WIDTH * 0.5, 0.08, SAND_CENTER.z)],
	]
	for band in bands:
		var mesh := BoxMesh.new()
		mesh.size = band[0]
		MapKit.deco(root, mesh, band[1], FOAM_COLOR)


## A fluffy cloud: white puffs on top, softer blue-grey puffs below for the shading. Visual only.
static func _cloud(root: Node3D, center: Vector3, rng: RandomNumberGenerator) -> void:
	for k in rng.randi_range(4, 6):
		var r := rng.randf_range(4.0, 7.0)
		var offset := Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(-1.0, 2.0), rng.randf_range(-5.0, 5.0))
		var puff := SphereMesh.new()
		puff.radius = r
		puff.height = r * 2.0
		MapKit.deco(root, puff, center + offset, Color(1.0, 1.0, 1.0))
		var shade := SphereMesh.new()
		shade.radius = r * 0.8
		shade.height = r * 1.6
		MapKit.deco(root, shade, center + offset + Vector3(0.0, -r * 0.45, 0.0), Color(0.78, 0.84, 0.93))
