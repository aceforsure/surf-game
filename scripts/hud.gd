class_name SurfHud
extends CanvasLayer
## On-screen HUD: timer, speed, best time, settings, messages, the course menu, the controls line,
## the version and the number of players online.

signal map_selected(index: int)

const MARGIN := 24.0
const MAP_NAMES := ["Sunny Shore", "Jungle Run"]

var _timer_label: Label
var _speed_label: Label
var _cross_label: Label
var _map_label: Label
var _version_label: Label
var _online_label: Label
var _best_label: Label
var _info_label: Label
var _message: Label
var _status_label: Label
var _menu: PanelContainer
var _message_tween: Tween
var _auto_bhop := false
var _sensitivity := 2.5


func _ready() -> void:
	_timer_label = _make_label(40, Color.WHITE, "0.000")
	_speed_label = _make_label(44, Color.WHITE, "0 u/s")
	_cross_label = _make_label(22, Color.WHITE, "+")
	_map_label = _make_label(26, Color(1.0, 0.97, 0.9), "")
	_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_map_label, MARGIN)
	_version_label = _make_label(18, Color(0.9, 0.9, 0.9), "")
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_version_label, MARGIN + 34.0)
	_online_label = _make_label(18, Color(0.9, 0.9, 0.9), "")
	_online_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin_top_right(_online_label, MARGIN + 58.0)
	_best_label = _make_label(22, Color(1.0, 0.9, 0.55), "")
	_info_label = _make_label(18, Color(0.9, 0.9, 0.9), "")
	_message = _make_label(34, Color.WHITE, "")
	_message.visible = false
	_status_label = _make_label(18, Color(0.9, 0.9, 0.9), "WASD move   Space jump   R restart   E checkpoint   C courses   Hold Tab scores   L lobby   B auto-hop   - = sens   Esc mouse   M music   [ ] volume")
	_build_menu()
	_refresh_info()


func _process(_delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size

	_timer_label.position = Vector2(MARGIN, MARGIN)
	var timer_h := _timer_label.get_combined_minimum_size().y
	_best_label.position = Vector2(MARGIN, MARGIN + timer_h)
	var best_h := _best_label.get_combined_minimum_size().y
	_info_label.position = Vector2(MARGIN, MARGIN + timer_h + best_h)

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


func set_values(speed_u: float, time_s: float, finished: bool) -> void:
	_speed_label.text = "%d u/s" % roundi(speed_u)
	_timer_label.text = "%.3f" % time_s
	_timer_label.modulate = Color(0.5, 1.0, 0.6) if finished else Color.WHITE


func set_map_name(map_name: String) -> void:
	_map_label.text = map_name


func set_version(version: String) -> void:
	_version_label.text = "v" + version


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
	_info_label.text = "Auto-hop %s     Sensitivity %.2f" % ["on" if _auto_bhop else "off", _sensitivity]


func _build_menu() -> void:
	_menu = PanelContainer.new()
	_menu.visible = false
	add_child(_menu)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_menu.add_child(box)

	var title := Label.new()
	title.text = "Choose a course"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	for i in MAP_NAMES.size():
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, MAP_NAMES[i]]
		button.custom_minimum_size = Vector2(320, 48)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_map_button.bind(i))
		box.add_child(button)

	var hint := Label.new()
	hint.text = "C to close"
	hint.add_theme_font_size_override("font_size", 16)
	box.add_child(hint)


func _on_map_button(index: int) -> void:
	_menu.visible = false
	map_selected.emit(index)


func _make_label(font_size: int, color: Color, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	return label
