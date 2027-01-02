extends SceneTree
## Two-process network check. Start the host first, then the client:
##   godot --headless --path . --script res://tests/net_test.gd -- host
##   godot --headless --path . --script res://tests/net_test.gd -- client
## With a code they go through the lobby, the way players do, on the game's own port:
##   ... -- host lobby            hosts from the lobby and prints the code
##   ... -- client <code>         pastes the code and joins
## Joining that must fail (the host for it can be "idle", which hosts for 25 s and expects nobody):
##   ... -- idle
##   ... -- fail <code> <words the message must have> [the version to pretend to have]
## The script removes any saved best times first, so every run here is a first run on its course.
## Each process prints PASS / FAIL lines and exits with the number of failures.
##
## Expected lead changes on Lost Canopy (course 2):
##   client 80 s  -> first time, takes the lead
##   host   70 s  -> beats it, takes the lead
##   client 90 s  -> slower than its own 80 s, no lead change

const PORT := 7788
const TIMEOUT_SEC := 40.0
const JUNGLE := 2   # Lost Canopy: the client asks for it, and both must end up there

var _role := "host"
var _code := ""
var _words := ""
var _pretend := ""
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
	if args.size() > 1:
		_code = args[1]
	if args.size() > 2:
		_words = args[2]
	if args.size() > 3:
		_pretend = args[3]
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://best_times_leaps.json"))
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
		if _pretend != "":
			_net.version = _pretend
		var err := OK
		if _role == "idle" or _code != "":
			_start_from_lobby()
		elif _role == "host":
			err = _net.host(PORT, "Host")
		else:
			err = _net.join("127.0.0.1", PORT, "Client")
		_check("network start", err == OK and _net.online)
		return false
	if _wait > 0.0:
		_wait -= delta
		return false
	match _role:
		"host":
			return _host_step()
		"client":
			return _client_step()
		"fail":
			return _fail_step()
	if _elapsed > 25.0:
		_check("nobody got in", _net.names.size() == 1 and _net.remotes.is_empty())
		quit(_failures)
		return true
	return false


func _start_from_lobby() -> void:
	var lobby: SurfLobby = _main._lobby
	lobby._name_edit.text = _role.capitalize()
	if _role == "host" or _role == "idle":
		lobby._on_host()
		_net.opener.changed.connect(func() -> void:
			print("CODE %s  %s" % [lobby._invite_label.text, _net.opener.explain()])
			_check("the lobby and the screen show the same code", lobby._invite_label.text == lobby.invite_code() and _main._hud._code == lobby.invite_code()))
		return
	_net.join_progress.connect(func(text: String) -> void: print("%5.1f s  %s" % [_elapsed, text]))
	lobby._code_edit.text = _code
	lobby._on_join()


## Waits for the lobby to say why joining did not work.
func _fail_step() -> bool:
	if _net.online:
		return false
	var said: String = _main._lobby._status.text
	print("%5.1f s  %s" % [_elapsed, said])
	_check("the lobby says why", _main._lobby.visible and _words in said)
	quit(_failures)
	return true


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
				var hat: Array = (_net.remotes[1] as Node).find_children("hat_head", "", true, false)
				_check("the other surfer wears the jungle hat, and we can see it", hat.size() == 1 and (hat[0] as VisualInstance3D).get_layer_mask_value(1))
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
