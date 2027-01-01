extends SceneTree
## Renders the launcher's pictures from the game itself: a surfer on one of the ramps, and plain views.
##   godot --rendering-method forward_plus --resolution 1920x1080 --path . --script res://tools/render_art.gd -- <shots>
## A surfer shot is  name:ramp:along:ahead:side:up:fov[:look_up[:sun_yaw:sun_pitch]]
##   ramp 1 to 16, along 0 to 1, then the camera's place measured from the surfer in metres
##   (ahead of them, out from the face, up). look_up moves the aim above the board.
## Frames go to /tmp/shots. HIGH=1 uses full quality.

var _main: Node
var _cam: Camera3D
var _surfer: Node3D
var _model: SurferModel
var _jobs: Array = []
var _name := ""
var _wait := 0
var _settle := 6


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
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
		_main.get_player().visible = false
		_main._quality = 0
		_main._apply_quality()
		root.scaling_3d_scale = 1.0
		if OS.has_environment("HIGH"):
			# a larger picture, scaled down afterwards, smooths edges faster than MSAA on a software renderer
			_main._env.ssao_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(3072, true)
			_main._sun.directional_shadow_max_distance = 120.0
			_settle = 3
		_cam = Camera3D.new()
		_cam.near = 0.05
		_cam.far = 5000.0
		root.add_child(_cam)
		_cam.current = true
		_surfer = Node3D.new()
		_model = SurferModel.new()
		_surfer.add_child(_model)
		_surfer.add_child(_spray())
		root.add_child(_surfer)
		_aim()
		return false
	_wait -= 1
	if _wait == 0:
		root.get_texture().get_image().save_png("/tmp/shots/%s.png" % _name)
		print("saved %s, %d draw calls, %.2f M triangles, %.0f s" % [_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Time.get_ticks_msec() / 1000.0])
		if _jobs.is_empty():
			quit()
			return true
		_aim()
	return false


func _aim() -> void:
	var job := (_jobs.pop_front() as String).split(":")
	_name = job[0]
	_wait = _settle
	if job[1] == "eye":
		_view(job)
		return
	_surfer.visible = true
	var ramp: Dictionary = _main.course()["ramps"][int(job[1]) - 1]
	var frames: Array = ramp["frames"]
	var f: Dictionary = frames[int(float(job[2]) * (frames.size() - 1))]
	var fwd := SurfCourse.dir(f["heading"]) * cos(float(f["pitch"])) + Vector3.DOWN * sin(float(f["pitch"]))
	var toward: Vector3 = f["toward"]
	var roll := deg_to_rad(SurfCourse.ROLL)
	var normal := (-toward * sin(roll) + Vector3.UP * cos(roll)).normalized()
	var at := SurfCourse.face_point(f, ramp["face"], 0.56, 0.05)
	# the board lies on the face; the rider's back is to the drop on a right-hand ramp
	_surfer.transform = Transform3D(Basis(fwd.cross(normal).normalized(), normal, -fwd).orthonormalized(), at)
	(_model.get_node("rider") as Node3D).rotation.z = float(ramp["side"]) * SurferModel.LEAN_BACK * -1.0
	_cam.fov = float(job[6])
	_cam.position = at + fwd * float(job[3]) - toward * float(job[4]) + Vector3.UP * float(job[5])
	var aim := at + normal * 0.5 + Vector3.UP * (float(job[7]) if job.size() > 7 else 0.3)
	if job.size() > 10:
		aim += _cam.global_basis.x * 0.0 + (aim - _cam.position).cross(Vector3.UP).normalized() * float(job[10])
	_cam.look_at(aim)
	var e: Dictionary = MapSunnyShore.environment()
	_main._sun.rotation_degrees = Vector3(float(job[9]), float(job[8]), 0.0) if job.size() > 9 else e["sun_rot"]


## A plain view:  name:eye:ramp:along:back:up:turn:tilt:fov  measured from the rider's line on a ramp.
func _view(job: PackedStringArray) -> void:
	_surfer.visible = false
	_main._sun.rotation_degrees = MapSunnyShore.environment()["sun_rot"]
	var frames: Array = _main.course()["ramps"][int(job[2]) - 1]["frames"]
	var f: Dictionary = frames[int(float(job[3]) * (frames.size() - 1))]
	_cam.fov = float(job[8])
	_cam.position = (f["ref"] as Vector3) - SurfCourse.dir(f["heading"]) * float(job[4]) + Vector3.UP * float(job[5])
	_cam.rotation = Vector3(deg_to_rad(float(job[7])), deg_to_rad(float(f["heading"]) + float(job[6])), 0.0)


## Water thrown up by the board's tail.
func _spray() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 900
	p.lifetime = 0.9
	p.preprocess = 0.9
	p.local_coords = true
	p.position = Vector3(0.0, 0.05, 0.75)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.22, 0.02, 0.35)
	pm.direction = Vector3(-0.35, 0.42, 1.0)
	pm.spread = 15.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.5
	pm.gravity = Vector3(0.0, -6.5, 0.0)
	pm.scale_min = 0.25
	pm.scale_max = 1.3
	p.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.016
	drop.height = 0.032
	drop.radial_segments = 8
	drop.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.97, 1.0)
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color(0.5, 0.75, 0.85)
	m.emission_energy_multiplier = 0.25
	drop.material = m
	p.draw_pass_1 = drop
	return p
