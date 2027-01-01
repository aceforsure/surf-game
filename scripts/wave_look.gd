class_name WaveLook
extends RefCounted
## What a wave ramp looks like: one huge breaking wave that rises from the canyon floor. Visual only.
##
## The wave is swept from outlines. Each outline starts in the sand in front, climbs the skirt to the
## bottom edge, follows the surf face exactly as SurfCourse has it, curls over at the lip, and runs down
## the back to the sand behind. Both ends are rounded off. It is all one mesh with one material.

const SUB := 3                    # outlines per cross-section frame, for a lumpy lip
const SKIRT := 7                  # strips from the sand up to the bottom edge, and
const ROLL := 5                   # of those below it, the heap of foam on the sand
const INNER := 8                  # strips under the curl
const TIP := 4                    # round its edge
const OUTER := 5                  # over the top of it
const BACK := 10                  # and down the back
const CAP := 6                    # strips round each end

const CURL := 1.22                # m: radius of the curl
const LIFT := 0.45                # m the lip runs straight up before it curls
const CURL_END := 194.0           # degrees: how far round the lip has fallen. 180 is level, pointing at the rider
const LIP_IN := Vector2(1.0, 15.0)     # m from the start over which the lip grows
const LIP_OUT := 11.0             # m before the end over which it shrinks again
const LIP_LEAST := 0.22           # size of the lip at the very ends
const SINK := 2.2                 # m the wave goes down into the sand
const SPRAY := 56

const BLUE := {"deep": Color(0.0, 0.11, 0.38), "body": Color(0.0, 0.42, 0.74), "bright": Color(0.0, 0.74, 0.70),
	"lip": Color(0.14, 0.92, 0.52), "band_color": Color(0.0, 0.70, 0.86), "foam_color": Color(0.95, 1.0, 1.0)}
const SUNSET := {"deep": Color(0.03, 0.12, 0.38), "body": Color(0.0, 0.44, 0.66), "bright": Color(0.06, 0.76, 0.60),
	"lip": Color(1.0, 0.50, 0.24), "band_color": Color(1.0, 0.39, 0.07), "foam_color": Color(1.0, 0.97, 0.93)}

## One slice across the wave, as the points of its outline. Each point has its foam (r), its light (g),
## whether it is on the surf face (b), how much it bobs (a), and its place on the face.
class Outline:
	var origin: Vector3            # under the reference line, at height 0
	var toward: Vector3            # the level way into the ramp
	var along: Vector3             # the level way ahead
	var at: float                  # metres along the ramp
	var size: float                # of the lip
	var tip: Vector2               # the edge of the lip
	var pts := PackedVector2Array()       # metres into the ramp, height
	var col := PackedColorArray()
	var up := PackedFloat32Array()
	var metres := PackedFloat32Array()    # along the outline, 0 at the bottom edge
	var ahead := PackedFloat32Array()     # metres each point is moved along the ramp, for the rounded ends

	func add(p: Vector2, foam: float, light: float, on_face: float, bob: float, u: float) -> void:
		pts.append(p)
		col.append(Color(clampf(foam, 0.0, 1.0), light, on_face, bob))
		up.append(u)
		ahead.append(0.0)

	func place(j: int) -> Vector3:
		return origin + toward * pts[j].x + Vector3.UP * pts[j].y + along * ahead[j]


## The mesh while it is being put together.
class Water:
	var vertex := PackedVector3Array()
	var normal := PackedVector3Array()
	var tangent := PackedFloat32Array()
	var color := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertex
		arrays[Mesh.ARRAY_NORMAL] = normal
		arrays[Mesh.ARRAY_TANGENT] = tangent
		arrays[Mesh.ARRAY_COLOR] = color
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = index
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


static var _lace: Texture2D
static var _puff: QuadMesh


static func build(home: Node3D, ramp: Dictionary) -> void:
	var lumps := FastNoiseLite.new()
	lumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	lumps.fractal_type = FastNoiseLite.FRACTAL_NONE
	lumps.frequency = 1.0
	lumps.seed = int(ramp["index"])

	var outlines: Array[Outline] = []
	var frames: Array = ramp["frames"]
	for i in frames.size() - 1:
		for k in SUB if i < frames.size() - 2 else SUB + 1:
			outlines.append(_slice(ramp, i, float(k) / SUB))
	var sand := PackedFloat32Array()
	var behind := PackedFloat32Array()
	for o in outlines:
		var low := o.pts[0]
		var ridge := o.pts[o.pts.size() - 1]
		# where the foot comes down depends on how far down the sand is, so look twice
		var first := _ground(o, low.x - 3.5, low.y)
		sand.append(_ground(o, low.x - 1.2 - 0.5 * (low.y - first), low.y))
		behind.append(clampf(_ground(o, ridge.x + 0.9 * (ridge.y - low.y + 6.0), low.y), low.y - 15.0, ridge.y - 3.0))
	sand = _smooth(sand)
	behind = _smooth(behind)
	for i in outlines.size():
		_outline(outlines[i], ramp, sand[i], behind[i], lumps)
	# the patterns on the lip and the back follow its broad shape, not every lump
	for j in range(ROLL + SKIRT + SurfCourse.WAVE_POINTS + 1, outlines[0].pts.size()):
		var column := PackedFloat32Array()
		for o in outlines:
			column.append(o.metres[j])
		column = _smooth(column)
		for i in outlines.size():
			outlines[i].metres[j] = column[i]

	var water := Water.new()
	var side: float = ramp["side"]
	var split := ROLL + SKIRT                       # the corner between the skirt and the face is a sharp one
	var last := outlines[0].pts.size() - 1
	_sweep(water, outlines, 0, split, side, 0)
	_sweep(water, outlines, split + 1, last, side, SurfCourse.WAVE_POINTS - 1)
	_sweep(water, _end(outlines[0], -1.0), 0, last, side, 0)
	_sweep(water, _end(outlines[-1], 1.0), 0, last, side, 0)
	var mi := RampLook._add(home, water.mesh(), _water(ramp))
	mi.name = "Wave"
	_spray(home, outlines)


## The frame of an outline at a share k of the way from frame i to the next, holding just the face. It is
## straight between the frames, as the collision is.
static func _slice(ramp: Dictionary, i: int, k: float) -> Outline:
	var a: Dictionary = ramp["frames"][i]
	var b: Dictionary = ramp["frames"][i + 1]
	var face: float = ramp["face"]
	var ref := (a["ref"] as Vector3).lerp(b["ref"], k)
	var o := Outline.new()
	o.origin = Vector3(ref.x, 0.0, ref.z)
	o.toward = (a["toward"] as Vector3).lerp(b["toward"], k)
	o.along = SurfCourse.dir(lerpf(a["heading"], b["heading"], k))
	o.at = lerpf(a["at"], b["at"], k)
	for j in SurfCourse.WAVE_POINTS:
		var u := float(j) / (SurfCourse.WAVE_POINTS - 1)
		var pa := SurfCourse.face_point(a, face, lerpf(a["low"], a["top"], u))
		var pb := SurfCourse.face_point(b, face, lerpf(b["low"], b["top"], u))
		o.pts.append(Vector2(
			lerpf((pa - (a["ref"] as Vector3)).dot(a["toward"]), (pb - (b["ref"] as Vector3)).dot(b["toward"]), k),
			lerpf(pa.y, pb.y, k)))
	return o


## Evens out a row of values over about 4 m along the wave.
static func _smooth(row: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in row.size():
		var sum := 0.0
		for k in range(-4, 5):
			sum += row[clampi(i + k, 0, row.size() - 1)]
		out.append(sum / 9.0)
	return out


## Draws the whole outline round the face: sand, skirt, face, lip and back. sand and behind are the
## height of the ground in front and at the back.
static func _outline(o: Outline, ramp: Dictionary, sand: float, behind: float, lumps: FastNoiseLite) -> void:
	var face: float = ramp["face"]
	var at := o.at
	var curve := o.pts
	var n := curve.size()
	o.pts = PackedVector2Array()
	var low := curve[0]
	var ridge := curve[n - 1]

	# the sand in front, a heap of foam on it, and the skirt up to the bottom edge
	var wide := lumps.get_noise_2d(at * 0.16, 3.0)
	var drop := low.y - sand
	var foot_x := low.x - 0.45 * drop
	var heap := clampf(drop * 0.14, 0.4, 1.0) * (1.0 + 0.35 * wide)
	for j in ROLL:
		var q := float(j) / ROLL
		var turn := lerpf(-0.5, 2.3, q)
		var bump := 1.0 + 0.42 * lumps.get_noise_2d(at * 0.5, 20.0 + q * 2.2)
		o.add(Vector2(foot_x - heap * (0.9 + 1.15 * cos(turn)) * bump, sand + heap * (1.15 * sin(turn) * bump) - (SINK if j == 0 else 0.0)), 1.0, 0.45, 0.0, 0.5, 0.0)
	for j in SKIRT + 1:
		var t := 1.0 - float(j) / SKIRT                 # 1 at the sand, 0 at the edge
		var x := low.x - drop * (0.20 * t + 0.25 * t * t * t)
		var wet := maxf(smoothstep(0.55, 1.0, t) * 1.1, 1.0 - t * 3.4)
		o.add(Vector2(x, low.y - (drop - heap * 0.6) * t), wet, 0.20 * (1.0 - t), 0.0, 0.25 * smoothstep(0.6, 1.0, t), -t)

	for j in n:
		var u := float(j) / (n - 1)
		o.add(curve[j], 0.0, lerpf(0.05, 0.92, pow(u, 1.15)), 1.0, 0.0, u)

	# the lip: an arc that leaves the ridge in the direction of the face and comes over
	var size := lerpf(LIP_LEAST, 1.0, smoothstep(LIP_IN.x, LIP_IN.y, at) * smoothstep(0.0, LIP_OUT, float(ramp["length"]) - at))
	var r := CURL * size * (1.0 + 0.10 * lumps.get_noise_2d(at * 0.11, 7.0))
	var from := SurfCourse._wave_angle((1.0 - SurfCourse.REF_UP) * face, face)
	var to := deg_to_rad(CURL_END + 11.0 * lumps.get_noise_2d(at * 0.30, 11.0))
	var root := ridge + Vector2(cos(from), sin(from)) * LIFT * size
	for j in range(1, INNER + 1):
		var q := float(j) / INNER
		o.add((root if j > 1 else ridge.lerp(root, 0.8)) + _arc(from, lerpf(from, to, (q - 1.0 / INNER) / (1.0 - 1.0 / INNER)), r), smoothstep(0.62, 1.0, q) * 0.9, 0.95, 0.0, 0.5 * smoothstep(0.7, 1.0, q), 1.0 + q * 0.2)
	var edge := root + _arc(from, to, r)
	var ahead := Vector2(cos(to), sin(to))
	var over := Vector2(ahead.y, -ahead.x)            # away from the middle of the curl
	var thick := 0.46 * size
	for j in TIP:
		var turn := PI * (float(j) + 0.5) / TIP
		var bump := 1.0 + 0.75 * lumps.get_noise_2d(at * 0.95, 40.0 + j * 0.45)
		o.add(edge + over * thick * 0.5 * (1.0 - cos(turn) * bump) + ahead * thick * 0.55 * sin(turn) * bump, 1.0, 1.0, 0.0, 1.0, 1.25)
	for j in OUTER:
		var q := float(j + 1) / OUTER
		var w := lerpf(to, deg_to_rad(142.0), q)
		var out := Vector2(sin(w), -cos(w))
		var bump := lumps.get_noise_2d(at * 0.8, 60.0 + q * 2.0) * 0.16 * size
		o.add(root + _arc(from, w, r) + out * (lerpf(thick, thick * 1.5, q) + bump), lerpf(1.0, 0.45, q), 1.0, 0.0, 0.7 * (1.0 - q), 1.3 + q * 0.1)

	# the back: a long slope that eases out into the sand
	var p0 := o.pts[o.pts.size() - 1]
	var fall := p0.y - sand
	var p3 := Vector2(p0.x + fall * 0.85, behind - SINK)
	var p1 := p0 + Vector2(0.79, -0.62) * fall * 0.28
	var p2 := p3 + Vector2(-0.40, 0.16) * fall
	for j in range(1, BACK + 1):
		var q := float(j) / BACK
		var bump := lumps.get_noise_2d(at * 0.13, 80.0 + q * 3.0) * 0.45 * sin(PI * q) * size
		o.add(p0.bezier_interpolate(p1, p2, p3, q) + Vector2(0.5, 0.8) * bump, maxf(0.45 - q * 1.5, smoothstep(0.82, 0.97, q)), lerpf(0.85, 0.12, pow(q, 0.6)), 0.0, 0.0, 1.4 + q)

	# metres along the outline, 0 at the bottom edge
	var run := 0.0
	for j in o.pts.size():
		run += o.pts[j].distance_to(o.pts[j - 1]) if j > 0 else 0.0
		o.metres.append(run)
	var zero := o.metres[ROLL + SKIRT]
	for j in o.metres.size():
		o.metres[j] -= zero
	o.tip = edge
	o.size = size


## Where an arc of radius r ends up when its direction turns from one angle to another.
static func _arc(from: float, to: float, r: float) -> Vector2:
	return Vector2(sin(to) - sin(from), cos(from) - cos(to)) * r


## Height of the sand x metres into the ramp. Where the island has no sensible answer, 6 m under the edge.
static func _ground(o: Outline, x: float, edge: float) -> float:
	var p: Vector3 = o.origin + o.toward * x
	var y := Island.height_at(p.x, p.z)
	return y if y < edge - 0.5 and y > edge - 14.0 else edge - 6.0


## Outlines that round off one end: the front and the back swing in behind the face and meet.
## way is -1 at the start and 1 at the end.
static func _end(o: Outline, way: float) -> Array[Outline]:
	var pts := o.pts
	var ridge := ROLL + SKIRT + SurfCourse.WAVE_POINTS
	var crest := ridge + INNER + TIP + OUTER
	var sand := pts[ROLL].y
	var tall := pts[ridge].y - sand
	# front and back meet on a straight line, so the seam between them is tight
	var foot := lerpf(pts[1].x, _x_at(pts, crest, pts.size() - 1, sand), 0.5)
	var out: Array[Outline] = []
	for i in CAP + 1:
		var a := PI * 0.5 * i / CAP
		var inward := 1.0 - cos(a)
		var e := Outline.new()
		e.origin = o.origin
		e.toward = o.toward
		e.along = o.along
		e.at = o.at + way * 2.0 * a
		for j in pts.size():
			var y := pts[j].y
			var high := clampf((y - sand) / tall, 0.0, 1.0)
			var spine := lerpf(foot, pts[ridge].x + 0.35, high)
			var c := o.col[j]
			# front and back take the same colours and patterns by height, so no seam shows where they meet
			var foam := maxf(c.r, 0.62 * smoothstep(0.72, 1.0, high) * (0.4 + 0.6 * inward))
			if j == ROLL + SKIRT + 1:
				foam = 1.0 - float(i) / CAP
			e.add(Vector2(lerpf(pts[j].x, spine, inward), y - maxf(y - sand, 0.0) * 0.30 * inward),
				lerpf(foam, 0.22 + smoothstep(0.16, 0.04, high) + 0.5 * smoothstep(0.80, 1.0, high), inward), lerpf(c.g, 0.10 + 0.66 * high, sin(a)), 0.0, c.a, o.up[j])
			e.metres.append(lerpf(o.metres[j], y - pts[ROLL + SKIRT].y, sin(a)))
			# the foot reaches out further than the top, and the start keeps clear of where riders land
			e.ahead[j] = way * sin(a) * (lerpf(3.4, 1.3, high) if way < 0.0 else lerpf(6.0, 4.0, high))
		out.append(e)
	if way < 0.0:
		out.reverse()
	return out


## Where the stretch of outline between two points crosses a height.
static func _x_at(pts: PackedVector2Array, a: int, b: int, y: float) -> float:
	for j in range(a, b):
		var lo := minf(pts[j].y, pts[j + 1].y)
		var hi := maxf(pts[j].y, pts[j + 1].y)
		if y >= lo and y <= hi and hi > lo:
			return lerpf(pts[j].x, pts[j + 1].x, (y - pts[j].y) / (pts[j + 1].y - pts[j].y))
	return pts[a].x if absf(pts[a].y - y) < absf(pts[b].y - y) else pts[b].x


## Adds the surface through points a to b of a row of outlines. The first `flat` strips are straight
## between the frames, so their normals are taken over whole frames to keep the curve smooth.
static func _sweep(water: Water, rows: Array[Outline], a: int, b: int, side: float, flat: int) -> void:
	var w := b - a + 1
	var pos := PackedVector3Array()
	for o in rows:
		for j in range(a, b + 1):
			pos.append(o.place(j))
	var base := water.vertex.size()
	water.vertex.append_array(pos)
	for i in rows.size():
		var o := rows[i]
		for j in w:
			var reach := SUB if j <= flat and flat > 0 else 1
			var along := pos[mini(i + reach, rows.size() - 1) * w + j] - pos[maxi(i - reach, 0) * w + j]
			var across := pos[i * w + mini(j + 1, w - 1)] - pos[i * w + maxi(j - 1, 0)]
			water.normal.append((across.cross(along) * side).normalized())
			along = along.normalized()
			water.tangent.append_array([along.x, along.y, along.z, -side])
			water.color.append(o.col[a + j])
			water.uv.append(Vector2(o.up[a + j], o.at))
			water.uv2.append(Vector2(o.metres[a + j], 0.0))
	for i in rows.size() - 1:
		for j in w - 1:
			var p := base + i * w + j
			var q := p + w
			if side > 0.0:
				water.index.append_array([p, q + 1, p + 1, p, q, q + 1])
			else:
				water.index.append_array([p, p + 1, q + 1, p, q + 1, q])


static func _water(ramp: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/wave.gdshader") as Shader
	m.set_shader_parameter("noise", Island.noise_tex())
	m.set_shader_parameter("lace_tex", _lace_tex())
	m.set_shader_parameter("face_m", ramp["face"])
	m.set_shader_parameter("length_m", ramp["length"])
	var look: Dictionary = SUNSET if float(ramp["side"]) > 0.0 else BLUE
	for key: String in look:
		m.set_shader_parameter(key, look[key])
	return m


## A net of rounded cells that tiles: 0 on the lines between them, 1 in the middle. Foam is drawn from it.
static func _lace_tex() -> Texture2D:
	if _lace == null:
		var cells := FastNoiseLite.new()
		cells.noise_type = FastNoiseLite.TYPE_CELLULAR
		cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		cells.fractal_type = FastNoiseLite.FRACTAL_NONE
		cells.frequency = 0.035
		cells.domain_warp_enabled = true
		cells.domain_warp_amplitude = 14.0
		cells.domain_warp_frequency = 0.02
		cells.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
		var img := cells.get_seamless_image(256, 256)
		img.generate_mipmaps()
		_lace = ImageTexture.create_from_image(img)
	return _lace


## Spray blown off the edge of the lip.
static func _spray(home: Node3D, rows: Array[Outline]) -> void:
	var middle := rows[rows.size() / 2]
	var center := middle.origin + middle.toward * middle.tip.x + Vector3.UP * middle.tip.y
	var spots := PackedVector3Array()
	var box := AABB(Vector3.ZERO, Vector3.ZERO)
	for o in rows:
		if o.size > 0.5:
			var p := o.origin + o.toward * (o.tip.x + 0.2) + Vector3.UP * (o.tip.y + 0.4) - center
			spots.append(p)
			box = box.expand(p)
	var img := Image.create_empty(spots.size(), 1, false, Image.FORMAT_RGBF)
	for i in spots.size():
		img.set_pixel(i, 0, Color(spots[i].x, spots[i].y, spots[i].z))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = spots.size()
	# up and back over the crest, away from the rider
	pm.direction = middle.toward * 0.7 + Vector3.UP
	pm.spread = 32.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.6
	pm.gravity = Vector3(0.0, -2.6, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	var spray := GPUParticles3D.new()
	spray.name = "Spray"
	spray.amount = SPRAY
	spray.lifetime = 1.8
	spray.preprocess = 1.8
	spray.process_material = pm
	spray.draw_pass_1 = _puff_quad()
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_aabb = box.grow(6.0)
	spray.position = center
	home.add_child(spray)


static func _puff_quad() -> QuadMesh:
	if _puff == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = tex
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		_puff = QuadMesh.new()
		_puff.material = m
	return _puff
