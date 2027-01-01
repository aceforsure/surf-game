extends SceneTree
## Checks for BeachSea (scripts/beach_sea.gd), then two still frames.
##   1. BeachSea.build adds more than 30 nodes, and none of them is a CollisionObject3D.
##   2. Every piece except the sea foam and shallows is at least 60 m from the course centreline.
##   3. Frames: one from just outside the course wall at 15 m up (/tmp/sea_outside.png), and one from
##      the sand near the shore, 12 m up, looking out over the pier, tower, boats and foam (/tmp/sea_shore.png).
## Needs a display for the frames. Run from the project folder:
##   xvfb-run -a -s "-screen 0 1600x900x24" /home/claude/godot-bin --rendering-method gl_compatibility --path . --script res://tests/beach_sea_test.gd

const MIN_NODES: int = 30
const CLEARANCE: float = 60.0
const SETTLE_FRAMES: int = 40
const READY_FRAMES_MAX: int = 600          # give up waiting for main.gd to build the course after this many frames
## Each view: camera position, the point it looks at, vertical field of view in degrees, and the output file.
const VIEWS: Array = [
	{"eye": Vector3(24.0, 15.0, -20.0), "aim": Vector3(60.0, 0.0, 320.0), "fov": 60.0, "path": "/tmp/sea_outside.png"},
	{"eye": Vector3(0.0, 12.0, 170.0), "aim": Vector3(0.0, 0.0, 330.0), "fov": 80.0, "path": "/tmp/sea_shore.png"},
]

var _main
var _holder: Node3D
var _cam: Camera3D
var _passed: int = 0
var _total: int = 0
var _frames: int = 0
var _view: int = -1      # index into VIEWS; -1 until the checks have run
var _wait: int = 0


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _view < 0:
		# main.gd builds the lobby and the course in _ready, which runs after _initialize.
		if _main._lobby == null or _main.route.is_empty():
			if _frames > READY_FRAMES_MAX:
				_check("main scene is ready", false, "no course after %d frames" % _frames)
				quit(1)
				return true
			return false
		_setup()
		return false
	_wait -= 1
	if _wait > 0:
		return false
	_save_view()
	_view += 1
	if _view >= VIEWS.size():
		print("SUMMARY %d/%d passed" % [_passed, _total])
		quit(0 if _passed == _total else 1)
		return true
	_start_view()
	return false


func _setup() -> void:
	_main._lobby.hide_lobby()
	_main._scoreboard.hide_board()
	_main._hud.visible = false

	_holder = Node3D.new()
	_holder.name = "BeachSeaTest"
	_main.add_child(_holder)
	BeachSea.build(_holder)

	_check_nodes()
	_check_collision()
	_check_clearance()

	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.current = true
	_view = 0
	_start_view()


func _start_view() -> void:
	var v: Dictionary = VIEWS[_view]
	_cam.fov = v["fov"]
	_cam.position = v["eye"]
	_cam.look_at(v["aim"], Vector3.UP)
	_wait = SETTLE_FRAMES


func _save_view() -> void:
	var path: String = VIEWS[_view]["path"]
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(path)
	_check("frame saved to %s" % path, err == OK, "save_png returned %d" % err)


func _check_nodes() -> void:
	var count: int = _descendants(_holder).size()
	_check("BeachSea adds more than %d nodes" % MIN_NODES, count > MIN_NODES, "%d nodes" % count)


func _check_collision() -> void:
	var bodies: int = 0
	for node in _descendants(_holder):
		if node is CollisionObject3D:
			bodies += 1
	_check("no CollisionObject3D nodes", bodies == 0, "%d collision nodes" % bodies)


func _check_clearance() -> void:
	# The centreline: the spawn point, then the route points the course runs through.
	var line: Array = [_main._spawn]
	line.append_array(_main.route)
	var nearest: float = INF
	var nearest_name: String = ""
	for node in _descendants(_holder):
		if not (node is MeshInstance3D):
			continue
		var node_name: String = String(node.name)
		if node_name.begins_with("BeachSea_Foam") or node_name.begins_with("BeachSea_Shallows"):
			continue   # sea foam and shallows lie at the shore by design
		var d: float = _distance_xz((node as Node3D).global_position, line)
		if d < nearest:
			nearest = d
			nearest_name = node_name
	_check("pieces at least %d m from the course centreline" % int(CLEARANCE), nearest >= CLEARANCE,
		"nearest %.1f m (%s)" % [nearest, nearest_name])


## Horizontal (XZ) distance from p to the nearest segment of the polyline in line.
func _distance_xz(p: Vector3, line: Array) -> float:
	var flat: Vector2 = Vector2(p.x, p.z)
	var best: float = INF
	for i in range(line.size() - 1):
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(flat, Vector2(a.x, a.z), Vector2(b.x, b.z))
		best = minf(best, flat.distance_to(q))
	return best


## Every node below node, depth first.
func _descendants(node: Node) -> Array:
	var found: Array = []
	for child in node.get_children():
		found.append(child)
		found.append_array(_descendants(child))
	return found


func _check(label: String, ok: bool, detail: String) -> void:
	_total += 1
	if ok:
		_passed += 1
	print("%s %s (%s)" % ["PASS" if ok else "FAIL", label, detail])
