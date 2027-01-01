class_name RemotePlayer
extends Node3D
## Another player's surfer. Positions arrive about 20 times a second, so every frame we ease
## towards the latest one instead of jumping. The player's name floats above the head.

var display_name := "Surfer"
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _tag: Label3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	var model := SurferModel.new()
	add_child(model)
	_show_on_main_layer(model)   # our own camera hides layer 2, so their head must be on layer 1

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
	global_position = pos
	rotation.y = yaw
	_target_pos = pos
	_target_yaw = yaw


func set_target(pos: Vector3, yaw: float) -> void:
	_target_pos = pos
	_target_yaw = yaw


func _process(delta: float) -> void:
	var t := clampf(delta * 14.0, 0.0, 1.0)
	global_position = global_position.lerp(_target_pos, t)
	rotation.y = lerp_angle(rotation.y, _target_yaw, t)


func _show_on_main_layer(node: Node) -> void:
	var visual := node as VisualInstance3D
	if visual:
		visual.set_layer_mask_value(1, true)
		visual.set_layer_mask_value(2, false)
	for child in node.get_children():
		_show_on_main_layer(child)
