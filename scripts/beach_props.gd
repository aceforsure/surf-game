class_name BeachProps
extends RefCounted
## Parts for a busy beach: towel groups with people, umbrellas, loungers, coolers, bags, surfboards and
## sand castles. Visual only. Scenery decides where they go. Towel cloth, patterns, the canopy and the
## board come from PropKit.

const BOARD_TILT := 60.0         # degrees: the board stands nose-down in the sand
const BOARD_HALF_LEN := 1.2      # m: half the board's length (2.4 m)
const BOARD_SINK := 0.08         # m the nose is pushed into the sand
const LOUNGER_CHANCE := 0.3

const TOWEL_SIZE := Vector3(0.95, 0.03, 1.9)
const TOWEL_SPACING := 2.0       # m between towel centres within a group
const CANOPY_RADIUS := 1.5
const CANOPY_HEIGHT := 0.35      # m the canopy apex rises above its rim
const CANOPY_GORES := 12         # alternating stripes around the canopy
const POLE_RADIUS := 0.035
const POLE_TOP := 2.2            # m: height of the canopy rim above the sand
const POLE_COLOR := Color(0.9, 0.9, 0.92)
const BAG_SIZE := Vector3(0.42, 0.26, 0.14)

const RED := Color(0.95, 0.12, 0.18)
const TEAL := Color(0.05, 0.72, 0.68)
const YELLOW := Color(1.0, 0.82, 0.08)
const PINK := Color(1.0, 0.33, 0.62)
const BLUE := Color(0.1, 0.45, 1.0)
const ORANGE := Color(1.0, 0.5, 0.1)
const NAVY := Color(0.1, 0.2, 0.55)
const WHITE := Color(0.98, 0.98, 0.96)
const DARK_GLASS := Color(0.07, 0.08, 0.12)
const CASTLE_SAND := Color(0.93, 0.68, 0.4)
const SKIN := [Color(0.98, 0.8, 0.66), Color(0.86, 0.62, 0.45), Color(0.6, 0.42, 0.3)]
const TOWEL_COLORS := [RED, TEAL, YELLOW, PINK, BLUE, ORANGE]
const SUIT_COLORS := [RED, TEAL, YELLOW, PINK, BLUE, NAVY]
const HAT_COLORS := [WHITE, YELLOW, PINK, TEAL]
const COOLER_COLORS := [RED, TEAL, YELLOW, PINK]
const BAG_COLORS := [PINK, YELLOW, TEAL]
const BOARD_COLORS := [RED, YELLOW, TEAL, PINK, ORANGE]
const BOARD_STRINGER := Color(0.12, 0.2, 0.42)


## One towel group: 2 to 4 towels, each with a person, and sometimes an umbrella, a cooler, a bag and a lounger.
## Positions inside the group are local to it, so the whole group turns with its yaw.
static func build_group(group: Node3D, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(2, 4)
	var first_x := -TOWEL_SPACING * float(count - 1) * 0.5
	var last_x := first_x + TOWEL_SPACING * float(count - 1)
	for k in count:
		var x := first_x + TOWEL_SPACING * float(k) + rng.randf_range(-0.15, 0.15)
		var z := rng.randf_range(-0.3, 0.3)
		_towel(group, Vector3(x, 0.0, z), rng.randf_range(-0.12, 0.12), rng)
	if rng.randf() < 0.75:
		_umbrella(group, Vector3(0.0, 0.0, 1.55), rng)
	if rng.randf() < 0.35:
		_cooler(group, Vector3(first_x - 1.2, 0.0, 0.3), rng)
	if rng.randf() < 0.3:
		_bag(group, Vector3(last_x + 1.0, 0.0, -0.6), rng)
	if rng.randf() < LOUNGER_CHANCE:
		_lounger(group, Vector3(0.0, 0.0, -2.0), rng)


## A towel: a striped or checked cloth with a slight pillow bulge and a fold, and a person on it.
static func _towel(group: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var towel := Node3D.new()
	towel.name = "Towel"
	towel.set_meta("kind", "towel")
	towel.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	group.add_child(towel)
	var colour := _pick(rng, TOWEL_COLORS)
	var pattern := rng.randi_range(0, 2)
	PropKit.part(towel, "Cloth", PropKit.towel_mesh(TOWEL_SIZE), Transform3D.IDENTITY, PropKit.textured_mat(PropKit.towel_texture(colour, pattern)))
	var head_side := 1.0 if rng.randf() < 0.5 else -1.0
	if rng.randf() < 0.6:
		_lying(towel, head_side, rng)
	else:
		_sitting(towel, head_side, rng)


## A person lying flat on the towel, head at one end (head_side is +1 or -1 along the towel's length).
static func _lying(towel: Node3D, head_side: float, rng: RandomNumberGenerator) -> void:
	var top := TOWEL_SIZE.y
	var body := _part(towel, "Body", _capsule(0.19, 0.95), Vector3(0.0, top + 0.19, 0.0), _pick(rng, SUIT_COLORS), Basis(Vector3.RIGHT, PI * 0.5))
	body.set_meta("kind", "person")
	var head_pos := Vector3(0.0, top + 0.19, 0.62 * head_side)
	_part(towel, "Head", _ball(0.14), head_pos, _pick(rng, SKIN))
	_sunglasses(towel, head_pos, 0.065, 0.09, 0.05 * head_side)
	if rng.randf() < 0.4:
		_hat(towel, head_pos + Vector3(0.0, 0.2, 0.0), rng)


## A person sitting on the towel's end with their legs out across it.
static func _sitting(towel: Node3D, head_side: float, rng: RandomNumberGenerator) -> void:
	var top := TOWEL_SIZE.y
	var z := -0.45 * head_side
	var body := _part(towel, "Body", _capsule(0.19, 0.75), Vector3(0.0, top + 0.375, z), _pick(rng, SUIT_COLORS))
	body.set_meta("kind", "person")
	var head_pos := Vector3(0.0, top + 0.85, z)
	_part(towel, "Head", _ball(0.13), head_pos, _pick(rng, SKIN))
	_sunglasses(towel, head_pos, 0.06, 0.02, 0.12)
	_part(towel, "Legs", _box(Vector3(0.3, 0.14, 0.5)), Vector3(0.0, top + 0.07, -0.2 * head_side), _pick(rng, SKIN))
	if rng.randf() < 0.4:
		_hat(towel, head_pos + Vector3(0.0, 0.17, 0.0), rng)


## A pair of dark sunglasses on a head: two lenses, spread either side of the head's centre, lifted and pushed forward.
static func _sunglasses(towel: Node3D, head_pos: Vector3, spread: float, lift: float, forward: float) -> void:
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		_part(towel, "Lens", _box(Vector3(0.08, 0.035, 0.05)), head_pos + Vector3(spread * sx, lift, forward), DARK_GLASS)


static func _hat(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	_part(parent, "Hat", _cyl(0.16, 0.32, 0.1), pos, _pick(rng, HAT_COLORS))


## A striped beach umbrella over the towels: a tilted pole with a finial, and a scalloped dome canopy
## of twelve gores alternating between a stripe colour and white.
static func _umbrella(group: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var umb := Node3D.new()
	umb.name = "Umbrella"
	umb.set_meta("kind", "umbrella")
	var tilt := Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
	umb.transform = Transform3D(Basis.from_euler(tilt), pos)
	group.add_child(umb)
	var pole_top := POLE_TOP + CANOPY_HEIGHT
	PropKit.part(umb, "Pole", PropKit.cylinder(POLE_RADIUS, POLE_RADIUS * 0.8, pole_top), Transform3D(Basis.IDENTITY, Vector3(0.0, pole_top * 0.5, 0.0)), PropKit.mat(POLE_COLOR, 0.4))
	PropKit.part(umb, "Finial", PropKit.sphere(0.06), Transform3D(Basis.IDENTITY, Vector3(0.0, pole_top + 0.03, 0.0)), PropKit.mat(YELLOW, 0.4))
	var colours: Array = [RED, WHITE] if rng.randf() < 0.5 else [TEAL, WHITE]
	var stripe: Color = colours[0]
	PropKit.part(umb, "Canopy", PropKit.canopy_mesh(CANOPY_RADIUS, CANOPY_HEIGHT, CANOPY_GORES, stripe, WHITE),
		Transform3D(Basis.IDENTITY, Vector3(0.0, POLE_TOP, 0.0)), PropKit.vertex_mat(true, 0.75))


## A cooler: a box body, a white lid and a carry loop. Its container node carries the "cooler" tag.
static func _cooler(group: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var cooler := Node3D.new()
	cooler.name = "Cooler"
	cooler.set_meta("kind", "cooler")
	cooler.transform = Transform3D(Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), pos)
	group.add_child(cooler)
	PropKit.add_cooler(cooler, _pick(rng, COOLER_COLORS))


## A beach bag with a loop handle. Its container node carries the "bag" tag.
static func _bag(group: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var bag := Node3D.new()
	bag.name = "Bag"
	bag.set_meta("kind", "bag")
	bag.transform = Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)), pos)
	group.add_child(bag)
	PropKit.add_bag(bag, _pick(rng, BAG_COLORS), BAG_SIZE)


## A beach lounger: a striped fabric seat, a back reclined on its frame, and four white legs.
static func _lounger(group: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var lounger := Node3D.new()
	lounger.name = "Lounger"
	lounger.set_meta("kind", "chair")
	lounger.transform = Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), pos)
	group.add_child(lounger)
	var fabric := PropKit.textured_mat(PropKit.towel_texture(_pick(rng, TOWEL_COLORS), 2), WHITE, 0.8)
	var frame := PropKit.mat(WHITE, 0.5)
	_part_mat(lounger, "Seat", PropKit.box(Vector3(0.7, 0.04, 1.0)), Vector3(0.0, 0.36, 0.0), fabric)
	_part_mat(lounger, "Back", PropKit.box(Vector3(0.7, 0.9, 0.04)), Vector3(0.0, 0.785, -0.7), fabric, Basis(Vector3.RIGHT, -0.45))
	for s in 4:
		var lx := -0.3 if s % 2 == 0 else 0.3
		var lz := -0.45 if s < 2 else 0.45
		_part_mat(lounger, "Leg%d" % s, PropKit.cylinder(0.025, 0.025, 0.36), Vector3(lx, 0.18, lz), frame)


## A sand castle: three stacked tiers, battlements round the bottom tier and a flag. Tagged "castle".
static func castle(home: Node3D, pos: Vector3) -> void:
	var castle := Node3D.new()
	castle.name = "SandCastle"
	castle.set_meta("kind", "castle")
	castle.position = pos
	home.add_child(castle)
	_part(castle, "Tier1", _cyl(1.0, 1.1, 0.6), Vector3(0.0, 0.3, 0.0), CASTLE_SAND)
	_part(castle, "Tier2", _cyl(0.75, 0.85, 0.5), Vector3(0.0, 0.85, 0.0), CASTLE_SAND)
	_part(castle, "Tier3", _cyl(0.5, 0.6, 0.4), Vector3(0.0, 1.3, 0.0), CASTLE_SAND)
	for i in 8:
		var a := TAU * float(i) / 8.0
		_part(castle, "Battlement%d" % i, _box(Vector3(0.22, 0.18, 0.22)), Vector3(cos(a) * 0.95, 0.69, sin(a) * 0.95), CASTLE_SAND)
	_part(castle, "Flagpole", _cyl(0.03, 0.03, 0.9), Vector3(0.0, 1.95, 0.0), WHITE)
	_part(castle, "Flag", _box(Vector3(0.5, 0.28, 0.02)), Vector3(0.25, 2.3, 0.0), RED)


## A surfboard stuck nose-first in the sand at BOARD_TILT degrees, with its fins at the tail (up top).
## The board's mesh runs along its Y axis, so it is turned to lie along Z, with its deck facing up.
static func surfboard(home: Node3D, pos: Vector3, yaw: float, color: Color) -> void:
	var tilt := deg_to_rad(BOARD_TILT)
	var board := Node3D.new()
	board.name = "Surfboard"
	board.set_meta("kind", "surfboard")
	var lift := BOARD_HALF_LEN * sin(tilt) - BOARD_SINK
	board.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -tilt), pos + Vector3(0.0, lift, 0.0))
	home.add_child(board)
	var mesh := PropKit.board_mesh(BOARD_HALF_LEN * 2.0, 0.6, 0.12, color, BOARD_STRINGER, WHITE)
	PropKit.part(board, "Deck", mesh, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), PropKit.vertex_mat(true, 0.5))


# ---- Small helpers -------------------------------------------------------------------------------

## One visual mesh under parent, with a plain colour material.
static func _part(parent: Node3D, part_name: String, mesh: Mesh, pos: Vector3, color: Color, basis: Basis = Basis.IDENTITY) -> MeshInstance3D:
	return PropKit.part(parent, part_name, mesh, Transform3D(basis, pos), PropKit.mat(color))


## One visual mesh under parent, with a given material (used for textured parts).
static func _part_mat(parent: Node3D, part_name: String, mesh: Mesh, pos: Vector3, mat: Material, basis: Basis = Basis.IDENTITY) -> MeshInstance3D:
	return PropKit.part(parent, part_name, mesh, Transform3D(basis, pos), mat)


static func _pick(rng: RandomNumberGenerator, colors: Array) -> Color:
	var c: Color = colors[rng.randi_range(0, colors.size() - 1)]
	return c


static func _box(size: Vector3) -> BoxMesh:
	return PropKit.box(size)


static func _cyl(top_r: float, bottom_r: float, h: float) -> CylinderMesh:
	return PropKit.cylinder(top_r, bottom_r, h)


static func _capsule(radius: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = h
	m.radial_segments = 10
	m.rings = 3
	return m


static func _ball(radius: float) -> SphereMesh:
	return PropKit.sphere(radius)
