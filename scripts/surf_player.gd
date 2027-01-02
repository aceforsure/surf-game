class_name SurfPlayer
extends CharacterBody3D
## Counter-Strike movement, following Valve's published Source code (CGameMovement in gamemovement.cpp):
## the same steps in the same order, with the values surf servers use. Source units become metres with UNIT.
## Anything that Counter-Strike doesn't have is marked as ours.

const UNIT := 0.0254                 # 1 Source unit (1 inch) in meters
const HULL_WIDTH_U := 32.0           # CS standing player box is 32 x 72 x 32
const HULL_HEIGHT_U := 72.0
const EYE_HEIGHT_U := 64.0
const AIR_SPEED_CAP_U := 30.0        # sv_air_max_wishspeed
const WALKABLE_NORMAL_Y := 0.7       # Source's floor test: planes steeper than this are surf, not floor
const COYOTE_SEC := 0.12              # coyote time: a jump still fires this long after walking off a floor (falling only)
const M_YAW_DEG := 0.022             # CS m_yaw
const FALL_RESET_SEC := 2.0          # falling this long in a row, with nothing under or beside us, resets to the checkpoint
const MOVE_MARGIN := 0.001            # m of clearance kept from surfaces
const VIEW_FOV := Vector2(98.0, 106.0)   # degrees across the screen, at a standstill and at full speed
const VIEW_LEAN_DEG := 3.5
const THIRD_PERSON_OFFSET := Vector3(0.0, 0.3, 2.8)   # camera position behind the eyes in third person (metres)

@export_group("Source convars")
# Counter-Strike's own values, as surf servers run them. Change them from here, one at a time.
@export var gravity_u := 800.0         # sv_gravity
@export var air_accelerate := 150.0    # sv_airaccelerate: 12 in a normal match, 150 on surf servers
@export var accelerate := 10.0         # sv_accelerate on surf servers (5.5 in a normal match)
@export var friction := 5.2            # sv_friction
@export var stop_speed_u := 80.0       # sv_stopspeed
@export var max_speed_u := 250.0       # running speed with the knife out, as everyone surfs
@export var max_velocity_u := 3500.0   # sv_maxvelocity
@export var jump_speed_u := 301.993    # jump impulse
@export var air_turn_gain_u := 0.0     # our own extra, off: strafing already gains speed in the air, as in CS

@export var auto_bhop := false         # hold Space to keep bunny-hopping (easy). Off = tap on each landing, like KZ

@export_group("Mouse")
@export var sensitivity := 2.5        # CS "sensitivity"

## Emitted after FALL_RESET_SEC of falling with no floor or surf contact. The main scene sends
## the player back to the last checkpoint.
signal fell_too_long

var head: Node3D
var camera: Camera3D
var _coyote := 0.0
var _on_ground := false
var _ground_normal := Vector3.UP
var _planes: Array = []               # [normal, body] of every surface met this tick
var _last_yaw := 0.0
var _jump_was_down := false
var _surfing := false
var _fall_time := 0.0                # seconds of falling in a row with no contact
var third_person := false            # Q toggles: first person (crosshair only) or the surfer seen from behind
var ramp := -1                       # index of the last ramp touched, -1 before the first
var _lean_to := 0.0                  # which way the face under us leans, for the camera
var _lean := 0.0
var _ground_up := Vector3.UP         # normal of the surface under the board
var _model: SurferModel


func _ready() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HULL_WIDTH_U, HULL_HEIGHT_U, HULL_WIDTH_U) * UNIT
	col.shape = box
	col.position = Vector3(0.0, HULL_HEIGHT_U * UNIT * 0.5, 0.0)
	add_child(col)

	_model = SurferModel.new()
	add_child(_model)

	head = Node3D.new()
	head.position = Vector3(0.0, EYE_HEIGHT_U * UNIT, 0.0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = VIEW_FOV.x
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.05
	camera.far = 3000.0
	head.add_child(camera)
	camera.current = true
	_apply_view()


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rad_per_px := deg_to_rad(M_YAW_DEG * sensitivity)
		rotate_y(-motion.relative.x * rad_per_px)
		head.rotate_x(-motion.relative.y * rad_per_px)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))


## First person only: the view widens with speed and leans a little with the ramp.
func _process(delta: float) -> void:
	var k := clampf((get_speed_units() - 400.0) / 400.0, 0.0, 1.0)
	camera.fov = lerpf(camera.fov, lerpf(VIEW_FOV.x, VIEW_FOV.y, k), 1.0 - exp(-4.0 * delta))
	_lean = lerpf(_lean, _lean_to * VIEW_LEAN_DEG if is_surfing() else 0.0, 1.0 - exp(-6.0 * delta))
	camera.rotation.z = deg_to_rad(_lean)
	if third_person:
		_model.spray(is_surfing())
		_model.lie_on(global_basis.inverse() * _ground_up, 1.0 - exp(-10.0 * delta))


## One tick, in the order of Source's CGameMovement::FullWalkMove: half the gravity, jump, friction or not,
## accelerate, move, find the ground, the other half of the gravity.
func _physics_process(delta: float) -> void:
	# Yaw rate this tick (rad/s). Positive is a turn to the left in Godot.
	var yaw_rate := wrapf(rotation.y - _last_yaw, -PI, PI) / maxf(delta, 0.0001)
	_last_yaw = rotation.y
	# Edge-detect the jump key on the physics tick. This also works when the key is
	# simulated with Input.action_press, which doesn't emit input events.
	var jump_down := Input.is_action_pressed("jump")
	var jump_edge := jump_down and not _jump_was_down
	_jump_was_down = jump_down
	# Coyote time (not in Source): a jump still fires for a moment after walking off a floor. It only
	# counts while falling, so a lip launch can't be boosted by a late press.
	_coyote = COYOTE_SEC if _on_ground else maxf(_coyote - delta, 0.0)
	var can_jump := _on_ground or (_coyote > 0.0 and velocity.y <= 0.0)
	var half_gravity := gravity_u * UNIT * 0.5 * delta
	var wish_dir := _wish_direction()
	var wish_speed: float = max_speed_u * UNIT if wish_dir != Vector3.ZERO else 0.0

	velocity.y -= half_gravity
	if can_jump and (jump_edge or (auto_bhop and jump_down)):
		velocity.y = jump_speed_u * UNIT - half_gravity
		_coyote = 0.0
		_on_ground = false
	_planes.clear()
	if _on_ground:
		velocity.y = 0.0
		_apply_friction(delta)
		_accelerate(wish_dir, wish_speed, accelerate, delta)
		velocity.y = 0.0
		_try_player_move(delta)
		_stay_on_ground()
	else:
		_air_accelerate(wish_dir, wish_speed, air_accelerate, delta)
		# Air turn gain (not in Source, off by default): A with a left turn, or D with a right turn, adds a
		# small push along your direction of travel.
		var strafe := Input.get_axis("move_left", "move_right")
		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		if air_turn_gain_u > 0.0 and strafe != 0.0 and signf(yaw_rate) == -signf(strafe) and absf(yaw_rate) > 0.05 and horiz.length() > 0.1:
			velocity += horiz.normalized() * air_turn_gain_u * UNIT * minf(absf(yaw_rate) / 2.0, 1.0) * delta
		_try_player_move(delta)
	_find_ground()

	# Source clamps each axis to sv_maxvelocity separately.
	var max_vel := max_velocity_u * UNIT
	velocity = velocity.clamp(Vector3.ONE * -max_vel, Vector3.ONE * max_vel)
	velocity.y -= half_gravity
	if _on_ground:
		velocity.y = 0.0

	# Surfing = touching a steep plane this tick, without standing on a floor.
	_surfing = false
	_ground_up = _ground_normal if _on_ground else Vector3.UP
	for plane in _planes:
		var n: Vector3 = plane[0]
		if n.y > 0.05 and n.y < WALKABLE_NORMAL_Y and not _on_ground:
			_surfing = true
			_ground_up = n
			_lean_to = signf(global_transform.basis.x.dot(n))
			var body := plane[1] as Node
			if body and body.has_meta("ramp"):
				ramp = body.get_meta("ramp")

	# Falling for FALL_RESET_SEC in a row, with no floor and no surf contact, resets the run.
	if _on_ground or _surfing or velocity.y >= 0.0:
		_fall_time = 0.0
	else:
		_fall_time += delta
		if _fall_time >= FALL_RESET_SEC:
			_fall_time = 0.0
			fell_too_long.emit()


## CGameMovement::TryPlayerMove. Moves along the velocity, and at each surface it meets cuts away only the
## part of the velocity that points into it (ClipVelocity, overbounce 1). That is what surfing is.
func _try_player_move(delta: float) -> void:
	var time_left := delta
	var original := velocity
	var primal := velocity
	var planes: Array[Vector3] = []
	for bump in 4:
		var motion := velocity * time_left
		if motion.length_squared() < 1e-12:
			break
		var hit := move_and_collide(motion, false, MOVE_MARGIN, true)
		if hit == null:
			break
		var travel := hit.get_travel().dot(motion.normalized())
		if travel > MOVE_MARGIN:
			original = velocity
			planes.clear()
		time_left -= time_left * clampf(travel / motion.length(), 0.0, 1.0)
		if planes.size() >= 5:
			velocity = Vector3.ZERO
			break
		var normal := hit.get_normal()
		var face := _face_under(hit)
		if face != Vector3.ZERO and face.dot(normal) < 0.995:
			normal = face
			move_and_collide(face * 0.02, false, MOVE_MARGIN)
		# two facets of one curved ramp are one surface: the newest counts
		if not planes.is_empty() and planes[-1].dot(normal) > 0.94:
			planes[-1] = normal
			original = velocity
		else:
			planes.append(normal)
		_planes.append([normal, hit.get_collider()])
		# keep the velocity out of every plane met so far; between two, run along their crease
		var clear := false
		for i in planes.size():
			velocity = _clip(original, planes[i])
			clear = true
			for j in planes.size():
				if j != i and velocity.dot(planes[j]) < -1e-5:
					clear = false
					break
			if clear:
				break
		if planes.size() == 1:
			original = velocity
		if not clear:
			if planes.size() != 2:
				velocity = _clip(velocity, normal)     # Source stops you dead here
				continue
			var crease := planes[0].cross(planes[1]).normalized()
			velocity = crease * crease.dot(velocity)
		if velocity.dot(primal) <= 0.0:
			velocity = Vector3.ZERO
			break


## Our version of the "ramp bug" fix that surf servers run. Where two triangles of a ramp meet, a fast hull
## can catch on the seam and get a normal that points back at it. This looks straight down at the touched
## spot and returns the slope that is really there, or zero if it isn't a ramp's face.
func _face_under(hit: KinematicCollision3D) -> Vector3:
	var body := hit.get_collider() as Node
	var at := hit.get_position()
	if body == null or not body.has_meta("ramp") or at.y > global_position.y + 0.6:
		return Vector3.ZERO
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.35, at + Vector3.DOWN * 0.35, collision_mask, [get_rid()])
	var found := get_world_3d().direct_space_state.intersect_ray(ray)
	if found.is_empty() or found["collider"] != body:
		return Vector3.ZERO
	var n: Vector3 = found["normal"]
	return n if n.y > 0.05 else Vector3.ZERO


## CGameMovement::ClipVelocity with overbounce 1, including its second pass.
func _clip(v: Vector3, normal: Vector3) -> Vector3:
	var out := v - normal * v.dot(normal)
	var adjust := out.dot(normal)
	return out - normal * adjust if adjust < 0.0 else out


## CGameMovement::CategorizePosition: a floor within 2 units below, no steeper than 0.7, unless moving up
## faster than 140 units per second.
func _find_ground() -> void:
	_on_ground = false
	if velocity.y > 140.0 * UNIT:
		return
	var hit := KinematicCollision3D.new()
	if test_move(global_transform, Vector3.DOWN * 2.0 * UNIT, hit, MOVE_MARGIN, true):
		if hit.get_normal().y >= WALKABLE_NORMAL_Y:
			_on_ground = true
			_ground_normal = hit.get_normal()


## CGameMovement::StayOnGround: follows a floor down by up to a step (18 units), so you don't hop down slopes.
func _stay_on_ground() -> void:
	var hit := KinematicCollision3D.new()
	if test_move(global_transform, Vector3.DOWN * 18.0 * UNIT, hit, MOVE_MARGIN, true) and hit.get_normal().y >= WALKABLE_NORMAL_Y:
		global_position += hit.get_travel()


## Everything touched this tick, as [normal, body].
func contacts() -> Array:
	return _planes


## A boost pad: a push along the way you are going. Not in Source itself, but surf maps have them too.
func boost(speed: float) -> void:
	velocity += velocity.normalized() * speed


## A bounce mushroom: throws you off with a fixed speed, whatever you arrived with.
func launch(speed: Vector3) -> void:
	velocity = speed
	_on_ground = false


func is_on_ground() -> bool:
	return _on_ground


func _wish_direction() -> Vector3:
	var axes := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward"))
	if axes == Vector2.ZERO:
		return Vector3.ZERO
	var dir := global_transform.basis.x * axes.x - global_transform.basis.z * axes.y
	dir.y = 0.0
	return dir.normalized()


func _apply_friction(delta: float) -> void:
	var horizontal := Vector2(velocity.x, velocity.z)
	var speed := horizontal.length()
	if speed < 0.0001:
		return
	var control := maxf(speed, stop_speed_u * UNIT)
	var new_speed := maxf(speed - control * friction * delta, 0.0)
	horizontal *= new_speed / speed
	velocity.x = horizontal.x
	velocity.z = horizontal.y


func _accelerate(wish_dir: Vector3, wish_speed: float, accel: float, delta: float) -> void:
	var current := velocity.dot(wish_dir)
	var add := wish_speed - current
	if add <= 0.0:
		return
	var accel_speed := minf(accel * wish_speed * delta, add)
	velocity += wish_dir * accel_speed


func _air_accelerate(wish_dir: Vector3, wish_speed: float, accel: float, delta: float) -> void:
	# Source: the speed check uses the capped wish speed, but the amount uses the uncapped one.
	var capped := minf(wish_speed, AIR_SPEED_CAP_U * UNIT)
	var current := velocity.dot(wish_dir)
	var add := capped - current
	if add <= 0.0:
		return
	var accel_speed := minf(accel * wish_speed * delta, add)
	velocity += wish_dir * accel_speed


## True while the player is sliding on a surf plane (touching a steep, non-walkable surface).
func is_surfing() -> bool:
	return _surfing


## Which side the ramp under you is on: 1 right (orange), -1 left (teal), 0 in the air or on a floor.
func ramp_side() -> float:
	return -_lean_to if _surfing else 0.0


## The camera's tilt in degrees.
func view_lean() -> float:
	return _lean


## Horizontal speed in Source units per second (what a KZ speedometer shows).
func get_speed_units() -> float:
	return Vector2(velocity.x, velocity.z).length() / UNIT


func teleport_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_fall_time = 0.0
	reset_physics_interpolation()


## Q: first person (the surfer is hidden, just the crosshair) or third person (the surfer is visible).
func toggle_view() -> void:
	third_person = not third_person
	_apply_view()


func _apply_view() -> void:
	_model.visible = third_person
	camera.position = THIRD_PERSON_OFFSET if third_person else Vector3.ZERO
