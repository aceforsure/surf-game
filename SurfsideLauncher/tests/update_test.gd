extends SceneTree
## Update test against a local update server. Build the update, serve it, then run this:
##   GODOT=/path/to/godot python3 Surfside/tools/make_update.py http://127.0.0.1:8765
##   (serve Surfside/dist on port 8765, e.g. python3 -m http.server 8765 --bind 127.0.0.1)
##   godot --headless --path . --script res://tests/update_test.gd
## It installs the newest version, checks the installed program is a Windows executable, and
## checks that a download with a wrong checksum is refused. Then it tries the quiet checks against a small
## server of its own on port 8766 (needs python3), whose version file it rewrites as it goes.

const GAME_BASE := "http://127.0.0.1:8765"
const GOOD := GAME_BASE + "/latest.json"
const BAD := GAME_BASE + "/bad.json"
const TIMEOUT_SEC := 180.0
const GAME := "user://game"
const NEWEST := "0.11.0"     # the version in Surfside/dist. The only line to change for a new release
const OWN_PORT := 8766
const OWN_BASE := "http://127.0.0.1:8766"
const LIVE := OWN_BASE + "/live.json"
const OTHER := OWN_BASE + "/other.json"

var _launcher
var _stage := 0
var _elapsed := 0.0
var _failures := 0
var _own_dir := OS.get_temp_dir() + "/surfside_launcher_test"
var _server := -1
var _newer := _one_higher(NEWEST)
var _quiet_done := 0         # how many quiet checks have come back
var _waiting := false        # a quiet check is on its way
var _shown := ""             # what the launcher showed when that check began
var _flickered := false


func _initialize() -> void:
	# Start from a clean install and point the launcher at the local server.
	OS.execute("rm", ["-rf", ProjectSettings.globalize_path(GAME), ProjectSettings.globalize_path("user://download.zip"),
		ProjectSettings.globalize_path("user://last_manifest.json")])
	DirAccess.make_dir_recursive_absolute(_own_dir)
	_server = OS.create_process("python3", ["-m", "http.server", str(OWN_PORT), "--bind", "127.0.0.1", "--directory", _own_dir])
	_point_at(GOOD)
	_open_launcher()


func _point_at(url: String) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("launcher", "manifest_url", url)
	cfg.save("user://launcher.cfg")


func _open_launcher() -> void:
	var packed := load("res://launcher.tscn") as PackedScene
	_launcher = packed.instantiate()
	_launcher.ready.connect(_listen)
	root.add_child(_launcher)


## Counts the quiet checks as they come back, after the launcher has read them.
func _listen() -> void:
	_launcher._quiet_request.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: _quiet_done += 1)


func _process(delta: float) -> bool:
	_elapsed += delta
	if _elapsed > TIMEOUT_SEC:
		_check("finished in time (stage %d)" % _stage, false)
		_finish()
		return true
	# The launcher's _ready starts the first check. Wait until it is ready and idle.
	if not _launcher.is_node_ready() or _launcher.busy:
		return false
	if _waiting:
		if _quiet_done == 0:
			_flickered = _flickered or _showing() != _shown
			return false
		_waiting = false
		_check("nothing flickers during the quiet check (stage %d)" % _stage, not _flickered)

	match _stage:
		0:
			if _launcher.latest.is_empty():
				return false
			_check("manifest read: newest is %s" % str(_launcher.latest["version"]), str(_launcher.latest["version"]) == NEWEST)
			_check("nothing installed before the update", _launcher.installed_version() == "")
			_check("the button offers to install", _launcher._play_button.caption == "INSTALL" and not _launcher._play_button.disabled)
			_check("the newest patch notes are shown", _launcher._news_kicker.text == "New in %s" % NEWEST)
			_launcher._on_big_button()
			_stage = 1
		1:
			_check("update installed as %s" % NEWEST, _launcher.installed_version() == NEWEST)
			_check("game program unpacked", FileAccess.file_exists(GAME + "/Surfside.exe"))
			_check("version file unpacked", FileAccess.file_exists(GAME + "/version.txt"))
			_check("download removed after install", not FileAccess.file_exists("user://download.zip"))
			_check("the button says PLAY once the game is installed", _launcher._play_button.caption == "PLAY" and not _launcher._play_button.disabled)
			_stage = 2
		2:
			var head := FileAccess.get_file_as_bytes(GAME + "/Surfside.exe").slice(0, 2)
			_check("installed program is a Windows executable (MZ header)", head == PackedByteArray([0x4D, 0x5A]))
			_check("is_newer: 0.2.0 over 0.1.0", _launcher.is_newer("0.2.0", "0.1.0"))
			_check("is_newer: 0.10.0 over 0.9.0", _launcher.is_newer("0.10.0", "0.9.0"))
			_check("is_newer: same version is not newer", not _launcher.is_newer("0.2.0", "0.2.0"))
			_check("is_newer: anything over nothing installed", _launcher.is_newer("0.2.0", ""))
			_launcher.manifest_url = BAD
			_launcher.check_for_update()
			_stage = 3
		3:
			_check("bad manifest read (version %s with a wrong checksum)" % NEWEST, str(_launcher.latest["version"]) == NEWEST)
			_launcher.download_update()
			_stage = 4
		4:
			var status: String = _launcher._status.text
			_check("wrong checksum is refused", status.contains("did not match"))
			_check("installed game unchanged after a refused download", _launcher.installed_version() == NEWEST)
			_check("refused download removed", not FileAccess.file_exists("user://download.zip"))
			_write("live.json", NEWEST)
			_launcher.manifest_url = LIVE
			_launcher.check_for_update()
			_stage = 5
		5:
			if _launcher.latest.is_empty():     # the small server may still be starting
				_launcher.check_for_update()
				return false
			_check("the button says PLAY with the newest version installed", _launcher._play_button.caption == "PLAY")
			_launcher._set_status(_launcher.GAME_STARTED)
			_write("live.json", NEWEST, "Same version, new words")
			_begin_quiet()
			_launcher.check_quietly()
			_stage = 6
		6:
			_check("new words in the version file are taken", _launcher._news_title.text == "Same version, new words")
			_check("a quiet check without an update keeps \"Game started\"", _launcher._status.text == _launcher.GAME_STARTED)
			_write("live.json", _newer)
			_begin_quiet()
			_launcher._checked_at -= _launcher.CHECK_EVERY_MS     # as if a minute went by
			_stage = 7
		7:
			_check("a quiet check finds %s and the button says UPDATE" % _newer, _launcher._play_button.caption == "UPDATE" and not _launcher._play_button.disabled)
			_check("the new version is named", _launcher._ready_label.text.contains(_newer))
			_write("live.json", NEWEST)
			_begin_quiet()
			_launcher.check_quietly()
			_stage = 8
		8:
			_check("a stale older file is ignored by a quiet check", _offers_newer())
			_launcher.check_for_update()
			_stage = 9
		9:
			_check("a stale older file is ignored by a normal check", _offers_newer())
			_launcher.free()
			_point_at(LIVE)
			_open_launcher()
			_stage = 10
		10:
			_check("a stale older file is ignored after a restart", _offers_newer())
			DirAccess.remove_absolute(_own_dir + "/live.json")
			_begin_quiet()
			_launcher._on_focus()
			_check("focus right after a check doesn't check again", not _quiet_running())
			_launcher._checked_at -= _launcher.FOCUS_GAP_MS
			_launcher.get_window().focus_entered.emit()
			_check("focus 20 seconds later does", _quiet_running())
			_stage = 11
		11:
			_check("a failed quiet check keeps the state", _offers_newer() and not _launcher._offline)
			_write("live.json", NEWEST)
			_write("other.json", NEWEST)
			_begin_quiet()
			_waiting = false
			_launcher.check_quietly()
			_check("a quiet check is on its way", _quiet_running())
			_launcher._on_big_button()
			_check("pressing the button then still starts the download", _launcher._downloading and not _quiet_running())
			_launcher.check_quietly()
			_check("no quiet check starts while downloading", not _quiet_running())
			_stage = 12
		12:
			# the "zip" here is only a small text file, so the download ends at the checksum
			_check("that download ran to its checksum", _launcher._status.text.contains("did not match"))
			_check("the stopped quiet check never came back", _quiet_done == 0)
			_launcher._url_edit.text = OTHER
			_launcher.save_settings()
			_stage = 13
		13:
			_check("another update address may hold an older version", str(_launcher.latest["version"]) == NEWEST and _launcher._play_button.caption == "PLAY")
			_finish()
			return true
	return false


## Writes a version file for the small server.
func _write(file_name: String, version: String, title: String = "Test") -> void:
	var file := FileAccess.open(_own_dir + "/" + file_name, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": version,
		"url": OWN_BASE + "/other.json",
		"sha256": "0".repeat(64),
		"news": [{"version": version, "title": title, "body": "", "points": []}],
	}))
	file.close()


## Remembers what is on show, so the next quiet check can be watched until it comes back.
func _begin_quiet() -> void:
	_quiet_done = 0
	_waiting = true
	_flickered = false
	_shown = _showing()


func _showing() -> String:
	return "%s|%s|%s|%s" % [_launcher._play_button.caption, _launcher._play_button.disabled, _launcher._ready_label.text, _launcher._status.text]


func _quiet_running() -> bool:
	return _launcher._quiet_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED


func _offers_newer() -> bool:
	return str(_launcher.latest.get("version", "")) == _newer and _launcher._play_button.caption == "UPDATE"


## The same version with its last number one higher.
static func _one_higher(version: String) -> String:
	var parts := version.split(".")
	parts[-1] = str(int(parts[-1]) + 1)
	return ".".join(parts)


## Stops the small server and leaves the launcher pointed at the usual local one.
func _finish() -> void:
	if _server > 0:
		OS.kill(_server)
	OS.execute("rm", ["-rf", _own_dir, ProjectSettings.globalize_path("user://last_manifest.json")])
	_point_at(GOOD)
	quit(_failures)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
