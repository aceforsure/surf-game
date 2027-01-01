class_name SurfPlayer
extends CharacterBody3D
## Source-engine style movement (CS:S / CS:GO / CS2 KZ and surf servers).
## Math and convars follow the Source SDK. Source units are converted to meters with UNIT.
## Surf comes from the floor test: planes steeper than WALKABLE_NORMAL_Y are not floor,
## so we run air movement on them. After move_and_slide we clip the velocity against every
## contact normal ourselves (overbounce 1.0), because Godot doesn't always update velocity.

const UNIT := 0.0254                 # 1 Source unit (1 inch) in meters
const HULL_WIDTH_U := 32.0           # CS standing player box is 32 x 72 x 32
const HULL_HEIGHT_U := 72.0
const EYE_HEIGHT_U := 64.0
const AIR_SPEED_CAP_U := 30.0        # Source caps the wish speed used for air strafing at 30
const WALKABLE_NORMAL_Y := 0.7       # Source's floor test: planes steeper than this are surf, not floor
const COYOTE_SEC := 0.12              # coyote time: a jump still fires this long after walking off a floor (falling only)
const JUMP_BUFFER_SEC := 0.0        # Source has no jump buffer: jump only fires on the tick the key is pressed (set > 0 to forgive early presses)
const M_YAW_DEG := 0.022             # CS m_yaw
const FALL_RESET_SEC := 2.0          # falling this long in a row, with nothing under or beside us, resets to the checkpoint
const LAUNCH_MIN := 1.2              # m/s upwards that is always left alone, so the kick at a ramp's end still works
const VIEW_FOV := Vector2(98.0, 106.0)   # degrees across the screen, at a standstill and at full speed
const VIEW_LEAN_DEG := 3.5
const THIRD_PERSON_OFFSET := Vector3(0.0, 0.3, 2.8)   # camera position behind the eyes in third person (metres)

@export_group("Source convars")
@export var gravity_u := 800.0        # sv_gravity
@export var jump_speed_u := 301.993   # jump impulse: CS:GO KZ (GOKZ) value, about 57 units of height. Source SDK default 268.328 gives 45
@export var max_speed_u := 320.0      # sv_maxspeed
@export var accelerate := 5.5         # sv_accelerate
@export var air_accelerate := 100.0   # sv_airaccelerate (surf and KZ servers)
@export var air_turn_gain_u := 30.0    # airborne, holding A or D and turning the mouse toward that key adds this much speed per second (full at a fast turn)
@export var friction := 4.0           # sv_friction
@export var stop_speed_u := 100.0     # sv_stopspeed
@export var max_velocity_u := 2000.0  # sv_maxvelocity

@export var cruise_speed_u := 540.0    # above this, air drag eases the speed back down. It is soft: a good line still goes faster
@export var launch_keep := 0.6          # share of the upward speed kept when you fly off a ramp going up it
@export var cruise_drag := 1.5         # share of the speed above cruise lost per second

@export var auto_bhop := false         # hold Space to keep bunny-hopping (easy). Off = tap on each landing, like KZ

@export_group("Mouse")
@export var sensitivity := 2.5        # CS "sensitivity"

## Emitted after FALL_RESET_SEC of falling with no floor or surf contact. The main scene sends
## the player back to the last checkpoint.
signal fell_too_long

var head: Node3D
var camera: Camera3D
var _jump_buffer := 0.0
var _coyote := 0.0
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
	floor_max_angle = acos(WALKABLE_NORMAL_Y)
	floor_block_on_wall = false           # surf planes must not stop us in place
	wall_min_slide_angle = 0.0            # slide on every steep plane, like Source
	floor_snap_length = 18.0 * UNIT       # Source's 18-unit step height, for walking down slopes
	max_slides = 6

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


func _physics_process(delta: float) -> void:
	# Yaw rate this tick (rad/s). Positive is a turn to the left in Godot.
	var yaw_rate := wrapf(rotation.y - _last_yaw, -PI, PI) / maxf(delta, 0.0001)
	_last_yaw = rotation.y
	# Edge-detect the jump key on the physics tick. This also works when the key is
	# simulated with Input.action_press, which doesn't emit input events.
	var jump_down := Input.is_action_pressed("jump")
	var jump_edge := jump_down and not _jump_was_down
	_jump_was_down = jump_down
	if jump_edge:
		_jump_buffer = JUMP_BUFFER_SEC
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	var grounded := _walkable_floor()
	# Coyote time: a jump still fires for a moment after walking off a floor. It only counts while
	# falling (velocity.y <= 0), so a lip launch can't be boosted by a late press.
	if grounded:
		_coyote = COYOTE_SEC
	else:
		_coyote = maxf(_coyote - delta, 0.0)
	var can_jump := grounded or (_coyote > 0.0 and velocity.y <= 0.0)
	var max_speed := max_speed_u * UNIT
	var wish_dir := _wish_direction()
	var wish_speed: float = max_speed if wish_dir != Vector3.ZERO else 0.0

	var jumped := false
	if can_jump and (jump_edge or (auto_bhop and jump_down) or _jump_buffer > 0.0):
		velocity.y = jump_speed_u * UNIT
		_jump_buffer = 0.0
		_coyote = 0.0
		jumped = true

	if grounded and not jumped:
		# Ground: friction, then ground acceleration. No gravity while we stand on floor.
		velocity.y = 0.0
		_apply_friction(delta)
		_accelerate(wish_dir, wish_speed, accelerate, delta)
	else:
		# Air. This also covers surf ramps, because is_on_floor() is false on them.
		# Jumping from the ground skips friction this tick, which is what keeps bhop speed.
		velocity.y -= gravity_u * UNIT * 0.5 * delta
		_air_accelerate(wish_dir, wish_speed, air_accelerate, delta)
		# Air turn gain: A (axis -1) with a left turn (positive yaw rate), or D with a right turn,
		# gives a small push along your direction of travel.
		var strafe := Input.get_axis("move_left", "move_right")
		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		if strafe != 0.0 and signf(yaw_rate) == -signf(strafe) and absf(yaw_rate) > 0.05 and horiz.length() > 0.1:
			var turn_scale := minf(absf(yaw_rate) / 2.0, 1.0)
			velocity += horiz.normalized() * air_turn_gain_u * UNIT * turn_scale * delta

	# Not in Source: without it a long descent only ever gets faster.
	var level := Vector2(velocity.x, velocity.z)
	var cruise := cruise_speed_u * UNIT
	if not grounded and level.length() > cruise:
		level *= (cruise + (level.length() - cruise) * exp(-cruise_drag * delta)) / level.length()
		velocity.x = level.x
		velocity.z = level.y

	# Source clamps each axis to sv_maxvelocity separately.
	var max_vel := max_velocity_u * UNIT
	velocity.x = clampf(velocity.x, -max_vel, max_vel)
	velocity.y = clampf(velocity.y, -max_vel, max_vel)
	velocity.z = clampf(velocity.z, -max_vel, max_vel)

	move_and_slide()

	# Godot's move_and_slide moves the body along the surface but doesn't always update
	# velocity. Clip the velocity against every contact normal, like Source's ClipVelocity
	# with overbounce 1.0 (sv_bounce 0). This is what makes the player slide down surf ramps.
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		var into := velocity.dot(n)
		if into < 0.0:
			velocity -= n * into

	# Surfing = touching a steep plane (not walkable) this tick. Used for the surf sound.
	var was_surfing := _surfing
	_surfing = false
	_ground_up = Vector3.UP
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var ny := hit.get_normal().y
		if ny > 0.05 and ny < WALKABLE_NORMAL_Y:
			_surfing = true
			_ground_up = hit.get_normal()
			_lean_to = signf(global_transform.basis.x.dot(hit.get_normal()))
			var body := hit.get_collider() as Node
			if body and body.has_meta("ramp"):
				ramp = body.get_meta("ramp")

	# Riding up a face and off it throws you upwards. Keep only part of that, once, as you leave.
	if was_surfing and not _surfing and not jumped and velocity.y > LAUNCH_MIN:
		velocity.y = LAUNCH_MIN + (velocity.y - LAUNCH_MIN) * launch_keep

	if not grounded or jumped:
		velocity.y -= gravity_u * UNIT * 0.5 * delta

	# Falling for FALL_RESET_SEC in a row, with no floor and no surf contact, resets the run.
	var touching := is_on_floor() or _surfing
	if touching or velocity.y >= 0.0:
		_fall_time = 0.0
	else:
		_fall_time += delta
		if _fall_time >= FALL_RESET_SEC:
			_fall_time = 0.0
			fell_too_long.emit()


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


## Grounded means a walkable surface under the hull, not just a touch. A hull edge resting on a
## steep surf face can make is_on_floor() true, which turns gravity off and stops the rider dead.
## So one short ray from a bottom corner must also land on a walkable normal.
func _walkable_floor() -> bool:
	if not is_on_floor():
		return false
	var space := get_world_3d().direct_space_state
	var feet := global_position + Vector3(0.0, 0.05, 0.0)
	var inset := HULL_WIDTH_U * UNIT * 0.4
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var from := feet + Vector3(sx * inset, 0.0, sz * inset)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -0.3, 0.0))
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit["normal"] as Vector3).y >= WALKABLE_NORMAL_Y:
				return true
	return false


## True while the player is sliding on a surf plane (touching a steep, non-walkable surface).
func is_surfing() -> bool:
	return _surfing and not is_on_floor()


## Horizontal speed in Source units per second (what a KZ speedometer shows).
func get_speed_units() -> float:
	return Vector2(velocity.x, velocity.z).length() / UNIT


func teleport_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_jump_buffer = 0.0
	_fall_time = 0.0
	reset_physics_interpolation()


## Q: first person (the surfer is hidden, just the crosshair) or third person (the surfer is visible).
func toggle_view() -> void:
	third_person = not third_person
	_apply_view()


func _apply_view() -> void:
	_model.visible = third_person
	camera.position = THIRD_PERSON_OFFSET if third_person else Vector3.ZERO
