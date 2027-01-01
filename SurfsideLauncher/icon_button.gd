class_name IconButton
extends Button
## A small line icon for the window's corner: "gear", "small" (minimise) or "close".

var kind := "close"


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _draw() -> void:
	var c := size * 0.5
	var col := Color(1.0, 1.0, 1.0, 1.0 if is_hovered() else 0.75)
	if is_hovered():
		draw_circle(c, 19.0, Color(1.0, 0.25, 0.35, 0.85) if kind == "close" else Color(1.0, 1.0, 1.0, 0.14), true, -1.0, true)
	match kind:
		"close":
			draw_line(c + Vector2(-6.5, -6.5), c + Vector2(6.5, 6.5), col, 1.8, true)
			draw_line(c + Vector2(6.5, -6.5), c + Vector2(-6.5, 6.5), col, 1.8, true)
		"small":
			draw_line(c + Vector2(-7.0, 0.0), c + Vector2(7.0, 0.0), col, 1.8, true)
		"gear":
			var ring := PackedVector2Array()
			for i in 64:
				var a := TAU * (i + 0.5) / 64.0
				var tooth := fposmod(a * 8.0 / TAU, 1.0)
				ring.append(c + Vector2(cos(a), sin(a)) * (10.0 if tooth > 0.22 and tooth < 0.72 else 7.6))
			ring.append(ring[0])
			draw_polyline(ring, col, 1.7, true)
			draw_arc(c, 3.3, 0.0, TAU, 24, col, 1.7, true)
