extends SceneTree
## Two-process network check. Start the host first, then the client:
##   godot --headless --path . --script res://tests/net_test.gd -- host
##   godot --headless --path . --script res://tests/net_test.gd -- client
## The script removes any saved best times first, so every run here is a first run on its course.
## Each process prints PASS / FAIL lines and exits with the number of failures.
##
## Expected lead changes on Surfer's Paradise (course 0):
##   client 80 s  -> first time, takes the lead
##   host   70 s  -> beats it, takes the lead
##   client 90 s  -> slower than its own 80 s, no lead change

const PORT := 7788
const TIMEOUT_SEC := 40.0
const JUNGLE := 0   # the only course

var _role := "host"
var _main
var _net
var _stage := 0
var _elapsed := 0.0
var _wait := 0.0
var _failures := 0
var _started := false
var _client_peer := -1    # the client's peer id, as seen by the host


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_role = args[0]
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://best_times_serpent.json"))
	var packed := load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	root.add_child(_main)


func _process(delta: float) -> bool:
	_elapsed += delta
	if _elapsed > TIMEOUT_SEC:
		_check("finished in time (stage %d)" % _stage, false)
		quit(_failures)
		return true
	if not _started:
		# The main scene builds its Net node in _ready, which runs a frame or two after startup.
		_net = _main.get_node_or_null("Net")
		if _net == null:
			return false
		_started = true
		var err: int
		if _role == "host":
			err = _net.host(PORT, "Host")
		else:
			err = _net.join("127.0.0.1", PORT, "Client")
		_check("network start", err == OK)
		return false
	if _wait > 0.0:
		_wait -= delta
		return false
	if _role == "host":
		return _host_step()
	return _client_step()


func _host_step() -> bool:
	var client_id := _client_peer
	match _stage:
		0:
			if _net.remotes.size() >= 1 and _net.names.size() >= 2:
				_client_peer = _client_id()
				client_id = _client_peer
				_check("client joined and its position arrives on the host", true)
				_check("scoreboard lists both players", _main.scoreboard_rows().size() == 2)
				_check("victory sound loads", load("res://audio/victory.wav") != null)
				_stage = 1
		1:
			if _main.map_index == JUNGLE:
				_check("course change from the client is applied on the host", true)
				_stage = 2
		2:
			if _net.bests.has(client_id) and _net.bests[client_id].has(JUNGLE):
				_check("client's first time reaches the host", is_equal_approx(_net.bests[client_id][JUNGLE], 80.0))
				_check("client's first time takes the lead", _any_lead(JUNGLE, client_id, 80.0))
				_net.report_finish(JUNGLE, 70.0)
				_stage = 3
		3:
			if _net.finish_count >= 3:
				_check("host's 70 s takes the lead from the client", _any_lead(JUNGLE, 1, 70.0))
				_check("client's slower 90 s changes no lead", _net.lead_events.size() == 2)
				_check("client keeps its own 80 s best", is_equal_approx(_net.bests[client_id][JUNGLE], 80.0))
				_check("host's best is 70 s", is_equal_approx(_net.bests[1][JUNGLE], 70.0))
				_stage = 4
		4:
			if _net.remotes.is_empty():
				_check("client leaving removes it from the board", not _net.bests.has(client_id))
				quit(_failures)
				return true
	return false


func _client_step() -> bool:
	match _stage:
		0:
			if _net.online and _net.names.get(1, "") == "Host":
				_check("joined: the welcome gives the host's name", true)
				_stage = 1
		1:
			if _net.remotes.has(1):
				_check("host's position arrives on the client", true)
				_net.request_course(JUNGLE)
				_stage = 2
		2:
			if _main.map_index == JUNGLE:
				_check("course change from the host is applied on the client", true)
				_net.report_finish(JUNGLE, 80.0)
				_stage = 3
		3:
			if _any_lead(JUNGLE, _net.my_id(), 80.0):
				_check("our first time takes the lead (announced to us)", true)
				_stage = 4
		4:
			if _net.lead_events.size() >= 2:
				_check("host's 70 s takes the lead (announced to us)", _any_lead(JUNGLE, 1, 70.0))
				_net.report_finish(JUNGLE, 90.0)
				_stage = 5
		5:
			if _net.finish_count >= 3:
				_check("our slower 90 s changes no lead", _net.lead_events.size() == 2)
				_check("our own best stays 80 s", is_equal_approx(_net.bests[_net.my_id()][JUNGLE], 80.0))
				_wait = 0.3   # give the last messages time to leave before we close
				_stage = 6
		6:
			_net.leave()
			quit(_failures)
			return true
	return false


## The peer id of the other player, as seen from the host.
func _client_id() -> int:
	for id in _net.names:
		if id != 1:
			return id
	return -1


func _last_lead() -> Array:
	if _net.lead_events.is_empty():
		return []
	return _net.lead_events[_net.lead_events.size() - 1]


func _is_lead(event: Array, course: int, id: int, seconds: float) -> bool:
	return event.size() == 3 and event[0] == course and event[1] == id and is_equal_approx(event[2], seconds)


## True if any lead event so far matches. Two announcements can arrive in the same frame, so the
## check must not depend on which one is last.
func _any_lead(course: int, id: int, seconds: float) -> bool:
	for event in _net.lead_events:
		if _is_lead(event, course, id, seconds):
			return true
	return false


func _check(what: String, ok: bool) -> void:
	print("%s %s: %s" % ["PASS" if ok else "FAIL", _role, what])
	if not ok:
		_failures += 1
