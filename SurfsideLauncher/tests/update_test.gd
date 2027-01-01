extends SceneTree
## Update test against a local update server. Build the update, serve it, then run this:
##   GODOT=/path/to/godot python3 Surfside/tools/make_update.py http://127.0.0.1:8765
##   (serve Surfside/dist on port 8765, e.g. python3 -m http.server 8765 --bind 127.0.0.1)
##   godot --headless --path . --script res://tests/update_test.gd
## It installs the newest version, checks the installed program is a Windows executable, and
## checks that a download with a wrong checksum is refused.

const GAME_BASE := "http://127.0.0.1:8765"
const GOOD := GAME_BASE + "/latest.json"
const BAD := GAME_BASE + "/bad.json"
const TIMEOUT_SEC := 180.0
const GAME := "user://game"
const NEWEST := "0.9.0"

var _launcher
var _stage := 0
var _elapsed := 0.0
var _failures := 0


func _initialize() -> void:
	# Start from a clean install and point the launcher at the local server.
	OS.execute("rm", ["-rf", ProjectSettings.globalize_path(GAME), ProjectSettings.globalize_path("user://download.zip")])
	var cfg := ConfigFile.new()
	cfg.set_value("launcher", "manifest_url", GOOD)
	cfg.save("user://launcher.cfg")
	var packed := load("res://launcher.tscn") as PackedScene
	_launcher = packed.instantiate()
	root.add_child(_launcher)


func _process(delta: float) -> bool:
	_elapsed += delta
	if _elapsed > TIMEOUT_SEC:
		_check("finished in time (stage %d)" % _stage, false)
		quit(_failures)
		return true
	# The launcher's _ready starts the first check. Wait until it is ready and idle.
	if not _launcher.is_node_ready() or _launcher.busy:
		return false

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
			quit(_failures)
			return true
	return false


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
