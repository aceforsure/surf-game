extends SceneTree
## Rides Surfer's Paradise in the real game with a bot that surfs like a player: it looks along the
## ramp, holds the key into it, and lets go when it is high on the face. Then it checks the rules.
##   godot --headless --fixed-fps 128 --path . --script res://tests/course_run.gd
## Three rides: a clean one and two with a wandering aim. Then: letting go must end in a wipeout on the
## sand, and a respawn must put the rider back at the last ramp at racing speed.

const WOBBLES := [0.0, 3.0, 5.0]       # degrees the bot's aim wanders
const MAX_SEC := 90.0
const KEYS := ["move_forward", "move_left", "move_right", "jump"]

var _main: Node
var _player: SurfPlayer
var _ramps: Array = []
var _tick := 0
var _ride := 0
var _next := 0
var _falls := 0
var _was_held := false
var _peak := 0.0
var _stage := "ride"
var _wait := 0
var _wiped_at := -1
var _failures := 0


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _check(ok: bool, what: String, detail: String = "") -> void:
	print("%s %s%s" % ["PASS" if ok else "FAIL", what, "" if detail == "" else ": " + detail])
	if not ok:
		_failures += 1


func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick < 4:
		return false
	if _player == null:
		_player = _main.get_player()
		_ramps = _main.course()["ramps"]
		_main._lobby.hide_lobby()
		_check(Island.load_data().course_key == str(hash(str(SurfCourse.layout()["ramps"]))), "the island was baked for this course")
		_begin()
		return false
	match _stage:
		"ride":
			_ride_tick()
		"let_go":
			return _let_go_tick()
	return false


func _begin() -> void:
	for k in KEYS:
		Input.action_release(k)
	_main.reset_run()
	_next = 0
	_falls = 0
	_peak = 0.0
	_wait = 0


func _ride_tick() -> void:
	_wait += 1
	_peak = maxf(_peak, _player.get_speed_units())
	if _player.is_held() and not _was_held:
		_falls += 1
		_next = _main._ramp
	_was_held = _player.is_held()
	if _main._run_finished or _wait > MAX_SEC * 128.0:
		var ok: bool = _main._run_finished
		_check(ok, "ride %d reaches the finish (aim wanders %.0f deg)" % [_ride + 1, WOBBLES[_ride]], "%.2f s, %d falls, top speed %.0f u/s, ramps touched %d of %d" % [_main._run_time, _falls, _peak, _main._ramp + 1, _ramps.size()])
		if ok:
			_check(_main._ramp == _ramps.size() - 1, "ride %d used the last ramp" % (_ride + 1))
		_ride += 1
		if _ride >= WOBBLES.size():
			_stage = "let_go"
			_wait = 0
			_begin()
			_main._ramp = 5
			_main.go_to_checkpoint()
			return
		_begin()
		return
	_steer(WOBBLES[_ride])


func _steer(wobble: float) -> void:
	var pos := _player.global_position
	while _next < _ramps.size():
		var last: Dictionary = _ramps[_next]["frames"][-1]
		if (pos - (last["ref"] as Vector3)).dot(SurfCourse.dir(last["heading"])) > 0.0:
			_next += 1
		else:
			break
	if _next >= _ramps.size():
		for k in KEYS:
			Input.action_release(k)
		return
	var ramp: Dictionary = _ramps[_next]
	var frames: Array = ramp["frames"]
	var f: Dictionary = frames[0]
	for g in frames:
		if _flat(g["ref"], pos) < _flat(f["ref"], pos):
			f = g
	var at: float = float(f["at"]) + (pos - (f["ref"] as Vector3)).dot(SurfCourse.dir(f["heading"])) + 3.0
	var h0: float = frames[0]["heading"]
	var heading := h0 + (float(frames[-1]["heading"]) - h0) * clampf(at / float(ramp["length"]), 0.0, 1.1)
	if not _main._run_running:
		heading = 0.0
	_player.rotation.y = deg_to_rad(heading + sin(_wait * 0.03) * wobble)
	var toward: Vector3 = f["toward"]
	var roll := deg_to_rad(SurfCourse.ROLL)
	var up := (pos + toward * SurfCourse.HULL_HALF - (f["ref"] as Vector3)).dot(toward * cos(roll) + Vector3.UP * sin(roll))
	var right: bool = float(ramp["side"]) > 0.0
	var hold: bool = up < 0.5 or _player.is_held()
	_press("move_right", right and hold)
	_press("move_left", not right and hold)
	_press("move_forward", not _main._run_running)


func _press(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Drops back in at ramp 6, then lets go of everything.
func _let_go_tick() -> bool:
	_wait += 1
	if _wait == 2:
		_check(_player.is_held(), "a respawn waits for a key")
		Input.action_press("move_left")
	if _wait == 60:
		Input.action_release("move_left")
		_check(not _player.is_held() and _player.get_speed_units() > 500.0, "then drops in at racing speed", "%.0f u/s" % _player.get_speed_units())
	if _wait > 62 and _wiped_at < 0 and _player.is_held():
		_wiped_at = _wait
	if _wiped_at > 0 or _wait > 128 * 8:
		_check(_wiped_at > 0, "letting go slides you off onto the sand", "wipeout after %.1f s" % ((_wiped_at - 60) / 128.0))
		print("SUMMARY: %d failures" % _failures)
		quit(_failures)
		return true
	return false
