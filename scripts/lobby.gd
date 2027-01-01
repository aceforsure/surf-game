class_name SurfLobby
extends CanvasLayer
## The lobby: your name, then either host a game and share the invite code, or paste a friend's
## code to join. Solo play needs no connection. No addresses are shown: the invite code carries them.
## The screen is a beach scene (sky, sea, palms) with the surfer beside the menu card. The art lives
## in res://art and is optional: without it the lobby falls back to a plain sky colour.

signal host_pressed(player_name: String, port: int)
signal join_pressed(player_name: String, ip: String, port: int)
signal solo_pressed(player_name: String)

const DEFAULT_PORT := 7777
const SCENE_PATH := "res://art/scene_bg.png"
const SURFER_PATH := "res://art/surfer.png"
const LOGO_PATH := "res://art/logo.png"
const SKY_COLOR := Color(0.36, 0.74, 0.95)
const TEAL := Color(0.15, 0.78, 0.82)
const ORANGE := Color(0.98, 0.56, 0.14)
const PANEL_BG := Color(0.06, 0.09, 0.13, 0.93)
const MUTED := Color(0.62, 0.7, 0.76)
const TEXT := Color(0.96, 0.97, 0.98)

var _name_edit: LineEdit
var _code_edit: LineEdit
var _invite_box: VBoxContainer
var _invite_label: Label
var _status: Label
var _host_button: Button
var _hosting := false
var selected_map := 0                          # index into MapList.MAPS; main reads this when a game starts
var _map_frames: Array[PanelContainer] = []


func _ready() -> void:
	layer = 10

	_add_scene_backdrop()

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 56)
	root.add_theme_constant_override("margin_right", 56)
	root.add_theme_constant_override("margin_top", 32)
	root.add_theme_constant_override("margin_bottom", 32)
	add_child(root)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	root.add_child(row)

	var left := VBoxContainer.new()
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(left)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.custom_minimum_size = Vector2(400, 0)
	left.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	if ResourceLoader.exists(LOGO_PATH):
		var logo := TextureRect.new()
		logo.texture = load(LOGO_PATH)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(0, 96)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(logo)
	else:
		var title := _label("SURFSIDE", 34, ORANGE)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(title)
	var subtitle := _label("Surfer's Paradise", 15, MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	box.add_child(HSeparator.new())

	box.add_child(_label("YOUR NAME", 12, TEAL))
	_name_edit = LineEdit.new()
	_name_edit.text = "Surfer"
	_name_edit.placeholder_text = "Surfer"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(0, 38)
	box.add_child(_name_edit)

	_build_map_row(box)

	box.add_child(_label("PLAY WITH FRIENDS", 12, TEAL))
	_host_button = _button("Host a game", TEAL, Color(0.04, 0.12, 0.14))
	_host_button.pressed.connect(_on_host)
	box.add_child(_host_button)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	box.add_child(join_row)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Invite code, e.g. ABCD-EFGH-IJKL"
	_code_edit.max_length = 16
	_code_edit.custom_minimum_size = Vector2(0, 38)
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.text_submitted.connect(func(_text: String) -> void: _on_join())
	join_row.add_child(_code_edit)
	var join_button := _button("Join", ORANGE, Color(0.16, 0.08, 0.02))
	join_button.custom_minimum_size = Vector2(96, 38)
	join_button.pressed.connect(_on_join)
	join_row.add_child(join_button)

	_invite_box = VBoxContainer.new()
	_invite_box.visible = false
	_invite_box.add_theme_constant_override("separation", 6)
	box.add_child(_invite_box)
	_invite_box.add_child(_label("YOUR INVITE CODE", 12, TEAL))
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	_invite_box.add_child(code_row)
	_invite_label = _label("", 30, TEXT)
	_invite_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite_label.add_theme_constant_override("outline_size", 0)
	code_row.add_child(_invite_label)
	var copy_button := _button("Copy", Color(0.22, 0.28, 0.34), TEXT)
	copy_button.custom_minimum_size = Vector2(90, 38)
	copy_button.pressed.connect(_on_copy)
	code_row.add_child(copy_button)

	box.add_child(HSeparator.new())
	var solo := _button("Play solo", Color(0.22, 0.28, 0.34), TEXT)
	solo.pressed.connect(_on_solo)
	box.add_child(solo)

	_status = _label("", 14, MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(360, 0)
	box.add_child(_status)

	var hint := _label("Press L to open the lobby again. Hold Tab for the scoreboard.", 12, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	_add_surfer(row)

	visible = false


func show_lobby() -> void:
	visible = true


func hide_lobby() -> void:
	visible = false


func set_status(text: String) -> void:
	_status.text = text


## Full-screen beach: the painted scene when the art is present, otherwise a sky colour.
func _add_scene_backdrop() -> void:
	var sky := ColorRect.new()
	sky.color = SKY_COLOR
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	if ResourceLoader.exists(SCENE_PATH):
		var scene := TextureRect.new()
		scene.texture = load(SCENE_PATH)
		scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		scene.set_anchors_preset(Control.PRESET_FULL_RECT)
		scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(scene)


## The surfer stands on the right, beside the menu card, holding his board.
func _add_surfer(row: HBoxContainer) -> void:
	if not ResourceLoader.exists(SURFER_PATH):
		return
	var surfer := TextureRect.new()
	surfer.texture = load(SURFER_PATH)
	surfer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surfer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	surfer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surfer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	surfer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(surfer)


func _on_host() -> void:
	if _hosting:
		set_status("You are already hosting. Share your invite code.")
		return
	var code := InviteCode.encode(InviteCode.best_address(), DEFAULT_PORT)
	if code.is_empty():
		set_status("Could not make an invite code for this computer.")
		return
	_hosting = true
	_invite_label.text = code
	_invite_box.visible = true
	_host_button.text = "Hosting"
	host_pressed.emit(_name_edit.text, DEFAULT_PORT)
	set_status("Waiting for friends. Send them the invite code.")


func _on_join() -> void:
	var info := InviteCode.decode(_code_edit.text)
	if info.is_empty():
		set_status("That invite code does not look right. Check it and try again.")
		return
	join_pressed.emit(_name_edit.text, info["ip"], info["port"])


func _on_solo() -> void:
	solo_pressed.emit(_name_edit.text)


func _on_copy() -> void:
	DisplayServer.clipboard_set(_invite_label.text)
	set_status("Invite code copied. Send it to your friends.")


## The map picker: one card per map, in a row that scrolls sideways when there are many.
func _build_map_row(box: VBoxContainer) -> void:
	box.add_child(_label("CHOOSE YOUR MAP", 12, TEAL))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 116)
	box.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	scroll.add_child(row)
	for i in MapList.count():
		row.add_child(_map_card(i))
	_refresh_map_cards()


func _map_card(index: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(172, 110)
	frame.set_meta("map_index", index)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 0)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(inner)
	var thumb_path := MapList.thumb_path(index)
	if ResourceLoader.exists(thumb_path):
		var picture := TextureRect.new()
		picture.texture = load(thumb_path)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.custom_minimum_size = Vector2(0, 84)
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(picture)
	else:
		var plain := ColorRect.new()
		plain.color = SKY_COLOR
		plain.custom_minimum_size = Vector2(0, 84)
		plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(plain)
	# A thumbnail carries its own title, so the name is only written on cards without one.
	if not ResourceLoader.exists(thumb_path):
		var name_label := _label(MapList.name_of(index), 14, TEXT)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(name_label)
	# A flat button over the whole card catches the click.
	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	hit.pressed.connect(_on_map_chosen.bind(index))
	frame.add_child(hit)
	_map_frames.append(frame)
	return frame


func _on_map_chosen(index: int) -> void:
	selected_map = index
	_refresh_map_cards()


## The chosen card gets an orange frame; the others get a quiet teal one.
func _refresh_map_cards() -> void:
	for frame in _map_frames:
		var chosen := int(frame.get_meta("map_index")) == selected_map
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.08, 0.11, 0.9)
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(3)
		sb.border_color = ORANGE if chosen else TEAL.darkened(0.45)
		sb.set_content_margin_all(4)
		frame.add_theme_stylebox_override("panel", sb)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, bg: Color, fg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", MUTED)
	b.add_theme_stylebox_override("normal", _button_style(bg))
	b.add_theme_stylebox_override("hover", _button_style(bg.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", _button_style(bg.darkened(0.15)))
	b.add_theme_stylebox_override("disabled", _button_style(bg.darkened(0.5)))
	return b


func _button_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	return sb


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(2)
	sb.border_color = TEAL.darkened(0.3)
	sb.set_content_margin_all(26)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	return sb
