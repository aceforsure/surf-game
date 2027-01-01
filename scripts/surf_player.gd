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
const JUMP_BUFFER_SEC := 0.0         # Source has no jump buffer: jump only fires on the tick the key is pressed (set > 0 to forgive early presses)
const M_YAW_DEG := 0.022             # CS m_yaw
const SIDEWAYS_GRAVITY_SCALE := 0.2  # while holding A or D on a sideways face, gravity is this fraction (1 = normal)
const SIDEWAYS_STICK_U := 40.0       # while holding A or D, push this many Source units per second into the face

@export_group("Source convars")
@export var gravity_u := 800.0        # sv_gravity
@export var jump_speed_u := 301.993   # jump impulse: CS:GO KZ (GOKZ) value, about 57 units of height. Source SDK default 268.328 gives 45
@export var max_speed_u := 320.0      # sv_maxspeed
@export var accelerate := 5.5         # sv_accelerate
@export var air_accelerate := 100.0   # sv_airaccelerate (surf and KZ servers)
@export var friction := 4.0           # sv_friction
@export var stop_speed_u := 100.0     # sv_stopspeed
@export var max_velocity_u := 2000.0  # sv_maxvelocity

@export var auto_bhop := false         # hold Space to keep bunny-hopping (easy). Off = tap on each landing, like KZ

@export_group("Mouse")
@export var sensitivity := 2.5        # CS "sensitivity"

## Emitted when the player falls off a sideways obstacle (lets go of the face in the air).
## The main scene restarts the run from the beginning.
signal glided_off_sideways

var head: Node3D
var camera: Camera3D
var _jump_buffer := 0.0
var _jump_was_down := false
var _surfing := false
var _on_sideways := false             # touched a sideways face (meta "sideways_surf") last tick
var _sideways_normal := Vector3.ZERO  # average outward normal of those faces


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

	add_child(SurferModel.new())

	head = Node3D.new()
	head.position = Vector3(0.0, EYE_HEIGHT_U * UNIT, 0.0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = 90.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.05
	camera.far = 3000.0
	camera.set_cull_mask_value(2, false)  # hide our own head, hair and bandana (layer 2)
	head.add_child(camera)
	camera.current = true


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rad_per_px := deg_to_rad(M_YAW_DEG * sensitivity)
		rotate_y(-motion.relative.x * rad_per_px)
		head.rotate_x(-motion.relative.y * rad_per_px)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))


func _physics_process(delta: float) -> void:
	# Edge-detect the jump key on the physics tick. This also works when the key is
	# simulated with Input.action_press, which doesn't emit input events.
	var jump_down := Input.is_action_pressed("jump")
	var jump_edge := jump_down and not _jump_was_down
	_jump_was_down = jump_down
	if jump_edge:
		_jump_buffer = JUMP_BUFFER_SEC
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	var grounded := is_on_floor()
	var max_speed := max_speed_u * UNIT
	var wish_dir := _wish_direction()
	var wish_speed: float = max_speed if wish_dir != Vector3.ZERO else 0.0

	var jumped := false
	if grounded and (jump_edge or (auto_bhop and jump_down) or _jump_buffer > 0.0):
		velocity.y = jump_speed_u * UNIT
		_jump_buffer = 0.0
		jumped = true

	# Sideways surf: touching a sideways face in the air while holding A or D keeps you on it.
	# Gravity is cut and the player is pushed gently into the face. Let go and you glide off.
	var sticking := _on_sideways and not grounded and _strafe_held()
	var gravity_scale := SIDEWAYS_GRAVITY_SCALE if sticking else 1.0
	if sticking:
		velocity -= _sideways_normal * SIDEWAYS_STICK_U * UNIT

	if grounded and not jumped:
		# Ground: friction, then ground acceleration. No gravity while we stand on floor.
		velocity.y = 0.0
		_apply_friction(delta)
		_accelerate(wish_dir, wish_speed, accelerate, delta)
	else:
		# Air. This also covers surf ramps, because is_on_floor() is false on them.
		# Jumping from the ground skips friction this tick, which is what keeps bhop speed.
		velocity.y -= gravity_u * UNIT * 0.5 * delta * gravity_scale
		_air_accelerate(wish_dir, wish_speed, air_accelerate, delta)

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
	_surfing = false
	for i in get_slide_collision_count():
		var ny := get_slide_collision(i).get_normal().y
		if ny > 0.05 and ny < WALKABLE_NORMAL_Y:
			_surfing = true

	# Sideways faces touched this tick. Remembered for the next tick's stick and gravity.
	var was_on_sideways := _on_sideways
	_on_sideways = false
	var face_sum := Vector3.ZERO
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var n := hit.get_normal()
		var body: Object = hit.get_collider()
		if body != null and body.has_meta("sideways_surf") and absf(n.y) < WALKABLE_NORMAL_Y:
			_on_sideways = true
			face_sum += n
	if _on_sideways and face_sum.length() > 0.001:
		_sideways_normal = face_sum.normalized()
	# Lost the face in the air without jumping: that's a fall off the obstacle.
	if was_on_sideways and not _on_sideways and not is_on_floor() and not jumped:
		glided_off_sideways.emit()

	if not grounded or jumped:
		velocity.y -= gravity_u * UNIT * 0.5 * delta * gravity_scale


## True while holding A or D (either strafe key).
func _strafe_held() -> bool:
	return Input.get_axis("move_left", "move_right") != 0.0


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
	return _surfing and not is_on_floor()


## True while touching a sideways face in the air (the face is tagged with meta "sideways_surf").
func is_on_sideways() -> bool:
	return _on_sideways and not is_on_floor()


## Average normal of the sideways faces touched last tick, pointing from the wall into the lane.
func sideways_normal() -> Vector3:
	return _sideways_normal


## Horizontal speed in Source units per second (what a KZ speedometer shows).
func get_speed_units() -> float:
	return Vector2(velocity.x, velocity.z).length() / UNIT


func teleport_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_jump_buffer = 0.0
	_on_sideways = false
	reset_physics_interpolation()
