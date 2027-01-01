class_name PropKit
extends RefCounted
## Shared look for the beach props (PalmTree, RoomProps, BeachProps, BeachSea): cached materials, small
## procedural textures drawn from code the first time they are used (so no art files ship), and mesh
## builders for the pieces that need more than a box: towel cloth, umbrella canopy, surfboard and the
## volleyball net. Visual only: nothing here has collision. Everything is deterministic.

const WHITE_CLOTH := Color(0.98, 0.98, 0.96)
const RED := Color(0.95, 0.12, 0.18)
const YELLOW := Color(1.0, 0.82, 0.08)
const BLUE := Color(0.1, 0.45, 1.0)
const ORANGE := Color(1.0, 0.5, 0.1)
const SEAM := Color(0.6, 0.6, 0.62)
const NET_DARK := Color(0.15, 0.17, 0.22)
const HANDLE_DARK := Color(0.2, 0.2, 0.22)
## Beach-ball panels, going round the ball: coloured panels alternate with white ones.
const BALL_PANELS := [RED, WHITE_CLOTH, YELLOW, WHITE_CLOTH, BLUE, WHITE_CLOTH, ORANGE, WHITE_CLOTH]

static var _materials: Dictionary = {}
static var _textures: Dictionary = {}


# ---- Materials ----------------------------------------------------------------------------------

## A cached matte material of one flat colour.
static func mat(color: Color, roughness: float = 0.8) -> StandardMaterial3D:
	var key := "flat|%s|%.2f" % [color.to_html(false), roughness]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_materials[key] = m
	return _materials[key]


## A cached material whose colour comes from each vertex (SurfaceTool.set_color).
static func vertex_mat(two_sided: bool = true, roughness: float = 0.8) -> StandardMaterial3D:
	var key := "vertex|%d|%.2f" % [int(two_sided), roughness]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = roughness
		if two_sided:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = m
	return _materials[key]


## A material that shows a texture multiplied by tint. Not cached: each caller gets its own.
static func textured_mat(tex: Texture2D, tint: Color = Color.WHITE, roughness: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The volleyball net's material: an alpha-cut grid of square cells, so the mesh shows through.
static func net_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = net_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	m.uv1_scale = Vector3(36.0, 4.0, 1.0)   # a 9 m by 1 m net in 0.25 m cells
	return m


# ---- Textures (drawn once, then cached) ---------------------------------------------------------

## A towel pattern, 64 by 128 texels, painted in base. pattern: 0 = bands at the ends, 1 = gingham checks,
## 2 = lengthwise stripes. The u axis runs across the towel's width, v along its length.
static func towel_texture(base: Color, pattern: int) -> ImageTexture:
	var key := "towel|%s|%d" % [base.to_html(false), pattern]
	if _textures.has(key):
		return _textures[key]
	var light := base.lerp(WHITE_CLOTH, 0.5)
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		var v := (float(y) + 0.5) / 128.0
		for x in 64:
			var u := (float(x) + 0.5) / 64.0
			var c := base
			if pattern == 0:
				if v < 0.1 or v > 0.9 or (v > 0.44 and v < 0.48) or (v > 0.52 and v < 0.56):
					c = WHITE_CLOTH
			elif pattern == 1:
				if (int(u * 8.0) + int(v * 16.0)) % 2 == 0:
					c = light
			else:
				if int(u * 8.0) % 2 == 1:
					c = WHITE_CLOTH
			img.set_pixel(x, y, c)
	var tex := _finish(img)
	_textures[key] = tex
	return tex


## A beach ball: eight panels round the equator, coloured and white in turn, with dark-ish seams.
## The u axis goes round the ball (SphereMesh UVs), so the panels meet at the poles.
static func ball_texture() -> ImageTexture:
	if _textures.has("ball"):
		return _textures["ball"]
	var img := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 256:
			var across := float(x) / 256.0 * BALL_PANELS.size()
			var panel: Color = BALL_PANELS[int(across) % BALL_PANELS.size()]
			var edge := fposmod(across, 1.0)
			if edge < 0.03 or edge > 0.97:
				panel = panel.lerp(SEAM, 0.7)
			img.set_pixel(x, y, panel)
	var tex := _finish(img)
	_textures["ball"] = tex
	return tex


## One cell of a volleyball net: a dark line along its top and left edges, clear elsewhere.
static func net_texture() -> ImageTexture:
	if _textures.has("net"):
		return _textures["net"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in 64:
		for x in 64:
			if x < 5 or y < 5:
				img.set_pixel(x, y, NET_DARK)
	var tex := _finish(img)
	_textures["net"] = tex
	return tex


## Straw for thatched roofs: pale strokes in a light grey, so the albedo colour tints it.
static func thatch_texture() -> ImageTexture:
	if _textures.has("thatch"):
		return _textures["thatch"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		var phase := rng.randf() * TAU
		for x in 128:
			var stroke := 0.5 + 0.5 * sin(float(x) * 0.55 + float(y) * 0.3 + phase * 0.25)
			var shade := 0.7 + 0.2 * stroke + 0.1 * (rng.randf() - 0.5)
			img.set_pixel(x, y, Color(shade, shade * 0.97, shade * 0.88, 1.0))
	var tex := _finish(img)
	_textures["thatch"] = tex
	return tex


## Pier planks: four boards across the texture, with dark gaps between them and a little grain.
static func deck_texture() -> ImageTexture:
	if _textures.has("deck"):
		return _textures["deck"]
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var wood := Color(0.93, 0.68, 0.42)
	var gap := Color(0.5, 0.31, 0.17)
	for y in 128:
		var v := float(y) / 128.0
		for x in 128:
			var across := float(x) / 32.0
			var plank := int(across)
			var edge := fposmod(across, 1.0)
			var c := shade(wood, 0.95 + 0.05 * sin(v * 70.0 + float(plank) * 2.3))
			if edge < 0.05 or edge > 0.95:
				c = gap
			img.set_pixel(x, y, c)
	var tex := _finish(img)
	_textures["deck"] = tex
	return tex


static func _finish(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A colour scaled by k, keeping its alpha.
static func shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)


# ---- Scene helpers ------------------------------------------------------------------------------

## Adds one mesh under parent at a transform, with a material, and returns it.
static func part(parent: Node3D, part_name: String, mesh: Mesh, xform: Transform3D, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.material_override = material
	mi.transform = xform
	parent.add_child(mi)
	return mi


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func cylinder(top_r: float, bottom_r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bottom_r
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	return m


static func sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	return m


## A loop handle: a thin torus whose ring lies in the XY plane once turned by Basis(RIGHT, PI / 2).
static func handle(ring_radius: float, tube: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = ring_radius - tube
	m.outer_radius = ring_radius + tube
	m.rings = 10
	m.ring_segments = 6
	return m


## A cooler under container (its origin is the floor under the cooler's centre): a box body, a
## lighter lid and a carry loop on top. The loop's lower half is hidden inside the box.
static func add_cooler(container: Node3D, body_colour: Color) -> void:
	part(container, "Body", box(Vector3(0.75, 0.42, 0.45)), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.21, 0.0)), mat(body_colour))
	part(container, "Lid", box(Vector3(0.79, 0.05, 0.49)), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.445, 0.0)), mat(WHITE_CLOTH, 0.5))
	part(container, "Handle", handle(0.12, 0.012), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.47, 0.0)), mat(HANDLE_DARK, 0.5))


## A beach bag under container (its origin is the floor under it): a box body with a loop handle across the top.
static func add_bag(container: Node3D, body_colour: Color, size: Vector3) -> void:
	part(container, "Body", box(size), Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), mat(body_colour, 0.7))
	part(container, "Strap", handle(size.x * 0.25, size.x * 0.03), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, size.y, 0.0)), mat(HANDLE_DARK, 0.6))


# ---- Triangles ----------------------------------------------------------------------------------

## Adds a triangle whose face normal comes from its winding. Use with a two-sided material.
static func flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	tri_facing(st, a, b, c, n.normalized(), col)


## Adds a triangle whose front faces along n. The winding is turned if it points the other way, so a
## surface can carry its own normals (a top face and a underside, say) and still light correctly.
static func tri_facing(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var p := b
	var q := c
	if (b - a).cross(c - a).dot(n) < 0.0:
		p = c
		q = b
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(p)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(q)


# ---- Meshes -------------------------------------------------------------------------------------

## A towel: a flat cloth of size (x across, y thick, z along) with a pillow bulge and a fold near one
## end. Its top is at y = size.y, centred on the origin. UVs run 0..1 across and along, for towel_texture.
static func towel_mesh(size: Vector3) -> ArrayMesh:
	var nu := 6
	var nv := 12
	var verts: Array[Vector3] = []
	for j in nv + 1:
		var v := float(j) / nv
		for i in nu + 1:
			var u := float(i) / nu
			var bulge := 0.02 * sin(PI * u) * sin(PI * v) + 0.03 * exp(-pow((v - 0.9) / 0.05, 2.0)) * (0.6 + 0.4 * sin(PI * u))
			verts.append(Vector3((u - 0.5) * size.x, size.y + bulge, (v - 0.5) * size.z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			for k in [a, a + nu + 2, a + 1, a, a + nu + 1, a + nu + 2]:
				st.set_uv(Vector2(float(k % (nu + 1)) / nu, float(k / (nu + 1)) / nv))
				st.add_vertex(verts[k])
	st.generate_normals()
	return st.commit()


## A beach umbrella canopy: a dome of `gores` panels alternating colours a and b, with a scalloped hem
## (each panel's edge dips between its scallops). The rim lies at y = 0 and the apex at y = height.
static func canopy_mesh(radius: float, height: float, gores: int, a: Color, b: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 3
	var rings := 3
	for g in gores:
		var col: Color = a if g % 2 == 0 else b
		for c in cols:
			for r in rings:
				var p00 := _canopy_point(g + float(c) / cols, float(r) / rings, radius, height, gores)
				var p10 := _canopy_point(g + float(c + 1) / cols, float(r) / rings, radius, height, gores)
				var p01 := _canopy_point(g + float(c) / cols, float(r + 1) / rings, radius, height, gores)
				var p11 := _canopy_point(g + float(c + 1) / cols, float(r + 1) / rings, radius, height, gores)
				flat_tri(st, p00, p10, p11, col)
				flat_tri(st, p00, p11, p01, col)
	return st.commit()


## A point on the canopy: gp is the position in gores (0 to gores), rho the fraction from apex to rim.
static func _canopy_point(gp: float, rho: float, radius: float, height: float, gores: int) -> Vector3:
	var theta := TAU * gp / gores
	var u := fposmod(gp, 1.0)
	var rim := radius * (0.9 + 0.1 * sin(PI * u))
	var rr := rho * rim
	return Vector3(cos(theta) * rr, height * (1.0 - rho * rho), sin(theta) * rr)


## A surfboard, standing along Y: tail at -length/2, nose at +length/2, width along X, thickness along Z
## (the deck faces +Z). A stringer stripe runs down the deck and three fins stand at the tail on the -Z side.
## Colours are per vertex, so use it with vertex_mat().
static func board_mesh(length: float, width: float, thick: float, deck: Color, stringer: Color, fin: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 12
	var ring: Array[Vector2] = []
	for k in steps + 1:
		var t := float(k) / steps
		ring.append(Vector2(_board_half_width(t, width), -length * 0.5 + length * t))
	for k in range(steps - 1, 0, -1):
		var t2 := float(k) / steps
		ring.append(Vector2(-_board_half_width(t2, width), -length * 0.5 + length * t2))
	var h := thick * 0.5
	var centre_top := Vector3(0.0, 0.0, h)
	var centre_bot := Vector3(0.0, 0.0, -h)
	var n := ring.size()
	for i in n:
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		var at := Vector3(a.x, a.y, h)
		var bt := Vector3(b.x, b.y, h)
		var ab := Vector3(a.x, a.y, -h)
		var bb := Vector3(b.x, b.y, -h)
		flat_tri(st, centre_top, at, bt, deck)
		flat_tri(st, centre_bot, bb, ab, deck)
		flat_tri(st, at, ab, bb, deck)
		flat_tri(st, at, bb, bt, deck)
	# Stringer: a dark strip down the middle of the deck.
	var sy0 := -length * 0.5 + 0.12
	var sy1 := length * 0.5 - 0.12
	var sw := 0.025
	var z := h + 0.003
	var s00 := Vector3(-sw, sy0, z)
	var s01 := Vector3(sw, sy0, z)
	var s10 := Vector3(-sw, sy1, z)
	var s11 := Vector3(sw, sy1, z)
	flat_tri(st, s00, s01, s11, stringer)
	flat_tri(st, s00, s11, s10, stringer)
	# Fins: a big centre fin and two small side fins, all standing out of the -Z face at the tail.
	var face_z := -h + 0.01
	_fin(st, 0.0, -length * 0.5 + 0.02, 0.3, 0.28, 0.012, face_z, fin)
	_fin(st, -width * 0.3, -length * 0.5 + 0.2, 0.2, 0.14, 0.01, face_z, fin)
	_fin(st, width * 0.3, -length * 0.5 + 0.2, 0.2, 0.14, 0.01, face_z, fin)
	return st.commit()


static func _board_half_width(t: float, width: float) -> float:
	return 0.5 * width * pow(sin(PI * clampf(0.04 + 0.92 * t, 0.0, 1.0)), 0.6)


## A thin triangular fin in the YZ plane at x. Its root runs along the board's -Z face (at face_z) from
## y0 for chord metres, and its tip stands height metres out from that face.
static func _fin(st: SurfaceTool, x: float, y0: float, chord: float, height: float, thick: float, face_z: float, col: Color) -> void:
	var p0 := Vector3(x, y0, face_z)
	var p1 := Vector3(x, y0 + chord, face_z)
	var p2 := Vector3(x, y0 + chord * 0.45, face_z - height)
	var d := Vector3(thick, 0.0, 0.0)
	_plate(st, p0, p1, p2, d, col)


## A plate: the triangle a, b, c, thickened by 2d (so it has two faces and three edges).
static func _plate(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	flat_tri(st, a + d, b + d, c + d, col)
	flat_tri(st, a - d, c - d, b - d, col)
	_edge(st, a, b, d, col)
	_edge(st, b, c, d, col)
	_edge(st, c, a, d, col)


static func _edge(st: SurfaceTool, p: Vector3, q: Vector3, d: Vector3, col: Color) -> void:
	flat_tri(st, p + d, q + d, q - d, col)
	flat_tri(st, p + d, q - d, p - d, col)
