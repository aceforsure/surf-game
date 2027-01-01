extends SceneTree
## Checks the port opener against a pretend router (tests/fake_router.py, needs python3 and a network that
## carries multicast). Nothing on a real router is touched as long as the pretend one answers first, so run
## it on a computer without a UPnP router.
## godot --headless --path . --script res://tests/port_test.gd   (exits with the number of failures)

const PORT := 7777
const WAN := "81.2.69.142"

var _failures := 0
var _router_pid := -1
var _log := OS.get_cache_dir().path_join("surfside_router.log")
var _home := InviteCode.home_address()
var _opener: PortOpener


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	# a normal router
	await _start([])
	_check("the first look finds the router and its address", _opener.state == PortOpener.State.READY and _opener.public_ip == WAN and _opener.home_ip == _home)
	_check("the first look changes nothing", not "Mapping" in _requests())
	var early := _opener.invite_code(PORT)
	await _open()
	_check("hosting opens the port", _opener.state == PortOpener.State.OPEN and "AddPortMapping 7777 UDP %s 7777 Surfside 86400" % _home in _requests())
	_check("the code is the same as before hosting", _opener.invite_code(PORT) == early)
	_check("the code holds both addresses", InviteCode.decode(early) == {"ip": WAN, "port": PORT, "home": _home} if early.length() == 19 else InviteCode.decode(early)["ip"] == WAN)
	_check("the host is told friends anywhere can join", "anywhere" in _opener.explain() and "anywhere" in _opener.explain_short())
	_opener.close()
	await _until(func() -> bool: return _opener.state == PortOpener.State.READY)
	_check("stopping closes it again", _maps() == "{}")
	await _open()
	var began := Time.get_ticks_msec()
	_check("quitting while hosting closes the port", _opener.finish() and _maps() == "{}")
	_check("and is quick", Time.get_ticks_msec() - began < 500)
	_stop()

	# ports in use, and entries that point to us
	await _start(["--take", "7777=10.9.9.9:7777:Box", "--take", "7778=10.9.9.9:3074:Box"])
	await _open()
	_check("a port used by another device is skipped", _opener.state == PortOpener.State.OPEN and _opener.outside_port == 7779)
	_check("the code has the other port", int(InviteCode.decode(_opener.invite_code(PORT))["port"]) == 7779)
	_opener.finish()
	_check("the other device keeps its ports", _maps().count("Box") == 2 and not "Surfside" in _maps())
	_stop()
	await _start(["--take", "7777=10.9.9.9:7777:Box", "--no-query"])
	await _open()
	_check("the same on a router that only says 'conflict'", _opener.outside_port == 7778)
	_stop()
	await _start(["--take", "7777=%s:7777:Surfside" % _home])
	await _open()
	_check("an entry left by a crash is used again", _opener.outside_port == 7777)
	_opener.finish()
	_check("and removed afterwards", _maps() == "{}")
	_stop()
	await _start(["--take", "7777=%s:7777:by hand" % _home])
	await _open()
	_check("a port the player opened by hand is used", _opener.state == PortOpener.State.OPEN and not "AddPort" in _requests())
	_opener.finish()
	_check("and left alone", not "DeletePort" in _requests())
	_stop()

	# routers that won't or can't
	await _start(["--permanent-only"])
	await _open()
	_check("a router that refuses an end time still works", _opener.state == PortOpener.State.OPEN)
	_stop()
	await _start(["--refuse"])
	await _open()
	_check("a refusal is told", _opener.state == PortOpener.State.REFUSED and "didn't open the door" in _opener.explain())
	_stop()
	for useless in ["100.70.1.2", "192.168.1.5", "0.0.0.0"]:
		await _start(["--wan", useless])
		await _open()
		_check("%s as internet address counts as unreachable" % useless, _opener.state == PortOpener.State.SHARED and "can't be reached" in _opener.explain() and _opener.public_ip == "")
		_check("nothing is opened then", not "AddPort" in _requests())
		_stop()

	# a router that hardly answers
	await _start(["--slow", "4"], false)
	_opener.open(PORT)
	await create_timer(1.5).timeout
	began = Time.get_ticks_msec()
	_opener.finish()
	_check("quitting does not wait for a slow router (%d ms)" % (Time.get_ticks_msec() - began), Time.get_ticks_msec() - began < 1200)
	_stop()

	# no router at all
	_opener = PortOpener.new()
	began = Time.get_ticks_msec()
	root.add_child(_opener)
	_check("starting does not wait", Time.get_ticks_msec() - began < 50)
	_check("there is a code for the home network meanwhile", InviteCode.decode(_opener.invite_code(PORT)).get("ip", "") == _home)
	began = Time.get_ticks_msec()
	_opener.finish()
	_check("quitting during the look does not wait (%d ms)" % (Time.get_ticks_msec() - began), Time.get_ticks_msec() - began < 200)
	_stop()
	_opener = PortOpener.new()
	root.add_child(_opener)
	_opener.open(PORT)
	began = Time.get_ticks_msec()
	await _until(func() -> bool: return _opener.state == PortOpener.State.NO_ROUTER, 20.0)
	_check("without a router the host is told after %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0), "only people on your network" in _opener.explain())
	_opener.queue_free()
	await process_frame
	print("%d failures" % _failures)
	quit(_failures)


func _start(extra: Array, wait := true) -> void:
	var args := [ProjectSettings.globalize_path("res://tests/fake_router.py"), _home, "--wan", WAN, "--log", _log]
	_router_pid = OS.create_process("python3", args + extra)
	await create_timer(0.7).timeout
	_opener = PortOpener.new()
	root.add_child(_opener)
	if wait:
		await _until(func() -> bool: return _opener.state != PortOpener.State.LOOKING)


func _open() -> void:
	_opener.open(PORT)
	await _until(func() -> bool: return _opener.state != PortOpener.State.OPENING)


func _stop() -> void:
	_opener.free()
	if _router_pid > 0:
		OS.kill(_router_pid)
	_router_pid = -1


func _until(done: Callable, seconds := 12.0) -> void:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < limit:
		await process_frame


func _requests() -> String:
	return FileAccess.get_file_as_string(_log)


## The router's list as it is now.
func _maps() -> String:
	var lines := _requests().split("maps now ")
	return lines[-1].get_slice("\n", 0) if lines.size() > 1 else ""


func _check(label: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures += 1
