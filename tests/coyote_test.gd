extends SceneTree
## Coyote time check. Walking off a floor, a jump pressed within COYOTE_SEC still fires.
## Pressed after the window, it does not. A lip launch (rising) never gets the boost.
## Run from the project folder:
##   /home/claude/godot-bin --headless --path . --script res://tests/coyote_test.gd

const SAND := Vector3(60.0, 0.2, -10.0)   # flat sand runway, top at y = 0
const EARLY_TICK := 2                      # press this many ticks after leaving the floor (inside the window)
const LATE_TICK := 16                      # press this many ticks after leaving the floor (outside the window)

var _main
var _player: SurfPlayer
var _tick := 0
var _stage := 0
var _t := 0
var _passed := 0
var _total := 0
var _failed := 0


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
		_player.teleport_to(SAND)
		_stage = 0
		return false

	_t += 1
	match _stage:
		0:  # stand on the sand
			if _t == 40:
				_check(_player.is_on_ground(), "standing on the sand before the test", "floor=%s" % _player.is_on_ground())
				_begin(1)
		1:  # lift a little, so the next fall is short (about 0.24 s): the early press is inside the window
			_player.global_position.y += 0.6
			_begin(2)
		2:  # press jump early, then check the rise
			if _t == EARLY_TICK:
				Input.action_press("jump")
			elif _t == EARLY_TICK + 2:
				Input.action_release("jump")
				_check(_player.velocity.y > 5.0, "jump fires inside the coyote window",
					"vy=%.2f m/s" % _player.velocity.y)
				_begin(3)
		3:  # back to the sand, then lift higher so the late press is after the window
			_player.teleport_to(SAND)
			_begin(4)
		4:
			if _t == 40:
				_player.global_position.y += 2.0
				_begin(5)
		5:  # press late, after the window: no jump, the rider keeps falling
			if _t == LATE_TICK:
				Input.action_press("jump")
			elif _t == LATE_TICK + 2:
				Input.action_release("jump")
				_check(_player.velocity.y < 1.0, "no jump after the coyote window",
					"vy=%.2f m/s" % _player.velocity.y)
				_begin(6)
		6:
			print("RESULT %d PASS, %d FAIL" % [_passed, _failed])
			quit(1 if _failed > 0 else 0)
			return true
	return false


func _begin(next: int) -> void:
	_stage = next
	_t = 0


func _check(ok: bool, name: String, detail: String) -> void:
	_total += 1
	if ok:
		_passed += 1
		print("PASS %s: %s" % [name, detail])
	else:
		_failed += 1
		print("FAIL %s: %s" % [name, detail])
