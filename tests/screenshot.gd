extends SceneTree
## Renders still frames from the rider's eye. It needs the real renderer, so it needs Vulkan (a software
## driver works, slowly):
##   godot --rendering-method forward_plus --resolution 1280x720 --path . --script res://tests/screenshot.gd -- <shots>
## A shot is name:ramp:along (1 to 16, 0 to 1), name:start, or name:finish:<metres past the landing>:<height>:<turn>.
## Frames go to /tmp/shots. The environment variable FAST=1 leaves out the slow light bounce.

const OUT := "/tmp/shots"

var _main: Node
var _cam: Camera3D
var _jobs: Array = []
var _name := ""
var _wait := 0
var _settle := 10


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_jobs = Array(OS.get_cmdline_user_args())


func _process(_delta: float) -> bool:
	if _cam == null:
		if _main.get_player() == null:
			return false
		_main._lobby.hide_lobby()
		_main._hud.visible = false
		_main.set_physics_process(false)
		_main.get_player().set_physics_process(false)
		if OS.has_environment("MEDIUM"):
			_main._quality = 1
			_main._apply_quality()
			_settle = 3
		if OS.has_environment("FAST"):
			_main._quality = 0
			_main._apply_quality()
			root.scaling_3d_scale = 1.0
			_settle = 4
		_cam = Camera3D.new()
		_cam.fov = 104.0
		_cam.keep_aspect = Camera3D.KEEP_WIDTH
		_cam.near = 0.05
		_cam.far = 5000.0
		root.add_child(_cam)
		_cam.current = true
		_aim()
		return false
	_wait -= 1
	if _wait == 0:
		root.get_texture().get_image().save_png("%s/%s.png" % [OUT, _name])
		print("saved %s, %d draw calls, %.2f M triangles" % [_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
		if _jobs.is_empty():
			quit()
			return true
		_aim()
	return false


func _aim() -> void:
	var job := (_jobs.pop_front() as String).split(":")
	_name = job[0]
	_wait = _settle
	var course: Dictionary = _main.course()
	if job[1] == "start":
		_cam.position = (course["spawn"] as Vector3) + Vector3.UP * 1.63
		_cam.rotation = Vector3(-0.1, 0.0, 0.0)
	elif job[1] == "finish":
		var heading := deg_to_rad(float(course["finish_heading"]))
		_cam.position = (course["finish"] as Vector3) + SurfCourse.dir(course["finish_heading"]) * float(job[2]) + Vector3.UP * float(job[3])
		_cam.rotation = Vector3(-0.08, heading + deg_to_rad(float(job[4])), 0.0)
	else:
		var frames: Array = course["ramps"][int(job[1]) - 1]["frames"]
		var f: Dictionary = frames[int(float(job[2]) * (frames.size() - 1))]
		_cam.position = (f["ref"] as Vector3) + Vector3.UP * 1.63
		_cam.rotation = Vector3(-0.12, deg_to_rad(float(f["heading"])), 0.0)
