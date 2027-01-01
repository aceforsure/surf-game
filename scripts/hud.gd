class_name SurfHud
extends CanvasLayer
## On-screen HUD. While playing it shows only the timer, the best time, the crosshair and the map name,
## so the screen stays clean, plus the invite code while you host. Escape opens the menu: resume, invite
## friends, back to the lobby, quit, and every key. The course menu, the short messages and the number of players online live here too.

signal map_selected(index: int)
signal resume_pressed
signal invite_pressed
signal lobby_pressed
signal quit_pressed

const MARGIN := 24.0
const KEY_COLOR := Color(1.0, 0.72, 0.30)
const MAIN_COLOR := Color(1.0, 0.36, 0.26)
const CONTROLS := [
	["D", "Hold on an orange ramp"],
	["A", "Hold on a teal ramp"],
	["W", "Run"],
	["Mouse", "Look"],
	["Space", "Jump"],
	["R", "Restart"],
	["Q", "First or third person"],
	["Hold Tab", "Scores"],
	["L", "Lobby"],
	["B", "Auto-hop"],
	["- and =", "Sensitivity"],
	["M", "Pause music"],
	["[ and ]", "Music volume"],
	["G", "Graphics quality"],
	["F11", "Full screen"],
	["Esc", "This menu"],
]

var _timer_label: Label
var _code_label: Label
var _menu_code: Label
var _menu_who: Label
var _code_row: HBoxContainer
var _invite_button: Button
var _code := ""
var _crosshair: SurfCrosshair
var _map_label: Label
var _online_label: Label
var _best_label: Label
var _message: Label
var _status_label: Label
var _menu: PanelContainer
var _controls: PanelContainer
var _controls_info: Label
var _message_tween: Tween
var _auto_bhop := false
var _sensitivity := 2.5
var _version := ""


func _ready() -> void:
	_timer_label = _make_label(56, Color(1.0, 0.95, 0.45), "0.000")
	_crosshair = SurfCrosshair.new()
	add_child(_crosshair)
	_map_label = _make_label(24, Color(1.0, 0.97, 0.9), "")
	_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_map_label, MARGIN)
	_online_label = _make_label(18, Color(0.9, 0.97, 1.0), "")
	_online_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_online_label, MARGIN + 36.0)
	_code_label = _make_label(20, KEY_COLOR, "")
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_code_label, MARGIN + 62.0)
	_best_label = _make_label(24, Color(1.0, 0.9, 0.55), "")
	_message = _make_label(34, Color.WHITE, "")
	_message.visible = false
	_status_label = _make_label(16, Color(1.0, 1.0, 1.0, 0.7), "Esc  menu")
	_build_menu()
	_build_controls()
	_refresh_info()


func _process(_delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size

	_timer_label.position = Vector2(MARGIN, MARGIN)
	var timer_h := _timer_label.get_combined_minimum_size().y
	_best_label.position = Vector2(MARGIN + 4.0, MARGIN + timer_h - 6.0)

	_crosshair.position = (vp - _crosshair.size) * 0.5

	var msg_size := _message.get_combined_minimum_size()
	_message.position = Vector2((vp.x - msg_size.x) * 0.5, vp.y * 0.28)

	var status_size := _status_label.get_combined_minimum_size()
	_status_label.position = Vector2(MARGIN, vp.y - status_size.y - MARGIN)

	var menu_size := _menu.get_combined_minimum_size()
	_menu.size = menu_size
	_menu.position = (vp - menu_size) * 0.5

	var controls_size := _controls.get_combined_minimum_size()
	_controls.size = controls_size
	_controls.position = (vp - controls_size) * 0.5


func set_values(time_s: float, finished: bool) -> void:
	_timer_label.text = "%.3f" % time_s
	_timer_label.modulate = Color(0.5, 1.0, 0.6) if finished else Color.WHITE


## The crosshair answers to the surfing: see SurfCrosshair.
func set_surf(side: float, lean_deg: float, speed: float) -> void:
	_crosshair.set_surf(side, lean_deg, speed)


func kick_crosshair() -> void:
	_crosshair.kick()


func set_map_name(map_name: String) -> void:
	_map_label.text = map_name


func set_version(version: String) -> void:
	_version = version
	_refresh_info()


## Shows how many players are in the game. Blank when playing alone.
func set_online(on: bool, count: int) -> void:
	_invite_button.disabled = on and _code == ""      # a guest can't open someone else's game
	_online_label.text = "Players online: %d" % count if on else ""


## The code friends join with, shown on screen and in the menu while hosting. Empty when not hosting.
## `who` says in a few words who can join with it.
func set_invite_code(code: String, who := "") -> void:
	_code = code
	_code_label.text = ("Invite code  %s\n%s" % [code, who]).strip_edges() if code != "" else ""
	_menu_code.text = code
	_menu_who.text = who
	_menu_who.visible = who != ""
	_code_row.visible = code != ""
	_invite_button.visible = code == ""


## Best run time for the current course. A negative value means no run has been finished yet.
func set_best(seconds: float) -> void:
	_best_label.text = "Best  %.2f s" % seconds if seconds >= 0.0 else ""


func set_auto_bhop(on: bool) -> void:
	_auto_bhop = on
	_refresh_info()


func set_sensitivity(value: float) -> void:
	_sensitivity = value
	_refresh_info()


## Shows the controls panel while the mouse is free. It stays hidden under the course menu.
func set_controls_visible(on: bool) -> void:
	_controls.visible = on and not _menu.visible
	_status_label.visible = not _controls.visible
	if _controls.visible:
		_message.visible = false


## Flashes a short message in the upper middle of the screen. The newest message wins.
func show_message(text: String, seconds := 0.9) -> void:
	_message.text = text
	_message.modulate.a = 1.0
	_message.visible = true
	if _message_tween and _message_tween.is_valid():
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_interval(seconds)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.8)
	_message_tween.tween_callback(func(): _message.visible = false)


## Opens or closes the course menu. Returns true while it is open.
func toggle_menu() -> bool:
	_menu.visible = not _menu.visible
	return _menu.visible


func is_menu_open() -> bool:
	return _menu.visible


func _pin_top_right(label: Label, top: float) -> void:
	label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.offset_right = -MARGIN
	label.offset_top = top


func _refresh_info() -> void:
	_controls_info.text = "Sensitivity %.2f    Auto-hop %s    Version %s" % [
		_sensitivity, "on" if _auto_bhop else "off", _version]


func _build_controls() -> void:
	_controls = PanelContainer.new()
	_controls.add_theme_stylebox_override("panel", _panel_style())
	_controls.visible = false
	add_child(_controls)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 56)
	_controls.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 330.0
	left.add_theme_constant_override("separation", 12)
	columns.add_child(left)
	left.add_child(_plain_label("Menu", 32, Color.WHITE))
	left.add_child(_menu_button("Resume", resume_pressed, MAIN_COLOR))
	_invite_button = _menu_button("Invite friends", invite_pressed, Color(1.0, 1.0, 1.0, 0.14))
	left.add_child(_invite_button)
	_code_row = HBoxContainer.new()
	_code_row.visible = false
	_code_row.add_theme_constant_override("separation", 12)
	left.add_child(_code_row)
	var code_col := VBoxContainer.new()
	code_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_row.add_child(code_col)
	code_col.add_child(_plain_label("Invite code", 14, KEY_COLOR))
	_menu_code = _plain_label("", 20, Color.WHITE)
	code_col.add_child(_menu_code)
	_menu_who = _plain_label("", 13, Color(0.75, 0.84, 0.92))
	code_col.add_child(_menu_who)
	var copy := Button.new()
	_style_button(copy, "Copy", Color(1.0, 1.0, 1.0, 0.14))
	copy.custom_minimum_size = Vector2(84.0, 44.0)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_code)
		copy.text = "Copied")
	_code_row.add_child(copy)
	left.add_child(_menu_button("Back to lobby", lobby_pressed, Color(1.0, 1.0, 1.0, 0.14)))
	left.add_child(_menu_button("Quit game", quit_pressed, Color(1.0, 1.0, 1.0, 0.14)))
	_controls_info = _plain_label("", 14, Color(0.75, 0.84, 0.92))
	left.add_child(_controls_info)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	columns.add_child(right)
	right.add_child(_plain_label("Controls", 20, KEY_COLOR))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 7)
	right.add_child(grid)
	for row in CONTROLS:
		grid.add_child(_plain_label(row[0], 17, Color.WHITE))
		grid.add_child(_plain_label(row[1], 17, Color(0.84, 0.90, 0.96)))


func _menu_button(text: String, pressed: Signal, color: Color) -> Button:
	var b := Button.new()
	_style_button(b, text, color)
	b.custom_minimum_size.y = 48.0
	b.pressed.connect(func() -> void: pressed.emit())
	return b


func _style_button(b: Button, text: String, color: Color) -> void:
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var look := StyleBoxFlat.new()
		look.bg_color = color.lightened(0.15) if state == "hover" else color
		if state == "hover" and color.a < 1.0:
			look.bg_color = Color(1.0, 1.0, 1.0, 0.24)
		if state == "disabled":
			look.bg_color = Color(1.0, 1.0, 1.0, 0.05)
		look.set_corner_radius_all(9)
		look.content_margin_left = 14.0
		look.content_margin_right = 14.0
		b.add_theme_stylebox_override(state, look)


func _build_menu() -> void:
	_menu = PanelContainer.new()
	_menu.add_theme_stylebox_override("panel", _panel_style())
	_menu.visible = false
	add_child(_menu)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_menu.add_child(box)

	box.add_child(_plain_label("Choose a course", 30, KEY_COLOR))

	for i in MapList.count():
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, MapList.name_of(i)]
		button.custom_minimum_size = Vector2(320, 48)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_map_button.bind(i))
		box.add_child(button)

	box.add_child(_plain_label("C to close", 16, Color(0.8, 0.92, 1.0)))


func _on_map_button(index: int) -> void:
	_menu.visible = false
	map_selected.emit(index)


## The dark glass panel the menus share.
func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.030, 0.085, 0.160, 0.94)
	style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(32)
	return style


## A label for a panel (it is not added to the HUD itself, and has no outline).
func _plain_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## A HUD label with a black outline and a drop shadow, for the bright cartoon look.
func _make_label(font_size: int, color: Color, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.1))
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	label.add_theme_constant_override("shadow_offset_x", 3)
	label.add_theme_constant_override("shadow_offset_y", 4)
	add_child(label)
	return label
