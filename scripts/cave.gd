class_name Cave
extends RefCounted
## Rock tunnels and arches over the canyon, with glowing crystals inside. Visual only: no collision.
##
## THE CLEARANCE RULE: nothing solid comes closer to the rider's feet line than CLEAR_SIDE metres to either
## side, over the whole height from CLEAR_Y below the feet to CLEAR_Y above. Every piece in here is
## either built outside that box or checked with _blocked(). Keep it so: riders fly through at speed.
## Only soft leaves may sway a few centimetres past it.
##
## All positions are in the space of `home`, which should sit at the world's origin without a turn.

const CLEAR_SIDE := 11.0
const CLEAR_Y := 9.0
const SPARE := 0.25              # m kept on top of the rule, because rock between two points is straight

const WALL := 13.3               # m from the line to the wall, before the bumps (which only go outward)
const CEILING := 12.0
const WALL_CELLS := 9            # cells up each wall, below the rider's feet
const ARCH_CELLS := 42           # cells over the arch, wall to wall
const CELLS := WALL_CELLS * 2 + ARCH_CELLS
const STEP := 1.1                # m between cross-sections
const HOLE := 4                  # half a skylight's size, in cells
const LIGHT_EVERY := 11.0        # m

const TINTS := [Color(0.0, 0.84, 0.86), Color(1.0, 0.13, 0.58), Color(1.0, 0.63, 0.06)]   # teal, pink, amber
const GLOWS := [Color(0.15, 0.75, 1.0), Color(1.0, 0.30, 0.72), Color(1.0, 0.66, 0.28)]    # the light each one throws
const LEAF := Color(0.20, 0.55, 0.14)
const LEAF_LIGHT := Color(0.50, 0.76, 0.20)
const SUN_RAY := Vector3(-0.42, -0.731, -0.537)   # the way the sunlight travels on the island

## Sheets of light that fade where you see them edge-on, and where you fly through them.
const BEAM_SHADER := "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float across = smoothstep(0.0, 1.0, 1.0 - abs(UV.x * 2.0 - 1.0));
	float along = smoothstep(0.0, 0.2, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	float turned = smoothstep(0.15, 0.8, abs(dot(normalize(NORMAL), normalize(VIEW))));
	float near = smoothstep(4.0, 16.0, -VERTEX.z);
	ALBEDO = vec3(1.0, 0.80, 0.50);
	ALPHA = 0.15 * across * along * turned * near;
}
"


## The rider's path, cut into even steps.
class Path:
	var pos := PackedVector3Array()
	var fwd := PackedVector3Array()
	var right := PackedVector3Array()
	var foot_in: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]    # wall foot, left and right, from the feet
	var foot_out: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var half_out: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]   # half-width of the rock outside
	var last := 0
	var step := 1.0
	var crest := 6.0                # m of rock over the ceiling
	var bulge := 2.4                # m the rims swell out past the ends
	var holes: Array[Vector2] = []  # skylight centres: cell, station
	var bumps := FastNoiseLite.new()

	## Where the path is at station s. Runs on straight past both ends.
	func at(s: float) -> Transform3D:
		var i := clampi(int(floorf(s)), 0, last - 1)
		var k := clampf(s - i, 0.0, 1.0)
		var f := fwd[i].lerp(fwd[i + 1], k).normalized()
		var p := pos[i].lerp(pos[i + 1], k) + f * (s - clampf(s, 0.0, last)) * step
		return Transform3D(Basis(right[i].lerp(right[i + 1], k).normalized(), Vector3.UP, -f), p)

	func pick(list: PackedFloat32Array, s: float) -> float:
		var i := clampi(int(floorf(s)), 0, last - 1)
		return lerpf(list[i], list[i + 1], clampf(s - i, 0.0, 1.0))


## Collects triangles for one material.
class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func add(p: Vector3, normal: Vector3, col: Color, tex := Vector2.ZERO) -> int:
		v.append(p)
		n.append(normal)
		c.append(col)
		uv.append(tex)
		return v.size() - 1

	## Godot draws the side whose corners run clockwise, so turn the triangle to agree with its normals.
	func tri(a: int, b: int, d: int) -> void:
		if (v[b] - v[a]).cross(v[d] - v[a]).dot(n[a] + n[b] + n[d]) > 0.0:
			idx.append_array([a, d, b])
		else:
			idx.append_array([a, b, d])

	func mesh_into(home: Node3D, node_name: String, mat: Material, shadows: bool) -> MeshInstance3D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		home.add_child(mi)
		return mi


## A natural rock tunnel along `line`, an Array of {"pos": Vector3 (the rider's feet), "heading": degrees}.
static func tunnel(home: Node3D, line: Array, seed_value: int) -> void:
	if line.size() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var path := _path(line, seed_value)
	var length := path.last * path.step
	_find_sides(path, 6.5)
	# skylights, leaning to the side the sun comes from
	var spots: Array[float] = []
	if length > 78.0:
		spots = [0.36, 0.70]
	elif length > 46.0:
		spots = [0.52]
	for k in spots:
		var s := roundf(k * path.last)
		var lean := 4.0 if path.right[int(s)].dot(SUN_RAY) < 0.0 else -4.0
		path.holes.append(Vector2(CELLS * 0.5 + lean, s))

	var node := _group(home, "Tunnel")
	var rock := Buf.new()
	var cover := Buf.new()
	_shell(path, rock, cover, 8)
	_stalactites(path, rock, rng, length)
	_boulders(path, rock, rng, length)
	var gems := Buf.new()
	var lamps: Array = []
	_crystal_rows(path, gems, rng, lamps)
	_mushrooms(path, gems, rng, length)
	var leaves := Buf.new()
	_greens(path, cover, leaves, rng, int(length * 0.5), int(length * 0.12))
	for end: float in [0.0, float(path.last)]:
		_vines(path, leaves, rng, end, 26)
	rock.mesh_into(node, "Rock", Island.ground_material(0.0), true)
	cover.mesh_into(node, "Cover", Island.ground_material(), true)
	gems.mesh_into(node, "Crystals", crystal_material(), false)
	leaves.mesh_into(node, "Leaves", Island.foliage(0.12, 1.7), false)
	_lamps(node, lamps)
	_sunbeams(node, path)


## One chunky rock arch across the canyon. `at` is the rider's feet under it.
static func arch(home: Node3D, at: Vector3, heading_deg: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var h := deg_to_rad(heading_deg)
	var fwd := Vector3(-sin(h), 0.0, -cos(h))
	var half := rng.randf_range(1.9, 2.7)
	var path := _path([{"pos": at - fwd * half, "heading": heading_deg}, {"pos": at + fwd * half, "heading": heading_deg}], seed_value)
	path.bulge = 1.7
	_find_sides(path, rng.randf_range(4.2, 5.6))
	var node := _group(home, "Arch")
	var rock := Buf.new()
	var cover := Buf.new()
	_shell(path, rock, cover, 8)
	var leaves := Buf.new()
	_greens(path, cover, leaves, rng, 26, 7)
	for end: float in [0.0, float(path.last)]:
		_vines(path, leaves, rng, end, 15)
	rock.mesh_into(node, "Rock", Island.ground_material(0.0), true)
	cover.mesh_into(node, "Cover", Island.ground_material(), true)
	leaves.mesh_into(node, "Leaves", Island.foliage(0.12, 1.7), false)


static func crystal_material() -> ShaderMaterial:
	return Island._shader("res://shaders/crystal.gdshader", {"noise": Island.noise_tex()})


static func _group(home: Node3D, node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.set_meta("keep", true)          # already one mesh per material, so MapKit.merge_meshes leaves it alone
	home.add_child(n)
	return n


# ---- the path -------------------------------------------------------------------------------------------

static func _path(line: Array, seed_value: int) -> Path:
	var path := Path.new()
	path.bumps.seed = seed_value
	path.bumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	path.bumps.fractal_type = FastNoiseLite.FRACTAL_NONE
	path.bumps.frequency = 1.0
	var total := 0.0
	var run := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		total += (line[i]["pos"] as Vector3).distance_to(line[i - 1]["pos"])
		run.append(total)
	path.last = maxi(int(roundf(total / STEP)), 2)
	path.step = total / path.last
	var j := 0
	for i in path.last + 1:
		var want := i * path.step
		while j < line.size() - 2 and run[j + 1] < want:
			j += 1
		var k := clampf((want - run[j]) / maxf(run[j + 1] - run[j], 0.001), 0.0, 1.0)
		var h := lerp_angle(deg_to_rad(float(line[j]["heading"])), deg_to_rad(float(line[j + 1]["heading"])), k)
		path.pos.append((line[j]["pos"] as Vector3).lerp(line[j + 1]["pos"], k))
		path.fwd.append(Vector3(-sin(h), 0.0, -cos(h)))
		path.right.append(Vector3(cos(h), 0.0, -sin(h)))
	return path


## How far the rock reaches to each side: until it is buried in the canyon's cliff, or a fair
## thickness where there is no cliff. Its feet go well below the ground.
static func _find_sides(path: Path, crest: float) -> void:
	path.crest = crest
	for side in 2:
		var sign_x := -1.0 if side == 0 else 1.0
		var raw := PackedFloat32Array()
		for i in path.last + 1:
			var half := 22.0
			for d in range(16, 36, 2):
				var q := path.pos[i] + path.right[i] * sign_x * d
				if Island.height_at(q.x, q.z) > path.pos[i].y + CEILING * 0.75:
					half = d + 5.0
					break
			raw.append(clampf(half, 20.0, 36.0))
		for i in path.last + 1:
			var sum := 0.0
			for k in range(-5, 6):
				sum += raw[clampi(i + k, 0, path.last)]
			var half := sum / 11.0
			path.half_out[side].append(half)
			path.foot_in[side].append(_foot(path, i, sign_x * (WALL + 1.0)))
			path.foot_out[side].append(_foot(path, i, sign_x * half))


static func _foot(path: Path, i: int, x: float) -> float:
	var low := 0.0
	for along: float in [-4.0, 0.0, 4.0]:
		var q := path.pos[i] + path.right[i] * x + path.fwd[i] * along
		low = minf(low, Island.height_at(q.x, q.z) - path.pos[i].y)
	return minf(low - 2.0, -CLEAR_Y - 1.0)


## True if a point breaks the clearance rule (with some room to spare).
static func _blocked(path: Path, p: Vector3, near: float, spare: float = SPARE) -> bool:
	var reach := int(16.0 / path.step)
	var a := clampi(int(near) - reach, 0, path.last)
	var b := clampi(int(near) + reach, 0, path.last)
	for i in range(a, b + 1):
		var d := p - path.pos[i]
		if absf(d.y) >= CLEAR_Y + spare or absf(d.dot(path.right[i])) >= CLEAR_SIDE + spare:
			continue
		var along := d.dot(path.fwd[i])
		if absf(along) <= path.step or (i == 0 and along < 0.0) or (i == path.last and along > 0.0):
			return true
	return false


# ---- the rock shell ---------------------------------------------------------------------------------------

## Distance from the middle of a squarish arch to its edge, in the direction (c, s).
static func _round_box(c: float, s: float, w: float, h: float, power: float) -> float:
	return pow(pow(absf(c) / w, power) + pow(absf(s) / h, power), -1.0 / power)


## Hard and soft layers in the sandstone: -1 to 1, changing with height and wandering a little.
static func _layers(path: Path, p: Vector3, scale: float) -> float:
	var wander := path.bumps.get_noise_3d(p.x * 0.03, 7.0, p.z * 0.03) * 2.5
	return clampf(path.bumps.get_noise_2d((p.y + wander) * scale, 91.0) * 1.9, -1.0, 1.0)


## A point of the rock. u counts cells from the left foot over the top to the right foot, s counts stations.
static func _rock_point(path: Path, u: float, s: float, outside: bool) -> Vector3:
	# skylights: squeeze the cells round a hole so that its square rim becomes a ragged circle
	for hole in path.holes:
		var a := (u - hole.x) / HOLE
		var b := (s - hole.y) / HOLE
		var m := maxf(absf(a), absf(b))
		if m > 0.01 and m < 2.0:
			var around := Vector2(a, b).normalized()
			var ragged := 1.0 + 0.16 * path.bumps.get_noise_3d(around.x * 1.6, around.y * 1.6, hole.y)
			var squeeze := lerpf(m / Vector2(a, b).length() * ragged, 1.0, clampf(m - 1.0, 0.0, 1.0))
			u = hole.x + a * HOLE * squeeze
			s = hole.y + b * HOLE * squeeze
			break
	var t := path.at(s)
	var side := 0 if u < CELLS * 0.5 else 1
	var sign_x := -1.0 if side == 0 else 1.0
	var from_foot := u if side == 0 else CELLS - u
	var out := Vector2(sign_x, 0.0)
	var flat := Vector2.ZERO
	var w := path.pick(path.half_out[side], s) if outside else WALL
	if from_foot < WALL_CELLS:
		var foot := path.pick(path.foot_out[side] if outside else path.foot_in[side], s)
		flat = Vector2(sign_x * w, foot * (1.0 - from_foot / WALL_CELLS))
	else:
		var a := PI * (1.0 - (u - WALL_CELLS) / ARCH_CELLS)
		out = Vector2(cos(a), sin(a))
		if outside:
			flat = out * _round_box(out.x, out.y, w, CEILING + path.crest, 2.7)
		else:
			flat = out * _round_box(out.x, out.y, WALL, CEILING, 3.2)
	var p := t * Vector3(flat.x, flat.y, 0.0)
	var n := path.bumps
	if outside:
		flat += out * (n.get_noise_3dv(p * 0.045) * 2.6 + n.get_noise_3dv(p * 0.13) * 1.2 + n.get_noise_3dv(p * 0.33) * 0.4 + _layers(path, p, 0.16) * 1.1)
	else:
		var push := clampf(0.45 + 0.8 * n.get_noise_3dv(p * 0.075), 0.0, 1.1) * 1.7
		push += (0.5 + 0.5 * _layers(path, p, 0.21)) * 1.1 + (0.5 + n.get_noise_3dv(p * 0.2)) * 1.1
		flat += out * maxf(push - 0.3, 0.0)
		# the rule at the top of the file
		if absf(flat.x) < CLEAR_SIDE + SPARE and absf(flat.y) < CLEAR_Y + SPARE:
			flat *= minf((CLEAR_SIDE + SPARE) / maxf(absf(flat.x), 0.01), (CLEAR_Y + SPARE) / maxf(absf(flat.y), 0.01))
	return t * Vector3(flat.x, flat.y, 0.0)


## The whole shell is one closed sheet: along the inside, round the far rim, back over the outside and
## round the near rim. So there are no paper-thin edges, and the light runs smoothly round the lips.
static func _shell(path: Path, rock: Buf, cover: Buf, rim: int) -> void:
	var last := path.last
	var wide := CELLS + 1
	var pts := PackedVector3Array()
	var sky := PackedFloat32Array()
	var length := last * path.step
	for i in last + 1:
		for u in wide:
			pts.append(_rock_point(path, u, i, false))
			var open := minf(i, last - i) * path.step
			var r := lerpf(0.80, 0.50, smoothstep(0.0, minf(13.0, length * 0.9), open))
			for hole in path.holes:
				r = maxf(r, lerpf(0.80, 0.50, smoothstep(3.5, 11.0, Vector2(u - hole.x, i - hole.y).length())))
			sky.append(r)
	_rim(path, pts, sky, last, rim, false)
	for i in range(last, -1, -1):
		for u in wide:
			pts.append(_rock_point(path, u, i, true))
			sky.append(0.92)
	_rim(path, pts, sky, 0, rim, true)
	var rows := pts.size() / wide
	var back := last + rim            # the row where the outside begins, at the far end

	# corners of every cell, without the skylights
	var tris := PackedInt32Array()
	var tri_row := PackedInt32Array()
	for j in rows:
		var station := -1
		if j < last:
			station = j
		elif j >= back and j < back + last:
			station = last - 1 - (j - back)
		for u in CELLS:
			if station >= 0 and _in_hole(path, u, station):
				continue
			var a := j * wide + u
			var b := ((j + 1) % rows) * wide + u
			if (j + u) % 2 == 0:
				tris.append_array([a, a + 1, b, a + 1, b + 1, b])
			else:
				tris.append_array([a, a + 1, b + 1, a, b + 1, b])
			tri_row.append_array([j, j])
	# the shafts that join inner and outer skylight rims
	for hole in path.holes:
		_shaft(path, hole, pts, sky, tris, tri_row, wide, back)

	# which way round is out? The ceiling must face down.
	var mid := (last / 4) * wide + CELLS / 2
	var turn := 1.0 if (pts[mid + 1] - pts[mid]).cross(pts[mid + wide] - pts[mid]).y < 0.0 else -1.0
	var normals := PackedVector3Array()
	normals.resize(pts.size())
	for t in range(0, tris.size(), 3):
		var f := (pts[tris[t + 1]] - pts[tris[t]]).cross(pts[tris[t + 2]] - pts[tris[t]]) * turn
		for k in 3:
			normals[tris[t + k]] += f
	for k in normals.size():
		normals[k] = normals[k].normalized()

	# the outside may carry grass, the inside not: two meshes that meet halfway round each rim
	var used: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	for which in 2:
		used[which].resize(pts.size())
		used[which].fill(-1)
	var half := rim / 2
	for t in tri_row.size():
		var j := tri_row[t]
		var which := 1 if j >= last + half and j < rows - half else 0
		var buf := cover if which == 1 else rock
		var q: Array[int] = []
		for k in 3:
			var p := tris[t * 3 + k]
			if used[which][p] < 0:
				used[which][p] = buf.add(pts[p], normals[p], Color(sky[p], 0.0, 0.0))
			q.append(used[which][p])
		buf.idx.append_array([q[0], q[2], q[1]] if turn > 0.0 else [q[0], q[1], q[2]])


static func _in_hole(path: Path, u: int, station: int) -> bool:
	for hole in path.holes:
		if u >= hole.x - HOLE and u < hole.x + HOLE and station >= hole.y - HOLE and station < hole.y + HOLE:
			return true
	return false


## The rounded lip at one end, from the inside out (or back in, at the near end).
static func _rim(path: Path, pts: PackedVector3Array, sky: PackedFloat32Array, station: int, rim: int, inward: bool) -> void:
	var t := path.at(station)
	var ahead := t.basis.z if inward else -t.basis.z
	for j in range(1, rim):
		var k := float(j) / rim
		if inward:
			k = 1.0 - k
		for u in CELLS + 1:
			var a := _rock_point(path, u, station, false)
			var b := _rock_point(path, u, station, true)
			var p := a.lerp(b, k)
			var swell := pow(maxf(sin(PI * k), 0.0), 0.6)
			p += ahead * swell * (path.bulge + path.bumps.get_noise_3dv(p * 0.11) * path.bulge * 0.8 + _layers(path, p, 0.2) * 0.8)
			p += (b - a).normalized() * swell * path.bumps.get_noise_3dv(p * 0.3) * 0.35 * smoothstep(0.1, 0.4, k)
			pts.append(p)
			sky.append(lerpf(0.80, 0.92, k))


static func _shaft(path: Path, hole: Vector2, pts: PackedVector3Array, sky: PackedFloat32Array, tris: PackedInt32Array, tri_row: PackedInt32Array, wide: int, back: int) -> void:
	# the rim's corners in order, as (cell, station)
	var ring: Array[Vector2i] = []
	var c := Vector2i(hole)
	for k in HOLE * 2:
		ring.append(c + Vector2i(-HOLE + k, -HOLE))
	for k in HOLE * 2:
		ring.append(c + Vector2i(HOLE, -HOLE + k))
	for k in HOLE * 2:
		ring.append(c + Vector2i(HOLE - k, HOLE))
	for k in HOLE * 2:
		ring.append(c + Vector2i(-HOLE, HOLE - k))
	var size := ring.size()
	var levels: Array[PackedInt32Array] = []
	const DEEP := 4
	for d in DEEP + 1:
		var row := PackedInt32Array()
		for q in ring:
			var low := q.y * wide + q.x
			var high := (back + path.last - q.y) * wide + q.x
			if d == 0:
				row.append(low)
			elif d == DEEP:
				row.append(high)
			else:
				var p := pts[low].lerp(pts[high], float(d) / DEEP)
				var away := Vector3(p.x, 0.0, p.z) - path.at(hole.y).origin * Vector3(1, 0, 1)
				p += away.normalized() * path.bumps.get_noise_3dv(p * 0.3) * 0.5
				pts.append(p)
				sky.append(0.8)
				row.append(pts.size() - 1)
		levels.append(row)
	for d in DEEP:
		for k in size:
			var a := levels[d][k]
			var b := levels[d][(k + 1) % size]
			var e := levels[d + 1][k]
			var f := levels[d + 1][(k + 1) % size]
			# the same turn as the inner sheet, whose edge runs the other way here
			tris.append_array([a, b, e, b, f, e])
			tri_row.append_array([0, 0])


# ---- loose rock --------------------------------------------------------------------------------------------

## A tapering spike of rock from root to tip.
static func _spike(rock: Buf, path: Path, root: Vector3, tip: Vector3, radius: float, r: float) -> void:
	var sides := 7
	var rings := 5
	var along := (tip - root).normalized()
	var x := along.cross(Vector3.FORWARD if absf(along.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := along.cross(x)
	var first := rock.v.size()
	for j in rings:
		var k := float(j) / rings
		var c := root.lerp(tip, k)
		for i in sides:
			var a := TAU * i / sides
			var d := x * cos(a) + z * sin(a)
			var wide := radius * pow(1.0 - k, 1.25) * (1.0 + 0.45 * path.bumps.get_noise_3dv((c + d * radius) * 0.6))
			rock.add(c + d * wide, (d + along * radius / maxf(root.distance_to(tip), 0.1)).normalized(), Color(r, 0.0, 0.0))
	var end := rock.add(tip, along, Color(r, 0.0, 0.0))
	for j in rings - 1:
		for i in sides:
			var a := first + j * sides + i
			var b := first + j * sides + (i + 1) % sides
			rock.tri(a, b, a + sides)
			rock.tri(b, b + sides, a + sides)
	for i in sides:
		rock.tri(first + (rings - 1) * sides + i, first + (rings - 1) * sides + (i + 1) % sides, end)


## Stalactites hang along the ceiling's edges. Over the middle only short ones, all above the rule's box.
static func _stalactites(path: Path, rock: Buf, rng: RandomNumberGenerator, length: float) -> void:
	for k in int(length * 1.1):
		var s := rng.randf_range(1.0, path.last - 1.0)
		var edge := rng.randf() < 0.62
		var deg := rng.randf_range(24.0, 42.0) if edge else rng.randf_range(46.0, 90.0)
		if rng.randf() < 0.5:
			deg = 180.0 - deg
		var u := WALL_CELLS + ARCH_CELLS * (1.0 - deg / 180.0)
		if _near_hole(path, u, s, 1.9):
			continue
		var p := _rock_point(path, u, s, false)
		var t := path.at(s)
		var size := rng.randf_range(0.45, 1.25) * (1.0 if edge else 0.7)
		var drop := size * rng.randf_range(3.2, 6.0)
		var tip := p + Vector3.DOWN * drop
		for turn in 12:
			if not _blocked(path, tip, s) and not _blocked(path, p.lerp(tip, 0.5), s, SPARE + size * 0.5):
				break
			drop *= 0.8
			tip = p + Vector3.DOWN * drop
		if drop < size * 1.3 or _blocked(path, p, s, SPARE + size * 1.1):
			continue
		_spike(rock, path, p + (p - t.origin).normalized() * 0.5, tip, size, 0.6)


static func _near_hole(path: Path, u: float, s: float, far: float) -> bool:
	for hole in path.holes:
		if maxf(absf(u - hole.x), absf(s - hole.y)) < HOLE * far:
			return true
	return false


## Adds a ready-made mesh to a buffer. Alpha under zero keeps the mesh's own colours.
static func _stamp(buf: Buf, mesh: Mesh, t: Transform3D, col: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var first := buf.v.size()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in v.size():
		buf.add(t * v[i], (t.basis * n[i]).normalized(), c[i] if col.a < 0.0 else col)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		buf.idx.append(first + i)


## Fallen boulders along the foot of both walls.
static func _boulders(path: Path, rock: Buf, rng: RandomNumberGenerator, length: float) -> void:
	var kinds: Array = Island.load_data().meshes["rock"]
	for k in int(length / 6.5):
		var s := rng.randf_range(0.0, path.last)
		var size := rng.randf_range(1.5, 3.4)
		var t := path.at(s)
		var x := (CLEAR_SIDE + SPARE + size * 0.55 + rng.randf() * 0.8) * (1.0 if rng.randf() < 0.5 else -1.0)
		var p := t * Vector3(x, 0.0, 0.0)
		p.y = Island.height_at(p.x, p.z) + size * 0.12
		var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size)
		_stamp(rock, kinds[rng.randi() % kinds.size()], Transform3D(turn, p), Color(0.55, 0.0, 0.0))


# ---- crystals and mushrooms ------------------------------------------------------------------------------------

## One six-sided crystal with a pointed tip and flat facets.
static func _crystal(gems: Buf, root: Vector3, dir: Vector3, length: float, radius: float, tint: Color, spin: float) -> void:
	var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := dir.cross(x)
	var tip := root + dir * length
	var neck := length * 0.76
	var col := Color(tint.r, tint.g, tint.b, 0.0)
	for i in 6:
		var a0 := spin + TAU * i / 6.0
		var a1 := spin + TAU * (i + 1) / 6.0
		var d0 := x * cos(a0) + z * sin(a0)
		var d1 := x * cos(a1) + z * sin(a1)
		var n := (d0 + d1).normalized()
		var a := gems.add(root + d0 * radius * 0.78, n, col, Vector2(0.0, 0.0))
		var b := gems.add(root + d1 * radius * 0.78, n, col, Vector2(1.0, 0.0))
		var c := gems.add(root + dir * neck + d1 * radius, n, col, Vector2(1.0, 0.76))
		var d := gems.add(root + dir * neck + d0 * radius, n, col, Vector2(0.0, 0.76))
		gems.tri(a, b, c)
		gems.tri(a, c, d)
		var m := (n * (length - neck) + dir * radius).normalized()
		var e := gems.add(root + dir * neck + d0 * radius, m, col, Vector2(0.0, 0.76))
		var f := gems.add(root + dir * neck + d1 * radius, m, col, Vector2(1.0, 0.76))
		var g := gems.add(tip, m, col, Vector2(0.5, 1.0))
		gems.tri(e, f, g)


## A fan of crystals growing from a point, mostly along `dir`. Each is shortened until it keeps the rule.
static func _cluster(path: Path, gems: Buf, rng: RandomNumberGenerator, at: Vector3, dir: Vector3, size: float, tint: Color, s: float) -> void:
	var count := rng.randi_range(6, 9)
	for k in count:
		var main := k == 0
		var spread := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.7), rng.randf_range(-1, 1)) * (0.15 if main else 0.75)
		var d := (dir + spread).normalized()
		var length := size * (1.0 if main else rng.randf_range(0.35, 0.78))
		var radius := length * rng.randf_range(0.11, 0.17)
		var root := at + Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)) * (0.0 if main else size * 0.20) - d * radius * 1.5
		for turn in 10:
			if not _blocked(path, root + d * length, s) and not _blocked(path, root + d * length * 0.76, s, SPARE + radius):
				break
			length *= 0.82
			radius *= 0.9
		if length < size * 0.2 or _blocked(path, root + d * length, s) or _blocked(path, root + d * length * 0.5, s, SPARE + radius) or _blocked(path, root, s, SPARE + radius):
			continue
		# neighbours in a cluster differ a little in shade
		var c := tint.lerp(Color.WHITE, rng.randf_range(0.0, 0.12)).darkened(rng.randf_range(0.0, 0.18))
		_crystal(gems, root, d, length, radius, c, rng.randf() * TAU)


static func _floor_point(path: Path, s: float, x: float) -> Vector3:
	var p := path.at(s) * Vector3(x, 0.0, 0.0)
	p.y = Island.height_at(p.x, p.z)
	return p


static func _crystal_rows(path: Path, gems: Buf, rng: RandomNumberGenerator, lamps: Array) -> void:
	var length := path.last * path.step
	# the big ones on the floor edges, each with a lamp, left and right by turns
	var count := maxi(int(length / LIGHT_EVERY), 2)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	for k in count:
		var s := (k + 0.5) / count * path.last + rng.randf_range(-0.6, 0.6)
		var tint: Color = TINTS[k % TINTS.size()]
		var t := path.at(s)
		var foot := _floor_point(path, s, side * rng.randf_range(12.6, 13.2))
		var lean := (Vector3.UP - t.basis.x * side * 0.10).normalized()
		_cluster(path, gems, rng, foot, lean, rng.randf_range(5.0, 7.0), tint, s)
		for more in 2:
			var off := rng.randf_range(2.2, 3.6) * (1.0 if more == 0 else -1.0) / path.step
			_cluster(path, gems, rng, _floor_point(path, s + off, side * rng.randf_range(12.2, 13.4)), lean, rng.randf_range(2.0, 3.6), tint, s + off)
		lamps.append([t * Vector3(side * 9.6, clampf(foot.y - t.origin.y + 4.0, -6.0, 0.0), 0.0), GLOWS[k % GLOWS.size()]])
		# across from it, a smaller one of the next colour
		var other: Color = TINTS[(k + 1) % TINTS.size()]
		_cluster(path, gems, rng, _floor_point(path, s + 2.0, -side * rng.randf_range(12.3, 13.4)), Vector3.UP, rng.randf_range(2.4, 4.2), other, s + 2.0)
		side = -side
	# on the walls and along the ceiling's edges, pointing into the cave
	for k in int(length / 4.0):
		var s := rng.randf_range(2.0, path.last - 2.0)
		var deg := rng.randf_range(2.0, 50.0) if rng.randf() < 0.72 else rng.randf_range(50.0, 88.0)
		if rng.randf() < 0.5:
			deg = 180.0 - deg
		var u := WALL_CELLS + ARCH_CELLS * (1.0 - deg / 180.0)
		if _near_hole(path, u, s, 1.6):
			continue
		var p := _rock_point(path, u, s, false)
		var t := path.at(s)
		var into := (t.origin - p).normalized()
		# lie along the wall more than out from it, so they stay long inside the narrow space
		var dir := (into * 0.55 + Vector3.UP * rng.randf_range(-0.5, 0.9) + t.basis.z * rng.randf_range(-0.9, 0.9)).normalized()
		_cluster(path, gems, rng, p, dir, rng.randf_range(2.2, 4.2), TINTS[int(s / path.last * count) % TINTS.size()], s)
	# tall ones either side of both mouths
	for end in 2:
		var s := -3.4 / path.step if end == 0 else path.last + 3.4 / path.step
		for sx: float in [-1.0, 1.0]:
			var tint: Color = TINTS[(end + (0 if sx < 0.0 else 1)) % TINTS.size()]
			var t := path.at(s)
			for k in 3:
				# as far out as the sand goes, not up on the cliff
				var x := sx * (13.4 + k * 1.9)
				while absf(x) > 12.2 and _floor_point(path, s, x).y > t.origin.y - 4.5:
					x -= sx * 0.6
				var lean := (Vector3.UP + t.basis.x * sx * (0.02 + 0.14 * k) + t.basis.z * (0.15 if end == 0 else -0.15)).normalized()
				_cluster(path, gems, rng, _floor_point(path, s, x), lean, [6.5, 8.5, 5.0][k] * rng.randf_range(0.9, 1.1), tint, s)


## Giant glowing mushrooms in little groups by the walls.
static func _mushrooms(path: Path, gems: Buf, rng: RandomNumberGenerator, length: float) -> void:
	for k in int(length / 6.0):
		var s := rng.randf_range(1.5, path.last - 1.5)
		var side := 1.0 if k % 2 == 0 else -1.0
		var tint: Color = TINTS[rng.randi() % 2].lerp(Color(0.55, 0.45, 1.0), 0.35)
		for m in rng.randi_range(2, 4):
			var q := s + rng.randf_range(-1.6, 1.6)
			var tall := rng.randf_range(0.9, 2.6)
			var cap := tall * rng.randf_range(0.30, 0.42)
			var x := side * (CLEAR_SIDE + SPARE + cap + rng.randf() * 0.9)
			_mushroom(gems, _floor_point(path, q, x) + Vector3.DOWN * 0.1, tall, cap, tint)


static func _mushroom(gems: Buf, foot: Vector3, tall: float, cap: float, tint: Color) -> void:
	var sides := 9
	# radius, height, normal's upward part, glow
	var outline := [
		[cap * 0.20, 0.0, 0.0, 0.0], [cap * 0.14, tall * 0.8, 0.0, 0.25],
		[cap * 0.16, tall * 0.8, -1.0, 1.0], [cap, tall * 0.72, -0.6, 1.0],
		[cap, tall * 0.72, 0.15, 0.8], [cap * 0.80, tall * 0.90, 0.8, 0.45], [cap * 0.42, tall, 1.6, 0.3], [0.0, tall * 1.03, 9.0, 0.25],
	]
	var pale := tint.lerp(Color(1.0, 0.96, 0.9), 0.45)
	var first := gems.v.size()
	for j in outline.size():
		var o: Array = outline[j]
		var col := pale if j < 2 else tint
		for i in sides:
			var a := TAU * i / sides
			var d := Vector3(cos(a), 0.0, sin(a))
			gems.add(foot + d * float(o[0]) + Vector3.UP * float(o[1]), (d + Vector3.UP * float(o[2])).normalized(), Color(col.r, col.g, col.b, 1.0), Vector2(0.5, o[3]))
	for j in outline.size() - 1:
		if j == 1 or j == 3:
			continue
		for i in sides:
			var a := first + j * sides + i
			var b := first + j * sides + (i + 1) % sides
			gems.tri(a, b, a + sides)
			if j < outline.size() - 2:
				gems.tri(b, b + sides, a + sides)


static func _lamps(node: Node3D, lamps: Array) -> void:
	for l: Array in lamps:
		var lamp := OmniLight3D.new()
		lamp.name = "CrystalLight"
		lamp.position = l[0]
		lamp.light_color = l[1]
		lamp.light_energy = 6.0
		lamp.omni_range = 26.0
		lamp.omni_attenuation = 1.1
		lamp.light_specular = 0.2
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 130.0
		lamp.distance_fade_length = 30.0
		node.add_child(lamp)


## Soft shafts of sunlight through the skylights: three thin sheets round one axis, along the sun's rays.
static func _sunbeams(node: Node3D, path: Path) -> void:
	for hole in path.holes:
		var top := _rock_point(path, hole.x, hole.y, true)
		var bottom := _rock_point(path, hole.x, hole.y, false)
		var from := top.lerp(bottom, 0.45)
		var reach := 24.0
		for k in 60:
			var q := from + SUN_RAY * k * 0.5
			if q.y < Island.height_at(q.x, q.z) or absf((q - path.at(hole.y).origin).dot(path.at(hole.y).basis.x)) > WALL + 1.0:
				reach = k * 0.5 + 0.5
				break
		var x := SUN_RAY.cross(Vector3.UP).normalized()
		var z := SUN_RAY.cross(x).normalized()
		var buf := Buf.new()
		for k in 3:
			var d := x * cos(PI * k / 3.0) + z * sin(PI * k / 3.0)
			var n := SUN_RAY.cross(d).normalized()
			var a := buf.add(from - d * 3.6, n, Color.WHITE, Vector2(0.0, 0.0))
			var b := buf.add(from + d * 3.6, n, Color.WHITE, Vector2(1.0, 0.0))
			var c := buf.add(from + d * 4.4 + SUN_RAY * reach, n, Color.WHITE, Vector2(1.0, 1.0))
			var e := buf.add(from - d * 4.4 + SUN_RAY * reach, n, Color.WHITE, Vector2(0.0, 1.0))
			buf.tri(a, b, c)
			buf.tri(a, c, e)
		buf.mesh_into(node, "Sunbeam", _beam_material(), false)


static func _beam_material() -> ShaderMaterial:
	if not Island._mats.has("sunbeam"):
		var shader := Shader.new()
		shader.code = BEAM_SHADER
		var m := ShaderMaterial.new()
		m.shader = shader
		Island._mats["sunbeam"] = m
	return Island._mats["sunbeam"]


# ---- leaves ------------------------------------------------------------------------------------------------------

## Grass and bushes on the flat parts of the top.
static func _greens(path: Path, cover: Buf, leaves: Buf, rng: RandomNumberGenerator, tufts: int, bushes: int) -> void:
	var meshes := Island.load_data().meshes
	var spots := PackedInt32Array()
	for i in cover.v.size():
		if cover.n[i].y > 0.78:
			spots.append(i)
	if spots.is_empty():
		return
	for k in tufts + bushes:
		var i := spots[rng.randi() % spots.size()]
		var bush := k >= tufts
		var mesh: Mesh = meshes["bush"][1 if rng.randf() < 0.5 else 3] if bush else meshes["grass"][rng.randi() % 3]
		var size := rng.randf_range(1.0, 1.8) if bush else rng.randf_range(1.3, 2.4)
		var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size)
		var p := cover.v[i] + Vector3(rng.randf_range(-0.5, 0.5), -0.12, rng.randf_range(-0.5, 0.5))
		_stamp(leaves, mesh, Transform3D(turn, p), Color(0, 0, 0, -1))


## Leafy strands that hang from the lip of one mouth. They stop above the rule's box, or hang beside it.
static func _vines(path: Path, leaves: Buf, rng: RandomNumberGenerator, end: float, count: int) -> void:
	var out := -1.0 if end == 0.0 else 1.0
	for k in count:
		var deg := rng.randf_range(24.0, 156.0)
		var u := WALL_CELLS + ARCH_CELLS * (1.0 - deg / 180.0)
		var a := _rock_point(path, u, end, false)
		var b := _rock_point(path, u, end, true)
		var t := path.at(end)
		var root := a.lerp(b, rng.randf_range(0.2, 0.5)) - t.basis.z * out * (path.bulge + 0.4)
		var want := rng.randf_range(2.0, 6.5)
		var steps := 0
		while steps * 0.36 < want and not _blocked(path, root + Vector3.DOWN * (steps + 1) * 0.36, end, SPARE + 0.3):
			steps += 1
		if steps < 3:
			continue
		for j in steps:
			var p := root + Vector3.DOWN * j * 0.36
			var low := float(j) / steps
			var ang := j * 2.4 + k
			for leaf in 2:
				var d := Vector3(cos(ang + leaf * PI), 0.0, sin(ang + leaf * PI))
				var w := d.cross(Vector3.UP) * lerpf(0.19, 0.10, low)
				var long := lerpf(0.50, 0.26, low)
				var n := (d + Vector3.UP * 0.8).normalized()
				var col := LEAF.lerp(LEAF_LIGHT, clampf(low * 0.8 + rng.randf() * 0.35, 0.0, 1.0))
				var c := Color(col.r, col.g, col.b, low * 0.9)
				var i0 := leaves.add(p, n, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6, low * 0.9))
				var i1 := leaves.add(p + d * long * 0.5 + w, n, c)
				var i2 := leaves.add(p + d * long * 0.5 - w, n, c)
				var i3 := leaves.add(p + d * long + Vector3.DOWN * long * 0.6, n, c)
				leaves.tri(i0, i1, i2)
				leaves.tri(i1, i3, i2)
