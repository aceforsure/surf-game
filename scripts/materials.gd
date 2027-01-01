class_name Materials
extends RefCounted
## Procedural materials for the courses: sandstone blocks, mauve stone with red-orange trim stripes,
## wooden planks and a lattice plate
## (the sideways surf face). Textures are generated once in code, so the project needs no
## image files. Cached, so every box that uses a material shares one texture.

const SIZE := 256

static var _cache := {}


## Sandstone: horizontal strata with fine grain. Used for blocks, walls and run-outs.
static func sandstone(tint: Color = Color(0.9, 0.72, 0.52)) -> StandardMaterial3D:
	var key := "sandstone_%s" % tint.to_html()
	if not _cache.has(key):
		_cache[key] = _triplanar(_sandstone_image(tint))
	return _cache[key]


## Sandstone with a warm self-glow. Used for tunnel floors: the roof blocks the sun, so an
## upward face would otherwise take only the blue sky light and read as teal water.
static func sandstone_glow(tint: Color = Color(0.9, 0.72, 0.52), glow: float = 0.35) -> StandardMaterial3D:
	var key := "sandstone_glow_%s_%.2f" % [tint.to_html(), glow]
	if not _cache.has(key):
		var mat := _triplanar(_sandstone_image(tint))
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.85, 0.65)
		mat.emission_texture = mat.albedo_texture
		mat.emission_energy_multiplier = glow
		_cache[key] = mat
	return _cache[key]


## Wood: vertical planks with seams and grain. Used for surf ramps and roofs.
static func wood(tint: Color = Color(0.42, 0.27, 0.15)) -> StandardMaterial3D:
	var key := "wood_%s" % tint.to_html()
	if not _cache.has(key):
		_cache[key] = _triplanar(_wood_image(tint))
	return _cache[key]


## Lattice: white frame with a diagonal mesh. Used on sideways faces, so the surf surface reads clearly.
static func lattice() -> StandardMaterial3D:
	if _cache.has("lattice"):
		return _cache["lattice"]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(_lattice_image())
	mat.roughness = 0.7
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
	_cache["lattice"] = mat
	return mat


## Mauve stone: smooth, faintly mottled, with a few fine scratches. Used for surf ramps, run-outs and roofs
## on Sunny Shore. glow > 0 adds a soft self-light, for roofed run-outs that the sun does not reach.
static func mauve_stone(tint: Color = Color(0.62, 0.54, 0.62), glow: float = 0.0) -> StandardMaterial3D:
	var key := "mauve_%s_%.2f" % [tint.to_html(), glow]
	if not _cache.has(key):
		var mat := _triplanar(_mauve_image(tint))
		if glow > 0.0:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.9, 0.8)
			mat.emission_texture = mat.albedo_texture
			mat.emission_energy_multiplier = glow
		_cache[key] = mat
	return _cache[key]


## Trim stripe: cream stone with red-orange horizontal bands and blue-grey recessed panels between them.
## It is projected in world space, so the bands stay level on every wall, whatever the wall's slope.
## Used for the solid faces of the sideways walls and the tunnel sides on Sunny Shore.
static func trim_stripe() -> StandardMaterial3D:
	if not _cache.has("trim_stripe"):
		var mat := _triplanar(_trim_image())
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.25, 0.25, 0.25)   # one band pattern per 4 m of wall
		_cache["trim_stripe"] = mat
	return _cache["trim_stripe"]


## Lattice with a red-orange frame and a cream inner line, for the sideways-surf faces. Same lattice
## pattern as lattice(), so the surface reads the same. lattice() itself is unchanged for the other maps.
static func lattice_trim() -> StandardMaterial3D:
	if not _cache.has("lattice_trim"):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = ImageTexture.create_from_image(_lattice_trim_image())
		mat.roughness = 0.7
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_cache["lattice_trim"] = mat
	return _cache["lattice_trim"]


static func _triplanar(img: Image) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.85
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_triplanar = true                  # projects the texture from three axes, so boxes need no UVs
	mat.uv1_scale = Vector3(0.12, 0.12, 0.12) # about one texture tile per 8 m
	return mat


static func _noise(freq: float, seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	return n


static func _sandstone_image(tint: Color) -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var fine := _noise(0.09, 11)
	var warp := _noise(0.02, 12)
	for y in SIZE:
		for x in SIZE:
			var f := fine.get_noise_2d(x, y) * 0.5 + 0.5
			var w := warp.get_noise_2d(x, y)
			var strata := 0.5 + 0.5 * sin(float(y) * 0.32 + w * 3.0)
			var shade := 0.8 + 0.14 * strata + 0.1 * f
			img.set_pixel(x, y, Color(tint.r * shade, tint.g * shade, tint.b * shade))
	return img


static func _wood_image(tint: Color) -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var grain := _noise(0.02, 21)
	var fine := _noise(0.12, 22)
	var plank_w := 32
	for y in SIZE:
		for x in SIZE:
			var plank := x / plank_w
			var plank_shade := 0.8 + 0.2 * (float((plank * 37) % 11) / 10.0)
			var streak := grain.get_noise_2d(x * 0.6, y * 0.05) * 0.5 + 0.5
			var f := fine.get_noise_2d(x, y) * 0.5 + 0.5
			var shade := plank_shade * (0.75 + 0.25 * streak) * (0.9 + 0.1 * f)
			if x % plank_w < 2:
				shade *= 0.5   # dark seam between planks
			img.set_pixel(x, y, Color(tint.r * shade, tint.g * shade, tint.b * shade))
	return img


static func _lattice_image() -> Image:
	var n := 128
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	var frame := Color(0.92, 0.9, 0.84)
	var tan := Color(0.74, 0.7, 0.56)
	var mesh := Color(0.32, 0.38, 0.36)
	for y in n:
		for x in n:
			var c := tan
			if x < 8 or y < 8 or x >= n - 8 or y >= n - 8:
				c = frame
			else:
				var a := (x + y) % 16
				var b := posmod(x - y, 16)
				if a < 2 or b < 2:
					c = mesh
			img.set_pixel(x, y, c)
	return img


## Noise with a few octaves, for the mottling of the new textures.
static func _tile_noise(freq: float, seed_value: int) -> FastNoiseLite:
	var n := _noise(freq, seed_value)
	n.fractal_octaves = 3
	return n


## Noise that wraps at the texture edge. The pixel maps onto a torus embedded in 3D (x runs round the
## big circle, y round the small one), so the noise repeats across both edges and the tile has no seam.
## scale sets the size of the torus: larger means finer features.
static func _wrap(n: FastNoiseLite, x: int, y: int, scale: float) -> float:
	var a := TAU * float(x) / float(SIZE)
	var b := TAU * float(y) / float(SIZE)
	var r := scale / 3.0
	var k := scale + r * cos(b)
	return n.get_noise_3d(k * cos(a), k * sin(a), r * sin(b))


## Per-pixel darkening for a few fine scratches: short, thin streaks at a shallow diagonal.
static func _scratch_map(seed_value: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	out.fill(1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for k in 14:
		var start := Vector2(rng.randf() * SIZE, rng.randf() * SIZE)
		var ang := rng.randf_range(0.3, 0.7)
		var dir := Vector2(cos(ang), sin(ang))
		if rng.randf() < 0.5:
			dir.x = -dir.x
		var len_px := rng.randf_range(30.0, 110.0)
		var strength := rng.randf_range(0.82, 0.93)
		for t in int(len_px):
			var p := start + dir * float(t)
			var px := posmod(int(p.x), SIZE)
			var py := posmod(int(p.y), SIZE)
			out[py * SIZE + px] = minf(out[py * SIZE + px], strength)
			out[py * SIZE + posmod(px + 1, SIZE)] = minf(out[py * SIZE + posmod(px + 1, SIZE)], strength)
	return out


## Mauve stone: a tinted base with soft blotches, a fine grain and a few scratches.
static func _mauve_image(tint: Color) -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var blotch := _tile_noise(1.0, 31)
	var grain := _tile_noise(1.0, 32)
	var scratches := _scratch_map(77)
	for y in SIZE:
		for x in SIZE:
			var soft := 0.5 + 0.5 * _wrap(blotch, x, y, 1.4)
			var fine := 0.5 + 0.5 * _wrap(grain, x, y, 8.0)
			var shade := (0.84 + 0.1 * soft + 0.05 * fine) * scratches[y * SIZE + x]
			img.set_pixel(x, y, Color(tint.r * shade, tint.g * shade, tint.b * shade))
	return img


## Trim stripe: rows by height. Red-orange bands sit over cream, with one blue-grey recessed panel
## per 4 m tile. The pattern repeats every tile, and the cream at both ends matches across the seam.
static func _trim_image() -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var grain := _tile_noise(1.0, 41)
	var cream := Color(0.92, 0.84, 0.8)
	var red := Color(0.76, 0.3, 0.16)
	var panel := Color(0.36, 0.46, 0.55)
	for y in SIZE:
		var v := float(y) / float(SIZE)
		var base := cream
		var shade := 1.0
		if (v >= 0.20 and v < 0.235) or (v >= 0.49 and v < 0.525) or (v >= 0.79 and v < 0.825):
			base = red
		elif v >= 0.235 and v < 0.49:
			base = panel
			# The panel is recessed, so its top and bottom edges sit in shade.
			var edge := minf(v - 0.235, 0.49 - v)
			shade = 0.86 + 0.14 * clampf(edge / 0.025, 0.0, 1.0)
		for x in SIZE:
			var f := 0.96 + 0.04 * (0.5 + 0.5 * _wrap(grain, x, y, 8.0))
			img.set_pixel(x, y, base * (shade * f))
	return img


## Lattice with a red-orange frame (4 px) and a cream inner line, over the same diagonal mesh as lattice().
static func _lattice_trim_image() -> Image:
	var n := 128
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	var red := Color(0.82, 0.32, 0.17)
	var cream := Color(0.92, 0.86, 0.82)
	var ground := Color(0.74, 0.64, 0.66)
	var mesh := Color(0.4, 0.5, 0.58)
	for y in n:
		for x in n:
			var c := ground
			var edge := mini(mini(x, y), mini(n - 1 - x, n - 1 - y))
			if edge < 4:
				c = red
			elif edge < 7:
				c = cream
			else:
				var a := (x + y) % 16
				var b := posmod(x - y, 16)
				if a < 2 or b < 2:
					c = mesh
			img.set_pixel(x, y, c)
	return img
