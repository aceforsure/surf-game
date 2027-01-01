class_name SurferModel
extends Node3D

const SKIN := Color(0.86, 0.63, 0.46)
const ORANGE := Color(0.98, 0.56, 0.14)
const BROWN := Color(0.55, 0.36, 0.2)
const BLONDE := Color(0.96, 0.84, 0.46)
const RED := Color(0.88, 0.16, 0.12)
const TEAL := Color(0.15, 0.78, 0.82)
const WHITE := Color(0.98, 0.98, 0.94)


func _ready() -> void:
	var board := Node3D.new()
	board.name = "board"
	board.position = Vector3(-0.36, 0.98, -0.55)
	add_child(board)

	for side in [-1.0, 1.0]:
		var x: float = 0.1 * side
		var arm_x: float = 0.27 * side
		_part(_capsule(0.075, 0.75), SKIN, Vector3(x, 0.375, 0.0))
		_part(_cylinder(0.1, 0.18), ORANGE, Vector3(x, 0.8, 0.0))
		_part(_box(Vector3(0.1, 0.04, 0.22)), BROWN, Vector3(x, 0.02, -0.03))
		_part(_capsule(0.05, 0.55), SKIN, Vector3(arm_x, 1.2, 0.0))
		_part(_sphere(0.06), SKIN, Vector3(arm_x, 0.92, -0.04))

	_part(_box(Vector3(0.36, 0.14, 0.24)), ORANGE, Vector3(0.0, 0.84, 0.0))
	_part(_capsule(0.15, 0.55), SKIN, Vector3(0.0, 1.2, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.75))

	_part(_box(Vector3(0.5, 0.06, 2.1)), TEAL, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false, board)
	_part(_box(Vector3(0.06, 0.01, 2.1)), WHITE, Vector3(0.0, 0.035, 0.0), Vector3.ZERO, Vector3.ONE, false, board)

	_part(_sphere(0.115), SKIN, Vector3(0.0, 1.55, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_part(_sphere(0.125), BLONDE, Vector3(0.0, 1.62, 0.005), Vector3.ZERO, Vector3(1.0, 0.8, 1.02), true)
	_part(_sphere(0.11), BLONDE, Vector3(0.0, 1.5, 0.08), Vector3.ZERO, Vector3(1.0, 1.3, 0.8), true)
	_part(_cylinder(0.127, 0.05), RED, Vector3(0.0, 1.575, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_part(_box(Vector3(0.05, 0.03, 0.2)), RED, Vector3(0.0, 1.56, 0.13), Vector3.ZERO, Vector3.ONE, true)


func _part(mesh: PrimitiveMesh, color: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale_v: Vector3 = Vector3.ONE, on_head_layer: bool = false, holder: Node3D = null) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	mesh.material = mat

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scale_v
	if on_head_layer:
		mi.set_layer_mask_value(1, false)
		mi.set_layer_mask_value(2, true)

	var target: Node3D = holder if holder != null else self
	target.add_child(mi)
	return mi


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


func _cylinder(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m
