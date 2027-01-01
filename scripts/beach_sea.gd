class_name BeachSea
extends RefCounted
## Beach and sea scenery around Surfer's Paradise: a pale shallow band and foam lines on the sea at each shore,
## three boats on the horizon (hull stripes, a cabin with windows, a sail and a flag), a lifeguard tower with a
## ramp, ladder and lifebuoy, three beach huts with thatched roofs, a pier with railings, a distant headland,
## low cloud banks and a flock of gulls. Visual only: nothing here has collision. Call BeachSea.build(parent)
## once; the pieces are added directly under parent. Placement is fixed, so the scene is the same every time.
## The thatch and the pier planks are small procedural textures from PropKit.
##
## Layout in metres, matching map_sunny_shore.gd. The course runs from the origin towards -Z. The sand
## slab covers x -450..450 and z -600..300, with its top at y = 0. Past its edges the sea lies at
## y = -0.8, so the shores are the four sand edges. The near shore (z = 300) is the one the boats, the
## pier and the lifeguard tower face. Everything except the sea strips is at least 60 m from the course.

const SAND_EDGE_X: float = 450.0          # the sand slab's half-width: the east and west shores
const SAND_LENGTH: float = 900.0          # the sand slab's side length
const SAND_Z_CENTRE: float = -150.0
const SAND_Z_NEAR: float = 300.0          # the near (+Z) shore
const SAND_Z_FAR: float = -600.0          # the far (-Z) shore

# The sea's waves run from y = -0.9 to -0.7 (map_sunny_shore.gd, water.gdshader). The strips sit above that.
const BAND_WIDTH: float = 16.0            # m of shallow water out from each shore
const BAND_Y: float = -0.64               # a thin slab from -0.66 to -0.62
const FOAM_WIDTH: float = 1.2             # m across one foam line
const FOAM_Y: float = -0.6                # a slab from -0.65 to -0.55
const FOAM_OFFSETS: Array = [2.5, 9.0, 17.0]   # m out from each sand edge
const SHALLOW_COLOR: Color = Color(0.62, 0.98, 0.93, 0.5)   # pale turquoise, see-through
const FOAM_COLOR: Color = Color(1.0, 1.0, 1.0, 0.55)        # white, gentle alpha

const WHITE: Color = Color(1.0, 1.0, 1.0)
const WOOD: Color = Color(0.86, 0.6, 0.34)
const GLASS: Color = Color(0.12, 0.22, 0.36)
const POST_WOOD: Color = Color(0.62, 0.4, 0.22)
const RED_BUOY: Color = Color(0.92, 0.14, 0.12)   # the lifebuoy's ring

## Boats on the horizon, 340 to 375 m from the start, on the sea beyond the near shore.
## Each entry: position, yaw in degrees (the bow is +Z), hull colour, sail colour.
const BOATS: Array = [
	[Vector3(-123.0, 0.0, 338.0), 80.0, Color(0.95, 0.18, 0.15), Color(1.0, 1.0, 1.0)],
	[Vector3(82.0, 0.0, 330.0), 200.0, Color(1.0, 0.82, 0.12), Color(1.0, 0.35, 0.1)],
	[Vector3(140.0, 0.0, 348.0), -30.0, Color(0.1, 0.75, 0.85), Color(1.0, 0.95, 0.6)],
]

const TOWER_AT: Vector3 = Vector3(100.0, 0.0, 268.0)   # 100 m from the centreline, 32 m back from the shore
const TOWER_HALF: float = 1.6                          # half the platform's width
const TOWER_LEG_TOP: float = 6.0                       # the platform stands on four legs this high

## Beach huts behind the beach, 128 to 158 m from the centreline, all facing the sea.
## Each entry: position, wall colour, straw tint for the thatch.
const HUTS: Array = [
	[Vector3(128.0, 0.0, 205.0), Color(0.2, 0.9, 0.85), Color(1.0, 0.86, 0.5)],
	[Vector3(-138.0, 0.0, 214.0), Color(1.0, 0.85, 0.2), Color(0.98, 0.74, 0.4)],
	[Vector3(158.0, 0.0, 232.0), Color(1.0, 0.42, 0.68), Color(1.0, 0.9, 0.6)],
]

const PIER_AT: Vector3 = Vector3(-150.0, 0.0, 296.0)   # the deck runs 20 m out from the near shore

## Distant headlands at the edge of the horizon. Each is a few overlapping lumps, so it reads as a ridge
## rather than a dome. Each lump: x, z, radius, height (its centre sits a quarter of its height up).
const HEADLANDS: Array = [
	[[-470.0, 840.0, 110.0, 120.0], [-360.0, 820.0, 130.0, 170.0], [-250.0, 840.0, 90.0, 110.0]],
	[[-130.0, 930.0, 70.0, 90.0], [-60.0, 940.0, 50.0, 60.0]],
]
const HEADLAND_COLOR: Color = Color(0.55, 0.56, 0.9)   # soft lavender-blue

## Low cloud banks over the sea and the horizon, 58 to 74 m up, well away from the course roof.
## Each bank is drawn at CLOUD_SCALE so it still reads at that distance.
const CLOUD_SCALE: float = 1.8
const CLOUD_BANKS: Array = [
	Vector3(-210.0, 66.0, 520.0),
	Vector3(260.0, 60.0, 430.0),
	Vector3(-300.0, 74.0, 700.0),
]
## Puffs relative to a bank's centre: x, y, z, radius. White tops, grey-blue bases for shading.
const CLOUD_TOP: Array = [
	[-18.0, 0.0, 0.0, 8.0], [-8.0, 2.0, 2.0, 10.0], [4.0, 3.0, -1.0, 11.0], [15.0, 1.0, 1.0, 9.0], [24.0, -1.0, 0.0, 7.0],
]
const CLOUD_BASE: Array = [
	[-10.0, -4.0, 0.0, 7.0], [6.0, -4.0, 1.0, 8.0], [18.0, -4.0, 0.0, 6.0],
]

## A flock of gulls high in the sky, over the beach and away from the course. Each entry: position, yaw in degrees.
const GULL_SCALE: float = 2.5   # drawn larger than life so they read as marks in the sky
const GULLS: Array = [
	[Vector3(120.0, 112.0, 262.0), 20.0],
	[Vector3(138.0, 118.0, 282.0), 110.0],
	[Vector3(150.0, 108.0, 258.0), -40.0],
	[Vector3(106.0, 121.0, 290.0), 75.0],
	[Vector3(164.0, 114.0, 276.0), 160.0],
]


## Adds all the beach and sea scenery under parent.
static func build(parent: Node3D) -> void:
	_shore_detail(parent)
	for i in BOATS.size():
		var boat: Array = BOATS[i]
		_boat(parent, i + 1, boat[0], boat[1], boat[2], boat[3])
	_lifeguard_tower(parent, TOWER_AT)
	for i in HUTS.size():
		var hut: Array = HUTS[i]
		_beach_hut(parent, i + 1, hut[0], hut[1], hut[2])
	_pier(parent, PIER_AT)
	for i in HEADLANDS.size():
		var lumps: Array = HEADLANDS[i]
		_headland(parent, i + 1, lumps)
	for i in CLOUD_BANKS.size():
		var bank: Vector3 = CLOUD_BANKS[i]
		_cloud_bank(parent, i + 1, bank)
	for i in GULLS.size():
		var gull: Array = GULLS[i]
		_gull(parent, i + 1, gull[0], gull[1])


## Each sand edge gets a pale shallow band just out to sea, with foam lines laid along it.
static func _shore_detail(parent: Node3D) -> void:
	# Each shore: the edge point on the sand, the direction out to sea, the direction along the shore, a label.
	var shores: Array = [
		[Vector3(0.0, 0.0, SAND_Z_NEAR), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), "Near"],
		[Vector3(0.0, 0.0, SAND_Z_FAR), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), "Far"],
		[Vector3(SAND_EDGE_X, 0.0, SAND_Z_CENTRE), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), "East"],
		[Vector3(-SAND_EDGE_X, 0.0, SAND_Z_CENTRE), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), "West"],
	]
	for shore in shores:
		var edge: Vector3 = shore[0]
		var out: Vector3 = shore[1]
		var along: Vector3 = shore[2]
		var label: String = shore[3]
		_strip(parent, "BeachSea_Shallows_" + label, _out_point(edge, out, BAND_WIDTH * 0.5, BAND_Y),
			out, along, BAND_WIDTH, 0.04, SHALLOW_COLOR)
		for i in FOAM_OFFSETS.size():
			var offset: float = FOAM_OFFSETS[i]
			_strip(parent, "BeachSea_Foam_%s%d" % [label, i + 1], _out_point(edge, out, offset, FOAM_Y),
				out, along, FOAM_WIDTH, 0.1, FOAM_COLOR)


## A long flat strip lying along a shore. Its width runs out to sea from centre; it has no shadow.
static func _strip(parent: Node3D, node_name: String, centre: Vector3, out: Vector3, along: Vector3,
		width: float, thick: float, color: Color) -> void:
	var size: Vector3 = Vector3(absf(along.x) * SAND_LENGTH + absf(out.x) * width, thick,
		absf(along.z) * SAND_LENGTH + absf(out.z) * width)
	var strip: MeshInstance3D = _box(parent, size, color, centre)
	strip.name = node_name
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The point d metres out from a sand edge, at height y.
static func _out_point(edge: Vector3, out: Vector3, d: float, y: float) -> Vector3:
	return Vector3(edge.x + out.x * d, y, edge.z + out.z * d)


## A small boat: a hull with a prow, white stripes along the sides, a wooden deck, a cabin with windows, a mast
## with a sail and a flag. The bow points +Z.
static func _boat(parent: Node3D, n: int, at: Vector3, yaw: float, hull_col: Color, sail_col: Color) -> void:
	var boat: Node3D = _group(parent, "BeachSea_Boat%d" % n, at, yaw)
	# The hull sits in the water: its bottom at the sea's mean height, its deck a little above.
	_box(boat, Vector3(2.2, 0.7, 6.0), hull_col, Vector3(0.0, -0.45, 0.0))
	# The prow: a triangle lying flat, its base on the hull's front edge (z = 3) and its point at z = 5.
	_prism(boat, Vector3(2.2, 2.0, 0.7), hull_col, Vector3(0.0, -0.45, 4.0),
		Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(90.0)))
	# A white stripe down each side, and the wooden deck.
	for s in 2:
		var sx: float = -1.11 if s == 0 else 1.11
		_box(boat, Vector3(0.06, 0.16, 5.6), WHITE, Vector3(sx, -0.25, 0.0))
	_box(boat, Vector3(2.1, 0.08, 5.6), WOOD, Vector3(0.0, -0.08, 0.0))
	# The cabin, with a coloured roof and two windows a side.
	_box(boat, Vector3(1.5, 1.0, 2.0), WHITE, Vector3(0.0, 0.42, -0.6))
	_box(boat, Vector3(1.62, 0.1, 2.12), hull_col, Vector3(0.0, 0.98, -0.6))
	for s in 2:
		var wx: float = -0.76 if s == 0 else 0.76
		for zz in [-1.1, -0.1]:
			_box(boat, Vector3(0.04, 0.38, 0.5), GLASS, Vector3(wx, 0.5, zz))
	# The mast, the sail on it, and a flag at the top.
	_cylinder(boat, 0.06, 3.1, WHITE, Vector3(0.0, 1.45, -0.6))
	_prism(boat, Vector3(1.9, 2.8, 0.05), sail_col, Vector3(0.0, 1.4, -0.6),
		Basis(Vector3(0.0, 1.0, 0.0), deg_to_rad(90.0)))
	_box(boat, Vector3(0.6, 0.3, 0.03), hull_col, Vector3(0.3, 2.9, -0.6))


## A lifeguard tower: four legs with cross braces, a platform with a railing, a ramp of steps up the -Z side,
## a ladder up the +Z side, a red and white lifebuoy on the rail, and a gable roof that is red on one side and
## yellow on the other, with white trim under the eaves.
static func _lifeguard_tower(parent: Node3D, at: Vector3) -> void:
	var tower: Node3D = _group(parent, "BeachSea_LifeguardTower", at, 0.0)
	var floor_y: float = TOWER_LEG_TOP + 0.3
	for i in 4:
		var sx: float = -1.0 if i % 2 == 0 else 1.0
		var sz: float = -1.0 if i < 2 else 1.0
		_cylinder(tower, 0.28, TOWER_LEG_TOP, WHITE, Vector3(sx * TOWER_HALF, TOWER_LEG_TOP * 0.5, sz * TOWER_HALF))
	# Cross braces low on the legs, on the two long sides.
	for s in 2:
		var bz: float = -TOWER_HALF if s == 0 else TOWER_HALF
		_box(tower, Vector3(2.0 * TOWER_HALF, 0.12, 0.1), WHITE, Vector3(0.0, 2.2, bz))
		_box(tower, Vector3(2.0 * TOWER_HALF, 0.12, 0.1), WHITE, Vector3(0.0, 4.0, bz))
	_box(tower, Vector3(3.8, 0.3, 3.8), WHITE, Vector3(0.0, TOWER_LEG_TOP + 0.15, 0.0))
	# Corner posts carry the roof. A top rail and a mid rail run round each side.
	for i in 4:
		var sx: float = -1.0 if i % 2 == 0 else 1.0
		var sz: float = -1.0 if i < 2 else 1.0
		_box(tower, Vector3(0.14, 1.4, 0.14), WHITE, Vector3(sx * TOWER_HALF, floor_y + 0.7, sz * TOWER_HALF))
	for i in 2:
		var rail_y: float = floor_y + 0.9 if i == 0 else floor_y + 0.45
		for s in 2:
			var side: float = -TOWER_HALF if s == 0 else TOWER_HALF
			_box(tower, Vector3(2.0 * TOWER_HALF, 0.1, 0.1), WHITE, Vector3(0.0, rail_y, side))
			_box(tower, Vector3(0.1, 0.1, 2.0 * TOWER_HALF), WHITE, Vector3(side, rail_y, 0.0))
	# A ramp of steps up the -Z side, from the sand to the platform's edge (rise 6 m over run 4.5 m).
	var run: float = 4.5
	var rise: float = TOWER_LEG_TOP
	var ramp_len: float = sqrt(run * run + rise * rise)
	_box(tower, Vector3(1.0, 0.12, ramp_len), WOOD, Vector3(0.0, rise * 0.5, -TOWER_HALF - 0.3 - run * 0.5),
		Basis(Vector3(1.0, 0.0, 0.0), -atan2(rise, run)))
	# A ladder on the +Z side: two rails and five rungs.
	for x in [0.6, 1.2]:
		_box(tower, Vector3(0.06, rise, 0.06), WHITE, Vector3(x, rise * 0.5, TOWER_HALF + 0.3))
	for y in [1.0, 2.2, 3.4, 4.6, 5.6]:
		_box(tower, Vector3(0.66, 0.05, 0.05), WHITE, Vector3(0.9, y, TOWER_HALF + 0.3))
	# A lifebuoy on the -Z railing: a red ring with its face towards the sea.
	var buoy := TorusMesh.new()
	buoy.inner_radius = 0.21
	buoy.outer_radius = 0.35
	buoy.rings = 16
	buoy.ring_segments = 8
	_part(tower, buoy, PropKit.mat(RED_BUOY, 0.6), Vector3(0.0, floor_y + 0.75, -TOWER_HALF - 0.12), Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(90.0)))
	# The roof: two slopes meeting at a ridge along Z. The left slope is red, the right one yellow.
	var pitch: float = deg_to_rad(25.0)
	var eave_y: float = floor_y + 1.4
	var run_roof: float = TOWER_HALF + 0.3
	var ridge_y: float = eave_y + run_roof * tan(pitch)
	var slope_len: float = run_roof / cos(pitch) + 0.1
	for i in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var roof_col: Color = Color(0.92, 0.12, 0.1) if i == 0 else Color(1.0, 0.82, 0.1)
		var tilt: float = -side * pitch
		_box(tower, Vector3(slope_len, 0.12, 4.2), roof_col,
			Vector3(side * run_roof * 0.5, ridge_y - run_roof * 0.5 * tan(pitch), 0.0),
			Basis(Vector3(0.0, 0.0, 1.0), tilt))
		# White trim along the eave, on the outer edge of each slope.
		_box(tower, Vector3(0.1, 0.1, 4.4), WHITE, Vector3(side * (run_roof + 0.05), eave_y - 0.02, 0.0))


## A beach hut: a box with a thatched gable roof, a door and a window on its front (+Z) wall, a step up to the
## door and two posts carrying a little porch.
static func _beach_hut(parent: Node3D, n: int, at: Vector3, wall_col: Color, straw_tint: Color) -> void:
	var hut: Node3D = _group(parent, "BeachSea_Hut%d" % n, at, 0.0)
	_box(hut, Vector3(4.0, 2.6, 3.0), wall_col, Vector3(0.0, 1.3, 0.0))
	_thatch_roof(hut, straw_tint)
	_box(hut, Vector3(0.9, 1.7, 0.1), Color(0.1, 0.45, 0.95), Vector3(-0.6, 0.85, 1.55))
	_box(hut, Vector3(0.9, 0.7, 0.1), Color(0.75, 0.95, 1.0), Vector3(0.9, 1.7, 1.55))
	_box(hut, Vector3(1.6, 0.18, 0.7), WOOD, Vector3(-0.6, 0.09, 2.0))
	for s in 2:
		var px: float = -1.9 if s == 0 else 1.9
		_cylinder(hut, 0.07, 2.6, WOOD, Vector3(px, 1.3, 2.1))


## A thatched gable roof over a 4 by 3 m hut: rows of straw on each slope from the eaves to the ridge, and
## the two gable ends filled in. The straw texture carries the strokes, and straw_tint colours it.
static func _thatch_roof(hut: Node3D, straw_tint: Color) -> void:
	var half_x: float = 2.2      # the roof overhangs the 4 m wall by 0.2 m at each end
	var half_z: float = 1.9      # and the 3 m wall by 0.4 m at each side
	var eave_y: float = 2.6
	var ridge_y: float = 3.9
	var rows := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s_idx in 2:
		var s: float = 1.0 if s_idx == 0 else -1.0
		var slope_n := Vector3(0.0, 1.9, s * 1.33).normalized()
		for r in rows:
			var f0 := float(r) / rows
			var f1 := float(r + 1) / rows
			var a := Vector3(-half_x, eave_y + (ridge_y - eave_y) * f0, s * half_z * (1.0 - f0))
			var b := Vector3(half_x, a.y, a.z)
			var c := Vector3(-half_x, eave_y + (ridge_y - eave_y) * f1, s * half_z * (1.0 - f1))
			var d := Vector3(half_x, c.y, c.z)
			_uv_tri(st, a, b, d, slope_n, Vector2(0.0, f0), Vector2(1.0, f0), Vector2(1.0, f1))
			_uv_tri(st, a, d, c, slope_n, Vector2(0.0, f0), Vector2(1.0, f1), Vector2(0.0, f1))
	for s_idx in 2:
		var sx: float = -half_x if s_idx == 0 else half_x
		var end_n := Vector3(-1.0 if s_idx == 0 else 1.0, 0.0, 0.0)
		var p0 := Vector3(sx, eave_y, -half_z)
		var p1 := Vector3(sx, eave_y, half_z)
		var p2 := Vector3(sx, ridge_y, 0.0)
		_uv_tri(st, p0, p1, p2, end_n, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0))
	var mi := MeshInstance3D.new()
	mi.name = "Thatch"
	mi.mesh = st.commit()
	mi.material_override = PropKit.textured_mat(PropKit.thatch_texture(), straw_tint, 0.95)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hut.add_child(mi)


## A triangle with uvs and a normal n. Its winding is chosen so it faces n.
static func _uv_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var p := b
	var q := c
	var up := ub
	var uq := uc
	if (b - a).cross(c - a).dot(n) < 0.0:
		p = c
		q = b
		up = uc
		uq = ub
	st.set_normal(n)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(up)
	st.add_vertex(p)
	st.set_normal(n)
	st.set_uv(uq)
	st.add_vertex(q)


## A wooden pier: a 20 m deck with a plank texture and railings on both sides, running out from the near shore
## (+Z), on posts down into the sea.
static func _pier(parent: Node3D, at: Vector3) -> void:
	var pier: Node3D = _group(parent, "BeachSea_Pier", at, 0.0)
	var deck_mat: StandardMaterial3D = PropKit.textured_mat(PropKit.deck_texture(), WHITE, 0.8)
	deck_mat.uv1_scale = Vector3(4.0, 6.0, 1.0)
	var deck := BoxMesh.new()
	deck.size = Vector3(3.0, 0.3, 20.0)
	_part(pier, deck, deck_mat, Vector3(0.0, 0.45, 10.0), Basis.IDENTITY)
	# Railings: a top rail and a mid rail on each side, with posts every 4 m.
	for s in 2:
		var x: float = -1.45 if s == 0 else 1.45
		_box(pier, Vector3(0.08, 0.08, 20.0), WOOD, Vector3(x, 1.05, 10.0))
		_box(pier, Vector3(0.08, 0.08, 20.0), WOOD, Vector3(x, 0.8, 10.0))
		for k in 5:
			_cylinder(pier, 0.05, 0.45, WOOD, Vector3(x, 0.83, 2.0 + 4.0 * k))
	for i in 4:
		var z: float = 1.0 + 6.0 * i
		for s in 2:
			var x: float = -1.2 if s == 0 else 1.2
			_cylinder(pier, 0.2, 1.9, POST_WOOD, Vector3(x, -0.65, z))


## A distant headland: overlapping rounded lumps, partly sunk in the sea, in soft lavender-blue.
static func _headland(parent: Node3D, n: int, lumps: Array) -> void:
	var rock: Node3D = _group(parent, "BeachSea_Headland%d" % n, Vector3.ZERO, 0.0)
	for lump in lumps:
		var l: Array = lump
		var height: float = l[3]
		# Few facets, so the lumps read as rock rather than as the soft clouds they would be when smooth.
		var mesh: SphereMesh = SphereMesh.new()
		mesh.radius = l[2]
		mesh.height = height
		mesh.radial_segments = 7
		mesh.rings = 4
		_part(rock, mesh, _mat(HEADLAND_COLOR), Vector3(l[0], height * 0.25, l[1]), Basis.IDENTITY)


## A low cloud bank: white puffs on top, grey-blue puffs underneath, flattened so it reads as a bank.
static func _cloud_bank(parent: Node3D, n: int, at: Vector3) -> void:
	var bank: Node3D = _group(parent, "BeachSea_Cloud%d" % n, at, 0.0)
	bank.scale = Vector3.ONE * CLOUD_SCALE
	var white: Color = Color(1.0, 1.0, 1.0)
	var shade: Color = Color(0.78, 0.86, 0.96)
	for p in CLOUD_TOP:
		_sphere(bank, p[3], p[3] * 1.4, white, Vector3(p[0], p[1], p[2]))
	for p in CLOUD_BASE:
		_sphere(bank, p[3], p[3] * 1.4, shade, Vector3(p[0], p[1], p[2]))


## A gull, seen from the front: two thin white wings raised at their tips, so the pair makes a V.
static func _gull(parent: Node3D, n: int, at: Vector3, yaw: float) -> void:
	var gull: Node3D = _group(parent, "BeachSea_Gull%d" % n, at, yaw)
	gull.scale = Vector3.ONE * GULL_SCALE
	var white: Color = Color(1.0, 1.0, 1.0)
	var wing: Vector3 = Vector3(1.6, 0.05, 0.25)
	var axis: Vector3 = Vector3(0.0, 0.0, 1.0)
	_box(gull, wing, white, Vector3(-0.725, 0.338, 0.0), Basis(axis, deg_to_rad(-25.0)))
	_box(gull, wing, white, Vector3(0.725, 0.338, 0.0), Basis(axis, deg_to_rad(25.0)))


## A named group node at a position and yaw, added under parent.
static func _group(parent: Node3D, node_name: String, at: Vector3, yaw: float) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = node_name
	group.position = at
	group.rotation_degrees = Vector3(0.0, yaw, 0.0)
	parent.add_child(group)
	return group


static func _box(group: Node3D, size: Vector3, color: Color, at: Vector3, rot: Basis = Basis.IDENTITY) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _part(group, mesh, _mat(color), at, rot)


static func _prism(group: Node3D, size: Vector3, color: Color, at: Vector3, rot: Basis = Basis.IDENTITY) -> MeshInstance3D:
	var mesh: PrismMesh = PrismMesh.new()
	mesh.size = size
	return _part(group, mesh, _mat(color), at, rot)


static func _cylinder(group: Node3D, radius: float, height: float, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	return _part(group, mesh, _mat(color), at, Basis.IDENTITY)


static func _sphere(group: Node3D, radius: float, height: float, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	return _part(group, mesh, _mat(color), at, Basis.IDENTITY)


## Adds one mesh under group at a position and orientation, with a material, and returns it.
static func _part(group: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot: Basis) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.transform = Transform3D(rot, at)
	group.add_child(part)
	return part


## A plain bright material with no texture. Opaque colours are shared through PropKit; a colour with alpha
## below 1 gets its own material, which blends over what is behind it.
static func _mat(color: Color) -> StandardMaterial3D:
	if color.a >= 1.0:
		return PropKit.mat(color, 0.8)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat
