extends Control
## Surfside launcher. It checks the update address for a newer version, downloads it,
## checks the SHA-256 checksum, unpacks it into its own user folder, and starts the game.
## The update holds Surfside.exe, a finished Windows program, so nothing else needs to be
## installed and Godot is not needed to play.

const CONFIG_PATH := "user://launcher.cfg"
const GAME_DIR := "user://game"
const GAME_EXE := "Surfside.exe"
const DOWNLOAD_PATH := "user://download.zip"
const DEFAULT_MANIFEST := "https://raw.githubusercontent.com/aceforsure/surf-game/main/downloads/latest.json"

# Look. The pictures are in res://art (drawn by art/make_art.py). Colours match the game.
const ART_BACKGROUND := "res://art/scene_bg.png"
const ART_SURFER := "res://art/surfer.png"
const ART_LOGO := "res://art/logo.png"
const ART_ICON := "res://art/icon.png"
const TEAL := Color(0.149, 0.780, 0.820)         # #26C7D1
const ORANGE := Color(0.980, 0.561, 0.141)       # #FA8F24
const CREAM := Color(1.0, 0.941, 0.824)
const INK := Color(0.102, 0.078, 0.176)          # dark text on the bright buttons
const EDGE := Color(0.102, 0.055, 0.173, 0.95)   # outline behind light text
const PANEL := Color(0.071, 0.051, 0.161, 0.74)  # translucent glass behind text
const SECONDARY := Color(0.110, 0.180, 0.290, 0.94)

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
	get_window().title = "Surfside Launcher"
	_build_ui()
	_set_window_icon()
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


## Builds the screen: the beach picture behind, the controls in a column on the left,
## and the surfer standing on the right.
func _build_ui() -> void:
	var background := _picture(ART_BACKGROUND, Vector2.ZERO)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var columns := HBoxContainer.new()
	margin.add_child(columns)

	# The controls take a fixed column on the left (about 45% of the 960 px window).
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(432, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	columns.add_child(box)

	box.add_child(_title_row())

	# Version labels, progress and status share one translucent panel, so they read over the picture.
	var status_panel := _panel()
	var status_col := VBoxContainer.new()
	status_col.add_theme_constant_override("separation", 4)
	status_panel.add_child(status_col)
	box.add_child(status_panel)

	var info := HBoxContainer.new()
	_installed_label = _label("")
	_installed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_installed_label)
	_latest_label = _label("")
	_latest_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_latest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(_latest_label)
	status_col.add_child(info)

	# The progress bar sits in a fixed slot, so the layout does not jump when it appears.
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(0, 14)
	status_col.add_child(slot)
	_progress = ProgressBar.new()
	_progress.visible = false
	_progress.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progress.add_theme_stylebox_override("background", _bar_box(Color(0.05, 0.04, 0.12, 0.85)))
	_progress.add_theme_stylebox_override("fill", _bar_box(TEAL))
	_progress.add_theme_font_size_override("font_size", 12)
	_progress.add_theme_color_override("font_color", Color.WHITE)
	slot.add_child(_progress)

	_status = _label("")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(0, 40)
	_status.add_theme_color_override("font_color", Color.WHITE)
	status_col.add_child(_status)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_check_button = _button("Check", check_for_update, SECONDARY, CREAM, TEAL)
	row.add_child(_check_button)
	_update_button = _button("Download", download_update, TEAL)
	row.add_child(_update_button)
	_play_button = _button("Play", play, ORANGE)
	row.add_child(_play_button)

	box.add_child(_settings_panel())

	# The surfer takes whatever width is left on the right and stays in proportion.
	var surfer := _picture(ART_SURFER, Vector2.ZERO)
	surfer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surfer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(surfer)


## The logo, centred above the panels.
func _title_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_picture(ART_LOGO, Vector2(400, 120)))
	return row


func _settings_panel() -> PanelContainer:
	var panel := _panel()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)

	# Row 1: heading and the save button. Row 2: the update address.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	col.add_child(head)
	var heading := _label("Settings")
	heading.add_theme_color_override("font_color", ORANGE)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	var save := _button("Save settings", save_settings, SECONDARY, CREAM, TEAL)
	save.size_flags_horizontal = Control.SIZE_SHRINK_END
	save.custom_minimum_size = Vector2(150, 32)
	save.add_theme_font_size_override("font_size", 14)
	head.add_child(save)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var address := _label("Update address")
	address.add_theme_font_size_override("font_size", 14)
	row.add_child(address)
	_url_edit = LineEdit.new()
	_url_edit.text = manifest_url
	_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_url_edit.add_theme_font_size_override("font_size", 13)
	_url_edit.add_theme_color_override("font_color", CREAM)
	_url_edit.add_theme_color_override("caret_color", TEAL)
	_url_edit.add_theme_stylebox_override("normal", _box(Color(0.04, 0.03, 0.10, 0.9), Color(0.149, 0.78, 0.82, 0.45), 8))
	_url_edit.add_theme_stylebox_override("focus", _box(Color(0.04, 0.03, 0.10, 0.95), TEAL, 8))
	row.add_child(_url_edit)
	return panel


## A picture from res://art, kept in its proportions. The mouse passes through it.
## Mipmaps (set in the .import files) keep the big art crisp when it is drawn small.
func _picture(path: String, min_size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = load(path) as Texture2D
	rect.custom_minimum_size = min_size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", CREAM)
	label.add_theme_color_override("font_outline_color", EDGE)
	label.add_theme_constant_override("outline_size", 4)
	return label


## A rounded button in one accent colour, with hover, pressed, disabled and focus looks.
func _button(text: String, on_press: Callable, accent: Color, ink: Color = INK, border: Color = Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(100, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _button_box(accent, border))
	b.add_theme_stylebox_override("hover", _button_box(accent.lightened(0.12), border))
	b.add_theme_stylebox_override("pressed", _button_box(accent.darkened(0.16), border))
	b.add_theme_stylebox_override("disabled", _button_box(Color(0.20, 0.24, 0.32, 0.9)))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.55), 12))
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.add_theme_color_override("font_pressed_color", ink)
	b.add_theme_color_override("font_disabled_color", Color(0.62, 0.67, 0.75, 0.8))
	b.pressed.connect(on_press)
	return b


## A translucent rounded panel that keeps text readable over the picture.
func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(PANEL, Color(0, 0, 0, 0), 12)
	sb.set_content_margin_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


func _button_box(bg: Color, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := _box(bg, border, 12)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	return sb


func _bar_box(bg: Color) -> StyleBoxFlat:
	return _box(bg, Color(0, 0, 0, 0), 8)


func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border.a > 0.0:
		sb.set_border_width_all(2)
		sb.border_color = border
	return sb


## Sets the window icon from res://art/icon.png. Headless runs have no window to set it on.
func _set_window_icon() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var icon := load(ART_ICON) as Texture2D
	if icon != null:
		DisplayServer.set_icon(icon.get_image())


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
