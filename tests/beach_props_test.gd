extends SceneTree
## Checks for the beach props (scripts/beach_props.gd). Run from the project folder, with a display:
##   xvfb-run -a -s "-screen 0 1600x900x24" /home/claude/godot-bin --rendering-method gl_compatibility --path . --script res://tests/beach_props_test.gd
## Prints PASS / FAIL lines and exits with the number of failures. It also saves two frames:
## /tmp/props_outside.png (outside the walls, 12 m up) and /tmp/props_spawn.png (the player's start).

const SHOT_OUTSIDE := "/tmp/props_outside.png"
const SHOT_CLOSE := "/tmp/props_close.png"
const SHOT_SPAWN := "/tmp/props_spawn.png"
const SETTLE_FRAMES := 40
const MIN_NODES := 40
const PALM_MIN_GAP := 2.0        # m: no prop's centre may be closer than this to a palm base

var _main
var _cam: Camera3D
var _frames := 0
var _wait := 0
var _stage := 0
var _passed := 0
var _total := 0
var _group: Node3D   # the first towel group on the course, for the close-up


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	root.add_child(_cam)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false   # let the main scene's _ready build the course
	if _wait > 0:
		_wait -= 1
		return false
	match _stage:
		0:
			_main._lobby.hide_lobby()
			_main._scoreboard.hide_board()
			_check_on_test_node()
			_check_on_course()
			_aim(Vector3(160.0, 12.0, -110.0), Vector3(0.0, 30.0, -150.0))   # outside the walls, 12 m up
			_wait = SETTLE_FRAMES
			_stage = 1
		1:
			_save(SHOT_OUTSIDE)
			if _group:
				# Close-up of one towel group, from 12 m away and 4 m up.
				var eye: Vector3 = _group.global_transform * Vector3(0.0, 4.0, 12.0)
				_aim(eye, _group.global_position + Vector3(0.0, 0.5, 0.0))
			_wait = SETTLE_FRAMES
			_stage = 2
		2:
			_save(SHOT_CLOSE)
			var spawn: Vector3 = _main._spawn
			_aim(spawn + Vector3(9.0, 6.0, 14.0), spawn + Vector3(0.0, -4.0, -10.0))   # the player's start
			_wait = SETTLE_FRAMES
			_stage = 3
		3:
			_save(SHOT_SPAWN)
			print("SUMMARY: %d/%d passed" % [_passed, _total])
			quit(_total - _passed)
			return true
	return false


## Builds on a plain test Node3D: it must add more than MIN_NODES nodes, with no collision objects.
func _check_on_test_node() -> void:
	var test_node := Node3D.new()
	test_node.name = "TestNode"
	root.add_child(test_node)
	BeachProps.build(test_node)
	var nodes := _count_nodes(test_node)
	_check(nodes > MIN_NODES, "build on a test Node3D adds more than %d nodes" % MIN_NODES, "nodes=%d" % nodes)
	var colliders := _count_colliders(test_node)
	_check(colliders == 0, "no CollisionObject3D under the props", "colliders=%d" % colliders)
	_check(test_node.has_node("BeachProps"), "props sit under one BeachProps node", "")
	root.remove_child(test_node)
	test_node.free()


## Builds on the real course: the props must keep out of the roof footprint, stay on the sand and
## keep clear of the palms. Also counts what was placed.
func _check_on_course() -> void:
	var course: Node3D = _main._course_root
	BeachProps.build(course)
	var home: Node3D = course.get_node("BeachProps")

	var roof_rect := Rect2()
	var roof_found := false
	var palms: Array = []
	for c in course.get_children():
		if c.has_meta("roof_size"):
			var size: Vector3 = c.get_meta("roof_size")
			var pos: Vector3 = c.position
			roof_rect = Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z)
			roof_found = true
		if c.has_node("Trunk") and c.has_node("Crown"):
			palms.append(Vector2(c.position.x, c.position.z))
	_check(roof_found, "course roof found, so the footprint check is real", "")
	# 16 palms stand outside the room (BeachProps), and RoomProps adds 40 inside it: 2 per side per vee.
	_check(palms.size() == 56, "the course has 56 palms (16 outside, 40 in the room)", "palms=%d" % palms.size())

	var sand := _sand_rect()
	var in_roof := 0
	var off_sand := 0
	var by_palm := 0
	var meshes := _meshes(home)
	for mi in meshes:
		var mesh_mi: MeshInstance3D = mi
		var aabb: AABB = mesh_mi.global_transform * mesh_mi.mesh.get_aabb()
		var flat := Rect2(aabb.position.x, aabb.position.z, aabb.size.x, aabb.size.z)
		if roof_rect.intersects(flat):
			in_roof += 1
		if not sand.encloses(flat):
			off_sand += 1
		var at := Vector2(mesh_mi.global_position.x, mesh_mi.global_position.z)
		for p in palms:
			if at.distance_to(p) < PALM_MIN_GAP:
				by_palm += 1
	_check(in_roof == 0, "no prop lies under the course roof footprint", "overlapping meshes=%d of %d" % [in_roof, meshes.size()])
	_check(off_sand == 0, "every prop lies on the sand", "off sand=%d" % off_sand)
	_check(by_palm == 0, "no prop stands on a palm base", "too close=%d" % by_palm)

	for g in home.get_children():
		if g.has_meta("kind") and g.get_meta("kind") == "group":
			_group = g
			break

	var groups := _count_kind(home, "group")
	var towels := _count_kind(home, "towel")
	var people := _count_kind(home, "person")
	var umbrellas := _count_kind(home, "umbrella")
	var boards := _count_kind(home, "surfboard")
	var coolers := _count_kind(home, "cooler")
	var bags := _count_kind(home, "bag")
	var castles := _count_kind(home, "castle")
	_check(groups == BeachProps.GROUP_COUNT, "towel groups placed", "groups=%d of %d" % [groups, BeachProps.GROUP_COUNT])
	_check(towels >= 2 * groups and towels <= 4 * groups, "2 to 4 towels per group", "towels=%d" % towels)
	_check(people == towels, "one person per towel", "people=%d towels=%d" % [people, towels])
	_check(umbrellas > 0 and boards == BeachProps.BOARD_COUNT and castles == 4,
		"umbrellas, surfboards and sand castles placed", "umbrellas=%d boards=%d castles=%d" % [umbrellas, boards, castles])
	print("INFO beach props: total nodes=%d, towels=%d, people=%d, umbrellas=%d, surfboards=%d, coolers=%d, bags=%d, castles=%d" % [
		_count_nodes(home), towels, people, umbrellas, boards, coolers, bags, castles])


func _sand_rect() -> Rect2:
	var size: Vector3 = MapSunnyShore.SAND_SIZE
	var centre: Vector3 = MapSunnyShore.SAND_CENTER
	return Rect2(centre.x - size.x * 0.5, centre.z - size.z * 0.5, size.x, size.z)


func _aim(eye: Vector3, target: Vector3) -> void:
	_cam.current = true
	_cam.position = eye
	_cam.look_at(target, Vector3.UP)


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	if img == null:
		_check(false, "frame captured for %s" % path, "no image (needs a display, not --headless)")
		return
	var err := img.save_png(path)
	_check(err == OK, "frame saved to %s" % path, "err=%d" % err)


func _count_nodes(node: Node) -> int:
	var n := 0
	for c in node.get_children():
		n += 1 + _count_nodes(c)
	return n


func _count_colliders(node: Node) -> int:
	var n := 0
	for c in node.get_children():
		if c is CollisionObject3D:
			n += 1
		n += _count_colliders(c)
	return n


func _count_kind(node: Node, kind: String) -> int:
	var n := 0
	for c in node.get_children():
		if c.has_meta("kind") and c.get_meta("kind") == kind:
			n += 1
		n += _count_kind(c, kind)
	return n


func _meshes(node: Node) -> Array:
	var out: Array = []
	for c in node.get_children():
		if c is MeshInstance3D:
			out.append(c)
		out.append_array(_meshes(c))
	return out


func _check(ok: bool, label: String, detail: String) -> void:
	_total += 1
	if ok:
		_passed += 1
	var suffix := "" if detail == "" else " (%s)" % detail
	print("%s beach: %s%s" % ["PASS" if ok else "FAIL", label, suffix])
