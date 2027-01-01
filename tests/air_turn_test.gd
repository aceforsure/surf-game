extends SceneTree
## Air turn gain check. Airborne, holding A and turning the mouse LEFT gains speed. Holding A and
## turning RIGHT does not get the same boost. Both runs start from the same speed.
## Run from the project folder:
##   /home/claude/godot-bin --headless --path . --script res://tests/air_turn_test.gd

const START := Vector3(60.0, 330.0, -10.0)  # high above the island, so the run stays in the air
const TURN_PER_TICK := 0.03                 # radians of yaw per physics tick (about 1.8 rad/s)
const RUN_TICKS := 60                       # one second of airtime per run

var _main
var _player: SurfPlayer
var _tick := 0
var _stage := 0
var _t := 0
var _run := 0
var _speeds: Array[float] = []
var _start_speed := 0.0
var _passed := 0
var _failed := 0
var _airborne_all := true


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
		_stage = 0
		return false

	_t += 1
	match _stage:
		0:  # set up a run: place the rider in the air with the same forward speed each time
			_player.teleport_to(START)
			_player.rotation.y = 0.0
			_stage = 1
			_t = 0
		1:
			_player.velocity = Vector3(0.0, 0.0, -8.0)
			_player.rotation.y = 0.0
			_stage = 2
			_t = 0
		2:  # run: hold A, and turn left (run 0) or right (run 1) with the mouse
			var turn_sign := 1.0 if _run == 0 else -1.0
			Input.action_press("move_left")
			_player.rotation.y += TURN_PER_TICK * turn_sign
			if _player.is_on_ground():
				_airborne_all = false
			if _t >= RUN_TICKS:
				Input.action_release("move_left")
				_stage = 3
		3:
			var h := Vector2(_player.velocity.x, _player.velocity.z).length()
			_speeds.append(h)
			_run += 1
			if _run < 2:
				_stage = 0
			else:
				_finish()
				return true
	return false


func _finish() -> void:
	var left: float = _speeds[0]
	var right: float = _speeds[1]
	var diff := left - right
	print("left turn (A + turn left) speed=%.2f m/s, right turn (A + turn right) speed=%.2f m/s, diff=%.2f" % [left, right, diff])
	_check(_airborne_all, "both runs stayed in the air", "airborne=%s" % _airborne_all)
	_check(diff > 0.4, "turning toward A gains speed over turning away", "diff=%.2f m/s (want > 0.4)" % diff)
	_check(diff < 4.0, "the gain stays slight", "diff=%.2f m/s (want < 4.0)" % diff)
	print("RESULT %d PASS, %d FAIL" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, name: String, detail: String) -> void:
	if ok:
		_passed += 1
		print("PASS %s: %s" % [name, detail])
	else:
		_failed += 1
		print("FAIL %s: %s" % [name, detail])
