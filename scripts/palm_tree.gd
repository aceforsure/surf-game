class_name PalmTree
extends RefCounted
## Procedural palm tree for the stylised beach. Visual only: nothing gets collision.
## All randomness comes from the RandomNumberGenerator passed in, so a given seed always produces the same palm.
##
## Trunk: one bent, tapering tube with ringed bark (leaf-scar ridges with darker grooves) and a root flare.
## Crown: 9 to 11 arching fronds. Each frond is a curved spine with leaflets on both sides, and each leaflet is a
## folded blade with a light top face and a darker underside, so the frond reads two-tone from any angle.
## Coconuts hang in a small cluster under the crown. Two nodes hold the palm's parts: Trunk and Crown.

const TRUNK_RINGS := 18          # cross-sections along the trunk
const TRUNK_SIDES := 10          # sides of each cross-section
const TRUNK_BASE_RADIUS := 0.3
const TRUNK_TOP_RADIUS := 0.13
const SCARS := 12                # leaf-scar ridges along the trunk
const BARK_DARK := Color(0.42, 0.28, 0.17)
const BARK_LIGHT := Color(0.7, 0.54, 0.36)

const LEAFLETS := 10             # leaflets on each side of a frond
const RISE := 0.25               # the spine's initial upward slope
const LEAF_EPS := 0.012          # m: the two faces of a leaflet sit this far apart
const FROND_TOP := Color(0.42, 0.9, 0.3)
const FROND_UNDER := Color(0.1, 0.42, 0.2)

const COCONUT_RADIUS := 0.12
const COCONUT_COLORS := [Color(0.42, 0.27, 0.14), Color(0.35, 0.22, 0.12)]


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
	# Extra detail draws from its own generator, seeded from this palm, so the main rng sequence stays simple.
	var detail := RandomNumberGenerator.new()
	detail.seed = int(lean_angle * 100000.0) + int(height * 1000.0)
	_build_fronds(crown, rng, detail)
	_build_coconuts(crown, rng, detail)
	return palm


## Trunk centreline: rises straight up and bends by `lean` at the top (quadratic in t).
static func _bend(t: float, height: float, lean: Vector3) -> Vector3:
	return Vector3(0.0, height * t, 0.0) + lean * t * t


static func _bend_tangent(t: float, height: float, lean: Vector3) -> Vector3:
	return Vector3(0.0, height, 0.0) + lean * (2.0 * t)


static func _build_trunk(trunk: Node3D, height: float, lean: Vector3) -> void:
	var pts: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	var cols: Array[Color] = []
	for i in TRUNK_RINGS + 1:
		var t := float(i) / TRUNK_RINGS
		var centre := _bend(t, height, lean)
		var tangent := _bend_tangent(t, height, lean).normalized()
		var side := tangent.cross(Vector3.FORWARD).normalized()
		var bin := tangent.cross(side).normalized()
		# Ridges at the leaf scars, grooves between them; the root flares out at the base.
		var ridge := pow(absf(sin(PI * t * SCARS)), 10.0)
		var radius := lerpf(TRUNK_BASE_RADIUS, TRUNK_TOP_RADIUS, t) * (1.0 + 0.35 * exp(-t * 14.0)) * (1.0 + 0.05 * ridge)
		var col := BARK_DARK.lerp(BARK_LIGHT, 0.2 + 0.7 * ridge)
		for j in TRUNK_SIDES:
			var ang := TAU * float(j) / TRUNK_SIDES
			var dir := side * cos(ang) + bin * sin(ang)
			pts.append(centre + dir * radius)
			nrm.append(dir)
			cols.append(col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := TRUNK_SIDES
	for i in TRUNK_RINGS:
		for j in s:
			var a := i * s + j
			var b := i * s + (j + 1) % s
			var c := (i + 1) * s + (j + 1) % s
			var d := (i + 1) * s + j
			_smooth_tri(st, pts, nrm, cols, a, b, c)
			_smooth_tri(st, pts, nrm, cols, a, c, d)

	var mi := MeshInstance3D.new()
	mi.name = "TrunkMesh"
	mi.mesh = st.commit()
	mi.material_override = PropKit.vertex_mat(true, 0.9)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	trunk.add_child(mi)


## A triangle with per-vertex normals. Its winding is chosen so it faces the way its normals point.
static func _smooth_tri(st: SurfaceTool, pts: Array[Vector3], nrm: Array[Vector3], cols: Array[Color], a: int, b: int, c: int) -> void:
	var avg: Vector3 = nrm[a] + nrm[b] + nrm[c]
	var pa: Vector3 = pts[a]
	var pb: Vector3 = pts[b]
	var pc: Vector3 = pts[c]
	var order := [a, b, c]
	if (pb - pa).cross(pc - pa).dot(avg) < 0.0:
		order = [a, c, b]
	for k in order:
		st.set_normal(nrm[k])
		st.set_color(cols[k])
		st.add_vertex(pts[k])


static func _build_fronds(crown: Node3D, rng: RandomNumberGenerator, detail: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := int(rng.randf_range(9.0, 12.0))   # 9, 10 or 11 fronds
	for i in count:
		var length := rng.randf_range(2.9, 3.6)
		var droop := rng.randf_range(0.35, 0.6)
		var yaw := TAU * float(i) / count + rng.randf_range(-0.12, 0.12)
		_frond(st, Basis(Vector3.UP, yaw), length, droop, detail)
	var mi := MeshInstance3D.new()
	mi.name = "Fronds"
	mi.mesh = st.commit()
	mi.material_override = PropKit.vertex_mat(true, 0.6)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	crown.add_child(mi)


## One frond, built in its own frame (spine along +X, leaflets out to either side of +Z), then turned by frame.
static func _frond(st: SurfaceTool, frame: Basis, length: float, droop: float, detail: RandomNumberGenerator) -> void:
	var tint := detail.randf_range(0.9, 1.08)
	var top_col := Color(FROND_TOP.r * tint, FROND_TOP.g * tint, FROND_TOP.b * tint)
	var under_col := Color(FROND_UNDER.r * tint, FROND_UNDER.g * tint, FROND_UNDER.b * tint)
	for s_idx in 2:
		var side := 1.0 if s_idx == 0 else -1.0
		for k in LEAFLETS:
			var s := lerpf(0.12, 0.95, float(k) / float(LEAFLETS - 1))
			var origin := _spine(s, length, droop)
			var tangent := _spine_tangent(s, length, droop).normalized()
			var taper := sin(PI * clampf(0.15 + 0.85 * s, 0.0, 1.0))
			var blade := length * 0.42 * taper * detail.randf_range(0.9, 1.08)
			var dir := (tangent * 0.45 + Vector3(0.0, 0.0, side) * 0.9 + Vector3.DOWN * detail.randf_range(0.3, 0.7)).normalized()
			var across := dir.cross(Vector3.UP).normalized()
			var normal := across.cross(dir).normalized()
			# Three points along the blade: base, middle and tip. The edges dip below the midrib (a V fold).
			var left: Array[Vector3] = []
			var right: Array[Vector3] = []
			for m in 3:
				var u := 0.5 * float(m)
				var c := origin + dir * (blade * u) + Vector3.DOWN * (blade * 0.4 * u * u)
				var w := blade * 0.2 * sin(PI * (0.1 + 0.9 * u))
				var fold := Vector3.DOWN * (w * 0.2)
				left.append(c - across * (w * 0.5) + fold)
				right.append(c + across * (w * 0.5) + fold)
			for face in 2:
				var face_sign := 1.0 if face == 0 else -1.0
				var n := normal * face_sign
				var off := n * LEAF_EPS
				var col := top_col if face == 0 else under_col
				for m in 2:
					var a := frame * (left[m] + off)
					var b := frame * (right[m] + off)
					var c2 := frame * (right[m + 1] + off)
					var d := frame * (left[m + 1] + off)
					PropKit.tri_facing(st, a, b, c2, frame * n, col)
					PropKit.tri_facing(st, a, c2, d, frame * n, col)


## A point along the frond spine, s = 0 at the base and 1 at the tip: it rises a little, then droops.
static func _spine(s: float, length: float, droop: float) -> Vector3:
	return Vector3(length * s, length * (RISE * s - droop * s * s), 0.0)


static func _spine_tangent(s: float, length: float, droop: float) -> Vector3:
	return Vector3(length, length * (RISE - 2.0 * droop * s), 0.0)


static func _build_coconuts(crown: Node3D, rng: RandomNumberGenerator, detail: RandomNumberGenerator) -> void:
	var spots: Array[Vector3] = []
	for i in 3:
		var angle := TAU * float(i) / 3.0 + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(0.12, 0.2)
		spots.append(Vector3(cos(angle) * r, -0.2 - rng.randf_range(0.0, 0.1), sin(angle) * r))
	# A fourth nut tucked in beside the first, so the cluster reads as a bunch.
	spots.append(spots[0] + Vector3(detail.randf_range(-0.1, 0.1), -0.08, detail.randf_range(-0.1, 0.1)))
	var sphere := SphereMesh.new()
	sphere.radius = COCONUT_RADIUS
	sphere.height = COCONUT_RADIUS * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	for i in spots.size():
		var mi := MeshInstance3D.new()
		mi.name = "Coconut%d" % i
		mi.mesh = sphere
		mi.material_override = PropKit.mat(COCONUT_COLORS[i % COCONUT_COLORS.size()], 0.7)
		mi.position = spots[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		crown.add_child(mi)
