class_name MapKit
extends RefCounted
## Shared builder for surf courses. A map is a list of segments; MapKit turns them into
## collision boxes and cylinders, triggers and a route for the test bot.
## Units are metres: 1 Godot unit = 1 m. The player hull is Source scale (0.81 m wide).
##
## Segment kinds:
##   "ramp"   pitch, length, width, gap, turn, curve, segs, drop, color
##            pitch > 45.57 deg is not walkable, so it's a surf plane.
##   "flat"   length, width, gap, turn, drop. Walkable (bhop) run-out.
##   "cp"     checkpoint at the low edge of the segment before it.
##   "pillar" stone column on the segment before it: f (0 = top, 1 = bottom), offset, radius, height.
##   "finish" the finish pad, placed `gap` past the last low edge of the segment before it.
## turn is the heading change before the segment, in degrees (0 = towards -Z). gap is the
## horizontal jump after the segment. drop is how far below the previous low edge it starts.

const RAMP_THICKNESS := 0.4
const DOWN_STEP := 1.0              # minimum drop between segments
const LANDING_MARGIN := 1.15        # the next top sits this far (x the flight line) below the jump
const CHECKPOINT_UP_SLOPE := 3.0    # respawn this far up the slope from a checkpoint's low edge
const START_ZONE_HEIGHT := 6.5      # Momentum: a zone with no ceiling is at least 6.5 m tall
const START_PLATFORM_THICK := 0.5
const COLUMN_WIDTH := 2.5
const WALL_THICKNESS := 1.0         # tunnel walls
const TUNNEL_ROOF := 12.0           # default height of a tunnel roof above its run-out. Clears every jump.
const TUNNEL_ROOF_THICK := 1.0


## Builds the course under root and returns its parts. With "auto_height" (default true) it
## first runs a dry build, then raises or lowers the start so the last low edge sits
## `finish_clearance` metres above the finish pad. The course then always fits its height.
static func build_course(root: Node3D, spec: Dictionary) -> Dictionary:
	if spec.get("auto_height", true):
		var probe := Node3D.new()
		var dry := _build(probe, spec)
		probe.free()
		var target_low := float(spec.get("finish_y", 0.02)) + float(spec.get("finish_clearance", 2.0))
		var shift := target_low - (dry["last_low"] as Vector3).y
		spec = spec.duplicate()
		spec["start_top"] = float(spec["start_top"]) + shift
	return _build(root, spec)


static func _build(root: Node3D, spec: Dictionary) -> Dictionary:
	var top := float(spec["start_top"])
	var sw := float(spec["start_width"])
	var sl := float(spec["start_length"])
	var colors: Dictionary = spec["colors"]

	box(root, Vector3(sw, START_PLATFORM_THICK, sl), Vector3(0, top - START_PLATFORM_THICK * 0.5, 0), colors["platform"], Basis.IDENTITY)
	var column_h := top - START_PLATFORM_THICK
	box(root, Vector3(COLUMN_WIDTH, column_h, COLUMN_WIDTH), Vector3(0, column_h * 0.5, 0), colors["column"], Basis.IDENTITY)

	var course := {
		"spawn": Vector3(0, top, 0),
		"start_area": trigger(root, Vector3(sw, START_ZONE_HEIGHT, sl), Vector3(0, top + START_ZONE_HEIGHT * 0.5, 0)),
		"checkpoints": [],
		"route": [],
		"finish_area": null,
		"path_m": 0.0,
		"last_low": Vector3(0, top, -sl * 0.5),
	}

	var high := Vector3(0, top, -sl * 0.5)   # front edge of the start platform
	var low := high
	var fwd := Vector3(0, 0, -1)
	var heading := 0.0
	var gap := 0.0
	var prev_pitch := 0.0
	var last_kind := ""
	var last: Dictionary = {}
	var last_pieces: Array = []      # the pieces of the most recent ramp or flat
	var first := true
	var auto_cp := bool(spec.get("auto_checkpoints", false))

	for seg in spec["segments"]:
		var kind: String = seg["kind"]
		if kind == "cp":
			# Explicit checkpoint segments are only used when auto_checkpoints is off.
			if not auto_cp:
				(course["checkpoints"] as Array).append(_checkpoint(root, last))
		elif kind == "pillar":
			_pillar(root, last, seg, colors["stone"])
		elif kind == "wall":
			# Every piece of the ramp before it, so the wall runs the full length of the ramp.
			for piece in last_pieces:
				_wall(root, piece, seg, colors)
		elif kind == "finish":
			var size := float(seg.get("size", 10.0))
			var y := float(spec.get("finish_y", 0.02))
			var center := low + fwd * (gap + size * 0.5)
			center.y = y - 0.25
			box(root, Vector3(size, 0.5, size), center, colors["finish"], Basis.IDENTITY)
			course["finish_area"] = trigger(root, Vector3(size, 2.0, size), Vector3(center.x, y + 1.0, center.z))
			(course["route"] as Array).append(Vector3(center.x, y, center.z))
			course["path_m"] = float(course["path_m"]) + gap + size * 0.5
		else:  # "ramp" or "flat"
			# With auto_checkpoints, every run-out starts with a checkpoint at the end of the ramp before it.
			if kind == "flat" and auto_cp and last_kind == "ramp":
				(course["checkpoints"] as Array).append(_checkpoint(root, last))
			heading += float(seg.get("turn", 0.0))
			var pitch := float(seg.get("pitch", 50.0)) if kind == "ramp" else 0.0
			var length := float(seg["length"])
			var width := float(seg.get("width", 12.0))
			var color: Variant = colors["flat"] if kind == "flat" else colors["ramp"]
			if not first:
				# A jump falls about gap * tan(pitch) before the next top edge. That top has to sit
				# below the flight line, or the rider flies under it.
				var default_drop := DOWN_STEP + maxf(0.0, gap * tan(deg_to_rad(prev_pitch))) * LANDING_MARGIN
				high = low + fwd * gap + Vector3(0, -float(seg.get("drop", default_drop)), 0)
			first = false

			var pieces := int(seg.get("segs", 1))
			var curve := float(seg.get("curve", 0.0))
			var step := curve / pieces
			# A kicker: the last lip_segs pieces bend from the ramp's pitch up to lip_pitch. A negative
			# lip_pitch rises, so the rider leaves the top of the ramp with speed and flies off it.
			var lip_segs := int(seg.get("lip_segs", 0))
			var lip_pitch := float(seg.get("lip_pitch", pitch))
			var seg_high := high
			var tunnel := kind == "flat" and bool(seg.get("tunnel", false))
			last_pieces = []
			for s in pieces:
				var yaw := heading + step * (s + 0.5)
				var piece_pitch := pitch
				if lip_segs > 0 and s >= pieces - lip_segs:
					piece_pitch = lerpf(pitch, lip_pitch, float(s - (pieces - lip_segs) + 1) / float(lip_segs))
				last = _surface(root, seg_high, yaw, piece_pitch, length / pieces, width, color)
				last_pieces.append(last)
				if tunnel:
					_tunnel(root, last, spec, colors)
				seg_high = last["low"]
				(course["route"] as Array).append(last["mid"])
			heading += curve

			low = last["low"]
			fwd = _fwd_of(last["rot"])
			gap = float(seg.get("gap", 0.0))
			prev_pitch = lip_pitch if lip_segs > 0 else pitch
			last_kind = kind
			course["last_low"] = low
			course["path_m"] = float(course["path_m"]) + length + gap

	return course


## One sloped or flat slab. high is the top edge at its upper end. Returns the pieces the
## builder needs: centre, basis, low and mid points on the top surface, length and width.
static func _surface(root: Node3D, high: Vector3, yaw_deg: float, pitch_deg: float, length: float, width: float, color: Variant) -> Dictionary:
	var rot := Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch_deg))
	var center := high - rot * Vector3(0, RAMP_THICKNESS * 0.5, length * 0.5)
	box(root, Vector3(width, RAMP_THICKNESS, length), center, color, rot)
	return {
		"center": center,
		"rot": rot,
		"length": length,
		"width": width,
		"low": center + rot * Vector3(0, RAMP_THICKNESS * 0.5, -length * 0.5),
		"mid": center + rot * Vector3(0, RAMP_THICKNESS * 0.5, 0.0),
	}


## Checkpoint just past the low edge of piece. Respawn is a few metres up the slope.
static func _checkpoint(root: Node3D, piece: Dictionary) -> Dictionary:
	var rot: Basis = piece["rot"]
	var low: Vector3 = piece["low"]
	var down := rot * Vector3(0, 0, -1)
	var spawn := low - down * CHECKPOINT_UP_SLOPE + rot * Vector3.UP * 0.5
	var fwd := _fwd_of(rot)
	var area := trigger(root, Vector3(float(piece["width"]), 3.0, 4.0), low + fwd * 1.5 + Vector3(0, 1.5, 0))
	return {"area": area, "spawn": spawn}


## Roofed tunnel over one flat run-out: a wall on each side and a roof, both ends open.
## The roof sits roof_h above the run-out, well clear of every jump. Its bottom height is
## stored as meta "roof_bottom" and its footprint as "roof_size", so tests can check clearance.
static func _tunnel(root: Node3D, piece: Dictionary, spec: Dictionary, colors: Dictionary) -> void:
	var roof_h := float(spec.get("tunnel_roof", TUNNEL_ROOF))
	var width := float(piece["width"])
	var length := float(piece["length"])
	var rot: Basis = piece["rot"]
	var top: Vector3 = piece["mid"]
	var wall_mat: Variant = colors.get("wall", colors["flat"])
	var roof_mat: Variant = colors.get("roof", colors["flat"])
	var sideways := bool(spec.get("tunnel_sideways", false))

	for side in [-1.0, 1.0]:
		# Each wall runs from half a metre below the run-out up to the roof's underside.
		var wall_h := roof_h + 0.5
		var local := Vector3(side * (width * 0.5 + WALL_THICKNESS * 0.5), (roof_h - 0.5) * 0.5, 0.0)
		var wall := box(root, Vector3(WALL_THICKNESS, wall_h, length), top + rot * local, wall_mat, rot)
		if sideways:
			wall.set_meta("sideways_surf", true)

	var roof_w := width + WALL_THICKNESS * 2.0
	var roof_center := top + rot * Vector3(0.0, roof_h + TUNNEL_ROOF_THICK * 0.5, 0.0)
	var roof := box(root, Vector3(roof_w, TUNNEL_ROOF_THICK, length), roof_center, roof_mat, rot)
	roof.set_meta("roof_bottom", top.y + roof_h)
	roof.set_meta("roof_size", Vector3(roof_w, 0.0, length))

	if bool(spec.get("tunnel_lights", false)):
		# The roof blocks the sun, so the floor would only get the blue sky light. Warm lanterns
		# every 24 m keep the floor and walls warm, and give the tunnel a lit, cosy look.
		var count := maxi(int(round(length / 24.0)), 1)
		for k in count:
			var along := -length * 0.5 + length * (float(k) + 0.5) / float(count)
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.78, 0.5)
			lamp.light_energy = 2.6
			lamp.omni_range = 22.0
			lamp.shadow_enabled = false
			lamp.position = top + rot * Vector3(0.0, 4.5, along)   # hung about 4.5 m above the floor, close enough to light it
			root.add_child(lamp)


## Sideways wall beside a surf ramp. The lane-side face is a lattice plate tagged sideways:
## hold A or D while touching it and you stay on it. A sandstone face stands behind it.
static func _wall(root: Node3D, piece: Dictionary, seg: Dictionary, colors: Dictionary) -> void:
	var side := float(seg.get("side", 1.0))
	var height := float(seg.get("height", 9.0))
	var length := float(piece["length"]) * float(seg.get("length_frac", 0.9))
	var half := float(piece["width"]) * 0.5
	var rot: Basis = piece["rot"]
	var mid: Vector3 = piece["mid"]
	_face(root, mid, rot, side * (half + 0.15), length, height, colors["wall"], false)
	_face(root, mid, rot, side * half, length, height, colors["plate"], true)


## A vertical quad that stands on a sloped surface. It runs along the surface at lateral offset
## `lateral` (across the slope), from 1 m below the surface up to height above it. Visible from
## both sides. Collides from both sides too, so the player can ride it either way.
static func _face(root: Node3D, mid: Vector3, rot: Basis, lateral: float, length: float, height: float, material: Variant, sideways: bool) -> StaticBody3D:
	var lat := Vector3(rot.x.x, 0.0, rot.x.z).normalized()
	var normal := -lat * signf(lateral)
	var a := mid + rot * Vector3(0.0, 0.0, -length * 0.5) + lat * lateral
	var b := mid + rot * Vector3(0.0, 0.0, length * 0.5) + lat * lateral
	var down := Vector3(0.0, -1.0, 0.0)
	var up := Vector3(0.0, height, 0.0)
	var corners: Array[Vector3] = [a + down, b + down, b + up, a + up]
	var uvs: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(length / 4.0, 0.0), Vector2(length / 4.0, (height + 1.0) / 4.0), Vector2(0.0, (height + 1.0) / 4.0)]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for flip in [false, true]:
			var order: Array = tri if not flip else [tri[0], tri[2], tri[1]]
			for k in order:
				st.set_normal(normal if not flip else -normal)
				st.set_uv(uvs[k])
				st.add_vertex(corners[k])
				faces.append(corners[k])

	var mesh := st.commit()
	mesh.surface_set_material(0, _material_of(material))
	var body := StaticBody3D.new()
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	if sideways:
		body.set_meta("sideways_surf", true)
	root.add_child(body)
	return body


## Stone column standing on the top surface of piece. Sunk 1 m into the slope so it never floats.
static func _pillar(root: Node3D, piece: Dictionary, seg: Dictionary, color: Variant) -> void:
	var f := float(seg.get("f", 0.5))
	var offset := float(seg.get("offset", 0.0))
	var radius := float(seg.get("radius", 1.2))
	var height := float(seg.get("height", 3.0))
	var length := float(piece["length"])
	var local := Vector3(offset, RAMP_THICKNESS * 0.5, length * 0.5 - f * length)
	var pt: Vector3 = (piece["center"] as Vector3) + (piece["rot"] as Basis) * local
	var total := height + 1.0
	cylinder(root, radius, total, Vector3(pt.x, pt.y - 1.0 + total * 0.5, pt.z), color)


## Horizontal forward direction of a basis (the way the slab runs downhill), as a unit vector.
static func _fwd_of(rot: Basis) -> Vector3:
	var d := rot * Vector3(0, 0, -1)
	return Vector3(d.x, 0, d.z).normalized()


## Solid box: a StaticBody3D with a visible mesh and a box collision shape.
## color is a Color (plain colour) or a Material (textured).
static func box(root: Node3D, size: Vector3, center: Vector3, color: Variant, rot: Basis, material: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = Transform3D(rot, center)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material if material != null else _material_of(color)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	return body


## Solid upright cylinder (pillars, columns), with a matching CylinderShape3D.
static func cylinder(root: Node3D, radius: float, height: float, center: Vector3, color: Variant) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.material = _material_of(color)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	return body


## Trigger volume (Area3D with a box shape). Fires body_entered / body_exited for the player.
static func trigger(root: Node3D, size: Vector3, center: Vector3) -> Area3D:
	var area := Area3D.new()
	area.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	area.add_child(collision)
	root.add_child(area)
	return area


## Visual-only mesh (no collision): trees, plants, decoration.
static func deco(root: Node3D, mesh: Mesh, center: Vector3, color: Color) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material_for(color)
	visual.position = center
	root.add_child(visual)


## Water plane at height y. The mesh needs subdivisions for the shader's wave displacement.
static func water(root: Node3D, y: float, material: ShaderMaterial) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)   # far enough that the sea edge sits inside the fog
	plane.subdivide_width = 240
	plane.subdivide_depth = 240
	plane.material = material
	var ocean := MeshInstance3D.new()
	ocean.mesh = plane
	ocean.position = Vector3(0, y, 0)
	root.add_child(ocean)


static func material_for(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat


## A colour from the spec becomes a plain material. A material from the spec is used as it is.
static func _material_of(value: Variant) -> Material:
	if value is Material:
		return value
	return material_for(value)


static func shader_material(path: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(path) as Shader
	return mat
