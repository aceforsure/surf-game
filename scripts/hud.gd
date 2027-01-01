class_name SurfHud
extends CanvasLayer
## On-screen HUD. While playing it shows only the timer, the best time, the speed, the crosshair and
## the map name, so the screen stays clean. Escape opens the controls panel: every key, the settings
## and the version. The course menu, the short messages and the number of players online live here too.

signal map_selected(index: int)

const MARGIN := 24.0
const MAP_NAMES := ["Surfer's Paradise"]
const KEY_COLOR := Color(1.0, 0.85, 0.3)
const CONTROLS := [
	["WASD / arrows", "Move"],
	["Mouse", "Look"],
	["Space", "Jump"],
	["Hold A or D and turn", "Gain speed in the air"],
	["R", "Restart"],
	["E", "Checkpoint"],
	["Q", "First or third person"],
	["C", "Courses"],
	["Hold Tab", "Scores"],
	["L", "Lobby"],
	["B", "Auto-hop"],
	["- and =", "Sensitivity"],
	["M", "Pause music"],
	["[ and ]", "Music volume"],
	["G", "Graphics quality"],
	["Esc", "Show or hide this panel"],
]

var _timer_label: Label
var _speed_label: Label
var _cross_label: Label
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
	_speed_label = _make_label(40, Color.WHITE, "0 u/s")
	_cross_label = _make_label(30, Color(1.0, 1.0, 1.0, 0.95), "+")
	_map_label = _make_label(24, Color(1.0, 0.97, 0.9), "")
	_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_map_label, MARGIN)
	_online_label = _make_label(18, Color(0.9, 0.97, 1.0), "")
	_online_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_online_label, MARGIN + 36.0)
	_best_label = _make_label(24, Color(1.0, 0.9, 0.55), "")
	_message = _make_label(34, Color.WHITE, "")
	_message.visible = false
	_status_label = _make_label(16, Color(1.0, 1.0, 1.0, 0.7), "Esc  controls")
	_build_menu()
	_build_controls()
	_refresh_info()


func _process(_delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size

	_timer_label.position = Vector2(MARGIN, MARGIN)
	var timer_h := _timer_label.get_combined_minimum_size().y
	_best_label.position = Vector2(MARGIN + 4.0, MARGIN + timer_h - 6.0)

	var speed_size := _speed_label.get_combined_minimum_size()
	_speed_label.position = Vector2((vp.x - speed_size.x) * 0.5, vp.y - speed_size.y - 60.0)

	var cross_size := _cross_label.get_combined_minimum_size()
	_cross_label.position = Vector2((vp.x - cross_size.x) * 0.5, (vp.y - cross_size.y) * 0.5)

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


func set_values(speed_u: float, time_s: float, finished: bool) -> void:
	_speed_label.text = "%d u/s" % roundi(speed_u)
	_timer_label.text = "%.3f" % time_s
	_timer_label.modulate = Color(0.5, 1.0, 0.6) if finished else Color.WHITE


func set_map_name(map_name: String) -> void:
	_map_label.text = map_name


func set_version(version: String) -> void:
	_version = version
	_refresh_info()


## Shows how many players are in the game. Blank when playing alone.
func set_online(on: bool, count: int) -> void:
	_online_label.text = "Players online: %d" % count if on else ""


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


## Flashes a short message in the upper middle of the screen. The newest message wins.
func show_message(text: String) -> void:
	_message.text = text
	_message.modulate.a = 1.0
	_message.visible = true
	if _message_tween and _message_tween.is_valid():
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_interval(0.9)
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
	_controls_info.text = "Auto-hop %s     Sensitivity %.2f     v%s" % [
		"on" if _auto_bhop else "off", _sensitivity, _version]


func _build_controls() -> void:
	_controls = PanelContainer.new()
	_controls.add_theme_stylebox_override("panel", _panel_style())
	_controls.visible = false
	add_child(_controls)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_controls.add_child(box)

	var title := _plain_label("Controls", 32, KEY_COLOR)
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for row in CONTROLS:
		grid.add_child(_plain_label(row[0], 20, KEY_COLOR))
		grid.add_child(_plain_label(row[1], 20, Color.WHITE))

	_controls_info = _plain_label("", 18, Color(0.9, 0.97, 1.0))
	box.add_child(_controls_info)
	box.add_child(_plain_label("Esc to close. Click the game to play.", 16, Color(0.8, 0.92, 1.0)))


func _build_menu() -> void:
	_menu = PanelContainer.new()
	_menu.add_theme_stylebox_override("panel", _panel_style())
	_menu.visible = false
	add_child(_menu)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_menu.add_child(box)

	box.add_child(_plain_label("Choose a course", 30, KEY_COLOR))

	for i in MAP_NAMES.size():
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, MAP_NAMES[i]]
		button.custom_minimum_size = Vector2(320, 48)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_map_button.bind(i))
		box.add_child(button)

	box.add_child(_plain_label("C to close", 16, Color(0.8, 0.92, 1.0)))


func _on_map_button(index: int) -> void:
	_menu.visible = false
	map_selected.emit(index)


## The blue panel with a gold border that the menus and the controls panel share.
func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.28, 0.46, 0.93)
	style.border_color = Color(1.0, 0.78, 0.2)
	style.set_border_width_all(4)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(22)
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
