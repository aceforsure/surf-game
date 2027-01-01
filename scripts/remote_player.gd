class_name RemotePlayer
extends Node3D
## Another player's surfer. Positions arrive about 20 times a second and can bunch up or arrive late.
## So we keep the last few snapshots, each stamped with its arrival time, and draw the player a short
## moment (RENDER_DELAY) behind the newest one, blending between the two snapshots around that moment.
## The result is smooth movement even with uneven network timing. The player's name floats above the head.

const RENDER_DELAY := 0.1      # seconds behind the newest snapshot; covers a late packet
const MAX_SNAPSHOTS := 12

var display_name := "Surfer"
var _snaps: Array = []         # each entry: [arrival time in seconds, position, yaw]
var _tag: Label3D
var _model: SurferModel


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	_model = SurferModel.new()
	add_child(_model)
	_show_on_main_layer(_model)   # our own camera hides layer 2, so their head must be on layer 1

	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 40
	_tag.pixel_size = 0.005
	_tag.outline_size = 10
	_tag.position = Vector3(0.0, 2.05, 0.0)
	add_child(_tag)
	_tag.text = display_name


func set_display_name(new_name: String) -> void:
	display_name = new_name
	if _tag:
		_tag.text = new_name


## Puts the player straight at a position, for the first frame after it appears.
func snap_to(pos: Vector3, yaw: float) -> void:
	_snaps.clear()
	_snaps.append([_now(), pos, yaw])
	_apply(pos, yaw)


## Called each time a new position arrives from the network.
func set_target(pos: Vector3, yaw: float) -> void:
	_snaps.append([_now(), pos, yaw])
	while _snaps.size() > MAX_SNAPSHOTS:
		_snaps.pop_front()


## Finds the ramp or deck under the player, so the board lies on it.
func _physics_process(delta: float) -> void:
	var from := global_position + Vector3.UP * 0.9
	var normal := Vector3.UP
	var nearest := INF
	for d: Vector3 in [Vector3.DOWN * 1.6, global_basis.x * 1.3 + Vector3.DOWN * 0.9, -global_basis.x * 1.3 + Vector3.DOWN * 0.9]:
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d))
		if not hit.is_empty() and from.distance_to(hit["position"]) < nearest and not hit["collider"] is CharacterBody3D:
			nearest = from.distance_to(hit["position"])
			normal = hit["normal"]
	_model.lie_on(global_basis.inverse() * normal, 1.0 - exp(-10.0 * delta))
	_model.spray(nearest < INF and normal.y < SurfPlayer.WALKABLE_NORMAL_Y)


func _process(_delta: float) -> void:
	if _snaps.is_empty():
		return
	var render_time := _now() - RENDER_DELAY
	var first: Array = _snaps[0]
	var last: Array = _snaps[_snaps.size() - 1]
	if render_time <= first[0]:
		_apply(first[1], first[2])
		return
	if render_time >= last[0]:
		_apply(last[1], last[2])   # no newer packet yet: hold the latest position
		return
	for i in range(_snaps.size() - 1):
		var a: Array = _snaps[i]
		var b: Array = _snaps[i + 1]
		if render_time >= a[0] and render_time <= b[0]:
			var span: float = b[0] - a[0]
			var t: float = 1.0 if span < 0.0001 else (render_time - a[0]) / span
			var pos: Vector3 = (a[1] as Vector3).lerp(b[1], t)
			var yaw: float = lerp_angle(a[2], b[2], t)
			_apply(pos, yaw)
			return


func _apply(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation.y = yaw


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _show_on_main_layer(node: Node) -> void:
	var visual := node as VisualInstance3D
	if visual:
		visual.set_layer_mask_value(1, true)
		visual.set_layer_mask_value(2, false)
	for child in node.get_children():
		_show_on_main_layer(child)
