class_name SurferParts
extends RefCounted
## Builds the surfer from generated shapes: tubes (limbs, hair, straps, ribbons), ellipsoids (head, hands,
## feet) and a surfboard. Shapes are grouped by material, one ArrayMesh per material, so one surfer costs a
## handful of draw calls. Materials and textures are made once and shared by every surfer.

## Which way Godot treats a triangle as facing. -1 means clockwise seen from the front (the usual Godot
## convention); +1 means counter-clockwise. Each triangle is turned so that its front follows its normal.
const FRONT_SIGN := -1.0

const SHIRT_RED := Color(0.86, 0.13, 0.11)
const LEAF_GREEN := Color(0.1, 0.46, 0.2)
const HIBISCUS_YELLOW := Color(1.0, 0.86, 0.18)
const HIBISCUS_CORE := Color(0.62, 0.05, 0.12)

const KHAKI := Color(0.76, 0.62, 0.38)

# on Lost Canopy these parts are made of something else
const JUNGLE := {
	"shirt": "j_shirt", "shorts": "j_shorts", "collar": "j_collar", "cream": "hat_dark", "pink": "j_sandal", "pink_dark": "rope",
	"board_pink": "j_board", "board_white": "j_board_line",
}

static var _materials: Dictionary = {}
static var _textures: Dictionary = {}

var head_mode := false          # shapes added while this is true go on layer 2 (the head layer)
var _buckets: Dictionary = {}   # bucket name -> {"mat": String, "head": bool, "st": SurfaceTool}


# ---- Shapes -------------------------------------------------------------------------------------

## A tube along a path of points. radii holds one entry per point: a float for a round section, or a
## Vector2 (across, up) for an oval one. A single entry is used at every point. Closed tubes form a loop.
## uv_scale: u repeats around the tube, v runs along it (uv_scale.y is tiles per metre).
func add_tube(mat: String, points: Array, radii: Array, sides: int, closed: bool = false, cap_start: bool = true, cap_end: bool = true, uv_scale: Vector2 = Vector2.ONE) -> void:
	var n := points.size()
	if n < 2 or sides < 3:
		return
	var st := _surface(mat)
	var rings: Array = []
	var normals: Array = []
	var tangents: Array = []
	var vs := PackedFloat32Array()
	var length := 0.0
	for i in n:
		var p := _pt(points, i)
		if i > 0:
			length += p.distance_to(_pt(points, i - 1))
		vs.append(length * uv_scale.y)
		var t := Vector3.ZERO
		if closed:
			t = _pt(points, (i + 1) % n) - _pt(points, (i - 1 + n) % n)
		elif i == 0:
			t = _pt(points, 1) - p
		elif i == n - 1:
			t = p - _pt(points, n - 2)
		else:
			t = _pt(points, i + 1) - _pt(points, i - 1)
		t = t.normalized()
		var rv := _radius(radii[i] if radii.size() > 1 else radii[0])
		# A frame across the tube: for mostly level runs the sides are horizontal, for near-vertical runs
		# they are taken from the forward axis, so the section never collapses.
		var right: Vector3
		if absf(t.y) < 0.85:
			right = t.cross(Vector3.UP).normalized()
		else:
			right = t.cross(Vector3.FORWARD).normalized()
		var up := right.cross(t).normalized()
		var ring := PackedVector3Array()
		var nring := PackedVector3Array()
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var ca := cos(ang)
			var sa := sin(ang)
			ring.append(p + right * (ca * rv.x) + up * (sa * rv.y))
			nring.append((right * (ca / rv.x) + up * (sa / rv.y)).normalized())
		rings.append(ring)
		normals.append(nring)
		tangents.append(t)

	var segs := n if closed else n - 1
	for i in segs:
		var i2 := (i + 1) % n
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i2]
		var n0: PackedVector3Array = normals[i]
		var n1: PackedVector3Array = normals[i2]
		for j in sides:
			var j2 := (j + 1) % sides
			var u0 := uv_scale.x * float(j) / float(sides)
			var u1 := uv_scale.x * float(j + 1) / float(sides)
			var ta := Vector2(u0, vs[i])
			var tb := Vector2(u1, vs[i])
			var tc := Vector2(u0, vs[i2])
			var td := Vector2(u1, vs[i2])
			_tri(st, r0[j], r0[j2], r1[j2], n0[j], n0[j2], n1[j2], ta, tb, td)
			_tri(st, r0[j], r1[j2], r1[j], n0[j], n1[j2], n1[j], ta, td, tc)

	if cap_start and not closed:
		_cap(st, _pt(points, 0), -(tangents[0] as Vector3), rings[0])
	if cap_end and not closed:
		_cap(st, _pt(points, n - 1), tangents[n - 1], rings[n - 1])


## An ellipsoid with semi-axes radii (x, y, z), centred on center. rings and sides set the detail.
func add_ellipsoid(mat: String, center: Vector3, radii: Vector3, rings: int = 10, sides: int = 14) -> void:
	var st := _surface(mat)
	var grid: Array = []
	var ngrid: Array = []
	for r in rings + 1:
		var phi := PI * float(r) / float(rings)
		var sp := sin(phi)
		var cp := cos(phi)
		var row := PackedVector3Array()
		var nrow := PackedVector3Array()
		for j in sides:
			var th := TAU * float(j) / float(sides)
			var ct := cos(th)
			var sn := sin(th)
			row.append(center + Vector3(radii.x * sp * ct, radii.y * cp, radii.z * sp * sn))
			nrow.append(Vector3(sp * ct / radii.x, cp / radii.y, sp * sn / radii.z).normalized())
		grid.append(row)
		ngrid.append(nrow)
	for r in rings:
		var g0: PackedVector3Array = grid[r]
		var g1: PackedVector3Array = grid[r + 1]
		var n0: PackedVector3Array = ngrid[r]
		var n1: PackedVector3Array = ngrid[r + 1]
		var v0 := float(r) / float(rings)
		var v1 := float(r + 1) / float(rings)
		for j in sides:
			var j2 := (j + 1) % sides
			var ua := float(j) / float(sides)
			var ub := float(j + 1) / float(sides)
			var ta := Vector2(ua, v0)
			var tb := Vector2(ub, v0)
			var tc := Vector2(ua, v1)
			var td := Vector2(ub, v1)
			_tri(st, g0[j], g0[j2], g1[j2], n0[j], n0[j2], n1[j2], ta, tb, td)
			_tri(st, g0[j], g1[j2], g1[j], n0[j], n1[j2], n1[j], ta, td, tc)


## A surfboard lying flat, centred on the origin: 2.1 m long along Z, nose at -Z, tail at +Z, 0.5 m wide at
## most. It has a rounded outline, a little rocker, a stringer down the deck and a fin under the tail.
func add_surfboard(deck: String, stringer: String, fin: String) -> void:
	var half := 1.05
	var rows := 20
	var cols := 4
	var zs: Array = []
	var hws: Array = []
	var tops: Array = []
	var bots: Array = []
	var top_n: Array = []
	var bot_n: Array = []
	var tops_y: Array = []
	for r in rows + 1:
		var z := lerpf(-half, half, float(r) / float(rows))
		var hw := _board_half_width(z, half)
		var ytop := _board_top(z, half)
		var ybot := _board_bottom(z, half)
		var rr := z / half
		var slope_top := 0.07 * rr / half
		var slope_bot := 0.11 * rr / half
		var row_t: Array = []
		var row_b: Array = []
		for k in cols + 1:
			var x := lerpf(-hw, hw, float(k) / float(cols))
			row_t.append(Vector3(x, ytop, z))
			row_b.append(Vector3(x, ybot, z))
		zs.append(z)
		hws.append(hw)
		tops.append(row_t)
		bots.append(row_b)
		tops_y.append(ytop)
		top_n.append(Vector3(0.0, 1.0, -slope_top).normalized())
		bot_n.append(Vector3(0.0, -1.0, slope_bot).normalized())

	var st := _surface(deck)
	var dz := 2.0 * half / float(rows)
	for r in rows:
		var t0: Array = tops[r]
		var t1: Array = tops[r + 1]
		var b0: Array = bots[r]
		var b1: Array = bots[r + 1]
		var nt0: Vector3 = top_n[r]
		var nt1: Vector3 = top_n[r + 1]
		var nb0: Vector3 = bot_n[r]
		var nb1: Vector3 = bot_n[r + 1]
		for k in cols:
			_quad(st, t0[k], t0[k + 1], t1[k + 1], t1[k], nt0, nt0, nt1, nt1)
			_quad(st, b0[k], b0[k + 1], b1[k + 1], b1[k], nb0, nb0, nb1, nb1)
		# Rails down both sides, facing out along the outline's slope.
		var dhw := (float(hws[r + 1]) - float(hws[r])) / dz
		var nr := Vector3(1.0, 0.0, -dhw).normalized()
		var nl := Vector3(-1.0, 0.0, -dhw).normalized()
		_quad(st, t0[cols], t1[cols], b1[cols], b0[cols], nr, nr, nr, nr)
		_quad(st, t0[0], t1[0], b1[0], b0[0], nl, nl, nl, nl)
	# Nose and tail ends.
	var nose_t: Array = tops[0]
	var nose_b: Array = bots[0]
	var tail_t: Array = tops[rows]
	var tail_b: Array = bots[rows]
	for k in cols:
		_quad(st, nose_t[k], nose_t[k + 1], nose_b[k + 1], nose_b[k], Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD)
		_quad(st, tail_t[k], tail_t[k + 1], tail_b[k + 1], tail_b[k], Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK)

	# Stringer: a narrow white strip down the middle of the deck.
	var sg := _surface(stringer)
	for r in rows:
		var za: float = zs[r]
		var zb: float = zs[r + 1]
		var ya: float = float(tops_y[r]) + 0.004
		var yb: float = float(tops_y[r + 1]) + 0.004
		var na: Vector3 = top_n[r]
		var nb: Vector3 = top_n[r + 1]
		_quad(sg, Vector3(-0.02, ya, za), Vector3(0.02, ya, za), Vector3(0.02, yb, zb), Vector3(-0.02, yb, zb), na, na, nb, nb)

	# Fin: a swept plate under the tail, thickened 6 mm each side.
	var fs := _surface(fin)
	var fa := Vector3(0.0, _board_bottom(0.62, half), 0.62)
	var fb := Vector3(0.0, -0.13, 0.84)
	var fc := Vector3(0.0, _board_bottom(0.98, half) + 0.002, 0.98)
	_fin_plate(fs, fa, fb, fc, 0.006)


## Adds every bucket as a MeshInstance3D child of holder. Head buckets go on layer 2 only.
func attach(holder: Node3D) -> void:
	for key in _buckets:
		var b: Dictionary = _buckets[key]
		var st: SurfaceTool = b["st"]
		var mesh := st.commit()
		mesh.surface_set_material(0, SurferParts.material_for(String(b["mat"])))
		var mi := MeshInstance3D.new()
		mi.name = String(key)
		mi.mesh = mesh
		if bool(b["head"]):
			mi.set_layer_mask_value(1, false)
			mi.set_layer_mask_value(2, true)
		holder.add_child(mi)


# ---- Triangles ----------------------------------------------------------------------------------

func _surface(mat: String) -> SurfaceTool:
	if SurferModel.jungle:
		mat = JUNGLE.get(mat, mat)
	var key := mat + ("_head" if head_mode else "")
	if not _buckets.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_buckets[key] = {"mat": mat, "head": head_mode, "st": st}
	return _buckets[key]["st"] as SurfaceTool


## Adds one triangle, turned if needed so that its front faces along the normals a, b and c.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var geo := (b - a).cross(c - a)
	if geo.length_squared() < 1e-14:
		return
	if geo.dot(na + nb + nc) * FRONT_SIGN < 0.0:
		_put(st, a, c, b, na, nc, nb, ua, uc, ub)
	else:
		_put(st, a, b, c, na, nb, nc, ua, ub, uc)


func _put(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	st.set_normal(na)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_normal(nb)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_normal(nc)
	st.set_uv(uc)
	st.add_vertex(c)


## Two triangles a-b-c-d (in that order around the quad), all with the given normals.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	var z := Vector2.ZERO
	_tri(st, a, b, c, na, nb, nc, z, z, z)
	_tri(st, a, c, d, na, nc, nd, z, z, z)


## A flat disc closing one end of a tube. Its normal is nrm, and its rim follows the ring.
func _cap(st: SurfaceTool, centre: Vector3, nrm: Vector3, ring: PackedVector3Array) -> void:
	var m := ring.size()
	var mid := Vector2(0.5, 0.5)
	for j in m:
		var j2 := (j + 1) % m
		var a0 := TAU * float(j) / float(m)
		var a1 := TAU * float(j + 1) / float(m)
		var ua := Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0))
		var ub := Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1))
		_tri(st, centre, ring[j], ring[j2], nrm, nrm, nrm, mid, ua, ub)


## A thin plate: the triangle a-b-c, thickened by half_t each way along X.
func _fin_plate(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, half_t: float) -> void:
	var d := Vector3(half_t, 0.0, 0.0)
	var face := Vector3.RIGHT
	var z := Vector2.ZERO
	_tri(st, a + d, b + d, c + d, face, face, face, z, z, z)
	_tri(st, a - d, c - d, b - d, -face, -face, -face, z, z, z)
	var centre := (a + b + c) / 3.0
	var edges := [[a, b], [b, c], [c, a]]
	for pair in edges:
		var p: Vector3 = pair[0]
		var q: Vector3 = pair[1]
		var e := q - p
		var nrm := Vector3(0.0, e.z, -e.y).normalized()
		if nrm.dot((p + q) * 0.5 - centre) < 0.0:
			nrm = -nrm
		_quad(st, p + d, q + d, q - d, p - d, nrm, nrm, nrm, nrm)


# ---- Board profile ------------------------------------------------------------------------------

static func _board_half_width(z: float, half: float) -> float:
	var t := (z + half) / (2.0 * half)
	return 0.25 * pow(sin(PI * (0.06 + 0.88 * t)), 0.5) * (1.0 - 0.15 * t)


static func _board_top(z: float, half: float) -> float:
	var rr := z / half
	return 0.018 + 0.035 * rr * rr


static func _board_bottom(z: float, half: float) -> float:
	var rr := z / half
	return -0.027 + 0.055 * rr * rr


# ---- Helpers ------------------------------------------------------------------------------------

static func _pt(points: Array, i: int) -> Vector3:
	var v: Vector3 = points[i]
	return v


static func _radius(r: Variant) -> Vector2:
	if r is Vector2:
		var rv: Vector2 = r
		return Vector2(maxf(rv.x, 0.0005), maxf(rv.y, 0.0005))
	var f := maxf(float(r), 0.0005)
	return Vector2(f, f)


# ---- Materials and textures (cached, shared by every surfer) ------------------------------------

static func material_for(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.6
	m.metallic_specular = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match key:
		"skin":
			m.albedo_color = Color(0.87, 0.63, 0.45)
			m.roughness = 0.5
		"eye_white":
			m.albedo_color = Color(0.97, 0.97, 0.95)
			m.roughness = 0.2
		"iris":
			m.albedo_color = Color(0.2, 0.42, 0.55)
			m.roughness = 0.15
			m.metallic_specular = 0.9
		"lips":
			m.albedo_color = Color(0.78, 0.36, 0.32)
			m.roughness = 0.4
		"hair":
			m.albedo_color = Color(0.98, 0.76, 0.28)
			m.roughness = 0.42
			m.metallic_specular = 0.7
		"hair_light":
			m.albedo_color = Color(1.0, 0.85, 0.42)
			m.roughness = 0.36
			m.metallic_specular = 0.8
		"hair_dark":
			m.albedo_color = Color(0.84, 0.56, 0.18)
			m.roughness = 0.5
		"collar":
			m.albedo_color = SHIRT_RED
			m.roughness = 0.7
			m.metallic_specular = 0.3
		"bandana":
			m.albedo_texture = texture_for("bandana")
			m.roughness = 0.7
		"shirt":
			m.albedo_texture = texture_for("hibiscus")
			m.roughness = 0.72
			m.metallic_specular = 0.3
		"shorts":
			m.albedo_texture = texture_for("shorts")
			m.roughness = 0.78
			m.metallic_specular = 0.3
		"cream":
			m.albedo_color = Color(0.98, 0.95, 0.86)
			m.roughness = 0.7
		"pink":
			m.albedo_color = Color(1.0, 0.45, 0.72)
			m.roughness = 0.3
			m.metallic_specular = 0.6
		"pink_dark":
			m.albedo_color = Color(0.93, 0.28, 0.6)
			m.roughness = 0.3
			m.metallic_specular = 0.6
		"board_pink":
			m.albedo_color = Color(1.0, 0.16, 0.44)
			m.roughness = 0.22
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
			m.clearcoat_roughness = 0.15
		"board_white":
			m.albedo_color = Color(0.98, 0.98, 0.94)
			m.roughness = 0.22
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
			m.clearcoat_roughness = 0.15
		"j_shirt":
			m.albedo_texture = texture_for("monstera")
			m.roughness = 0.75
			m.metallic_specular = 0.3
		"j_collar":
			m.albedo_color = Color(0.10, 0.36, 0.20)
			m.roughness = 0.75
		"j_shorts":
			m.albedo_texture = texture_for("khaki")
			m.roughness = 0.85
			m.metallic_specular = 0.25
		"j_sandal":
			m.albedo_color = Color(0.45, 0.27, 0.14)
			m.roughness = 0.7
		"j_board", "j_board_line":
			m.albedo_color = Color(0.22, 0.72, 0.16) if key == "j_board" else Color(1.0, 0.84, 0.20)
			m.roughness = 0.22
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
			m.clearcoat_roughness = 0.15
		"hat":
			m.albedo_color = KHAKI
			m.roughness = 0.9
			m.metallic_specular = 0.2
		"hat_dark":
			m.albedo_color = Color(0.50, 0.36, 0.20)
			m.roughness = 0.9
		"leopard":
			m.albedo_texture = texture_for("leopard")
			m.roughness = 0.8
		"feather":
			m.albedo_color = Color(0.95, 0.10, 0.10)
			m.roughness = 0.5
		"feather_tip":
			m.albedo_color = Color(0.05, 0.55, 0.95)
			m.roughness = 0.5
		"paint":
			m.albedo_color = Color(0.10, 0.55, 0.16)
			m.roughness = 0.6
		"vine":
			m.albedo_color = Color(0.25, 0.42, 0.10)
		"leaf":
			m.albedo_color = Color(0.24, 0.62, 0.14)
			m.roughness = 0.45
		"rope":
			m.albedo_color = Color(0.72, 0.56, 0.34)
			m.roughness = 0.95
		"fin":
			m.albedo_color = Color(1.0, 0.80, 0.12)
			m.roughness = 0.22
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
			m.clearcoat_roughness = 0.15
	_materials[key] = m
	return m


static func texture_for(kind: String) -> Texture2D:
	if not _textures.has(kind):
		var img: Image
		match kind:
			"hibiscus":
				img = _hibiscus_image()
			"bandana":
				img = _bandana_image()
			"monstera":
				img = _monstera_image()
			"khaki":
				img = _khaki_image()
			"leopard":
				img = _leopard_image()
			_:
				img = _shorts_image()
		_textures[kind] = ImageTexture.create_from_image(img)
	return _textures[kind]


## The shirt print: yellow hibiscus flowers with red centres and green leaves on a red ground, tiled.
static func _hibiscus_image() -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(SHIRT_RED)
	var centres: Array[Vector2] = []
	for gy in 4:
		for gx in 4:
			var shift := 32.0 if gy % 2 == 1 else 0.0
			centres.append(Vector2(gx * 64.0 + shift + 32.0, gy * 64.0 + 32.0))
	for i in centres.size():
		var c: Vector2 = centres[i]
		for ang in [0.6, 3.7]:
			var dir := Vector2(cos(ang), sin(ang))
			_leaf(img, c + dir * 27.0, dir)
	for i in centres.size():
		_flower(img, centres[i], 19.0)
	img.generate_mipmaps()
	return img


static func _leaf(img: Image, centre: Vector2, dir: Vector2) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var reach := 21
	for py in range(int(centre.y) - reach, int(centre.y) + reach + 1):
		for px in range(int(centre.x) - reach, int(centre.x) + reach + 1):
			var d := Vector2(px, py) - centre
			var u := d.dot(dir) / 18.0
			var v := d.dot(perp) / 7.0
			if u * u + v * v <= 1.0:
				var col := LEAF_GREEN.darkened(0.25) if absf(v) < 0.12 else LEAF_GREEN
				_paint(img, px, py, col)


static func _flower(img: Image, centre: Vector2, radius: float) -> void:
	var reach := int(ceil(radius)) + 1
	for py in range(int(centre.y) - reach, int(centre.y) + reach + 1):
		for px in range(int(centre.x) - reach, int(centre.x) + reach + 1):
			var d := Vector2(px, py) - centre
			var r := d.length()
			var theta := atan2(d.y, d.x)
			var edge := radius * (0.8 + 0.2 * cos(5.0 * theta))   # five broad petals with shallow notches
			if r > edge:
				continue
			var k := smoothstep(0.08, 0.5, r / edge)
			var col := HIBISCUS_CORE.lerp(HIBISCUS_YELLOW, k)
			if r < radius * 0.13:
				col = Color(0.98, 0.93, 0.62)
			_paint(img, px, py, col)


## The jungle shirt: pale split leaves and small orange flowers on deep green, tiled.
static func _monstera_image() -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(Color(0.05, 0.27, 0.17))
	var tones := [Color(0.30, 0.66, 0.24), Color(0.55, 0.80, 0.30), Color(0.16, 0.50, 0.28)]
	for i in 12:
		var c := Vector2((i % 3) * 85.3 + (42.0 if (i / 3) % 2 == 1 else 0.0) + 30.0, (i / 3) * 64.0 + 30.0)
		var turn := i * 2.1
		var dir := Vector2(cos(turn), sin(turn))
		var side := Vector2(-dir.y, dir.x)
		for py in range(int(c.y) - 42, int(c.y) + 43):
			for px in range(int(c.x) - 42, int(c.x) + 43):
				var d := Vector2(px, py) - c
				var u := d.dot(dir) / 40.0
				var v := d.dot(side) / 40.0
				var half := 0.80 * sqrt(maxf(1.0 - u * u, 0.0)) * (0.62 - 0.30 * u)
				if absf(u) > 1.0 or absf(v) > half:
					continue
				var slot := fposmod(u * 3.2 - absf(v) * 1.6, 1.0)
				if slot < 0.24 and absf(v) > half * 0.34:
					continue
				var col: Color = tones[i % 3]
				_paint(img, px, py, col.lightened(0.25) if absf(v) < 0.035 else col)
	for i in 6:
		var at := Vector2((i % 3) * 85.3 + 70.0, (i / 3) * 128.0 + 92.0)
		for py in range(int(at.y) - 14, int(at.y) + 15):
			for px in range(int(at.x) - 14, int(at.x) + 15):
				var d := Vector2(px, py) - at
				if d.length() < 13.0 * (0.72 + 0.28 * cos(5.0 * atan2(d.y, d.x))):
					_paint(img, px, py, Color(1.0, 0.85, 0.3) if d.length() < 3.5 else Color(1.0, 0.45, 0.12))
	img.generate_mipmaps()
	return img


static func _khaki_image() -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var weave := 0.96 + 0.05 * sin(x * 1.3) * sin(y * 1.3)
			var seam := 0.78 if absi(x - 64) < 2 or y % 64 < 2 else 1.0
			img.set_pixel(x, y, Color(KHAKI.r * weave * seam, KHAKI.g * weave * seam, KHAKI.b * weave * seam))
	img.generate_mipmaps()
	return img


static func _leopard_image() -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color(0.93, 0.66, 0.26))
	for i in 20:
		var c := Vector2(fposmod(i * 47.0, 128.0), fposmod(i * 29.0 + (i % 4) * 8.0, 128.0))
		for py in range(int(c.y) - 11, int(c.y) + 12):
			for px in range(int(c.x) - 11, int(c.x) + 12):
				var d := Vector2(px, py) - c
				var r := d.length() + 1.6 * sin(atan2(d.y, d.x) * 3.0 + i)
				if r < 9.5:
					_paint(img, px, py, Color(0.72, 0.42, 0.14) if r < 5.0 else Color(0.20, 0.11, 0.05))
	img.generate_mipmaps()
	return img


## The bandana print: white dots on red, in a staggered grid, tiled.
static func _bandana_image() -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color(0.9, 0.12, 0.1))
	for gy in 4:
		for gx in 4:
			var cx := gx * 32 + (16 if gy % 2 == 1 else 0) + 8
			var cy := gy * 32 + 8
			for py in range(cy - 5, cy + 6):
				for px in range(cx - 5, cx + 6):
					if Vector2(px - cx, py - cy).length() <= 4.0:
						_paint(img, px, py, Color(0.98, 0.95, 0.88))
	img.generate_mipmaps()
	return img


## The boardshorts print: orange with darker diagonal stripes, tiled.
static func _shorts_image() -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var base := Color(0.99, 0.53, 0.13)
	var stripe := Color(0.86, 0.34, 0.08)
	for y in 128:
		for x in 128:
			img.set_pixel(x, y, stripe if posmod(x + y, 32) < 8 else base)
	img.generate_mipmaps()
	return img


static func _paint(img: Image, x: int, y: int, col: Color) -> void:
	img.set_pixel(posmod(x, img.get_width()), posmod(y, img.get_height()), col)
