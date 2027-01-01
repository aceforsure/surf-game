class_name MapKit
extends RefCounted
## Small builders shared by the maps: solid boxes and cylinders, and trigger volumes. Units are metres.


## Solid box: a StaticBody3D with a visible mesh and a box collision shape.
## color is a Color (plain colour) or a Material (textured).
static func box(root: Node3D, size: Vector3, center: Vector3, color: Variant, rot: Basis, material: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = Transform3D(rot, center)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material if material != null else _material_of(color)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	return body


## Solid upright cylinder (pillars, columns), with a matching CylinderShape3D.
static func cylinder(root: Node3D, radius: float, height: float, center: Vector3, color: Variant) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.material = _material_of(color)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	return body


## Trigger volume (Area3D with a box shape). Fires body_entered / body_exited for the player.
static func trigger(root: Node3D, size: Vector3, center: Vector3) -> Area3D:
	var area := Area3D.new()
	area.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	area.add_child(collision)
	root.add_child(area)
	return area


static func material_for(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat


## A colour from the spec becomes a plain material. A material from the spec is used as it is.
static func _material_of(value: Variant) -> Material:
	if value is Material:
		return value
	return material_for(value)


## Joins the many small meshes under a node into one per material and area, which draws far faster.
## Labels, lights and bodies stay as they are. Call it once the node is complete.
static func merge_meshes(home: Node3D, cell: float = 60.0) -> void:
	var groups: Dictionary = {}
	_collect_meshes(home, Transform3D.IDENTITY, groups, cell)
	for key in groups:
		var g: Dictionary = groups[key]
		var mi := MeshInstance3D.new()
		mi.name = "Merged"
		mi.mesh = (g["st"] as SurfaceTool).commit()
		mi.material_override = g["mat"]
		mi.cast_shadow = g["shadow"]
		home.add_child(mi)


static func _collect_meshes(node: Node3D, xform: Transform3D, groups: Dictionary, cell: float) -> void:
	for child in node.get_children():
		if not child is Node3D or child is PhysicsBody3D or child.has_meta("keep"):
			continue
		var t: Transform3D = xform * (child as Node3D).transform
		_collect_meshes(child, t, groups, cell)
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() != 1 or mi.material_override == null:
			continue
		var key := [mi.material_override, mi.cast_shadow, floori(t.origin.x / cell), floori(t.origin.z / cell), mi.mesh is ArrayMesh]
		if not groups.has(key):
			var st := SurfaceTool.new()
			groups[key] = {"st": st, "mat": mi.material_override, "shadow": mi.cast_shadow}
		(groups[key]["st"] as SurfaceTool).append_from(mi.mesh, 0, t)
		if mi.get_child_count() == 0:
			node.remove_child(mi)
			mi.free()
		else:
			mi.mesh = null
