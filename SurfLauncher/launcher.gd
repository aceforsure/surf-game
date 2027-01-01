extends Control
## Surf Game launcher. It checks the update address for a newer version, downloads it,
## checks the SHA-256 checksum, unpacks it into its own user folder, and starts the game.
## The update holds SurfGame.exe, a finished Windows program, so nothing else needs to be
## installed and Godot is not needed to play.

const CONFIG_PATH := "user://launcher.cfg"
const GAME_DIR := "user://game"
const GAME_EXE := "SurfGame.exe"
const DOWNLOAD_PATH := "user://download.zip"
const DEFAULT_MANIFEST := "https://raw.githubusercontent.com/aceforsure/surf-game/main/downloads/latest.json"

var manifest_url := DEFAULT_MANIFEST
var latest: Dictionary = {}      # the manifest from the last check; empty until one arrives
var busy := false

var _downloading := false
var _status: Label
var _installed_label: Label
var _latest_label: Label
var _progress: ProgressBar
var _check_button: Button
var _update_button: Button
var _play_button: Button
var _url_edit: LineEdit
var _manifest_request: HTTPRequest
var _zip_request: HTTPRequest


func _ready() -> void:
	_load_config()
	_build_ui()
	_manifest_request = HTTPRequest.new()
	add_child(_manifest_request)
	_manifest_request.request_completed.connect(_on_manifest_done)
	_zip_request = HTTPRequest.new()
	add_child(_zip_request)
	_zip_request.request_completed.connect(_on_zip_done)
	_refresh_labels()
	check_for_update()


func _process(_delta: float) -> void:
	if _downloading:
		var total := _zip_request.get_body_size()
		if total > 0:
			_progress.value = 100.0 * float(_zip_request.get_downloaded_bytes()) / float(total)


## Asks the update address for the newest version.
func check_for_update() -> void:
	if busy:
		return
	busy = true
	_set_status("Checking for updates...")
	var err := _manifest_request.request(manifest_url)
	if err != OK:
		_finish_busy("Could not start the check (error %d). Check the update address under Settings." % err)


## Downloads the newest version, checks it, and unpacks it over the installed game.
func download_update() -> void:
	if busy or latest.is_empty():
		return
	busy = true
	_downloading = true
	_progress.visible = true
	_progress.value = 0.0
	_zip_request.download_file = ProjectSettings.globalize_path(DOWNLOAD_PATH)
	var err := _zip_request.request(str(latest["url"]))
	if err != OK:
		_finish_busy("Could not start the download (error %d)." % err)
		return
	_set_status("Downloading version %s..." % str(latest["version"]))


## Starts the installed game program.
func play() -> void:
	if installed_version() == "":
		_set_status("Nothing is installed yet. Press Download first.")
		return
	if not _game_installed():
		_set_status("The installed game is missing its program. Press Download to reinstall it.")
		return
	var pid := OS.create_process(_game_program(), [])
	if pid <= 0:
		_set_status("Could not start the game.")
	else:
		_set_status("Game started. Have fun!")


func _game_program() -> String:
	return ProjectSettings.globalize_path(GAME_DIR + "/" + GAME_EXE)


func _game_installed() -> bool:
	return FileAccess.file_exists(GAME_DIR + "/" + GAME_EXE)


func installed_version() -> String:
	var path := GAME_DIR + "/version.txt"
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path).strip_edges()


## True when `newest` is a higher version than `installed`. Compares dot-separated numbers.
static func is_newer(newest: String, installed: String) -> bool:
	if installed == "":
		return newest != ""
	var a := newest.split(".")
	var b := installed.split(".")
	for i in maxi(a.size(), b.size()):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false


func save_settings() -> void:
	manifest_url = _url_edit.text.strip_edges()
	var cfg := ConfigFile.new()
	cfg.set_value("launcher", "manifest_url", manifest_url)
	cfg.save(CONFIG_PATH)
	_set_status("Settings saved.")
	check_for_update()


func _on_manifest_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		latest = {}
		_finish_busy("Could not reach the update address (result %d, HTTP %d)." % [result, code])
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary) or not parsed.has("version") or not parsed.has("url") or not parsed.has("sha256"):
		latest = {}
		_finish_busy("The update address does not hold a valid version file.")
		return
	latest = parsed
	if is_newer(str(latest["version"]), installed_version()):
		_finish_busy("Version %s is ready to download." % str(latest["version"]))
	else:
		_finish_busy("You have the newest version.")


func _on_zip_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_downloading = false
	_zip_request.download_file = ""
	var zip_path := ProjectSettings.globalize_path(DOWNLOAD_PATH)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_finish_busy("The download failed (result %d, HTTP %d). Try again." % [result, code])
		return

	# Refuse anything that doesn't match the checksum from the manifest.
	if FileAccess.get_sha256(zip_path) != str(latest["sha256"]).to_lower():
		DirAccess.remove_absolute(zip_path)
		_finish_busy("The download did not match the expected checksum, so nothing was installed. Try again.")
		return

	_set_status("Installing...")
	var err := _unpack(zip_path, ProjectSettings.globalize_path(GAME_DIR))
	DirAccess.remove_absolute(zip_path)
	if err != OK:
		_finish_busy("Could not unpack the game (error %d)." % err)
		return

	if not _game_installed():
		_finish_busy("The update did not contain the game program, so nothing was changed. Try again later.")
		return
	_finish_busy("Version %s installed. Press Play." % installed_version())


func _finish_busy(message: String) -> void:
	busy = false
	_downloading = false
	_progress.visible = false
	_set_status(message)
	_refresh_labels()


func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		manifest_url = str(cfg.get_value("launcher", "manifest_url", DEFAULT_MANIFEST))


func _refresh_labels() -> void:
	var installed := installed_version()
	_installed_label.text = "Installed: %s" % (installed if installed != "" else "nothing yet")
	if latest.is_empty():
		_latest_label.text = "Newest available: unknown"
	else:
		_latest_label.text = "Newest available: %s" % str(latest["version"])
	var update_ready := not latest.is_empty() and is_newer(str(latest["version"]), installed)
	_update_button.text = ("Download %s" % str(latest["version"])) if update_ready else "Download"
	_update_button.disabled = busy or not update_ready
	_check_button.disabled = busy
	_play_button.disabled = busy or installed == "" or not _game_installed()


func _set_status(text: String) -> void:
	_status.text = text


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Surf Game"
	title.add_theme_font_size_override("font_size", 34)
	box.add_child(title)

	_installed_label = Label.new()
	box.add_child(_installed_label)
	_latest_label = Label.new()
	box.add_child(_latest_label)

	_progress = ProgressBar.new()
	_progress.visible = false
	_progress.custom_minimum_size = Vector2(0, 18)
	box.add_child(_progress)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 56)
	box.add_child(_status)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_check_button = _button("Check", check_for_update)
	row.add_child(_check_button)
	_update_button = _button("Download", download_update)
	row.add_child(_update_button)
	_play_button = _button("Play", play)
	row.add_child(_play_button)

	box.add_child(HSeparator.new())
	var settings_title := Label.new()
	settings_title.text = "Settings"
	box.add_child(settings_title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_url_edit = _setting_row(grid, "Update address", manifest_url)
	box.add_child(_button("Save settings", save_settings))


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 40)
	b.pressed.connect(on_press)
	return b


func _setting_row(grid: GridContainer, label_text: String, value: String) -> LineEdit:
	var label := Label.new()
	label.text = label_text
	grid.add_child(label)
	var edit := LineEdit.new()
	edit.text = value
	edit.custom_minimum_size = Vector2(380, 0)
	grid.add_child(edit)
	return edit


## Unpacks the zip into dest, replacing what was there. Skips entries that try to leave the folder.
static func _unpack(zip_path: String, dest: String) -> int:
	var reader := ZIPReader.new()
	var err := reader.open(zip_path)
	if err != OK:
		return err
	_remove_dir(dest)
	DirAccess.make_dir_recursive_absolute(dest)
	for entry in reader.get_files():
		if entry.begins_with("/") or entry.contains(".."):
			continue
		var target := dest + "/" + entry
		if entry.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(target)
			continue
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			var open_err := FileAccess.get_open_error()
			reader.close()
			return open_err
		file.store_buffer(reader.read_file(entry))
		file.close()
	reader.close()
	return OK


static func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := path + "/" + entry
			if dir.current_is_dir():
				_remove_dir(full)
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)
