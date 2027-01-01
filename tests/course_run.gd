extends SceneTree
## Rides Surfer's Paradise in the real game with a bot that surfs like a player: it looks along the
## ramp, holds the key into it, and lets go when it is high on the face. Then it checks the rules.
##   godot --headless --fixed-fps 128 --path . --script res://tests/course_run.gd
## Three rides: a clean one and two with a wandering aim. Then: letting go must end in a wipeout on the
## sand, which puts the rider back on the start deck with the clock at zero.

const WOBBLES := [0.0, 3.0, 5.0]       # degrees the bot's aim wanders
const MAX_SEC := 240.0
const KEYS := ["move_forward", "move_left", "move_right", "jump"]

var _main: Node
var _player: SurfPlayer
var _ramps: Array = []
var _tick := 0
var _ride := 0
var _next := 0
var _falls := 0
var _last_ramp := -1
var _peak := 0.0
var _stage := "ride"
var _wait := 0
var _air := 0                          # ticks since the last touch
var _let_go := false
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
	if _main._ramp < _last_ramp:
		_falls += 1
		_next = 0
	_last_ramp = _main._ramp
	if _main._run_finished or _wait > MAX_SEC * 128.0:
		var ok: bool = _main._run_finished
		_check(ok, "ride %d reaches the finish (aim wanders %.0f deg)" % [_ride + 1, WOBBLES[_ride]], "%.2f s, %d falls, top speed %.0f u/s, ramps touched %d of %d" % [_main._run_time, _falls, _peak, _main._ramp + 1, _ramps.size()])
		if ok:
			_check(_main._ramp == _ramps.size() - 1, "ride %d used the last ramp" % (_ride + 1))
		_ride += 1
		if _ride >= WOBBLES.size():
			_stage = "let_go"
			_begin()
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
	var hold: bool = up < 0.5
	_press("move_right", right and hold)
	_press("move_left", not right and hold)
	_press("move_forward", not _main._run_running)
	# In the air it turns towards the next landing, as a player does with the mouse and A or D.
	_air = 0 if _player.is_surfing() else _air + 1
	if _main._run_running and _air > 2 and float(f["at"]) < 8.0:
		var goal: Vector3 = (frames[5]["ref"] as Vector3) - (frames[5]["toward"] as Vector3) * 0.3 - pos
		var vel := _player.velocity
		var have := atan2(-vel.x, -vel.z)
		var off := wrapf(atan2(-goal.x, -goal.z) - have, -PI, PI)
		_player.rotation.y = have
		var turn := goal.dot(SurfCourse.dir(frames[5]["heading"])) > 2.0 and absf(off) > 0.012 and _wait % 3 == 0
		_press("move_left", turn and off > 0.0)
		_press("move_right", turn and off < 0.0)


func _press(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Rides to the second ramp, then lets go of everything.
func _let_go_tick() -> bool:
	_wait += 1
	if not _let_go:
		_steer(0.0)
		if _main._ramp >= 1 and _player.is_surfing():
			_let_go = true
			_wait = 0
			for k in KEYS:
				Input.action_release(k)
		return false
	if _main._ramp >= 0 and _wait < 128 * 8:
		return false
	_check(_main._ramp < 0, "letting go slides you off onto the sand", "after %.1f s" % (_wait / 128.0))
	_check(not _main._run_running and _main._run_time == 0.0 and _player.global_position.distance_to(_main._spawn) < 0.5, "a fall starts over: start deck, clock at zero")
	_main._leave_to_lobby()
	_check(_main._lobby.visible, "the menu's Back to lobby opens the lobby")
	_check(_main._lobby.invite_code().length() >= 12 and _main._lobby._invite_label.text == _main._lobby.invite_code(), "the lobby shows an invite code right away")
	print("SUMMARY: %d failures" % _failures)
	quit(_failures)
	return true
