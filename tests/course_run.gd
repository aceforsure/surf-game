extends SceneTree
## Headless playtest bot. It steers the player along each map's route from the start
## platform to the finish pad and prints the run time and respawn count. The bot holds
## forward, steers the air with yaw (Source air strafing) and bunny-hops on the flats.
## Run from the project folder:
##   /home/claude/godot-bin --headless --path . --script res://tests/course_run.gd

const TICKS_PER_SEC := 128.0
const WAYPOINT_RADIUS := 12.0      # metres: move to the next route point inside this range
const MAX_RUN_SEC := 240.0
const MAP_LABELS := ["Surfer's Paradise"]
const DEBUG_TRACE := false          # print the bot's position every half second
const GLIDE_ONLY := true            # the course is glided: the bot never presses W, A, D or jump

var _main
var _player: SurfPlayer
var _tick := 0
var _map := 0
var _start_tick := -1      # physics tick the run timer started on
var _wp := 0               # index of the route point the bot is steering for
var _respawns := 0
var _side_dbg := 0
var _roof_hits := 0
var _min_roof_clear := INF
var _prev_pos := Vector3.ZERO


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
		_start_map(0)
		return false

	var pos := _player.global_position
	if _start_tick >= 0 and pos.distance_to(_prev_pos) > 5.0:
		_respawns += 1     # a jump of more than 5 m in one tick is a checkpoint respawn
		_wp = _nearest_route_index(pos)   # after a respawn, aim at the route point nearest the new spot
		if DEBUG_TRACE:
			print("respawn #%d at t=%.1f from=(%.1f, %.1f, %.1f) to=(%.1f, %.1f, %.1f) wp=%d" % [_respawns, float(_tick - _start_tick) / TICKS_PER_SEC, _prev_pos.x, _prev_pos.y, _prev_pos.z, pos.x, pos.y, pos.z, _wp])
	_prev_pos = pos

	if _start_tick < 0 and _main._run_running:
		_start_tick = _tick
	if _main._run_finished:
		_report(true)
		return _next_map()
	if _start_tick >= 0 and _tick - _start_tick > MAX_RUN_SEC * TICKS_PER_SEC:
		_report(false)
		return _next_map()

	_check_roofs()
	_drive()
	if DEBUG_TRACE and _tick % 64 == 0:
		var v := _player.velocity
		var t := float(_tick) / TICKS_PER_SEC
		print("trace tick=%d t=%.1f run=%s pos=(%.2f, %.2f, %.2f) vel=(%.2f, %.2f, %.2f) speed=%.1f m/s floor=%s surf=%s side=%s slides=%d wp=%d/%d" % [_tick, t, str(_main._run_running), pos.x, pos.y, pos.z, v.x, v.y, v.z, Vector2(v.x, v.z).length(), str(_player.is_on_floor()), str(_player.is_surfing()), str(_player.is_on_sideways()), _player.get_slide_collision_count(), _wp, _main.route.size()])
		if _tick > 128 * 60:
			quit(0)   # stop after a minute of game time, so the trace is written out
	return false


func _start_map(index: int) -> void:
	_map = index
	_main.load_map(index)
	_start_tick = -1
	_wp = 0
	_respawns = 0
	_roof_hits = 0
	_min_roof_clear = INF
	_prev_pos = _player.global_position


func _next_map() -> bool:
	if _map + 1 >= MAP_LABELS.size():
		quit(0)
		return true
	_start_map(_map + 1)
	return false


func _report(ok: bool) -> void:
	var secs := float(_tick - _start_tick) / TICKS_PER_SEC if _start_tick >= 0 else 0.0
	var status := "DONE" if ok else "FAIL"
	print("%s %s: %.1f s, respawns %d, route points %d, checkpoints %d" % [status, MAP_LABELS[_map], secs, _respawns, _main.route.size(), _checkpoint_count()])
	var clear := "none under a roof" if _min_roof_clear == INF else "%.2f m" % _min_roof_clear
	print("  roofs: head clearance %s, head hits %d" % [clear, _roof_hits])


func _drive() -> void:
	var route: Array = _main.route
	var pos := _player.global_position
	while _wp < route.size() - 1 and _flat_dist(pos, route[_wp]) < WAYPOINT_RADIUS:
		_wp += 1
	var target: Vector3 = route[_wp]
	var to := Vector2(target.x - pos.x, target.z - pos.z)
	var grounded := _player.is_on_floor()
	var vel := _player.velocity

	# Headings are measured from +Z towards +X, as atan2(x, z).
	var heading_to := atan2(to.x, to.y)
	var steer := heading_to
	if not grounded and Vector2(vel.x, vel.z).length() > 1.0:
		# Air: Source air acceleration only adds speed when the wish direction is nearly
		# sideways to the velocity (within about 0.76 m/s per tick). So steer bang-bang, a
		# sideways wish until the heading error is inside a small dead band. A proportional
		# wish angle leaves the velocity short of the target and it orbits.
		var heading_vel := atan2(vel.x, vel.z)
		var err := wrapf(heading_to - heading_vel, -PI, PI)
		if absf(err) > 0.05:
			steer = heading_vel + signf(err) * PI * 0.5
		else:
			steer = heading_vel

	# Forward on the yaw is (-sin yaw, -cos yaw), so yaw = heading + PI.
	_player.rotation.y = steer + PI
	if GLIDE_ONLY:
		# The course is glided: no W after the start, no A or D, no jumps. Only the nose (set above) is
		# steered. The run clock starts when the rider leaves the start platform, so the bot steps off
		# it with W first, then lets go.
		for key in ["move_back", "move_left", "move_right", "jump"]:
			Input.action_release(key)
		if _start_tick < 0:
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		return
	if _player.is_on_sideways():
		# Riding a sideways wall: hold the strafe key that pushes into the wall, and no forward,
		# so you stay on the wall.
		var toward_wall := -_player.sideways_normal()
		var wall_on_right := toward_wall.dot(_player.global_transform.basis.x) > 0.0
		if DEBUG_TRACE and _side_dbg < 60:
			_side_dbg += 1
			print("side pos=(%.2f, %.2f, %.2f) vel=(%.1f, %.1f, %.1f) n=(%.2f, %.2f, %.2f) right_key=%s grounded=%s" % [pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, _player.sideways_normal().x, _player.sideways_normal().y, _player.sideways_normal().z, str(wall_on_right), str(grounded)])
		Input.action_release("move_forward")
		Input.action_press("move_right" if wall_on_right else "move_left")
		Input.action_release("move_left" if wall_on_right else "move_right")
	else:
		Input.action_press("move_forward")
		Input.action_release("move_left")
		Input.action_release("move_right")
	if grounded:
		Input.action_press("jump")
	else:
		Input.action_release("jump")


## Roof check: while the player is under a roof (inside its footprint), measure the gap from the
## top of the player's head to the roof's underside. A negative gap is a hit on the roof.
func _check_roofs() -> void:
	var pos := _player.global_position
	var head := pos.y + SurfPlayer.HULL_HEIGHT_U * SurfPlayer.UNIT
	for c in _main._course_root.get_children():
		if not (c is StaticBody3D and c.has_meta("roof_bottom")):
			continue
		var roof_bottom := float(c.get_meta("roof_bottom"))
		if pos.y >= roof_bottom:
			continue   # above the roof: a jump over it is not a hit
		var local: Vector3 = (c as Node3D).global_transform.affine_inverse() * pos
		var size: Vector3 = c.get_meta("roof_size")
		if absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.z * 0.5:
			var gap := roof_bottom - head
			_min_roof_clear = minf(_min_roof_clear, gap)
			if gap < 0.0:
				_roof_hits += 1


## Checkpoints are the trigger areas on the course, minus the start and finish triggers.
func _checkpoint_count() -> int:
	var areas := 0
	for c in _main._course_root.get_children():
		if c is Area3D:
			areas += 1
	return areas - 2


func _nearest_route_index(pos: Vector3) -> int:
	var route: Array = _main.route
	var best := 0
	var best_d := INF
	for i in route.size():
		var d := _flat_dist(pos, route[i])
		if d < best_d:
			best_d = d
			best = i
	return best


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
