class_name SurfLobby
extends CanvasLayer
## Lobby: choose a name, host a server, or join one by IP address. Solo play needs no connection.

signal host_pressed(player_name: String, port: int)
signal join_pressed(player_name: String, ip: String, port: int)
signal solo_pressed(player_name: String)

const DEFAULT_PORT := 7777

var _name_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _status: Label


func _ready() -> void:
	layer = 10
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Surf Game lobby"
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_name_edit = _add_row(grid, "Name", "Surfer")
	_name_edit.max_length = 16
	_ip_edit = _add_row(grid, "Host IP", "127.0.0.1")
	_port_edit = _add_row(grid, "Port", str(DEFAULT_PORT))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	buttons.add_child(_button("Host", _on_host))
	buttons.add_child(_button("Join", _on_join))
	buttons.add_child(_button("Solo", _on_solo))

	var addresses := Label.new()
	addresses.text = "Your address on this network: %s" % _local_addresses()
	addresses.add_theme_font_size_override("font_size", 16)
	box.add_child(addresses)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 16)
	box.add_child(_status)

	var hint := Label.new()
	hint.text = "Host: your game runs the server. Friends join with your IP and port.\nPress L to open this again."
	hint.add_theme_font_size_override("font_size", 14)
	box.add_child(hint)

	visible = false


func show_lobby() -> void:
	visible = true


func hide_lobby() -> void:
	visible = false


func set_status(text: String) -> void:
	_status.text = text


func _on_host() -> void:
	var port := _read_port()
	if port > 0:
		host_pressed.emit(_name_edit.text, port)


func _on_join() -> void:
	var port := _read_port()
	if port > 0:
		join_pressed.emit(_name_edit.text, _ip_edit.text.strip_edges(), port)


func _on_solo() -> void:
	solo_pressed.emit(_name_edit.text)


func _read_port() -> int:
	var text := _port_edit.text.strip_edges()
	if not text.is_valid_int() or int(text) < 1 or int(text) > 65535:
		set_status("The port must be a number from 1 to 65535.")
		return -1
	return int(text)


func _add_row(grid: GridContainer, label_text: String, default_text: String) -> LineEdit:
	var label := Label.new()
	label.text = label_text
	grid.add_child(label)
	var edit := LineEdit.new()
	edit.text = default_text
	edit.custom_minimum_size = Vector2(240, 0)
	grid.add_child(edit)
	return edit


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


static func _local_addresses() -> String:
	var found := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			found.append(ip)
	return ", ".join(found) if not found.is_empty() else "not found"
