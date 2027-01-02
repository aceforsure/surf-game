extends SceneTree
## Rides Lost Canopy in the real game with bots that surf like players who know the map: they look along the
## ramp, aim for each opening, turn towards the next landing in the air, and never press forward.
##   godot --headless --fixed-fps 128 --path . --script res://tests/jungle_run.gd
## Every rider aims a little differently and some fall. Three must reach the finish, at about a minute.

const MAX_RIDES := 24
const WANTED := 3

var _main: Node
var _p: SurfPlayer
var _ramps: Array = []
var _tick := 0
var _ride := 0
var _next := 0
var _rng := RandomNumberGenerator.new()
var _wobble := 0.0
var _phase := 0.0
var _aim := 0.5
var _lead := 3.0
var _miss := 0.0
var _times: Array = []
var _bounced: Dictionary = {}
var _ride_tick := 0
var _failures := 0


func _initialize() -> void:
	_rng.seed = 5
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _check(ok: bool, what: String, detail: String = "") -> void:
	print("%s %s%s" % ["PASS" if ok else "FAIL", what, "" if detail == "" else ": " + detail])
	if not ok:
		_failures += 1


func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _begin() -> void:
	_main.reset_run()
	_next = 0
	_ride_tick = 0
	_wobble = _rng.randf_range(0.0, 5.0)
	_phase = _rng.randf_range(0.0, TAU)
	_aim = _rng.randf_range(-1.2, 2.4)
	_lead = _rng.randf_range(1.5, 4.5)


func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick < 4:
		return false
	if _p == null:
		_main.load_map(2)
		_main._lobby.hide_lobby()
		_p = _main.get_player()
		_ramps = _main.course()["ramps"]
		_check(Island.load_data().course_key == str(hash(str(SurfCourse.layout(JungleCourse.RAMPS)["ramps"]))), "the land was baked for this course")
		_check(SurferModel.jungle, "the surfer wears jungle clothes")
		_check((_main.course()["caps"] as Array).size() == 2, "two mushrooms to bounce on")
		for cap: Array in _main.course()["caps"]:
			(cap[0] as Area3D).body_entered.connect(func(_b: Node3D) -> void: _bounced[cap[1]["index"]] = _p.velocity.y)
		_begin()
		return false
	_ride_tick += 1
	if _main._run_finished:
		_times.append(_main._run_time)
		_next_ride()
	elif (_ride_tick > 64 and _main._ramp < 0 and _next > 0) or _ride_tick > 128 * 90:
		_next_ride()      # the game put the rider back on the start deck
	else:
		_steer()
	if _ride >= MAX_RIDES or _times.size() >= WANTED:
		_check(_times.size() >= WANTED, "riders reach the finish", "%d of %d, times %s" % [_times.size(), _ride, _times.map(func(t: float) -> String: return "%.1f" % t)])
		_check(_times.all(func(t: float) -> bool: return t > 45.0 and t < 75.0), "a run takes about a minute")
		_check(_bounced.size() == 2 and _bounced.values().all(func(v: float) -> bool: return v > 9.0), "the mushrooms throw the rider up", str(_bounced))
		_main.load_map(0)
		_check(not SurferModel.jungle and Island.load_data().resource_path == Island.DATA_PATH, "back on the beach, in beach clothes")
		print("%d failures" % _failures)
		quit(_failures)
	return false


func _next_ride() -> void:
	_ride += 1
	_begin()


func _steer() -> void:
	var pos := _p.global_position
	var going: bool = _main._run_running
	for k in ["move_left", "move_right"]:
		_hold(k, false)
	_hold("move_forward", not going)
	if _next >= _ramps.size():
		return
	var r: Dictionary = _ramps[_next]
	var flat := _p.velocity * Vector3(1.0, 0.0, 1.0)
	var have := atan2(-flat.x, -flat.z)
	if r["kind"] == "cap":
		_p.rotation.y = have
		var to: Vector3 = (r["exit_pos"] as Vector3) - pos
		_turn(to, have, to.length() > 4.0)
		if _bounced.has(r["index"]) and _p.velocity.y > 5.0 and to.length() < 9.0:
			_next += 1
		return
	var frames: Array = r["frames"]
	var f: Dictionary = frames[0]
	for g: Dictionary in frames:
		if (g["ref"] - pos).length_squared() < (f["ref"] - pos).length_squared():
			f = g
	var tip := deg_to_rad(SurfCourse.ROLL)
	var slope: Vector3 = f["toward"] * cos(tip) + Vector3.UP * sin(tip)
	var up: float = (pos + f["toward"] * SurfCourse.HULL_HALF - f["ref"]).dot(slope)
	var last: Dictionary = frames[-1]
	var past: float = (pos - last["ref"]).dot(SurfCourse.dir(last["heading"]))
	var along: float = float(f["at"]) + (pos - f["ref"]).dot(SurfCourse.dir(f["heading"])) + _lead
	var heading: float = lerpf(frames[0]["heading"], last["heading"], clampf(along / float(r["length"]), 0.0, 1.1))
	if not going:
		heading = 0.0
	_p.rotation.y = deg_to_rad(heading + sin(_ride_tick * 0.03 + _phase) * _wobble)
	var aim: float = _aim
	if r["kind"] == "stone":
		aim = maxf(aim, (float(f["low"]) - SurfCourse.REF_UP) * float(r["face"]) + 1.6)
	var block: Dictionary = r["block"]
	if not block.is_empty() and float(f["at"]) / float(r["length"]) < float(block["at"]) + 0.04:
		# look a little ahead, and turn into the face to climb to the opening
		aim = Blockers.AIM[block["kind"]] + _miss * 0.8
		up += _p.velocity.dot(slope) * 0.35
		_p.rotation.y -= float(r["side"]) * deg_to_rad(clampf((aim - up) * 4.0, 0.0, 14.0))
	_hold("move_right" if float(r["side"]) > 0.0 else "move_left", up < aim)
	if going and not _p.is_surfing() and past <= 0.0 and float(f["at"]) < 8.0:
		var g: Dictionary = frames[mini(3 if r["kind"] == "leaf" else 5, frames.size() - 1)]
		var to: Vector3 = g["ref"] - g["toward"] * (0.3 + _miss) - pos
		_p.rotation.y = have
		_turn(to, have, to.dot(SurfCourse.dir(g["heading"])) > 2.0)
	if past > 0.0:
		_miss = _rng.randf_range(-0.6, 0.6)
		_next += 1


## Air strafing towards a point: look where you fly, and hold the key on that side.
func _turn(to: Vector3, have: float, on: bool) -> void:
	var off := wrapf(atan2(-to.x, -to.z) - have, -PI, PI)
	_hold("move_left", on and off > 0.012 and _ride_tick % 3 == 0)
	_hold("move_right", on and off < -0.012 and _ride_tick % 3 == 0)
