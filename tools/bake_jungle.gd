extends "res://tools/bake_island.gd"
## Step 3 of baking the jungle: turns bake_jungle.py's output into art/island/jungle.res.
##   godot --headless --path . --script res://tools/bake_jungle.gd -- /tmp/jungle_bake

func _target() -> String:
	return "res://art/island/jungle.res"


func _table() -> Array:
	return JungleCourse.RAMPS


func _plant_kinds() -> Array:
	return ["giants", "crowns", "palms", "ferns", "leaves", "flowers", "grass", "mushrooms", "bushes", "hangs", "rocks"]


## The stream above and below the gorge, and the river at its bottom, as one mesh.
func _water(meta: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	for part in meta["stream"]:
		st.append_from(_stream(part), 0, Transform3D.IDENTITY)
	var pts: Array = []
	var sides: Array = []
	var ups: Array = []
	for p in meta["river"]:
		pts.append(Vector3(p[0], p[1], p[2]))
	for i in pts.size():
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		sides.append(t.cross(Vector3.UP).normalized())
		ups.append(Vector3.UP)
	st.append_from(_ribbon(pts, sides, 21.0, ups), 0, Transform3D.IDENTITY)
	return st.commit()


func _plant_meshes(rng: RandomNumberGenerator) -> Dictionary:
	return JungleFlora.all(rng)
