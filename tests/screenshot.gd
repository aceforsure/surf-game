extends SceneTree
## Renders still frames of both courses and of the course menu. Needs a display:
##   xvfb-run -a /home/claude/godot-bin --rendering-method gl_compatibility --path . --script res://tests/screenshot.gd
## Frames go to /tmp/shots/<course>_<view>.png.

const OUT_DIR := "/tmp/shots"
const SETTLE_FRAMES := 40

var _main
var _cam: Camera3D
var _jobs: Array = []
var _job: Dictionary = {}
var _wait := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	root.add_child(_cam)
	for m in [0, 1]:
		for v in ["start", "mid", "far"]:
			_jobs.append({"map": m, "view": v})
	_jobs.append({"map": 0, "view": "wall"})     # close-up of a sideways lattice face
	_jobs.append({"map": 0, "view": "tunnel"})   # inside a roofed run-out on Sunny Shore
	_jobs.append({"map": 1, "view": "tunnel"})   # inside a covered log bridge on Jungle Run
	_jobs.append({"map": 1, "view": "board"})
	_jobs.append({"map": 0, "view": "menu"})   # last, because the menu stays open


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			var img := root.get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [OUT_DIR, _key(_job["map"]), _job["view"]])
			print("saved %s %s" % [_job["map"], _job["view"]])
		return false
	if _jobs.is_empty():
		quit(0)
		return true
	_job = _jobs.pop_front()
	_main.load_map(_job["map"])
	_main._lobby.hide_lobby()          # the lobby opens at start; hide it so the frames show the game
	_main._scoreboard.hide_board()
	var route: Array = _main.route
	var mid: Vector3 = route[route.size() / 2]
	var spawn: Vector3 = _main._spawn
	var eye: Vector3
	var target: Vector3
	match _job["view"]:
		"start":
			eye = spawn + Vector3(9.0, 6.0, 14.0)
			target = spawn + Vector3(0.0, -4.0, -10.0)
		"mid":
			eye = mid + Vector3(-25.0, 14.0, 40.0)
			target = mid
		"board":
			eye = spawn + Vector3(9.0, 6.0, 14.0)
			target = spawn + Vector3(0.0, -4.0, -10.0)
			# Sample rows, to check the layout: the current course is highlighted and rows are sorted by it.
			# Stop the game refreshing the board, so these sample rows stay on screen.
			_main._board_refresh_left = 1000.0
			_main._scoreboard.show_board(["Sunny Shore", "Jungle Run"], 1, [
				{"name": "You", "bests": {0: 63.04, 1: 77.71}, "me": true},
				{"name": "Alex", "bests": {0: 61.2}, "me": false},
				{"name": "Sam", "bests": {1: 70.5}, "me": false},
			])
		"wall":
			var plate := _first_plate()
			var c := _mesh_center(plate)
			var n := _mesh_normal(plate)
			eye = c + n * 6.0 + Vector3(0.0, 2.0, 0.0)
			target = c
		"tunnel":
			var roof := _first_roof()
			var rp: Vector3 = roof.global_position
			var fwd := -roof.global_transform.basis.z
			eye = rp + Vector3(0.0, -6.0, 0.0) - fwd * 18.0
			target = rp + Vector3(0.0, -5.0, 0.0) + fwd * 20.0
		"menu":
			eye = spawn + Vector3(9.0, 6.0, 14.0)
			target = spawn + Vector3(0.0, -4.0, -10.0)
			_main._scoreboard.hide_board()
			_main._hud.toggle_menu()
		_:
			eye = mid + Vector3(-160.0, 120.0, 200.0)
			target = mid
	_cam.current = true
	_cam.position = eye
	_cam.look_at(target, Vector3.UP)
	_wait = SETTLE_FRAMES
	return false


## First lattice face on a ramp (a sideways quad, not a tunnel box).
func _first_plate() -> Node3D:
	for c in _main._course_root.get_children():
		if c is StaticBody3D and c.has_meta("sideways_surf") and not ((c.get_child(0) as MeshInstance3D).mesh is BoxMesh):
			return c
	return null


## First roofed tunnel.
func _first_roof() -> Node3D:
	for c in _main._course_root.get_children():
		if c is StaticBody3D and c.has_meta("roof_bottom"):
			return c
	return null


## Centre of a quad body's mesh, in world space.
func _mesh_center(body: Node3D) -> Vector3:
	var arrays := (body.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sum := Vector3.ZERO
	for v in verts:
		sum += body.global_transform * v
	return sum / float(verts.size())


## Face normal of a quad body, in world space.
func _mesh_normal(body: Node3D) -> Vector3:
	var arrays := (body.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	return (body.global_transform.basis * normals[0]).normalized()


func _key(index: int) -> String:
	return "sunny" if index == 0 else "jungle"
