extends SceneTree
## Step 1 of baking the island: writes the course as JSON for tools/bake_island.py.
##   godot --headless --path . --script res://tools/dump_course.gd -- /tmp/island/course.json

func _initialize() -> void:
	var l := SurfCourse.layout()
	var out := {"start_top": l["start_top"], "finish": _v(l["finish"]), "finish_heading": l["finish_heading"], "ramps": []}
	for r in l["ramps"]:
		var frames := []
		for f in r["frames"]:
			frames.append({"ref": _v(f["ref"]), "heading": f["heading"], "low": _v(SurfCourse.face_point(f, r["face"], 0.0)), "high": _v(SurfCourse.face_point(f, r["face"], f["top"]))})
		(out["ramps"] as Array).append({"side": r["side"], "kind": r["kind"], "frames": frames})
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()


func _v(p: Vector3) -> Array:
	return [p.x, p.y, p.z]
