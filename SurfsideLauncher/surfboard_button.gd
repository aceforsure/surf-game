class_name SurfboardButton
extends Button
## The launcher's one big button, shaped like a surfboard. While something downloads it fills up from tail
## to nose instead of showing a separate progress bar.

const SUNSET := [Color(1.0, 0.72, 0.20), Color(1.0, 0.44, 0.16), Color(1.0, 0.14, 0.42)]
const RESTING := Color(0.20, 0.30, 0.42, 0.92)
const STEPS := 72

var caption := "PLAY":
	set(value):
		caption = value
		queue_redraw()
var fill := 1.0:                # 0 to 1: how much of the board is lit
	set(value):
		fill = value
		queue_redraw()
var face: Font
var _glow := 0.0


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _process(delta: float) -> void:
	var want := 0.0
	if not disabled:
		want = 1.0 if is_hovered() or has_focus() else 0.0
	var next := move_toward(_glow, want, delta * 6.0)
	if next != _glow:
		_glow = next
		queue_redraw()


## Half the board's height at t, from the squared-off tail (0) to the pointed nose (1).
func _half(t: float) -> float:
	var tail := pow(clampf(t / 0.16, 0.0, 1.0), 0.45) * 0.28 + 0.72
	var nose := pow(clampf(1.0 - pow(clampf((t - 0.42) / 0.58, 0.0, 1.0), 2.3), 0.0, 1.0), 0.62)
	return size.y * 0.5 * tail * nose


func _outline(grow: float) -> PackedVector2Array:
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var x := lerpf(-grow, size.x + grow * 1.6, t)
		var h := _half(t) + grow
		top.append(Vector2(x, size.y * 0.5 - h))
		low.append(Vector2(x, size.y * 0.5 + h))
	low.reverse()
	top.append_array(low)
	return top


func _band(from: float, to: float, shade: Callable, inset: float = 0.0) -> void:
	for i in STEPS:
		var t0 := float(i) / STEPS
		var t1 := float(i + 1) / STEPS
		if t1 <= from or t0 >= to:
			continue
		t0 = maxf(t0, from)
		t1 = minf(t1, to)
		var h0 := maxf(_half(t0) - inset, 0.0)
		var h1 := maxf(_half(t1) - inset, 0.0)
		if h0 < 0.3 and h1 < 0.3:
			continue
		var c0: Color = shade.call(t0)
		var c1: Color = shade.call(t1)
		var mid := size.y * 0.5
		draw_polygon(
			PackedVector2Array([Vector2(t0 * size.x, mid - h0), Vector2(t1 * size.x, mid - h1), Vector2(t1 * size.x, mid), Vector2(t0 * size.x, mid)]),
			PackedColorArray([c0.lightened(0.16), c1.lightened(0.16), c1, c0]))
		draw_polygon(
			PackedVector2Array([Vector2(t0 * size.x, mid), Vector2(t1 * size.x, mid), Vector2(t1 * size.x, mid + h1), Vector2(t0 * size.x, mid + h0)]),
			PackedColorArray([c0, c1, c1.darkened(0.14), c0.darkened(0.14)]))


func _sunset(t: float) -> Color:
	var c: Color = SUNSET[0].lerp(SUNSET[1], t * 2.0) if t < 0.5 else SUNSET[1].lerp(SUNSET[2], t * 2.0 - 1.0)
	return c.lightened(0.14 * _glow).darkened(0.12 if button_pressed or (is_pressed() and not disabled) else 0.0)


func _draw() -> void:
	if not disabled:
		for k in 16:
			draw_colored_polygon(_outline(1.0 + k * (1.0 + 0.35 * _glow)), Color(1.0, 0.32, 0.28, 0.012 + 0.012 * _glow))
	_band(0.0, 1.0, func(_t: float) -> Color: return RESTING)
	_band(0.0, fill, _sunset)
	# the stringer, the strip of wood down the middle of a real board, broken for the word
	var mid := size.y * 0.5
	var text_w := face.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _text_size()).x
	var c := size.x * 0.47
	var line := Color(1.0, 1.0, 1.0, 0.55)
	draw_line(Vector2(size.x * 0.035, mid), Vector2(c - text_w * 0.5 - 22.0, mid), line, 2.0, true)
	draw_line(Vector2(c + text_w * 0.5 + 22.0, mid), Vector2(size.x * 0.965, mid), line, 2.0, true)
	var edge := _outline(0.0)
	edge.append(edge[0])
	draw_polyline(edge, Color(1.0, 1.0, 1.0, 0.30 + 0.45 * _glow), 1.6, true)
	var ascent := face.get_ascent(_text_size())
	var descent := face.get_descent(_text_size())
	var base := Vector2(c - text_w * 0.5, mid + (ascent - descent) * 0.5)
	draw_string(face, base + Vector2(0.0, 2.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _text_size(), Color(0.35, 0.02, 0.10, 0.45))
	draw_string(face, base, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _text_size(), Color.WHITE)


func _text_size() -> int:
	return 32 if caption.length() < 10 else 22


func _has_point(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point, _outline(2.0))
