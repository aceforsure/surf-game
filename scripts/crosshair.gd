class_name SurfCrosshair
extends Control
## The crosshair: a small sun, a dot with eight short rays. The dot never moves.
## The rays answer to the surfing: on a ramp they turn a little with it and those on that side take the
## ramp's colour, in the air they open up, and a boost throws them outward for a moment.
## Put it anywhere with any size: it draws around its own middle. Sizes below are pixels on a 1080-high screen.

const BASE_HEIGHT := 1080.0
const WHITE := Color(1.0, 1.0, 1.0)
const ORANGE := Color(1.0, 0.74, 0.30)
const TEAL := Color(0.45, 1.0, 0.92)
const OUTLINE := Color(0.02, 0.11, 0.22, 0.62)

const DOT_RADIUS := 2.0
const OUTLINE_SOLID := 0.5              # how far the outline is fully dark past the white
const OUTLINE_SOFT := 1.5               # and how far it then fades out
const RAYS := 8
const RAY_START := 8.0                  # from the middle to where a ray begins
const RAY_LONG := 6.0                   # length of the rays up, down, left and right
const RAY_SHORT := 3.4                  # and of the four between them
const RAY_THICK := Vector2(1.9, 2.5)    # at its inner and its outer end

const TILT_MIN := 2.0                   # degrees of tilt on a ramp
const TILT_MAX := 6.0
const AIR_OPEN := 1.5                   # how far the rays move out in the air
const SPEED_LOW := 400.0                # from here to SPEED_HIGH the rays grow longer
const SPEED_HIGH := 1100.0
const SPEED_STRETCH := 1.5
const FOLLOW := 9.0                     # how fast the rays follow, per second
const KICK_SPEED := 200.0               # a boost pushes the rays about 6 px out
const SPRING := 220.0
const DAMPING := 21.0

# Each of these glides toward its goal: [tilt in degrees, orange 0-1, teal 0-1, air 0-1, speed 0-1].
var _now := PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 0.0])
var _goal := PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 0.0])
var _push := 0.0                        # how far out the boost has the rays
var _push_speed := 0.0
var _px := 1.0                          # real screen pixels for one pixel at 1080


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_notify_transform(true)


func _enter_tree() -> void:
	get_viewport().size_changed.connect(queue_redraw)


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED or what == NOTIFICATION_RESIZED:
		queue_redraw()


## Call every frame. side: 1 on an orange ramp (right), -1 on a teal one (left), 0 in the air or on a deck.
func set_surf(side: float, lean_deg: float, speed: float) -> void:
	side = clampf(side, -1.0, 1.0)
	# An orange ramp climbs to the right, so the sun turns that way.
	_aim(0, -side * minf(TILT_MIN + absf(lean_deg) * 0.5, TILT_MAX))
	_aim(1, maxf(side, 0.0))
	_aim(2, maxf(-side, 0.0))
	_aim(3, 1.0 - absf(side))
	_aim(4, snappedf(clampf(inverse_lerp(SPEED_LOW, SPEED_HIGH, speed), 0.0, 1.0), 0.05))


## A boost pad: the rays spring outward and settle again.
func kick() -> void:
	_push_speed = KICK_SPEED
	set_process(true)


func _aim(i: int, value: float) -> void:
	if not is_equal_approx(_goal[i], value):
		_goal[i] = value
		set_process(true)


## Runs only while something still moves.
func _process(delta: float) -> void:
	var moving := false
	var blend := 1.0 - exp(-FOLLOW * delta)
	for i in _now.size():
		if absf(_goal[i] - _now[i]) < 0.005:
			_now[i] = _goal[i]
		else:
			_now[i] = lerpf(_now[i], _goal[i], blend)
			moving = true
	# Small steps keep the spring the same at every frame rate.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 1.0 / 240.0)
		_push_speed += (-SPRING * _push - DAMPING * _push_speed) * step
		_push += _push_speed * step
		left -= step
	if absf(_push) < 0.02 and absf(_push_speed) < 0.5:
		_push = 0.0
		_push_speed = 0.0
	else:
		moving = true
	queue_redraw()
	set_process(moving)


func _draw() -> void:
	# Draw in real screen pixels, so the edges are one pixel soft at every window size.
	var window := get_viewport().get_final_transform()
	var to_screen := window * get_global_transform_with_canvas()
	if is_zero_approx(to_screen.determinant()):
		return
	_px = get_viewport_rect().size.y * window.get_scale().y / BASE_HEIGHT
	var middle := ((to_screen * (size * 0.5)) * 2.0).round() * 0.5
	# Godot draws controls on whole numbers; undo that, or the dot sits a little beside the middle.
	if get_viewport().gui_snap_controls_to_pixels:
		var place := get_transform().origin
		to_screen = to_screen.translated_local((place + Vector2(0.5, 0.5)).floor() - place)
	draw_set_transform_matrix(to_screen.affine_inverse() * Transform2D(0.0, middle))

	for outline: bool in [true, false]:
		for i in RAYS:
			_draw_stroke(_ray(i), OUTLINE if outline else _ray_color(i), outline)
		_draw_dot(OUTLINE if outline else WHITE, outline)


func _ray_dir(i: int) -> Vector2:
	return Vector2.from_angle(TAU * i / RAYS)


## The line of one ray, in screen pixels around the dot. Ray 0 points right, and they go round clockwise.
func _ray(i: int) -> PackedVector2Array:
	var from := RAY_START + AIR_OPEN * _now[3] + maxf(_push, -1.0)
	var long := (RAY_LONG if i % 2 == 0 else RAY_SHORT) + SPEED_STRETCH * _now[4]
	var dir := _ray_dir(i).rotated(deg_to_rad(_now[0])) * _px
	return PackedVector2Array([dir * from, dir * (from + long * 0.5), dir * (from + long)])


## The rays on the ramp's side take its colour.
func _ray_color(i: int) -> Color:
	var x := _ray_dir(i).x
	return WHITE.lerp(ORANGE, _now[1] * smoothstep(0.1, 0.6, x)).lerp(TEAL, _now[2] * smoothstep(0.1, 0.6, -x))


## A stroke along a line, with soft edges and ends.
func _draw_stroke(line: PackedVector2Array, color: Color, outline: bool) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var triangles := PackedInt32Array()
	var clear := Color(color, 0.0)
	var last := line.size() - 1
	var cap := (OUTLINE_SOLID + OUTLINE_SOFT) * _px if outline else 0.5
	# One step before the line and one after it, see-through, to fade the ends.
	for i in range(-1, last + 2):
		var at := clampi(i, 0, last)
		var t := float(at) / last
		var thick := lerpf(RAY_THICK.x, RAY_THICK.y, t)
		var edge := _edge(thick * 0.5, outline)
		var along := (line[mini(at + 1, last)] - line[maxi(at - 1, 0)]).normalized()
		var across := along.orthogonal()
		var spot := line[at] + along * cap * float(i - at)
		var ink := color if i == at else clear
		points.append_array([spot - across * edge.y, spot - across * edge.x,
				spot + across * edge.x, spot + across * edge.y])
		colors.append_array([clear, ink, ink, clear])
		if i >= 0:
			for k in 3:
				var b := (i + 1) * 4 + k
				triangles.append_array([b - 4, b - 3, b, b - 3, b + 1, b])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, points, colors)


func _draw_dot(color: Color, outline: bool) -> void:
	const SIDES := 32
	var edge := _edge(DOT_RADIUS, outline)
	var clear := Color(color, 0.0)
	var points := PackedVector2Array([Vector2.ZERO])
	var colors := PackedColorArray([color])
	var triangles := PackedInt32Array()
	for i in SIDES:
		var dir := Vector2.from_angle(TAU * i / SIDES)
		points.append_array([dir * edge.x, dir * edge.y])
		colors.append_array([color, clear])
		var a := 1 + i * 2
		var b := 1 + ((i + 1) % SIDES) * 2
		triangles.append_array([0, a, b, a, a + 1, b + 1, a, b + 1, b])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, points, colors)


## Where an edge starts to fade (x) and where it is gone (y), in screen pixels from the middle of the line.
func _edge(half: float, outline: bool) -> Vector2:
	if outline:
		return Vector2(half + OUTLINE_SOLID, half + OUTLINE_SOLID + OUTLINE_SOFT) * _px
	return Vector2(maxf(half * _px - 0.5, 0.0), half * _px + 0.5)
