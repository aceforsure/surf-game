class_name RoomProps
extends RefCounted
## Beach life inside the course room: palms, towel groups with bags, umbrellas with coolers, beach
## balls, surfboards and a volleyball net. They stand on the room's floor plate, beside the channels
## and inside the walls, so the rider sees them while surfing. They have no collision: they are
## decoration, kept clear of the slabs. Seeded, so every run looks the same. The textures and the
## larger meshes (towel cloth, canopy, board, net) come from PropKit, which BeachProps shares.

const LAT_MIN := 8.0        # m from the channel's centreline: nearest a prop may stand
const LAT_MAX := 12.0       # m: furthest a prop may stand (the room's walls are 14 m out)
const FLOOR_DROP := 1.5     # m: the plate's top is this far under the channel's floor (MapKit.PLATE_DEPTH)

const TOWEL_COLORS := [Color(0.95, 0.25, 0.3), Color(0.2, 0.6, 0.95), Color(1.0, 0.85, 0.2), Color(0.3, 0.85, 0.5), Color(1.0, 0.5, 0.75)]
const TOWEL_SIZE := Vector3(0.9, 0.03, 1.9)
const UMBRELLA_COLORS := [Color(0.95, 0.2, 0.2), Color(1.0, 0.85, 0.15), Color(0.15, 0.7, 0.95), Color(1.0, 0.5, 0.75)]
const CANOPY_GORES := 12
const BAG_COLOR := Color(0.55, 0.36, 0.22)
const BAG_SIZE := Vector3(0.5, 0.35, 0.3)
const COOLER_COLOR := Color(0.3, 0.75, 1.0)
const BOARD_COLORS := [Color(0.2, 0.85, 0.85), Color(1.0, 0.45, 0.2), Color(1.0, 0.95, 0.4)]
const BOARD_LENGTH := 2.4
const BOARD_STRINGER := Color(0.12, 0.2, 0.42)
const POLE_COLOR := Color(0.95, 0.95, 0.9)


## Builds the room's props along every vee. vees is the list of vee pieces that MapKit returns.
static func build(root: Node3D, vees: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in vees.size():
		var vee: Dictionary = vees[i]
		var mid: Vector3 = vee["mid"]
		var base: Basis = vee["rot"]
		var length: float = vee["length"]
		for side in [-1.0, 1.0]:
			# Two palms on each side, about a quarter and three quarters of the way along the vee.
			for k in 2:
				var zoff := -length * (0.25 + 0.5 * float(k))
				var lat := rng.randf_range(LAT_MIN + 1.0, LAT_MAX + 1.0)
				PalmTree.build(root, _floor_point(mid, base, side * lat, zoff), rng.randf_range(6.0, 8.0), rng)
			# A towel group with a bag, and an umbrella with a cooler beside it.
			_towels(root, _floor_point(mid, base, side * rng.randf_range(LAT_MIN, LAT_MAX), -length * rng.randf_range(0.1, 0.9)), rng)
			_umbrella(root, _floor_point(mid, base, side * rng.randf_range(LAT_MIN, LAT_MAX), -length * rng.randf_range(0.2, 0.8)), rng)
			# A surfboard stood on its tail, and a beach ball, on the far side.
			_board(root, _floor_point(mid, base, side * rng.randf_range(LAT_MIN, LAT_MAX), -length * rng.randf_range(0.3, 0.7)), rng)
		_ball(root, _floor_point(mid, base, -rng.randf_range(LAT_MIN, LAT_MAX), -length * rng.randf_range(0.2, 0.8)))
		# A volleyball net beside every other vee, running along the course.
		if i % 2 == 0:
			_net(root, _floor_point(mid, base, -10.0, -length * 0.5), base)


## A point on the room's floor plate: lateral metres from the channel's centreline, zoff metres along it.
static func _floor_point(mid: Vector3, base: Basis, lateral: float, zoff: float) -> Vector3:
	return mid + base * Vector3(lateral, 0.0, zoff) + Vector3(0.0, -FLOOR_DROP, 0.0)


static func _add(root: Node3D, mesh: Mesh, xform: Transform3D, material: Material) -> MeshInstance3D:
	return PropKit.part(root, "Prop", mesh, xform, material)


## Two towels side by side, a bag at their foot with its handle up.
static func _towels(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf_range(0.0, TAU)
	var basis := Basis(Vector3.UP, yaw)
	for k in 2:
		var off := basis * Vector3(float(k) * 1.1 - 0.55, 0.0, 0.0)
		var colour: Color = TOWEL_COLORS[rng.randi() % TOWEL_COLORS.size()]
		var pattern := rng.randi() % 3
		var mat := PropKit.textured_mat(PropKit.towel_texture(colour, pattern))
		_add(root, PropKit.towel_mesh(TOWEL_SIZE), Transform3D(basis, at + off), mat)
	var bag := Node3D.new()
	bag.name = "Bag"
	bag.transform = Transform3D(basis, at + basis * Vector3(0.0, 0.0, -1.2))
	root.add_child(bag)
	PropKit.add_bag(bag, BAG_COLOR, BAG_SIZE)


## An umbrella, a little tilted, with a striped scalloped canopy, and a cooler beside it.
static func _umbrella(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var umb := Node3D.new()
	umb.name = "Umbrella"
	var tilt := Vector3(rng.randf_range(-0.07, 0.07), 0.0, rng.randf_range(-0.07, 0.07))
	umb.transform = Transform3D(Basis.from_euler(tilt), at)
	root.add_child(umb)
	var pole_top := 2.4
	PropKit.part(umb, "Pole", PropKit.cylinder(0.05, 0.04, pole_top), Transform3D(Basis.IDENTITY, Vector3(0.0, pole_top * 0.5, 0.0)), PropKit.mat(POLE_COLOR, 0.4))
	var stripe: Color = UMBRELLA_COLORS[rng.randi() % UMBRELLA_COLORS.size()]
	var canopy_rim := pole_top - 0.1
	PropKit.part(umb, "Canopy", PropKit.canopy_mesh(1.4, 0.5, CANOPY_GORES, stripe, PropKit.WHITE_CLOTH),
		Transform3D(Basis.IDENTITY, Vector3(0.0, canopy_rim, 0.0)), PropKit.vertex_mat(true, 0.75))
	PropKit.part(umb, "Finial", PropKit.sphere(0.07), Transform3D(Basis.IDENTITY, Vector3(0.0, canopy_rim + 0.55, 0.0)), PropKit.mat(PropKit.RED, 0.5))
	var cooler := Node3D.new()
	cooler.name = "Cooler"
	cooler.transform = Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), at + Vector3(1.4, 0.0, 0.6))
	root.add_child(cooler)
	PropKit.add_cooler(cooler, COOLER_COLOR)


## A surfboard stood on its tail, nose up, with its fins on the floor.
static func _board(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var deck: Color = BOARD_COLORS[rng.randi() % BOARD_COLORS.size()]
	var board := PropKit.board_mesh(BOARD_LENGTH, 0.6, 0.08, deck, BOARD_STRINGER, PropKit.WHITE_CLOTH)
	var yaw := rng.randf_range(0.0, TAU)
	_add(root, board, Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, BOARD_LENGTH * 0.5, 0.0)), PropKit.vertex_mat(true, 0.5))


## A beach ball with eight panels, sitting on the floor.
static func _ball(root: Node3D, at: Vector3) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.38
	ball.height = 0.76
	ball.radial_segments = 20
	ball.rings = 10
	_add(root, ball, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.38, 0.0)), PropKit.textured_mat(PropKit.ball_texture(), Color.WHITE, 0.45))


## A volleyball net across the room, running along the course: two poles on flat feet, a mesh panel
## between them, and white tape along the top.
static func _net(root: Node3D, at: Vector3, base: Basis) -> void:
	var pole_h := 2.5
	var post_mat := PropKit.mat(POLE_COLOR, 0.4)
	for s in [-4.5, 4.5]:
		var foot := at + base * Vector3(0.0, 0.0, s)
		PropKit.part(root, "Foot", PropKit.box(Vector3(0.6, 0.06, 0.6)), Transform3D(base, foot + Vector3(0.0, 0.03, 0.0)), PropKit.mat(PropKit.HANDLE_DARK, 0.6))
		PropKit.part(root, "Pole", PropKit.cylinder(0.05, 0.05, pole_h), Transform3D(Basis.IDENTITY, foot + Vector3(0.0, pole_h * 0.5, 0.0)), post_mat)
		PropKit.part(root, "PoleCap", PropKit.sphere(0.07), Transform3D(Basis.IDENTITY, foot + Vector3(0.0, pole_h + 0.04, 0.0)), post_mat)
	# A quad lies in the XY plane; turn it so its width runs along the course and it faces across the room.
	var quad := QuadMesh.new()
	quad.size = Vector2(9.0, 1.0)
	var net_basis := Basis(base.z, Vector3.UP, base.x)
	PropKit.part(root, "NetPanel", quad, Transform3D(net_basis, at + Vector3(0.0, 2.05, 0.0)), PropKit.net_material())
	PropKit.part(root, "NetTape", PropKit.box(Vector3(0.06, 0.07, 9.0)), Transform3D(base, at + Vector3(0.0, 2.56, 0.0)), PropKit.mat(PropKit.WHITE_CLOTH, 0.5))
	PropKit.part(root, "NetCord", PropKit.box(Vector3(0.03, 0.03, 9.0)), Transform3D(base, at + Vector3(0.0, 1.55, 0.0)), PropKit.mat(PropKit.WHITE_CLOTH, 0.5))
