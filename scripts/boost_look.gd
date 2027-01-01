class_name BoostLook
extends RefCounted
## A boost pad: glowing arrows that run along the ramp's face, with a lit frame, and hoops of light over the
## jump that follows. Ride over it or the next jump is too long. Visual only.

const LIFT := 0.04          # m above the face


static func build(root: Node3D, ramp: Dictionary) -> void:
	var home := Node3D.new()
	home.name = "BoostLook%d" % (int(ramp["index"]) + 1)
	root.add_child(home)
	var rows := SurfCourse.boost_pad(ramp)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first: float = rows[0]["at"]
	for f in rows:
		for k in 2:
			var up: float = SurfCourse.BOOST_UP.x if k == 0 else SurfCourse.BOOST_UP.y
			st.set_normal((SurfCourse.face_point(f, ramp["face"], up, 1.0) - SurfCourse.face_point(f, ramp["face"], up, 0.0)).normalized())
			st.set_uv(Vector2(k, float(f["at"]) - first))
			st.add_vertex(SurfCourse.face_point(f, ramp["face"], up, LIFT))
	for i in rows.size() - 1:
		for k in [0, 1, 2, 1, 3, 2]:
			st.add_index(i * 2 + k)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/boost.gdshader") as Shader
	mat.set_shader_parameter("size", Vector2((SurfCourse.BOOST_UP.y - SurfCourse.BOOST_UP.x) * float(ramp["face"]), float(rows[-1]["at"]) - first))
	var pad := MeshInstance3D.new()
	pad.mesh = RampLook._face_outward(st.commit())
	pad.material_override = mat
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(pad)
	_hoops(home, ramp)


## Three hoops of light along the flight to the next ramp, wide enough to fly through from anywhere.
static func _hoops(home: Node3D, ramp: Dictionary) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 5.0
	torus.outer_radius = 5.32
	torus.rings = 48
	torus.ring_segments = 8
	var pos: Vector3 = ramp["exit_pos"]
	var vel: Vector3 = ramp["exit_vel"]
	for i in 3:
		var t := 0.18 + 0.24 * i
		var along := (vel + Vector3.DOWN * SurfCourse.GRAVITY * t).normalized()
		var mat := StandardMaterial3D.new()
		var color := Color(1.0, 0.78, 0.15).lerp(Color(1.0, 0.25, 0.5), i / 2.0)
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.6
		var hoop := MeshInstance3D.new()
		hoop.mesh = torus
		hoop.material_override = mat
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var x := along.cross(Vector3.UP).normalized()
		hoop.transform = Transform3D(Basis(x, along, x.cross(along)), pos + vel * t + Vector3.DOWN * 0.5 * SurfCourse.GRAVITY * t * t + Vector3.UP * 1.2)
		home.add_child(hoop)
