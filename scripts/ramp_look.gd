class_name RampLook
extends RefCounted
## What the ramps look like: painted decks, rounded rails, timber legs down to the sand, and big A / D
## signs on the first few. Collision comes from SurfCourse, so nothing here affects how it rides.

const RAIL := 0.16
const RAIL_SIDES := 10
const LEG := 0.20
const SIGNED_RAMPS := 4       # the first ramps carry a sign with the key to hold

const ORANGE := {"paint": Color(1.0, 0.33, 0.06), "paint_low": Color(0.93, 0.07, 0.20), "stripe": Color(1.0, 0.66, 0.10), "rail": Color(1.0, 0.86, 0.35)}
const TEAL := {"paint": Color(0.0, 0.58, 0.66), "paint_low": Color(0.04, 0.22, 0.62), "stripe": Color(0.10, 0.80, 0.70), "rail": Color(0.45, 0.95, 0.88)}


static func build(root: Node3D, ramp: Dictionary) -> void:
	var home := Node3D.new()
	home.name = "RampLook%d" % (int(ramp["index"]) + 1)
	root.add_child(home)
	var look: Dictionary = ORANGE if float(ramp["side"]) > 0.0 else TEAL
	var frames: Array = ramp["frames"]
	var face: float = ramp["face"]
	var is_frame: bool = ramp["kind"] == "frame"

	var rows: Array[PackedVector3Array] = []
	for f in frames:
		rows.append(SurfCourse.section(f, ramp))
	_add(home, _sheet(frames, rows, 0, 1, face), _paint(look, face, 1.0))
	if is_frame:
		_add(home, _sheet(frames, rows, 2, 1, face), _paint(look, face, 0.0))
	else:
		_add(home, _sheet(frames, rows, 3, 2, face), _timber())
		_add(home, _sheet(frames, rows, 0, 3, 0.5), _timber())
		_add(home, _sheet(frames, rows, 2, 1, 0.5), _timber())
	_add(home, _caps(rows), _paint(look, face, 0.0))
	_add(home, _tube(rows, 1), _rail(look["rail"]))
	_add(home, _tube(rows, 0), _rail(Color(1.0, 0.98, 0.94)))
	if is_frame:
		_add(home, _tube(rows, 2), _rail(Color(1.0, 0.98, 0.94)))
	_legs(home, ramp, rows)
	if int(ramp["index"]) < SIGNED_RAMPS:
		_sign(home, ramp, look)
	MapKit.merge_meshes(home, 1000.0)


static func _add(home: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	home.add_child(mi)
	return mi


static func _paint(look: Dictionary, face: float, marks: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ramp.gdshader") as Shader
	m.set_shader_parameter("noise", Island.noise_tex())
	m.set_shader_parameter("paint", look["paint"])
	m.set_shader_parameter("paint_low", look["paint_low"])
	m.set_shader_parameter("stripe", look["stripe"])
	m.set_shader_parameter("face_m", face)
	m.set_shader_parameter("marks", marks)
	return m


static func _timber() -> StandardMaterial3D:
	return Materials.wood(Color(0.72, 0.56, 0.42))


static func _rail(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.22
	m.clearcoat_enabled = true
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.10
	return m


## The surface between outline points a and b, swept along the ramp. UV.x runs from a to b.
static func _sheet(frames: Array, rows: Array[PackedVector3Array], a: int, b: int, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rows.size():
		var pa: Vector3 = rows[i][a]
		var pb: Vector3 = rows[i][b]
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 1, rows.size() - 1)
		var along := (((rows[i1][a] as Vector3) + rows[i1][b]) - ((rows[i0][a] as Vector3) + rows[i0][b])).normalized()
		var across := (pb - pa).normalized()
		var n := across.cross(along).normalized()
		# outward is away from the middle of the cross-section
		var mid := Vector3.ZERO
		for p in rows[i]:
			mid += p
		mid /= (rows[i] as PackedVector3Array).size()
		if n.dot((pa + pb) * 0.5 - mid) < 0.0:
			n = -n
		for k in 2:
			st.set_normal(n)
			st.set_uv(Vector2(float(k), float(frames[i]["at"])))
			st.set_tangent(Plane(across, 1.0))
			st.add_vertex(pa if k == 0 else pb)
	for i in rows.size() - 1:
		var q := i * 2
		for k in [q, q + 1, q + 2, q + 1, q + 3, q + 2]:
			st.add_index(k)
	var mesh := st.commit()
	return _face_outward(mesh)


## Godot draws the side whose corners run clockwise. Flip the order where it disagrees with the normal.
static func _face_outward(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]])
		if c.dot(n[idx[t]]) > 0.0:
			var keep := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = keep
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _caps(rows: Array[PackedVector3Array]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end in [0, rows.size() - 1]:
		var row: PackedVector3Array = rows[end]
		var other: PackedVector3Array = rows[1 if end == 0 else rows.size() - 2]
		var n := (row[0] - other[0]).normalized()
		for t in range(1, row.size() - 1):
			var tri: Array[Vector3] = [row[0], row[t], row[t + 1]]
			if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n) > 0.0:
				tri = [row[0], row[t + 1], row[t]]
			for p in tri:
				st.set_normal(n)
				st.set_uv(Vector2((p.y - row[0].y) / maxf(row[1].y - row[0].y, 0.1), Vector2(p.x - row[0].x, p.z - row[0].z).length()))
				st.set_tangent(Plane(Vector3.UP.cross(n).normalized(), 1.0))
				st.add_vertex(p)
	return st.commit()


## A rounded rail along one corner of the outline.
static func _tube(rows: Array[PackedVector3Array], corner: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rows.size():
		var p: Vector3 = rows[i][corner]
		var t := ((rows[mini(i + 1, rows.size() - 1)][corner] as Vector3) - rows[maxi(i - 1, 0)][corner]).normalized()
		var x := t.cross(Vector3.UP).normalized()
		var y := x.cross(t).normalized()
		for s in RAIL_SIDES:
			var a := TAU * s / RAIL_SIDES
			var d := x * cos(a) + y * sin(a)
			st.set_normal(d)
			# the rail hugs the edge from below, so its top is level with the deck and never looks like a bump
			st.add_vertex(p - y * RAIL * 0.75 + d * RAIL)
	for i in rows.size() - 1:
		for s in RAIL_SIDES:
			var a := i * RAIL_SIDES + s
			var b := i * RAIL_SIDES + (s + 1) % RAIL_SIDES
			for k in [a, b, a + RAIL_SIDES, b, b + RAIL_SIDES, a + RAIL_SIDES]:
				st.add_index(k)
	return _face_outward(st.commit())


## Timber legs from the ramp's corners into the sand, in pairs with a cross-brace.
static func _legs(home: Node3D, ramp: Dictionary, rows: Array[PackedVector3Array]) -> void:
	var mat := _timber()
	var is_frame: bool = ramp["kind"] == "frame"
	var step := 3
	for i in range(1, rows.size() - 1, step):
		var row: PackedVector3Array = rows[i]
		var inner := row[0].lerp(row[1], 0.06)
		var outer := row[2].lerp(row[1], 0.06) if is_frame else row[1].lerp(row[0], 0.10)
		var feet: Array = []
		for p: Vector3 in [inner, outer]:
			var top: Vector3 = p + Vector3.DOWN * 0.35
			var foot := Island.on_ground(p.x, p.z) + Vector3.DOWN * 0.5
			if top.y - foot.y > 0.6:
				_beam(home, top, foot, LEG, mat)
				feet.append([top, foot])
		if feet.size() == 2:
			var a: Vector3 = (feet[0][0] as Vector3).lerp(feet[0][1], 0.35)
			var b: Vector3 = (feet[1][0] as Vector3).lerp(feet[1][1], 0.45 if is_frame else 0.55)
			_beam(home, a, b, LEG * 0.65, mat)


static func _beam(home: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius * 1.12
	c.height = a.distance_to(b)
	c.radial_segments = 10
	c.rings = 1
	var mi := _add(home, c, mat)
	var up := (a - b).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, up, x.cross(up)), (a + b) * 0.5)


## A round board at the ramp's leading end with the key to hold.
static func _sign(home: Node3D, ramp: Dictionary, look: Dictionary) -> void:
	var f: Dictionary = ramp["frames"][0]
	var toward: Vector3 = f["toward"]
	var back := -SurfCourse.dir(f["heading"])
	var at := SurfCourse.face_point(f, ramp["face"], 1.0) + toward * 0.6 + Vector3.UP * 1.7 + back * 0.2
	var basis := Basis(Vector3.UP.cross(back).normalized(), Vector3.UP, back)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.25
	disc.bottom_radius = 1.25
	disc.height = 0.16
	var board := _add(home, disc, _rail(Color(1.0, 0.98, 0.94)))
	board.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), at)
	var disc2 := CylinderMesh.new()
	disc2.top_radius = 1.08
	disc2.bottom_radius = 1.08
	disc2.height = 0.20
	var m := _rail(look["paint"])
	var board2 := _add(home, disc2, m)
	board2.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), at)
	var text := Label3D.new()
	text.text = "D" if float(ramp["side"]) > 0.0 else "A"
	text.font_size = 220
	text.pixel_size = 0.0075
	text.outline_size = 30
	text.outline_modulate = Color(0.1, 0.05, 0.1, 0.85)
	text.transform = Transform3D(basis, at + back * 0.13)
	home.add_child(text)
	_beam(home, at, SurfCourse.face_point(f, ramp["face"], 1.0) + toward * 0.6 + Vector3.DOWN * 0.8, 0.10, _timber())
