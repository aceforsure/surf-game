class_name SurfScoreboard
extends CanvasLayer
## Scoreboard, shown while Tab is held: every player's best time on each course.
## The course being played is highlighted, and the rows are sorted by its times.

const HIGHLIGHT := Color(1.0, 0.9, 0.5)

var _grid: GridContainer


func _ready() -> void:
	layer = 11   # above the lobby, so Tab still shows the board while the lobby is open
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.1, 0.94)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Scoreboard: best times"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 26)
	_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(_grid)

	visible = false


## rows: one Dictionary per player: { "name": String, "bests": { course index: seconds }, "me": bool }
func show_board(course_titles: Array, current: int, rows: Array) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_grid.columns = course_titles.size() + 1

	_add_cell("Player", Color(0.8, 0.8, 0.8))
	for i in course_titles.size():
		_add_cell(str(course_titles[i]), HIGHLIGHT if i == current else Color.WHITE)

	var sorted_rows := rows.duplicate()
	sorted_rows.sort_custom(func(a, b): return _ranks_before(a, b, current))
	for row in sorted_rows:
		var label := str(row["name"]) + ("  (you)" if row["me"] else "")
		_add_cell(label, Color.WHITE)
		for i in course_titles.size():
			var t: float = row["bests"].get(i, -1.0)
			_add_cell(("%.2f s" % t) if t > 0.0 else "-", HIGHLIGHT if i == current else Color.WHITE)
	visible = true


func hide_board() -> void:
	visible = false


static func _ranks_before(a: Dictionary, b: Dictionary, current: int) -> bool:
	var ta: float = a["bests"].get(current, -1.0)
	var tb: float = b["bests"].get(current, -1.0)
	if ta <= 0.0 and tb <= 0.0:
		return str(a["name"]) < str(b["name"])
	if ta <= 0.0:
		return false
	if tb <= 0.0:
		return true
	return ta < tb


func _add_cell(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	_grid.add_child(label)
