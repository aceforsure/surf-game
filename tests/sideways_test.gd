extends SceneTree
## Sideways surf check on Surfer's Paradise. The player starts in the air beside a sideways face,
## moving along it, and holds A or D into the face. It should stay on the face and fall slowly
## (gravity is cut). Letting go should make it glide off, and the run should restart from the start.
##   /home/claude/godot-bin --headless --path . --script res://tests/sideways_test.gd

const TICKS_PER_SEC := 128.0
const HOLD_SEC := 1.0
const RELEASE_SEC := 1.5
const FREE_FALL_1S := 0.5 * 800.0 * 0.0254 * 1.0 * 1.0   # metres: a full-gravity fall over one second (sv_gravity 800 units)
const MAX_DROP_HELD := 2.0         # metres: gravity is cut, so the drop while held should be well under free fall
const MIN_TOUCH_FRACTION := 0.8    # the player should touch the face on at least this share of the hold

var _main
var _player: SurfPlayer
var _tick := 0
var _stage := 0
var _stage_tick := 0
var _face_center := Vector3.ZERO
var _normal := Vector3.ZERO
var _tangent := Vector3.ZERO
var _strafe := ""
var _touch_ticks := 0
var _contact_tick := -1     # hold tick of the first contact with the face
var _y_contact := 0.0       # height at the first contact
var _drop := 0.0
var _glides := 0
var _glides_before_release := 0
var _failures := 0


func _initialize() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _player == null:
		if _tick < 3:
			return false
		for c in _main.get_children():
			if c is SurfPlayer:
				_player = c
		if _player == null:
			push_error("SurfPlayer not found")
			quit(1)
			return true
		_player.glided_off_sideways.connect(_on_glide)
		if not _find_face():
			_check("sideways face found on Surfer's Paradise", false)
			quit(_failures)
			return true
		_check("sideways face found on Surfer's Paradise", true)
		_start_hold()
		return false

	_stage_tick += 1
	match _stage:
		1:
			if _player.is_on_sideways():
				if _contact_tick < 0:
					_contact_tick = _stage_tick
					_y_contact = _player.global_position.y
				_touch_ticks += 1
			if _stage_tick >= int(HOLD_SEC * TICKS_PER_SEC):
				_end_hold()
		2:
			if _stage_tick >= int(RELEASE_SEC * TICKS_PER_SEC):
				_end_release()
				quit(_failures)
				return true
	return false


func _start_hold() -> void:
	# 0.5 m on the lane side of the face (the face normal points into the lane), in the air and
	# high on the face, so the fall does not reach the ramp before the first contact.
	_player.teleport_to(_face_center + _normal * 0.5 + Vector3(0.0, 1.5, 0.0))
	var yaw := atan2(-_tangent.x, -_tangent.z)
	_player.rotation.y = yaw
	_player.velocity = _tangent * 6.0
	# Right-hand vector for this yaw. Strafe towards the face. Only the strafe key is held:
	# forward speed would block the sideways air acceleration, just as in Source.
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	_strafe = "move_right" if (-_normal).dot(right) > 0.0 else "move_left"
	Input.action_press(_strafe)
	_contact_tick = -1
	_touch_ticks = 0
	_stage = 1
	_stage_tick = 0


func _end_hold() -> void:
	if _contact_tick < 0:
		_check("touches the face while A or D is held", false)
		quit(_failures)
		return
	# Measure from the first contact: the approach from the lane is not part of the ride.
	var ride_ticks := maxi(_stage_tick - _contact_tick + 1, 1)   # inclusive of the contact tick
	var touch := float(_touch_ticks) / float(ride_ticks)
	_drop = _y_contact - _player.global_position.y
	_check("touches the face on approach (first contact after %.2f s)" % (float(_contact_tick) / TICKS_PER_SEC), true)
	_check("stays on the face while A or D is held (touched %.0f%% of the ride)" % (touch * 100.0), touch >= MIN_TOUCH_FRACTION)
	_check("falls slowly while held: %.2f m in the ride (free fall %.1f m per second)" % [_drop, FREE_FALL_1S], _drop < MAX_DROP_HELD)
	# Let go of the strafe key. The player should glide off.
	Input.action_release(_strafe)
	_glides_before_release = _glides
	_stage = 2
	_stage_tick = 0


func _end_release() -> void:
	_check("gliding off when A and D are released (fall-off signal fired)", _glides > _glides_before_release)
	var back_at_start := _player.global_position.distance_to(_main._spawn) < 1.0
	_check("the run restarts from the beginning after a fall off", back_at_start)


func _on_glide() -> void:
	_glides += 1


## First lattice face on a ramp: a sideways quad (not a tunnel box). Its mesh is in the body's
## local space, so the vertices and normal are moved into world space with the body's transform.
func _find_face() -> bool:
	for c in _main._course_root.get_children():
		if not (c is StaticBody3D and c.has_meta("sideways_surf")):
			continue
		var mi := c.get_child(0) as MeshInstance3D
		if mi.mesh is BoxMesh:
			continue
		var xf: Transform3D = (c as Node3D).global_transform
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var sum := Vector3.ZERO
		for v in verts:
			sum += xf * v
		_face_center = sum / float(verts.size())
		_normal = (xf.basis * normals[0]).normalized()
		var a := xf * verts[0]
		var b := xf * verts[1]
		_tangent = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		return true
	return false


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
