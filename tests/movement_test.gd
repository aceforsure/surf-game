extends SceneTree
## Headless movement checks for the surf controller.
## Run from the project folder:
##   /home/claude/godot-bin --headless --path . --script res://tests/movement_test.gd

const SAND_START := Vector3(0.0, 400.02, 150.0)   # the far end of the test floor
const STRAFE_OFFSET := -0.05                   # radians: view slightly behind velocity, strafe right

const FLOOR := Vector3(0.0, 400.0, 0.0)

var _main
var _player: SurfPlayer
var _tick := 0
var _stage := -1
var _t := 0
var _passed := 0
var _total := 0
var _jump_hold := 0
var _was_on_floor := false
var _landing_speeds: Array[float] = []
var _strafe_started := false
var _airborne_seen := false
var _takeoff_speed := 0.0
var _air_peak := 0.0
var _min_y := INF


func _initialize() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _player == null:
		if _tick < 2:
			return false
		for c in _main.get_children():
			if c is SurfPlayer:
				_player = c
		if _player == null:
			print("ERROR: SurfPlayer not found")
			quit(1)
			return true
		# A wide flat floor high above the island, so the ground checks have room to run.
		MapKit.box(_main, Vector3(400.0, 1.0, 400.0), FLOOR + Vector3.DOWN * 0.5, Color.GRAY, Basis.IDENTITY)
		_player.teleport_to(FLOOR + Vector3.UP * 0.02)
		_begin(0)
		return false

	_t += 1
	var on_floor := _player.is_on_ground()
	_min_y = minf(_min_y, _player.global_position.y)
	if _jump_hold > 0:
		_jump_hold -= 1
		if _jump_hold == 0:
			Input.action_release("jump")

	match _stage:
		0:  # stand still on the start platform
			if _t == 30:
				_check(on_floor and _player.get_speed_units() < 1.0, "ground standing",
					"floor=%s speed=%.2f u/s" % [on_floor, _player.get_speed_units()])
				_begin(1)
		1:  # walk forward on flat sand until full speed
			if _t == 1:
				_player.teleport_to(SAND_START)
				Input.action_press("move_forward")
			if _t == 128:
				var s := _player.get_speed_units()
				_check(s >= 240.0, "ground acceleration reaches max speed", "speed=%.1f u/s after 1 s" % s)
				_begin(2)
		2:  # bunnyhop: keep forward held and jump on every landing
			if _t == 1:
				_jump_once()
			if on_floor and not _was_on_floor and _t > 1:
				_landing_speeds.append(_player.get_speed_units())
				_jump_once()
			if _landing_speeds.size() >= 4 or _t > 600:
				Input.action_release("move_forward")
				var worst := INF
				for s in _landing_speeds:
					worst = minf(worst, s)
				_check(_landing_speeds.size() >= 4 and worst >= 240.0,
					"bunnyhop keeps speed (no friction on jump)",
					"landing speeds=%s" % str(_landing_speeds))
				_begin(3)
		3:  # air strafing from a ground jump, view slightly behind velocity, strafing right
			if not _strafe_started and on_floor and _t > 5:
				_takeoff_speed = _player.get_speed_units()
				Input.action_press("move_right")
				_jump_once()
				_strafe_started = true
			elif _strafe_started:
				if not on_floor:
					_airborne_seen = true
					var vh := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
					if vh.length() > 0.001:
						_player.rotation.y = atan2(-vh.x, -vh.z) + STRAFE_OFFSET
					_air_peak = maxf(_air_peak, _player.get_speed_units())
				elif _airborne_seen or _t > 400:
					Input.action_release("move_right")
					_check(_air_peak > _takeoff_speed + 20.0, "air strafing gains speed",
						"takeoff=%.1f u/s peak_in_air=%.1f u/s" % [_takeoff_speed, _air_peak])
					_begin(4)
		4:  # a surf ramp: start just off the middle of the first ramp's face, no input
			if _t == 1:
				var ramp: Dictionary = _main.course()["ramps"][0]
				var frame: Dictionary = ramp["frames"][(ramp["frames"] as Array).size() / 2]
				_player.teleport_to(SurfCourse.face_point(frame, ramp["face"], 0.85, 0.5) - (frame["toward"] as Vector3) * SurfCourse.HULL_HALF)
				_min_y = INF
			if _t == 40:
				var s := _player.get_speed_units()
				_check(not on_floor and s > 100.0 and _min_y > -1.0, "surf plane: slides and gains speed",
					"speed=%.1f u/s after 40 ticks, lowest y=%.2f" % [s, _min_y])
				_begin(5)
		5:
			print("SUMMARY: %d/%d passed" % [_passed, _total])
			quit(0)
			return true

	_was_on_floor = on_floor
	return false


func _begin(stage: int) -> void:
	_stage = stage
	_t = 0
	_min_y = INF


func _jump_once() -> void:
	Input.action_press("jump")
	_jump_hold = 3


func _check(ok: bool, label: String, detail: String) -> void:
	_total += 1
	if ok:
		_passed += 1
	print("%s %s: %s" % ["PASS" if ok else "FAIL", label, detail])
