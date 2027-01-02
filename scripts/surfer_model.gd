class_name SurferModel
extends Node3D
## The surfer seen in third person, on the other players and in the launcher's pictures: an easy-going
## surfer with long blonde hair, a red bandana, a red hibiscus shirt, orange boardshorts and pink
## flip-flops, riding a hot pink board in a low side-on stance. Built from generated shapes by SurferParts.
## On Lost Canopy the surfer dresses for the jungle instead: explorer hat with a parrot feather, leaf shirt,
## khaki shorts with a vine belt, green face paint, and a leaf-green board.
## Faces along -Z. The board is the child node "board". Head parts are on layer 2, the rest on layer 1.

const HEAD_AT := Vector3(0.10, 1.235, -0.13)
const HEAD_SCALE := 1.42
const LEAN_BACK := 0.28       # radians the rider straightens up against a tilted ramp, feet on the board
const GROUP := "surfers"
const DECK := 0.085           # m: top of the board where the feet stand

static var jungle := false     # what every surfer wears. Change it with dress()

var show_head := false         # other players' heads are drawn on the main layer, your own is not
var _rider: Node3D
var _water: GPUParticles3D
var _up := Vector3.UP          # the surface normal the board lies on now, in the parent's space


## Lays the board on a surface. normal is in the parent's space; blend 1 snaps, less eases over.
func lie_on(normal: Vector3, blend: float = 1.0) -> void:
	_up = _up.lerp(normal, blend).normalized()
	var x := _up.cross(Vector3.BACK).normalized()
	basis = Basis(x, _up, x.cross(_up))
	_rider.rotation.z = clampf(-_up.x, -1.0, 1.0) * -LEAN_BACK


## Turns the water behind the board on or off.
func spray(on: bool) -> void:
	_water.emitting = on


func _ready() -> void:
	add_to_group(GROUP)
	_build()


## Puts every surfer in the world into jungle or beach clothes.
static func dress(tree: SceneTree, for_jungle: bool) -> void:
	if jungle == for_jungle:
		return
	jungle = for_jungle
	for surfer: SurferModel in tree.get_nodes_in_group(GROUP):
		for part in surfer.get_children():
			surfer.remove_child(part)
			part.queue_free()
		surfer._build()


func _build() -> void:
	_rider = Node3D.new()
	_rider.name = "rider"
	_rider.position = Vector3(0.0, DECK, 0.0)
	add_child(_rider)
	var body_root := Node3D.new()
	body_root.position = Vector3(0.0, -DECK, 0.0)
	_rider.add_child(body_root)
	var body := SurferParts.new()
	_build_legs(body)
	_build_torso(body)
	_build_arms(body)
	body.attach(body_root)

	var head := Node3D.new()
	head.name = "head"
	# looking down the line, a little over the front shoulder
	head.transform = Transform3D(Basis(Vector3.UP, -0.22) * Basis(Vector3.RIGHT, 0.06), HEAD_AT).scaled_local(Vector3.ONE * HEAD_SCALE)
	body_root.add_child(head)
	var face := SurferParts.new()
	_build_head(face)
	face.attach(head)

	var board := Node3D.new()
	board.name = "board"
	board.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)).scaled_local(Vector3(1.25, 1.0, 1.12))
	add_child(board)
	var board_parts := SurferParts.new()
	board_parts.add_surfboard("board_pink", "board_white", "fin")
	board_parts.attach(board)
	_water = _make_spray()
	_water.emitting = false
	add_child(_water)
	if show_head:
		_to_main_layer(self)


func _to_main_layer(node: Node) -> void:
	var visual := node as VisualInstance3D
	if visual:
		visual.set_layer_mask_value(1, true)
		visual.set_layer_mask_value(2, false)
	for child in node.get_children():
		_to_main_layer(child)


## Bent legs, side-on to the board: the left foot in front, both feet across the deck.
func _build_legs(p: SurferParts) -> void:
	var hip := Vector3(-0.13, 0.63, 0.03)
	var legs := [
		[hip + Vector3(0.02, 0.0, -0.10), Vector3(0.20, 0.45, -0.33), Vector3(0.00, DECK + 0.07, -0.42), -0.35],
		[hip + Vector3(0.02, 0.0, 0.11), Vector3(0.17, 0.40, 0.30), Vector3(-0.02, DECK + 0.07, 0.42), 0.12],
	]
	for leg in legs:
		var h: Vector3 = leg[0]
		var k: Vector3 = leg[1]
		var a: Vector3 = leg[2]
		var turn: float = leg[3]
		p.add_tube("skin", [h.lerp(k, 0.45), h.lerp(k, 0.80), k.lerp(a, 0.04), k.lerp(a, 0.32) + Vector3(-0.012, 0.0, 0.0), k.lerp(a, 0.7), a], [0.082, 0.076, 0.070, 0.068, 0.047, 0.040], 14)
		p.add_ellipsoid("skin", k, Vector3(0.072, 0.072, 0.072), 12, 16)
		# boardshorts to just above the knee, loose at the hem
		p.add_tube("shorts", [h + Vector3(0.0, 0.06, 0.0), h.lerp(k, 0.35), h.lerp(k, 0.72)], [0.118, 0.112, 0.116], 18, false, true, false, Vector2(2.0, 3.0))
		p.add_tube("cream", [h.lerp(k, 0.70), h.lerp(k, 0.745)], [0.119], 18, false, false, false)
		# foot and flip-flop, toes to the right
		var toe := Vector3(cos(turn), 0.0, sin(turn))
		var heel := a + Vector3(0.0, -0.045, 0.0)
		p.add_tube("skin", [heel - toe * 0.055, heel + toe * 0.02 + Vector3(0, 0.018, 0), heel + toe * 0.12, heel + toe * 0.20], [Vector2(0.040, 0.034), Vector2(0.046, 0.046), Vector2(0.056, 0.030), Vector2(0.044, 0.020)], 12)
		p.add_tube("pink", [heel - toe * 0.085 + Vector3(0, -0.032, 0), heel + toe * 0.05 + Vector3(0, -0.032, 0), heel + toe * 0.16 + Vector3(0, -0.032, 0), heel + toe * 0.245 + Vector3(0, -0.032, 0)], [Vector2(0.044, 0.014), Vector2(0.056, 0.014), Vector2(0.066, 0.014), Vector2(0.038, 0.014)], 14)
		var side := Vector3(-toe.z, 0.0, toe.x)
		for s: float in [-1.0, 1.0]:
			p.add_tube("pink_dark", [heel + toe * 0.165 + Vector3(0, 0.018, 0), heel + toe * 0.10 + side * 0.034 * s + Vector3(0, 0.030, 0), heel + toe * 0.03 + side * 0.058 * s + Vector3(0, -0.016, 0)], [0.010], 7)
	# seat of the shorts and the waistband
	p.add_ellipsoid("shorts", hip + Vector3(0.0, 0.02, 0.0), Vector3(0.155, 0.13, 0.19), 12, 18)
	if jungle:
		_vine_ring(p, Vector3(-0.155, 0.665, 0.045), 0.215, 0.180, 9)


## The shirt: from the hips, bent forward over the board and up to the shoulders.
func _build_torso(p: SurferParts) -> void:
	p.add_tube("shirt", [Vector3(-0.165, 0.60, 0.05), Vector3(-0.145, 0.70, 0.045), Vector3(-0.09, 0.82, 0.025), Vector3(-0.03, 0.94, -0.005), Vector3(0.03, 1.05, -0.04), Vector3(0.06, 1.12, -0.06), Vector3(0.075, 1.155, -0.075)],
		[Vector2(0.215, 0.185), Vector2(0.195, 0.160), Vector2(0.185, 0.140), Vector2(0.205, 0.145), Vector2(0.215, 0.140), Vector2(0.165, 0.115), Vector2(0.085, 0.080)], 24, false, true, true, Vector2(3.0, 2.4))
	p.add_tube("skin", [Vector3(0.055, 1.10, -0.065), Vector3(0.10, 1.25, -0.12)], [0.068], 14)
	var collar: Array = []
	for k in 14:
		var a := TAU * float(k) / 14.0
		collar.append(Vector3(0.082 + 0.088 * cos(a), 1.158 - 0.022 * cos(a), -0.085 + 0.088 * sin(a)))
	p.add_tube("collar", collar, [Vector2(0.018, 0.022)], 8, true, false, false)
	if jungle:
		# a string with a shark tooth
		var cord: Array = []
		for k in 16:
			var a := TAU * float(k) / 16.0
			cord.append(Vector3(0.088 + 0.100 * cos(a), 1.145 - 0.062 * cos(a), -0.088 + 0.098 * sin(a)))
		p.add_tube("rope", cord, [0.006], 6, true, false, false)
		p.add_tube("eye_white", [Vector3(0.192, 1.085, -0.088), Vector3(0.200, 1.030, -0.090)], [Vector2(0.018, 0.010), Vector2(0.002, 0.002)], 8)


## A vine tied round the body, with leaves: the belt, and the bands on the arms.
func _vine_ring(p: SurferParts, c: Vector3, rx: float, rz: float, leaves: int) -> void:
	var ring: Array = []
	for k in 22:
		var a := TAU * float(k) / 22.0
		ring.append(c + Vector3(rx * cos(a), 0.010 * sin(a * 4.0), rz * sin(a)))
	p.add_tube("vine", ring, [0.014], 7, true, false, false)
	for k in leaves:
		var a := TAU * k / leaves + 0.3
		var o := Vector3(cos(a), 0.0, sin(a))
		var q := c + Vector3(rx * o.x, 0.0, rz * o.z)
		p.add_tube("leaf", [q, q + o * 0.030 + Vector3(0.0, -0.035, 0.0), q + o * 0.040 + Vector3(0.0, -0.085, 0.0)], [Vector2(0.006, 0.006), Vector2(0.026, 0.005), Vector2(0.002, 0.002)], 8)


## Arms out for balance: the front one reaching down the line, the back one raised.
func _build_arms(p: SurferParts) -> void:
	var arms := [
		[Vector3(0.05, 1.06, -0.20), Vector3(0.17, 0.98, -0.45), Vector3(0.25, 1.07, -0.70)],
		[Vector3(0.02, 1.07, 0.13), Vector3(-0.02, 1.08, 0.42), Vector3(0.10, 1.27, 0.60)],
	]
	for arm in arms:
		var s: Vector3 = arm[0]
		var e: Vector3 = arm[1]
		var w: Vector3 = arm[2]
		p.add_ellipsoid("shirt", s, Vector3(0.100, 0.092, 0.100), 10, 14)
		p.add_tube("shirt", [s, s.lerp(e, 0.38), s.lerp(e, 0.74)], [0.092, 0.092, 0.100], 16, false, true, false, Vector2(3.0, 2.0))
		p.add_tube("skin", [s.lerp(e, 0.45), e, e.lerp(w, 0.3), w], [0.058, 0.050, 0.053, 0.036], 14)
		p.add_ellipsoid("skin", e, Vector3(0.051, 0.051, 0.051), 8, 12)
		if jungle:
			var q := e.lerp(w, 0.72)
			p.add_tube("rope", [q, q.lerp(w, 0.22)], [0.050], 12)
			p.add_tube("leaf", [q.lerp(w, 0.35), q.lerp(w, 0.48)], [0.048], 12)
		# an open hand with a thumb
		var d := (w - e).normalized()
		p.add_tube("skin", [w, w + d * 0.045, w + d * 0.085], [Vector2(0.034, 0.026), Vector2(0.050, 0.024), Vector2(0.046, 0.022)], 12)
		for f in 4:
			var spread := Vector3.UP.cross(d).normalized() * (f - 1.5) * 0.024
			p.add_tube("skin", [w + d * 0.075 + spread * 0.9, w + d * 0.155 + spread * 1.5], [0.0125, 0.0095], 7)
		p.add_tube("skin", [w + d * 0.02 + Vector3.UP * 0.02, w + d * 0.065 + Vector3.UP * 0.068], [0.014, 0.010], 7)


## Head, built round its own middle: skull, face, swept-back hair in three tones, and the bandana. Layer 2.
func _build_head(p: SurferParts) -> void:
	p.head_mode = true
	p.add_ellipsoid("skin", Vector3(0.0, 0.09, 0.0), Vector3(0.100, 0.118, 0.108), 16, 22)
	p.add_ellipsoid("skin", Vector3(0.0, 0.035, -0.030), Vector3(0.072, 0.062, 0.076), 12, 16)       # jaw
	p.add_ellipsoid("skin", Vector3(0.0, 0.070, -0.112), Vector3(0.016, 0.018, 0.020), 8, 10)         # nose
	for sx: float in [-1.0, 1.0]:
		p.add_ellipsoid("skin", Vector3(0.099 * sx, 0.082, 0.010), Vector3(0.016, 0.028, 0.020), 8, 10)
		p.add_ellipsoid("eye_white", Vector3(0.038 * sx, 0.098, -0.091), Vector3(0.023, 0.025, 0.014), 10, 14)
		p.add_ellipsoid("iris", Vector3(0.036 * sx, 0.097, -0.1015), Vector3(0.0125, 0.0155, 0.007), 8, 12)
		p.add_tube("hair_dark", [Vector3(0.016 * sx, 0.134, -0.104), Vector3(0.038 * sx, 0.143, -0.100), Vector3(0.064 * sx, 0.135, -0.084)], [0.0065, 0.0075, 0.0045], 7)
	# a wide grin
	p.add_tube("lips", [Vector3(-0.040, 0.036, -0.094), Vector3(-0.022, 0.022, -0.104), Vector3(0.0, 0.017, -0.1075), Vector3(0.022, 0.022, -0.104), Vector3(0.040, 0.036, -0.094)], [0.0055, 0.0075, 0.0085, 0.0075, 0.0055], 8)
	p.add_tube("eye_white", [Vector3(-0.030, 0.0335, -0.099), Vector3(0.0, 0.0245, -0.1085), Vector3(0.030, 0.0335, -0.099)], [Vector2(0.004, 0.0065)], 8)
	# hair: a full crown, then long locks streaming back in the wind
	p.add_ellipsoid("hair", Vector3(0.0, 0.168 if not jungle else 0.140, 0.022), Vector3(0.116, 0.104, 0.124), 14, 20)
	p.add_ellipsoid("hair_dark", Vector3(0.0, 0.085, 0.066), Vector3(0.104, 0.120, 0.072), 12, 16)
	var tones := ["hair", "hair_light", "hair_dark"]
	for k in 13:
		var a := lerpf(-1.25, 1.25, k / 12.0)
		var root := Vector3(0.100 * sin(a), 0.100 + 0.030 * cos(a * 2.0), 0.050 + 0.050 * cos(a))
		var out := Vector3(sin(a) * 0.55, 0.0, 1.0).normalized()
		var long := 0.24 + 0.07 * sin(k * 2.3)
		var wave := 0.018 * sin(k * 1.7)
		p.add_tube(tones[k % 3], [root, root + out * long * 0.35 + Vector3(0.0, -0.020, 0.0), root + out * long * 0.70 + Vector3(wave, -0.055, 0.0), root + out * long + Vector3(-wave, -0.060 + 0.012 * sin(k * 1.1), 0.0)], [0.040, 0.036, 0.025, 0.005], 9)
	if jungle:
		_explorer_hat(p)
		p.head_mode = false
		return
	for sx: float in [-1.0, 1.0]:
		p.add_tube("hair_light", [Vector3(0.020 * sx, 0.212, -0.070), Vector3(0.070 * sx, 0.215, -0.050), Vector3(0.108 * sx, 0.170, 0.0), Vector3(0.118 * sx, 0.110, 0.055)], [0.018, 0.026, 0.024, 0.014], 9)
	p.add_tube("hair_light", [Vector3(0.0, 0.222, -0.070), Vector3(0.016, 0.250, -0.010), Vector3(0.0, 0.232, 0.070)], [0.020, 0.030, 0.022], 9)
	# the bandana, with its knot and two long tails
	var ring: Array = []
	for k in 28:
		var a := TAU * float(k) / 28.0
		ring.append(Vector3(0.110 * cos(a), 0.166 + 0.006 * sin(a), 0.006 + 0.116 * sin(a)))
	p.add_tube("bandana", ring, [Vector2(0.010, 0.024)], 10, true, false, false, Vector2(2.0, 1.0))
	p.add_ellipsoid("bandana", Vector3(0.0, 0.162, 0.134), Vector3(0.030, 0.026, 0.026), 8, 12)
	p.add_tube("bandana", [Vector3(0.012, 0.160, 0.145), Vector3(0.045, 0.150, 0.235), Vector3(0.030, 0.165, 0.320), Vector3(0.060, 0.150, 0.390)], [Vector2(0.012, 0.018), Vector2(0.008, 0.026), Vector2(0.007, 0.028), Vector2(0.004, 0.016)], 9, false, true, true, Vector2(1.0, 4.0))
	p.add_tube("bandana", [Vector3(-0.012, 0.158, 0.145), Vector3(-0.030, 0.128, 0.225), Vector3(-0.050, 0.125, 0.300), Vector3(-0.030, 0.100, 0.350)], [Vector2(0.012, 0.018), Vector2(0.008, 0.024), Vector2(0.007, 0.025), Vector2(0.004, 0.014)], 9, false, true, true, Vector2(1.0, 4.0))
	p.head_mode = false


## The jungle hat: a wide soft brim turned up at the sides, a dented crown, a leopard band and a feather.
## Two green stripes of paint on each cheek go with it.
func _explorer_hat(p: SurferParts) -> void:
	var up := Basis(Vector3.RIGHT, 0.13)                  # tipped back a little
	var at := Vector3(0.0, 0.158, 0.010)
	var sides := 32
	# the brim in two sheets, top and underside
	for layer in 2:
		var rows: Array = []
		for r in 4:
			var ring: Array = []
			for k in sides:
				var a := TAU * k / sides
				var w := lerpf(0.100, 0.232, r / 3.0)
				var lift := (0.062 * pow(absf(cos(a)), 3.0) - 0.020 * absf(sin(a))) * pow(r / 3.0, 1.6)
				ring.append(at + up * Vector3(w * cos(a) * 0.92, lift + (0.0 if layer == 0 else -0.009), w * sin(a) * 1.10))
			rows.append(ring)
		for r in 3:
			for k in sides:
				var t := (k + 1) % sides
				var n := (up * (Vector3.UP if layer == 0 else Vector3.DOWN)).normalized()
				p._quad(p._surface("hat"), rows[r][k], rows[r][t], rows[r + 1][t], rows[r + 1][k], n, n, n, n)
	var rim: Array = []
	for k in sides:
		var a := TAU * k / sides
		rim.append(at + up * Vector3(0.232 * cos(a) * 0.92, 0.062 * pow(absf(cos(a)), 3.0) - 0.020 * absf(sin(a)) - 0.004, 0.232 * sin(a) * 1.10))
	p.add_tube("hat_dark", rim, [0.0075], 6, true, false, false)
	p.add_tube("hat", [at + up * Vector3(0.0, -0.01, 0.0), at + up * Vector3(0.0, 0.055, 0.0), at + up * Vector3(0.0, 0.105, 0.004), at + up * Vector3(0.0, 0.128, 0.006), at + up * Vector3(0.0, 0.120, 0.006)], [Vector2(0.118, 0.128), Vector2(0.112, 0.122), Vector2(0.098, 0.110), Vector2(0.062, 0.084), Vector2(0.006, 0.020)], 24)
	p.add_tube("leopard", [at + up * Vector3(0.0, 0.006, 0.0), at + up * Vector3(0.0, 0.040, 0.0)], [Vector2(0.1215, 0.1315), Vector2(0.1185, 0.1285)], 24, false, false, false, Vector2(5.0, 24.0))
	# a parrot feather in the band, swept back
	var root := at + up * Vector3(0.112, 0.020, 0.020)
	p.add_tube("feather", [root, root + Vector3(0.030, 0.090, 0.060), root + Vector3(0.040, 0.180, 0.150), root + Vector3(0.030, 0.235, 0.250)], [Vector2(0.005, 0.010), Vector2(0.007, 0.030), Vector2(0.006, 0.034), Vector2(0.002, 0.004)], 9)
	p.add_tube("feather_tip", [root + Vector3(0.002, 0.0, 0.016), root + Vector3(0.036, 0.055, 0.085), root + Vector3(0.046, 0.110, 0.180)], [Vector2(0.004, 0.008), Vector2(0.006, 0.022), Vector2(0.002, 0.003)], 9)
	for sx: float in [-1.0, 1.0]:
		for k in 2:
			var y := 0.066 - k * 0.021
			p.add_tube("paint", [Vector3(0.040 * sx, y, -0.0955 + k * 0.004), Vector3(0.060 * sx, y + 0.003, -0.084 + k * 0.006), Vector3(0.078 * sx, y + 0.007, -0.066 + k * 0.008)], [Vector2(0.007, 0.006)], 7)


## Water thrown up by the board's tail.
func _make_spray() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 420
	p.lifetime = 0.9
	p.preprocess = 0.9
	p.visibility_aabb = AABB(Vector3(-8.0, -5.0, -3.0), Vector3(16.0, 10.0, 14.0))
	p.local_coords = true
	p.position = Vector3(0.0, 0.05, 0.75)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.22, 0.02, 0.35)
	pm.direction = Vector3(-0.35, 0.42, 1.0)
	pm.spread = 15.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.5
	pm.gravity = Vector3(0.0, -6.5, 0.0)
	pm.scale_min = 0.25
	pm.scale_max = 1.3
	p.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.016
	drop.height = 0.032
	drop.radial_segments = 8
	drop.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.97, 1.0)
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color(0.5, 0.75, 0.85)
	m.emission_energy_multiplier = 0.25
	drop.material = m
	p.draw_pass_1 = drop
	return p
