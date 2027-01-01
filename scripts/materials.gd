class_name Materials
extends RefCounted
## Textured materials from art/textures, made once and shared.

const TEX_DIR := "res://art/textures/"

static var _cache: Dictionary = {}


## Wood: vertical planks with seams, grain, knots and a normal map. Used for surf ramps and roofs.
static func wood(tint: Color = Color(0.74, 0.5, 0.3)) -> StandardMaterial3D:
	var key := "wood_%s" % tint.to_html()
	if not _cache.has(key):
		_cache[key] = _pbr("wood", tint, 0.12)
	return _cache[key]


## A texture from res://art/textures, cached. Null (with a warning) if the file is missing, so the
## material then shows only its plain colour.
static func _tex(file: String) -> Texture2D:
	var key := "tex_" + file
	if not _cache.has(key):
		var path := TEX_DIR + file
		var tex: Texture2D = null
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		else:
			push_warning("Missing texture: %s" % path)
		_cache[key] = tex
	return _cache[key]


## Sets a tangent-space normal map on mat, if the file exists.
static func _apply_normal(mat: StandardMaterial3D, file: String) -> void:
	var tex := _tex(file)
	if tex != null:
		mat.normal_enabled = true
		mat.normal_texture = tex
		mat.normal_scale = 1.0


## A triplanar material from an image set: <set_name>_albedo.png, _normal.png and _rough.png.
## The tint multiplies the albedo. It is given in sRGB, like the colours elsewhere, so it is converted
## to linear here.
static func _pbr(set_name: String, tint: Color, uv_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint.srgb_to_linear()
	mat.albedo_texture = _tex(set_name + "_albedo.png")
	_apply_normal(mat, set_name + "_normal.png")
	mat.roughness_texture = _tex(set_name + "_rough.png")
	mat.roughness = 1.0                       # the roughness map sets the value
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true                  # projects the texture from three axes, so boxes need no UVs
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	return mat
