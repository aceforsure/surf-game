class_name BeachSea
extends RefCounted
## Bigger parts for the beach: boats, a lifeguard tower, thatched huts, a pier and gulls. Visual only.
## Scenery decides where they go.

const WHITE: Color = Color(1.0, 1.0, 1.0)
const WOOD: Color = Color(0.86, 0.6, 0.34)
const GLASS: Color = Color(0.12, 0.22, 0.36)
const POST_WOOD: Color = Color(0.62, 0.4, 0.22)
const RED_BUOY: Color = Color(0.92, 0.14, 0.12)   # the lifebuoy's ring
const TOWER_HALF: float = 1.6                          # half the platform's width
const TOWER_LEG_TOP: float = 6.0                       # the platform stands on four legs this high


## A small boat: a hull with a prow, white stripes along the sides, a wooden deck, a cabin with windows, a mast
## with a sail and a flag. The bow points +Z.
static func boat(parent: Node3D, n: int, at: Vector3, yaw: float, hull_col: Color, sail_col: Color) -> void:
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
static func lifeguard_tower(parent: Node3D, at: Vector3) -> void:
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
static func beach_hut(parent: Node3D, n: int, at: Vector3, wall_col: Color, straw_tint: Color) -> void:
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
static func pier(parent: Node3D, at: Vector3) -> void:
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


## A gull gliding towards -Z: a plump body, and long bent wings with grey tips.
static func gull(parent: Node3D, n: int, at: Vector3, yaw: float) -> void:
	var bird: Node3D = _group(parent, "BeachSea_Gull%d" % n, at, yaw)
	var body := SphereMesh.new()
	body.radius = 0.16
	body.height = 0.32
	body.radial_segments = 12
	body.rings = 6
	_part(bird, body, PropKit.mat(WHITE, 0.7), Vector3.ZERO, Basis.IDENTITY.scaled(Vector3(0.9, 0.8, 2.3)))
	_part(bird, body, PropKit.mat(WHITE, 0.7), Vector3(0.0, 0.07, -0.36), Basis.IDENTITY.scaled(Vector3.ONE * 0.62))
	_part(bird, PropKit.cylinder(0.005, 0.035, 0.14), PropKit.mat(Color(1.0, 0.66, 0.1), 0.5), Vector3(0.0, 0.05, -0.50), Basis(Vector3.RIGHT, -PI * 0.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		var line := [[Vector3(0.05 * s, 0.05, -0.16), Vector3(0.05 * s, 0.05, 0.16)], [Vector3(0.62 * s, 0.26, -0.24), Vector3(0.62 * s, 0.24, 0.08)], [Vector3(1.35 * s, 0.16, 0.02), Vector3(1.28 * s, 0.15, 0.14)]]
		for seg in 2:
			var col := WHITE if seg == 0 else Color(0.62, 0.66, 0.72)
			for q: Vector3 in [line[seg][0], line[seg + 1][0], line[seg + 1][1], line[seg][0], line[seg + 1][1], line[seg][1]]:
				st.set_normal(Vector3.UP)
				st.set_color(WHITE.lerp(col, clampf(absf(q.x) - 0.5, 0.0, 1.0)))
				st.add_vertex(q)
	_part(bird, st.commit(), PropKit.vertex_mat(true, 0.8), Vector3.ZERO, Basis.IDENTITY)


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
