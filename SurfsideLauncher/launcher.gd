extends Control
## Surfside launcher. It checks the update address for a newer version, downloads it, checks the SHA-256
## checksum, unpacks it into its own user folder, and starts the game. One button does whatever comes
## next: install, update or play. The pictures are rendered from the game (tools/render_art.gd there).
## The update holds Surfside.exe, a finished Windows program, so nothing else needs to be
## installed and Godot is not needed to play.

const CONFIG_PATH := "user://launcher.cfg"
const LAUNCHER_VERSION := "1.0.4"
const GAME_DIR := "user://game"
const GAME_EXE := "Surfside.exe"
const DOWNLOAD_PATH := "user://download.zip"
const DEFAULT_MANIFEST := "https://raw.githubusercontent.com/aceforsure/surf-game/main/downloads/latest.json"

const CACHE_PATH := "user://last_manifest.json"     # the last version file, so the news shows offline too
const FRESH: PackedStringArray = ["Cache-Control: no-cache", "Pragma: no-cache"]     # ask caches on the way for a new copy
const CHECK_EVERY_MS := 60000     # how often to look again while the launcher is open
const FOCUS_GAP_MS := 20000       # coming back to the window looks again, but not more often than this
const GAME_STARTED := "Game started. Have fun!"

const ART_ICON := "res://art/icon.png"
const ORANGE := Color(1.0, 0.62, 0.22)
const WHITE := Color(1.0, 1.0, 1.0)
const SOFT := Color(0.84, 0.90, 0.96)
const MUTED := Color(0.66, 0.75, 0.85)
const NIGHT := Color(0.012, 0.050, 0.105)
const TABS := ["Home", "Maps", "Patch notes", "Controls"]
const MARGIN := 56.0
const BAR := 76.0

const PARADISE := "Ramps, breaking waves, giant surfboards and bamboo rafts wind through a sandstone canyon, from a deck on top of the island to the party on its beach. Hold D on orange, A on teal. Let go and you're in the sand."
const CANOPY := "From a village in the treetops, over giant leaves and stone snakes, through a hollow tree and round a lost temple, into the mouth of a stone god. Two mega dives, bouncing mushrooms, and gaps you have to squeeze through."
## The pictures on the map page: [picture, map, what it says about it]
const MAP_VIEWS := [
	["v_wave", "Surfer's Paradise", PARADISE],
	["v_sunset", "Sunset Paradise", "The same canyon in the last light of the day, with lanterns, torches and a sea on fire. It keeps its own best times."],
	["v_jungle", "Lost Canopy", CANOPY],
	["v_temple", "Lost Canopy", CANOPY],
]

const CONTROL_GROUPS := [
	["Surf", [["D", "Hold on an orange ramp"], ["A", "Hold on a teal ramp"], ["Mouse", "Look along the ramp, into the turn"], ["W", "Run off the start deck"], ["Space", "Jump"]]],
	["Your run", [["R", "Back to the start"], ["Q", "First or third person"], ["Tab", "Best times"]]],
	["Game", [["L", "Lobby: host or join friends"], ["G", "Graphics: High, Medium, Low"], ["M", "Music on or off"], ["- =", "Mouse sensitivity"], ["Esc", "All controls"]]],
]

## Shown until the first version file arrives.
const BUILT_IN_NEWS := [{"version": "", "title": "One ramp at a time", "body": "A new course with real gaps, a winding canyon and sand to fall into.", "points": []}]

var manifest_url := DEFAULT_MANIFEST
var latest: Dictionary = {}      # the manifest from the last check; empty until one arrives
var busy := false

var _newest: Dictionary = {}     # the newest manifest this address ever gave, also from earlier runs
var _seen_from := ""             # the address _newest came from
var _checked_at := 0             # when the last check started, in milliseconds
var _downloading := false
var _tab := 0
var _offline := false
var _news: Array = BUILT_IN_NEWS
var _display: FontVariation
var _strong: FontVariation
var _body: FontVariation
var _back: Array[TextureRect] = []      # two layers that fade into each other
var _front := 0
var _shade: TextureRect
var _dim: ColorRect
var _pages: Array[Control] = []
var _tab_buttons: Array[Button] = []
var _underline: TextureRect
var _ready_label: Label
var _status: Label
var _play_button: SurfboardButton
var _skip_button: Button
var _thumbs: Array[Button] = []
var _map_view := 0
var _map_title: Label
var _map_text: Label
var _news_kicker: Label
var _news_title: Label
var _news_body: Label
var _notes_list: VBoxContainer
var _settings: Control
var _url_edit: LineEdit
var _dragging := false
var _manifest_request: HTTPRequest
var _quiet_request: HTTPRequest
var _zip_request: HTTPRequest


func _ready() -> void:
	_load_config()
	get_window().title = "Surfside"
	_fit_window()
	_make_fonts()
	_build_ui()
	_set_window_icon()
	_manifest_request = HTTPRequest.new()
	add_child(_manifest_request)
	_manifest_request.request_completed.connect(_on_manifest_done)
	_quiet_request = HTTPRequest.new()
	add_child(_quiet_request)
	_quiet_request.request_completed.connect(_on_quiet_done)
	_zip_request = HTTPRequest.new()
	add_child(_zip_request)
	_zip_request.request_completed.connect(_on_zip_done)
	_load_cached_news()
	_show_news()
	_refresh_labels()
	check_for_update()
	get_window().focus_entered.connect(_on_focus)


func _process(delta: float) -> void:
	if Time.get_ticks_msec() - _checked_at >= CHECK_EVERY_MS:
		check_quietly()
	if _downloading:
		var total := _zip_request.get_body_size()
		if total > 0:
			var part := float(_zip_request.get_downloaded_bytes()) / float(total)
			_play_button.fill = part
			_play_button.caption = "%d%%" % int(part * 100.0)
			_status.text = "%d of %d MB" % [_zip_request.get_downloaded_bytes() / 1048576, total / 1048576]
	# the picture drifts a little against the mouse, which gives it depth
	var off := (get_local_mouse_position() / size - Vector2(0.5, 0.5)).clampf(-0.5, 0.5) * -14.0
	for layer in _back:
		layer.position = layer.position.lerp(Vector2(-16.0, -10.0) + off, 1.0 - exp(-5.0 * delta))


## Asks the update address for the newest version.
func check_for_update() -> void:
	if busy:
		return
	_quiet_request.cancel_request()
	busy = true
	_offline = false
	_refresh_labels()
	_checked_at = Time.get_ticks_msec()
	_forget_old_address()
	var err := _manifest_request.request(manifest_url, FRESH)
	if err != OK:
		_offline = true
		_finish_busy("The update address doesn't work. Check it under Settings.")


## Looks for a newer version without showing it. The button and the texts only change when there is news.
func check_quietly() -> void:
	if busy:
		return
	_checked_at = Time.get_ticks_msec()
	_forget_old_address()
	_quiet_request.cancel_request()
	_quiet_request.request(manifest_url, FRESH)


func _on_focus() -> void:
	if Time.get_ticks_msec() - _checked_at >= FOCUS_GAP_MS:
		check_quietly()


## Downloads the newest version, checks it, and unpacks it over the installed game.
func download_update() -> void:
	if busy or latest.is_empty():
		return
	_quiet_request.cancel_request()
	busy = true
	_downloading = true
	_refresh_labels()
	_play_button.fill = 0.0
	_zip_request.download_file = ProjectSettings.globalize_path(DOWNLOAD_PATH)
	var err := _zip_request.request(str(latest["url"]))
	if err != OK:
		_finish_busy("Could not start the download (error %d)." % err)
		return


## Starts the installed game program.
func play() -> void:
	if installed_version() == "":
		_set_status("Nothing is installed yet. Press Install first.")
		return
	if not _game_installed():
		_set_status("The installed game is missing its program. Press Install to get it back.")
		return
	var pid := OS.create_process(_game_program(), [])
	if pid <= 0:
		_set_status("Could not start the game.")
	else:
		_set_status(GAME_STARTED)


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


func _on_manifest_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		latest = {}
		_offline = true
		_finish_busy("")
		return
	if not _take_manifest(body.get_string_from_utf8()):
		latest = {}
		_finish_busy("The update address does not hold a valid version file.")
		return
	_finish_busy("")


## A quiet check that fails changes nothing. What was known still holds.
func _on_quiet_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if busy or result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var before := latest
	var was_ready := _update_ready()
	if not _take_manifest(body.get_string_from_utf8()):
		return
	if latest == before and not _offline:
		return
	_offline = false
	var appeared: bool = _update_ready() and (not was_ready or latest["version"] != before["version"])
	var started := _status.text == GAME_STARTED
	_refresh_labels()
	if started and not appeared:
		_set_status(GAME_STARTED)


## Reads a version file into latest. False if it isn't a valid one. Caches can hand out an old copy for a
## few minutes after a release, so a file older than the newest one seen is left out.
func _take_manifest(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if not _is_manifest(parsed):
		return false
	if not _newest.is_empty() and is_newer(str(_newest["version"]), str(parsed["version"])):
		latest = _newest
		return true
	latest = parsed
	if latest != _newest:
		_newest = latest
		_store_news(text)
	return true


func _is_manifest(parsed: Variant) -> bool:
	return parsed is Dictionary and parsed.has("version") and parsed.has("url") and parsed.has("sha256")


## Another update address may well hold an older version, so what the last one gave no longer counts.
func _forget_old_address() -> void:
	if manifest_url == _seen_from:
		return
	_seen_from = manifest_url
	_newest = {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE_PATH))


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
	_finish_busy("")


func _finish_busy(message: String) -> void:
	busy = false
	_downloading = false
	_refresh_labels()
	if message != "":
		_set_status(message)


func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		manifest_url = str(cfg.get_value("launcher", "manifest_url", DEFAULT_MANIFEST))


## Saves the update address and checks it straight away. Empty goes back to the usual one.
func save_settings() -> void:
	manifest_url = _url_edit.text.strip_edges()
	if manifest_url == "":
		manifest_url = DEFAULT_MANIFEST
		_url_edit.text = manifest_url
	var cfg := ConfigFile.new()
	cfg.set_value("launcher", "manifest_url", manifest_url)
	cfg.save(CONFIG_PATH)
	_settings.visible = false
	check_for_update()


## Downloads the newest version again over the installed one.
func repair() -> void:
	_settings.visible = false
	if latest.is_empty():
		check_for_update()
	else:
		download_update()


# ---- what the big button does now ------------------------------------------------------------------

func _update_ready() -> bool:
	return not latest.is_empty() and (is_newer(str(latest["version"]), installed_version()) or not _game_installed())


func _can_play() -> bool:
	return installed_version() != "" and _game_installed()


## Where to get a newer launcher, if the version file names one. Only links to GitHub are followed.
func _new_launcher_url() -> String:
	var info: Variant = latest.get("launcher")
	if not info is Dictionary or not is_newer(str(info.get("version", "")), LAUNCHER_VERSION):
		return ""
	var url := str(info.get("url", ""))
	return url if url.begins_with("https://github.com/") else ""


func _on_side_button() -> void:
	if _can_play() and _update_ready():
		play()
	elif _new_launcher_url() != "":
		OS.shell_open(_new_launcher_url())


func _on_big_button() -> void:
	if _update_ready():
		download_update()
	elif _can_play():
		play()
	else:
		check_for_update()


func _refresh_labels() -> void:
	var playable := _can_play()
	_play_button.fill = 1.0
	_play_button.disabled = busy or (not playable and not _update_ready() and not _offline)
	_skip_button.visible = not busy and ((playable and _update_ready()) or _new_launcher_url() != "")
	_skip_button.text = "Play %s without updating" % installed_version() if playable and _update_ready() else "Get the new launcher"
	if _downloading:
		_ready_label.text = "Getting version %s" % str(latest["version"])
		_status.text = "Starting the download..."
		_play_button.caption = "0%"
	elif busy:
		_ready_label.text = "Looking for updates"
		_status.text = "One moment..."
		_play_button.caption = "PLAY"
		_play_button.fill = 0.0
	elif _update_ready():
		_ready_label.text = "Version %s is here" % str(latest["version"]) if playable else "Ready to install"
		_status.text = "You have %s." % installed_version() if playable else "Version %s, the newest one." % str(latest["version"])
		_play_button.caption = "UPDATE" if playable else "INSTALL"
	elif playable:
		_ready_label.text = "Ready to play"
		_status.text = "Version %s, the newest one." % installed_version() if not _offline else "Version %s. No connection, so no update check." % installed_version()
		_play_button.caption = "PLAY"
	else:
		_ready_label.text = "No connection"
		_status.text = "Surfside needs the internet to install."
		_play_button.caption = "TRY AGAIN"


func _set_status(text: String) -> void:
	_status.text = text


# ---- news and patch notes ------------------------------------------------------------------------------

func _load_cached_news() -> void:
	_seen_from = manifest_url
	if FileAccess.file_exists(CACHE_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CACHE_PATH))
		_take_news(parsed)
		if _is_manifest(parsed):
			_newest = parsed


func _store_news(text: String) -> void:
	_take_news(JSON.parse_string(text))
	_show_news()
	var file := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(text)


func _take_news(parsed: Variant) -> void:
	if parsed is Dictionary and parsed.get("news") is Array and not (parsed["news"] as Array).is_empty():
		_news = parsed["news"]


func _show_news() -> void:
	var top: Dictionary = _news[0]
	var version := str(top.get("version", ""))
	_news_kicker.text = "New in %s" % version if version != "" else "New"
	_news_title.text = str(top.get("title", ""))
	_news_body.text = str(top.get("body", ""))
	for c in _notes_list.get_children():
		c.queue_free()
	for entry in _news:
		if not entry is Dictionary:
			continue
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		_notes_list.add_child(col)
		col.add_child(_label("Version %s" % str(entry.get("version", "")), _strong, 15, ORANGE))
		col.add_child(_label(str(entry.get("title", "")), _strong, 24, WHITE))
		if str(entry.get("body", "")) != "":
			col.add_child(_wrapped(str(entry["body"]), 16, SOFT, 660.0))
		var points: Variant = entry.get("points", [])
		if points is Array:
			for p in points:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 12)
				var dot := _label("~", _strong, 16, ORANGE)
				dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				row.add_child(dot)
				row.add_child(_wrapped(str(p), 16, SOFT, 636.0))
				col.add_child(row)


# ---- window ---------------------------------------------------------------------------------------------

## Sizes the window to the screen it opens on, so it isn't tiny on a 4K display.
func _fit_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	var screen := DisplayServer.screen_get_usable_rect(win.current_screen)
	var k := clampf(minf(screen.size.x * 0.66 / 1280.0, screen.size.y * 0.72 / 720.0), 0.75, 2.5)
	win.size = Vector2i(Vector2(1280.0, 720.0) * k)
	win.position = screen.position + (screen.size - win.size) / 2


func _on_bar_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b and b.button_index == MOUSE_BUTTON_LEFT and b.pressed:
		get_window().start_drag()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _settings.visible:
		_settings.visible = false


# ---- look --------------------------------------------------------------------------------------------------

func _make_fonts() -> void:
	_display = _font("res://fonts/Montserrat.ttf", 900)
	_strong = _font("res://fonts/Montserrat.ttf", 700)
	_body = _font("res://fonts/DMSans.ttf", 450)


func _font(path: String, weight: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(path) as Font
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f


func _build_ui() -> void:
	clip_contents = true
	for k in 2:
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.size = Vector2(1312.0, 740.0)
		pic.position = Vector2(-16.0, -10.0)
		pic.modulate.a = 1.0 if k == 0 else 0.0
		add_child(pic)
		_back.append(pic)
	_back[0].texture = _art("hero")

	# night falls from the left and the bottom, so text reads over any picture
	_shade = TextureRect.new()
	_shade.texture = _slope([0.0, 0.34, 0.66], [0.90, 0.62, 0.0], Vector2(1.0, 0.0))
	_cover(_shade)
	var floor_shade := TextureRect.new()
	floor_shade.texture = _slope([0.0, 0.5], [0.0, 0.0], Vector2(0.0, 1.0), [0.55, 1.0], [0.0, 0.62])
	_cover(floor_shade)
	var top_shade := TextureRect.new()
	top_shade.texture = _slope([0.0, 0.22], [0.66, 0.0], Vector2(0.0, 1.0))
	_cover(top_shade)
	_dim = ColorRect.new()
	_dim.color = Color(NIGHT, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	var bar := Control.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = BAR
	bar.size = Vector2(1280.0, BAR)
	bar.gui_input.connect(_on_bar_input)
	add_child(bar)
	_build_bar(bar)

	_pages = [_home_page(), _maps_page(), _notes_page(), _controls_page()]
	for page in _pages:
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(page)
	_build_play_block()
	_build_settings()
	move_child(bar, -1)

	var frame := ReferenceRect.new()
	frame.editor_only = false
	frame.border_color = Color(1.0, 1.0, 1.0, 0.16)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	show_tab(0, true)


func _cover(rect: TextureRect) -> void:
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)


## A soft see-through gradient of the night colour. at and alpha give the stops.
func _slope(at: Array, alpha: Array, along: Vector2, at2: Array = [], alpha2: Array = []) -> GradientTexture2D:
	var g := Gradient.new()
	var offsets := PackedFloat32Array(at if at2.is_empty() else at2)
	var cols := PackedColorArray()
	for a in (alpha if at2.is_empty() else alpha2):
		cols.append(Color(NIGHT, a))
	g.offsets = offsets
	g.colors = cols
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = along
	t.width = 256
	t.height = 256
	return t


func _art(art_name: String) -> Texture2D:
	return load("res://art/%s.jpg" % art_name) as Texture2D


func _show_picture(art_name: String) -> void:
	var tex := _art(art_name)
	if _back[_front].texture == tex:
		return
	_front = 1 - _front
	_back[_front].texture = tex
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	move_child(_back[_front], 1)
	_back[_front].modulate.a = 0.0
	tw.tween_property(_back[_front], "modulate:a", 1.0, 0.35)


## Turns to a tab: 0 Home, 1 Maps, 2 Patch notes, 3 Controls.
func show_tab(index: int, instant: bool = false) -> void:
	_tab = index
	for i in _pages.size():
		_pages[i].visible = i == index
		_tab_buttons[i].add_theme_color_override("font_color", WHITE if i == index else MUTED)
	_show_picture(MAP_VIEWS[_map_view][0] if index == 1 else "hero")
	var page := _pages[index]
	page.modulate.a = 0.0 if not instant else 1.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(page, "modulate:a", 1.0, 0.3)
	tw.tween_property(_dim, "color:a", 0.66 if index >= 2 else 0.0, 0.3)
	# the underline slides over once the buttons have their sizes
	await get_tree().process_frame
	var b := _tab_buttons[index]
	var to := Vector2(b.global_position.x, BAR - 14.0)
	if instant:
		_underline.position = to
		_underline.size.x = b.size.x
	else:
		var slide := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		slide.tween_property(_underline, "position", to, 0.28)
		slide.tween_property(_underline, "size:x", b.size.x, 0.28)


func _build_bar(bar: Control) -> void:
	var icon := TextureRect.new()
	icon.texture = load(ART_ICON) as Texture2D
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.position = Vector2(MARGIN, 20.0)
	icon.size = Vector2(36.0, 36.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(icon)
	var row := HBoxContainer.new()
	row.position = Vector2(MARGIN + 66.0, 26.0)
	row.add_theme_constant_override("separation", 38)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)
	for i in TABS.size():
		var b := _text_button(TABS[i], 17, show_tab.bind(i))
		b.add_theme_color_override("font_hover_color", WHITE)
		row.add_child(b)
		_tab_buttons.append(b)
	_underline = TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.76, 0.24), Color(1.0, 0.20, 0.42)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	_underline.texture = tex
	_underline.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_underline.size = Vector2(50.0, 3.0)
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_underline)
	var x := 1280.0 - MARGIN + 10.0
	for kind in ["close", "small", "gear"]:
		x -= 44.0
		var b := IconButton.new()
		b.kind = kind
		b.tooltip_text = {"close": "Close", "small": "Minimise", "gear": "Settings"}[kind]
		b.position = Vector2(x, 18.0)
		b.size = Vector2(40.0, 40.0)
		b.pressed.connect({"close": get_tree().quit, "small": _minimise, "gear": _toggle_settings}[kind])
		bar.add_child(b)


func _minimise() -> void:
	get_window().mode = Window.MODE_MINIMIZED


func _toggle_settings() -> void:
	_settings.visible = not _settings.visible


func _home_page() -> Control:
	var page := Control.new()
	var mark := TextureRect.new()
	mark.texture = load("res://art/wordmark.png") as Texture2D
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mark.position = Vector2(MARGIN - 20.0, 118.0)
	mark.size = Vector2(560.0, 132.0)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(mark)
	var col := VBoxContainer.new()
	col.position = Vector2(MARGIN, 284.0)
	col.add_theme_constant_override("separation", 8)
	page.add_child(col)
	_news_kicker = _label("", _strong, 15, ORANGE)
	col.add_child(_news_kicker)
	_news_title = _label("", _strong, 30, WHITE)
	col.add_child(_news_title)
	_news_body = _wrapped("", 17, SOFT, 440.0)
	col.add_child(_news_body)
	var more := _text_button("Read the patch notes", 16, show_tab.bind(2))
	more.add_theme_color_override("font_color", ORANGE)
	more.add_theme_color_override("font_hover_color", WHITE)
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(more)
	return page


func _maps_page() -> Control:
	var page := Control.new()
	var col := VBoxContainer.new()
	col.position = Vector2(MARGIN, 196.0)
	col.add_theme_constant_override("separation", 14)
	page.add_child(col)
	_map_title = _label("", _display, 62, WHITE)
	_map_title.add_theme_constant_override("line_spacing", -14)
	col.add_child(_map_title)
	_map_text = _wrapped("", 17, SOFT, 430.0)
	col.add_child(_map_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.position = Vector2(1280.0 - MARGIN - MAP_VIEWS.size() * 160.0 + 12.0, 720.0 - 60.0 - 84.0)
	page.add_child(row)
	for i in MAP_VIEWS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(148.0, 84.0)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.clip_contents = true
		b.tooltip_text = MAP_VIEWS[i][1]
		var pic := TextureRect.new()
		pic.texture = _art(MAP_VIEWS[i][0])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.show_behind_parent = true
		b.add_child(pic)
		b.pressed.connect(_pick_view.bind(i))
		row.add_child(b)
		_thumbs.append(b)
	_mark_thumbs()
	return page


func _pick_view(index: int) -> void:
	_map_view = index
	_mark_thumbs()
	_show_picture(MAP_VIEWS[index][0])


func _mark_thumbs() -> void:
	_map_title.text = (MAP_VIEWS[_map_view][1] as String).replace(" ", "\n")
	_map_text.text = MAP_VIEWS[_map_view][2]
	for i in _thumbs.size():
		var on := i == _map_view
		for state in ["normal", "hover", "pressed", "focus"]:
			var hot: bool = on or state != "normal"
			_thumbs[i].add_theme_stylebox_override(state, _box(Color(NIGHT, 0.0 if hot else 0.35), ORANGE if on else Color(1.0, 1.0, 1.0, 0.75 if hot else 0.30), 0, 3 if on else 1))


func _notes_page() -> Control:
	var page := Control.new()
	var title := _label("Patch notes", _display, 44, WHITE)
	title.position = Vector2(MARGIN, 104.0)
	page.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(MARGIN, 182.0)
	scroll.size = Vector2(760.0, 340.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var thin := _box(Color(1.0, 1.0, 1.0, 0.30), Color.TRANSPARENT, 3, 0)
	var sb := scroll.get_v_scroll_bar()
	sb.add_theme_stylebox_override("scroll", _box(Color(1.0, 1.0, 1.0, 0.08), Color.TRANSPARENT, 3, 0))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		sb.add_theme_stylebox_override(state, thin)
	sb.custom_minimum_size.x = 6.0
	page.add_child(scroll)
	_notes_list = VBoxContainer.new()
	_notes_list.add_theme_constant_override("separation", 30)
	_notes_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_notes_list)
	return page


func _controls_page() -> Control:
	var page := Control.new()
	var title := _label("Controls", _display, 44, WHITE)
	title.position = Vector2(MARGIN, 104.0)
	page.add_child(title)
	var row := HBoxContainer.new()
	row.position = Vector2(MARGIN, 190.0)
	row.add_theme_constant_override("separation", 64)
	page.add_child(row)
	for group in CONTROL_GROUPS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 12)
		row.add_child(col)
		col.add_child(_label(group[0], _strong, 18, ORANGE))
		for pair in group[1]:
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 14)
			var key := PanelContainer.new()
			key.custom_minimum_size = Vector2(70.0, 36.0)
			key.add_theme_stylebox_override("panel", _box(Color(1.0, 1.0, 1.0, 0.10), Color(1.0, 1.0, 1.0, 0.30), 7, 1))
			var cap := _label(pair[0], _strong, 15, WHITE)
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			key.add_child(cap)
			line.add_child(key)
			var what := _label(pair[1], _body, 16, SOFT)
			what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(what)
			col.add_child(line)
	return page


func _build_play_block() -> void:
	_ready_label = _label("", _strong, 18, WHITE)
	_ready_label.position = Vector2(MARGIN, 540.0)
	add_child(_ready_label)
	_status = _label("", _body, 16, MUTED)
	_status.position = Vector2(MARGIN, 565.0)
	add_child(_status)
	_play_button = SurfboardButton.new()
	_play_button.face = _display
	_play_button.position = Vector2(MARGIN, 598.0)
	_play_button.size = Vector2(372.0, 78.0)
	_play_button.pressed.connect(_on_big_button)
	add_child(_play_button)
	_skip_button = _text_button("", 14, _on_side_button)
	_skip_button.position = Vector2(MARGIN + 392.0, 625.0)
	_skip_button.add_theme_color_override("font_hover_color", WHITE)
	_skip_button.visible = false
	add_child(_skip_button)


func _build_settings() -> void:
	_settings = ColorRect.new()
	(_settings as ColorRect).color = Color(NIGHT, 0.72)
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.visible = false
	add_child(_settings)
	var panel := PanelContainer.new()
	var look := _box(Color(0.045, 0.105, 0.185, 0.98), Color(1.0, 1.0, 1.0, 0.14), 14, 1)
	look.set_content_margin_all(30.0)
	panel.add_theme_stylebox_override("panel", look)
	panel.position = Vector2(350.0, 200.0)
	panel.custom_minimum_size = Vector2(580.0, 0.0)
	_settings.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(_label("Settings", _display, 28, WHITE))
	col.add_child(_label("Update address", _strong, 14, MUTED))
	_url_edit = LineEdit.new()
	_url_edit.text = manifest_url
	_url_edit.custom_minimum_size.y = 42.0
	_url_edit.add_theme_font_override("font", _body)
	_url_edit.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "focus"]:
		var edit := _box(Color(0.0, 0.02, 0.06, 0.8), ORANGE if state == "focus" else Color(1.0, 1.0, 1.0, 0.2), 7, 1)
		edit.content_margin_left = 12.0
		edit.content_margin_right = 12.0
		_url_edit.add_theme_stylebox_override(state, edit)
	col.add_child(_url_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	row.add_child(_plain_button("Download the game again", repair))
	row.add_child(_plain_button("Open game folder", _open_folder))
	var gap := Control.new()
	gap.custom_minimum_size.y = 4.0
	col.add_child(gap)
	var end := HBoxContainer.new()
	end.alignment = BoxContainer.ALIGNMENT_END
	end.add_theme_constant_override("separation", 10)
	col.add_child(end)
	end.add_child(_plain_button("Cancel", _toggle_settings))
	var save := _plain_button("Save", save_settings)
	save.add_theme_stylebox_override("normal", _box(Color(1.0, 0.36, 0.24), Color.TRANSPARENT, 8, 0, 18.0))
	save.add_theme_stylebox_override("hover", _box(Color(1.0, 0.46, 0.32), Color.TRANSPARENT, 8, 0, 18.0))
	end.add_child(save)


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GAME_DIR))
	OS.shell_open(ProjectSettings.globalize_path(GAME_DIR))


func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _wrapped(text: String, font_size: int, color: Color, width: float) -> Label:
	var l := _label(text, _body, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.add_theme_constant_override("line_spacing", 5)
	return l


func _text_button(text: String, font_size: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", _strong)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", MUTED)
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, Color(1.0, 1.0, 1.0, 0.0), 4, 0))
	b.pressed.connect(on_press)
	return b


func _plain_button(text: String, on_press: Callable) -> Button:
	var b := _text_button(text, 14, on_press)
	b.flat = false
	b.add_theme_color_override("font_color", WHITE)
	b.custom_minimum_size.y = 40.0
	b.add_theme_stylebox_override("normal", _box(Color(1.0, 1.0, 1.0, 0.10), Color.TRANSPARENT, 8, 0, 18.0))
	b.add_theme_stylebox_override("hover", _box(Color(1.0, 1.0, 1.0, 0.18), Color.TRANSPARENT, 8, 0, 18.0))
	b.add_theme_stylebox_override("pressed", _box(Color(1.0, 1.0, 1.0, 0.07), Color.TRANSPARENT, 8, 0, 18.0))
	return b


func _box(bg: Color, border: Color, radius: int, width: int, pad: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if width > 0:
		sb.set_border_width_all(width)
		sb.border_color = border
	sb.content_margin_left = pad
	sb.content_margin_right = pad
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
