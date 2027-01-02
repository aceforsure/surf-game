extends SceneTree
## Step 3 of baking the island: turns bake_island.py's output into art/island/island.res.
##   godot --headless --path . --script res://tools/bake_island.gd -- /tmp/island

const TILE := 64

var _w := 0
var _h := 0
var _x0 := 0.0
var _z0 := 0.0
var _hgt := PackedFloat32Array()
var _mask := PackedByteArray()


func _initialize() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/meta.json"))
	_w = int(meta["w"])
	_h = int(meta["h"])
	_x0 = float(meta["x0"])
	_z0 = float(meta["z0"])
	var raw := FileAccess.get_file_as_bytes(dir + "/height.f32")
	_hgt = raw.to_float32_array()
	_mask = FileAccess.get_file_as_bytes(dir + "/masks.u8")
	var data := IslandData.new()
	data.origin = Vector2(_x0, _z0)
	data.heights = Image.create_from_data(_w, _h, false, Image.FORMAT_RF, raw)
	data.course_key = str(hash(str(SurfCourse.layout(_table())["ramps"])))

	var path: Array = meta["path"]
	var tris := 0
	for tz in (_h - 1) / TILE:
		for tx in (_w - 1) / TILE:
			var mid := Vector2(_x0 + (tx + 0.5) * TILE, _z0 + (tz + 0.5) * TILE)
			var d := INF
			for p in path:
				d = minf(d, mid.distance_to(Vector2(p[0], p[2 - 1])))
			var step := 1 if d < 68.0 else (2 if d < 120.0 else 4)
			var mesh := _tile(tx * TILE, tz * TILE, step)
			if mesh:
				data.ground.append(mesh)
				tris += (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("tiles %d, triangles %d" % [data.ground.size(), tris])

	data.stream = _water(meta)
	for f in meta["falls"]:
		data.falls.append(_fall(f))

	for kind in _plant_kinds():
		var flat := PackedFloat32Array()
		for p in meta[kind]:
			for v in p:
				flat.append(float(v))
		data.plants[kind] = flat
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	data.meshes = _plant_meshes(rng)
	for k in data.meshes:
		for m in data.meshes[k]:
			print("  %s: %d triangles" % [k, (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
	DirAccess.make_dir_recursive_absolute("res://art/island")
	var err := ResourceSaver.save(data, _target(), ResourceSaver.FLAG_COMPRESS)
	print("saved: %d" % err)
	quit(err)


# ---- what differs from map to map (bake_jungle.gd changes these) ----------------------------------

func _target() -> String:
	return "res://art/island/island.res"


func _table() -> Array:
	return SurfCourse.RAMPS


func _plant_kinds() -> Array:
	return ["palms_canyon", "palms_rim", "palms_beach", "bushes", "grass", "flowers", "rocks"]


func _water(meta: Dictionary) -> ArrayMesh:
	return _stream(meta["stream"])


func _plant_meshes(rng: RandomNumberGenerator) -> Dictionary:
	return {
		"palm": [Flora.palm(8.5, 1, true), Flora.palm(10.0, 2, true), Flora.palm(11.5, 3, true), Flora.palm(7.0, 4, true), Flora.palm(9.2, 5, true)],
		"palm_far": [Flora.palm(8.5, 1, false), Flora.palm(10.0, 2, false), Flora.palm(11.5, 3, false), Flora.palm(7.0, 4, false), Flora.palm(9.2, 5, false)],
		"bush": [Flora.fern(rng), Flora.broadleaf(rng), Flora.shrub(rng), Flora.broadleaf(rng), Flora.fern(rng)],
		"flower": [Flora.shrub(rng, Color(0.95, 0.05, 0.14)), Flora.shrub(rng, Color(1.0, 0.22, 0.50)), Flora.broadleaf(rng, Color(1.0, 0.36, 0.05)), Flora.shrub(rng, Color(1.0, 0.72, 0.06))],
		"grass": [Flora.grass(rng), Flora.grass(rng), Flora.grass(rng)],
		"rock": [Flora.rock(rng), Flora.rock(rng), Flora.rock(rng), Flora.rock(rng)],
	}


func _at(ix: int, iz: int) -> float:
	return _hgt[clampi(iz, 0, _h - 1) * _w + clampi(ix, 0, _w - 1)]


## One 32 m tile. Coarser tiles get a short skirt, so no gap shows where two detail levels meet.
func _tile(x0: int, z0: int, step: int) -> ArrayMesh:
	var n := TILE / step
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var highest := -INF
	for j in n + 1:
		for i in n + 1:
			var ix := x0 + i * step
			var iz := z0 + j * step
			var y := _at(ix, iz)
			highest = maxf(highest, y)
			verts.append(Vector3(_x0 + ix, y, _z0 + iz))
			norms.append(Vector3(_at(ix - 1, iz) - _at(ix + 1, iz), 2.0, _at(ix, iz - 1) - _at(ix, iz + 1)).normalized())
			var m := (clampi(iz, 0, _h - 1) * _w + clampi(ix, 0, _w - 1)) * 3
			cols.append(Color8(_mask[m], _mask[m + 1], _mask[m + 2]))
	if highest < -5.0:
		return null      # deep under the sea: never seen
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			var b := a + 1
			var c := a + n + 1
			var d := c + 1
			# split along the flatter diagonal, which keeps cliff edges clean
			if absf(verts[a].y - verts[d].y) < absf(verts[b].y - verts[c].y):
				idx.append_array([a, b, d, a, d, c])
			else:
				idx.append_array([a, b, c, b, d, c])
	var rim: Array = []
	for i in n + 1:
		rim.append(i)
	for j in range(1, n + 1):
		rim.append(j * (n + 1) + n)
	for i in range(n - 1, -1, -1):
		rim.append(n * (n + 1) + i)
	for j in range(n - 1, -1, -1):
		rim.append(j * (n + 1))
	var base := verts.size()
	for v in rim:
		verts.append(verts[v] + Vector3.DOWN * 1.5)
		norms.append(norms[v])
		cols.append(cols[v])
	for k in rim.size() - 1:
		idx.append_array([rim[k], base + k, rim[k + 1], rim[k + 1], base + k, base + k + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _ribbon(points: Array, sides: Array, half: float, ups: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var run := 0.0
	var cuts := 6
	for i in points.size():
		if i > 0:
			run += (points[i] as Vector3).distance_to(points[i - 1])
		for c in cuts + 1:
			var u := float(c) / cuts
			st.set_uv(Vector2(u, run))
			st.set_normal(ups[i])
			st.set_tangent(Plane(sides[i], 1.0))
			st.add_vertex((points[i] as Vector3) + (sides[i] as Vector3) * (u * 2.0 - 1.0) * half)
	for i in points.size() - 1:
		for c in cuts:
			var a := i * (cuts + 1) + c
			for k in [a, a + 1, a + cuts + 1, a + 1, a + cuts + 2, a + cuts + 1]:
				st.add_index(k)
	return st.commit()


func _stream(raw: Array) -> ArrayMesh:
	var pts: Array = []
	for p in raw:
		pts.append(Vector3(p[0], p[1], p[2]))
	var sides: Array = []
	var ups: Array = []
	for i in pts.size():
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var s := t.cross(Vector3.UP).normalized()
		sides.append(s)
		ups.append(s.cross(t).normalized())
	return _ribbon(pts, sides, 2.9, ups)


## A waterfall: leaves the rim, falls in an arc clear of the rock, and ends in the sand at its foot.
func _fall(f: Dictionary) -> Dictionary:
	var n := Vector3(f["n"][0], 0.0, f["n"][1])      # from the cliff towards the middle of the canyon
	var at := Vector3(f["at"][0], 0.0, f["at"][2])
	var prof: Array = f["profile"]                   # [metres into the cliff, height], from the canyon inwards
	var foot_y := float(f["at"][1])
	var top_y := -INF
	var lip := 0.0
	for p in prof:
		if float(p[1]) > top_y + 0.35:
			top_y = float(p[1])
			lip = float(p[0])
	var pts: Array = []
	var start := at - n * (lip + 5.0) + Vector3.UP * (top_y + 0.15)
	pts.append(start)
	pts.append(at - n * (lip + 1.5) + Vector3.UP * (top_y + 0.25))
	var x := lip
	var y := top_y + 0.1
	var vx := 2.2
	var vy := 0.0
	while y > foot_y - 0.5 and pts.size() < 90:
		var dt := 0.05
		x -= vx * dt
		vy += 11.0 * dt
		y -= vy * dt
		# stay in front of the rock
		for p in prof:
			if float(p[1]) > y - 0.2 and float(p[0]) < x + 0.55:
				x = float(p[0]) - 0.55
				break
		pts.append(at - n * x + Vector3.UP * y)
	var side := n.cross(Vector3.UP).normalized()
	var sides: Array = []
	var ups: Array = []
	for i in pts.size():
		sides.append(side)
		ups.append(n)
	var foot: Vector3 = pts[-1]
	foot.y = _sample(foot.x, foot.z)
	return {"mesh": _ribbon(pts, sides, float(f["width"]) * 0.5, ups), "foot": foot, "out": n, "width": float(f["width"]), "height": top_y - foot_y}


func _sample(x: float, z: float) -> float:
	return _at(int(round(x - _x0)), int(round(z - _z0)))
