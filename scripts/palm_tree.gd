class_name PalmTree
extends RefCounted
## Procedural palm tree for the stylised beach. Visual only: nothing gets collision.
## All randomness comes from the RandomNumberGenerator passed in, so a given seed
## always produces the same palm.

const TRUNK_SEGMENTS := 10
const TRUNK_BASE_RADIUS := 0.28
const TRUNK_TOP_RADIUS := 0.14
const TRUNK_COLOR := Color(0.55, 0.4, 0.25)

const FROND_SEGMENTS := 8
const FROND_BASE_WIDTH := 0.25
const FROND_RISE := 0.3        # initial upward slope of the spine at the base
const FROND_FOLD := 0.6        # how far the leaf halves drop below the spine (V-fold)
const FROND_COLOR_A := Color(0.22, 0.62, 0.28)
const FROND_COLOR_B := Color(0.3, 0.7, 0.32)

const COCONUT_RADIUS := 0.13
const COCONUT_COLOR := Color(0.35, 0.22, 0.12)


## Builds a palm at `base` (metres) under `parent` and returns the "Palm" root node.
static func build(parent: Node3D, base: Vector3, height: float, rng: RandomNumberGenerator) -> Node3D:
	var palm := Node3D.new()
	palm.name = "Palm"
	palm.position = base
	parent.add_child(palm)

	# Lean direction and amount both come from rng.
	var lean_angle := rng.randf_range(0.0, TAU)
	var lean_amount := rng.randf_range(1.0, 2.5)
	var lean := Vector3(cos(lean_angle), 0.0, sin(lean_angle)) * lean_amount

	var trunk := Node3D.new()
	trunk.name = "Trunk"
	palm.add_child(trunk)
	_build_trunk(trunk, height, lean)

	var crown := Node3D.new()
	crown.name = "Crown"
	crown.position = _bend(1.0, height, lean)
	palm.add_child(crown)
	_build_fronds(crown, rng)
	_build_coconuts(crown, rng)
	return palm


## Trunk centreline: rises straight up and bends by `lean` at the top (quadratic in t).
static func _bend(t: float, height: float, lean: Vector3) -> Vector3:
	return Vector3(0.0, height * t, 0.0) + lean * t * t


static func _build_trunk(trunk: Node3D, height: float, lean: Vector3) -> void:
	for i in TRUNK_SEGMENTS:
		var t0 := float(i) / TRUNK_SEGMENTS
		var t1 := float(i + 1) / TRUNK_SEGMENTS
		var p0 := _bend(t0, height, lean)
		var p1 := _bend(t1, height, lean)

		var cyl := CylinderMesh.new()
		cyl.bottom_radius = lerpf(TRUNK_BASE_RADIUS, TRUNK_TOP_RADIUS, t0)
		cyl.top_radius = lerpf(TRUNK_BASE_RADIUS, TRUNK_TOP_RADIUS, t1)
		cyl.height = p0.distance_to(p1) * 1.1  # slight overlap hides the joints
		cyl.radial_segments = 8
		cyl.rings = 1
		cyl.material = _material(TRUNK_COLOR, false)

		var seg := MeshInstance3D.new()
		seg.name = "TrunkSegment%d" % i
		seg.mesh = cyl
		# CylinderMesh runs along local Y, so rotate Y onto the segment direction.
		var dir := (p1 - p0).normalized()
		seg.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (p0 + p1) * 0.5)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		trunk.add_child(seg)


static func _build_fronds(crown: Node3D, rng: RandomNumberGenerator) -> void:
	var count := clampi(int(rng.randf_range(7.0, 10.0)), 7, 9)
	for i in count:
		var length := rng.randf_range(2.6, 3.4)
		var droop := rng.randf_range(0.4, 0.6)
		var yaw := TAU * float(i) / count + rng.randf_range(-0.15, 0.15)
		var color: Color = FROND_COLOR_B if i % 2 == 1 else FROND_COLOR_A

		var mi := MeshInstance3D.new()
		mi.name = "Frond%d" % i
		mi.mesh = _frond_mesh(length, droop)
		mi.material_override = _material(color, true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.rotation = Vector3(0.0, yaw, 0.0)  # spine runs along local +X, turned around the crown
		crown.add_child(mi)


## Spine point at s (0 = base, 1 = tip): rises slightly, then droops under gravity.
static func _spine_point(s: float, length: float, droop: float) -> Vector3:
	return Vector3(length * s, length * (FROND_RISE * s - droop * s * s), 0.0)


static func _frond_mesh(length: float, droop: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left: Array[Vector3] = []
	var spine: Array[Vector3] = []
	var right: Array[Vector3] = []
	for k in FROND_SEGMENTS + 1:
		var s := float(k) / FROND_SEGMENTS
		var c := _spine_point(s, length, droop)
		var half := FROND_BASE_WIDTH * 0.5 * (1.0 - s)  # width tapers to a point
		var drop := FROND_FOLD * half                   # leaf halves sit below the ridge
		left.append(c + Vector3(0.0, -drop, -half))
		spine.append(c)
		right.append(c + Vector3(0.0, -drop, half))
	for k in FROND_SEGMENTS:
		# Left half, then right half, each split into two triangles around the spine.
		_tri(st, left[k], spine[k], left[k + 1])
		_tri(st, spine[k], spine[k + 1], left[k + 1])
		_tri(st, spine[k], right[k], spine[k + 1])
		_tri(st, right[k], right[k + 1], spine[k + 1])
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _build_coconuts(crown: Node3D, rng: RandomNumberGenerator) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = COCONUT_RADIUS
	sphere.height = COCONUT_RADIUS * 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	sphere.material = _material(COCONUT_COLOR, false)
	for i in 3:
		var angle := TAU * float(i) / 3.0 + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(0.12, 0.2)
		var mi := MeshInstance3D.new()
		mi.name = "Coconut%d" % i
		mi.mesh = sphere
		mi.position = Vector3(cos(angle) * r, -0.2 - rng.randf_range(0.0, 0.1), sin(angle) * r)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		crown.add_child(mi)


static func _material(color: Color, double_sided: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
