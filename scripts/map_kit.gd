class_name MapKit
extends RefCounted
## Shared builder for surf courses. A map is a list of segments; MapKit turns them into
## collision boxes and cylinders, triggers and a route for the test bot.
## Units are metres: 1 Godot unit = 1 m. The player hull is Source scale (0.81 m wide).
##
## Segment kinds:
##   "ramp"   pitch, length, width, gap, turn, curve, segs, drop, lip_segs, lip_pitch
##            pitch > 45.57 deg is not walkable, so it's a surf plane. A negative pitch rises:
##            a kicker that launches the rider over the gap after it. With segs > 1 the ramp is
##            split into pieces that turn a little each, so the rider stays on the curve.
##   "vee"    pitch, length, width, roll, turn. A triangular channel: two steep slabs meet at a floor
##            that runs downhill. The rider glides down the inside of the V, no jump and no W needed.
##            Each vee starts where the one before ends, so the course never stops for a landing.
##   "flat"   length, width, gap, turn, drop. Walkable (bhop) run-out.
##   "wall"   sideways lattice face beside the ramp before it: side, height, length_frac.
##   "cp"     checkpoint at the low edge of the segment before it.
##   "pillar" stone column on the segment before it: f (0 = top, 1 = bottom), offset, radius, height.
##   "finish" the finish pad, placed `gap` past the last low edge of the segment before it.
## turn is the heading change before the segment, in degrees (0 = towards -Z). gap is the
## horizontal jump after the segment. drop is how far below the previous low edge it starts.
##
## Enclosure (spec "enclosed", default true): plain solid outer walls stand OUTER_WALL_OFFSET
## metres either side of every piece, gap and the start and finish. One roof covers the whole
## course at the highest point plus ROOF_ABOVE metres, so the rider never sees the sky, the sea or
## the terrain. The walls are ordinary solid walls, not sideways surfaces.

const RAMP_THICKNESS := 0.4
const DOWN_STEP := 1.0              # minimum drop between segments
const LANDING_MARGIN := 1.15        # the next top sits this far (x the flight line) below the jump
const CHECKPOINT_UP_SLOPE := 3.0    # respawn this far up the slope from a checkpoint's low edge
const START_ZONE_HEIGHT := 6.5      # Momentum: a zone with no ceiling is at least 6.5 m tall
const START_PLATFORM_THICK := 0.5
const COLUMN_WIDTH := 2.5
const WALL_THICKNESS := 1.0
const OUTER_WALL_OFFSET := 14.0     # metres from the centreline to each outer wall
const ROOF_ABOVE := 10.0            # the roof sits this far above the highest point of the course
const ROOF_THICK := 1.0
const LAMP_SPACING := 24.0          # m between lanterns along a piece
const LAMP_HEIGHT := 4.5            # m a lantern hangs above the surface it lights
const PLATE_DEPTH := 1.5            # m the room's floor plate lies under the channel's floor (vee)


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
	var enclosed := bool(spec.get("enclosed", true))
	# Every piece of the course is noted here, so the walls and the roof can be laid out once the
	# highest point is known.
	var shell := {"pieces": [], "top_y": top}

	box(root, Vector3(sw, START_PLATFORM_THICK, sl), Vector3(0, top - START_PLATFORM_THICK * 0.5, 0), colors["platform"], Basis.IDENTITY)
	var column_h := top - START_PLATFORM_THICK
	box(root, Vector3(COLUMN_WIDTH, column_h, COLUMN_WIDTH), Vector3(0, column_h * 0.5, 0), colors["column"], Basis.IDENTITY)
	if enclosed:
		_note(shell, Vector3(0, top, 0), Basis.IDENTITY, sl, sl, top - 1.0, top, true)

	var course := {
		"spawn": Vector3(0, top, 0),
		"start_area": trigger(root, Vector3(sw, START_ZONE_HEIGHT, sl), Vector3(0, top + START_ZONE_HEIGHT * 0.5, 0)),
		"checkpoints": [],
		"route": [],
		"vees": [],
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
	var last_width := sw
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
			var pad_rot := Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))
			var center := low + fwd * (gap + size * 0.5)
			center.y = y - 0.25
			var edge := low + fwd * gap
			if enclosed:
				_note_gap(shell, low, Vector3(edge.x, y, edge.z), fwd, colors)
				_note(shell, Vector3(center.x, y, center.z), pad_rot, size, size, y - 1.0, y, false)
			box(root, Vector3(size, 0.5, size), center, colors["finish"], pad_rot)
			course["finish_area"] = trigger(root, Vector3(size, 2.0, size), Vector3(center.x, y + 1.0, center.z))
			(course["route"] as Array).append(Vector3(center.x, y, center.z))
			course["path_m"] = float(course["path_m"]) + gap + size * 0.5
		elif kind == "vee":
			# A triangular channel. The floor carries straight on into the next vee (no drop, no gap).
			heading += float(seg.get("turn", 0.0))
			var v_pitch := float(seg.get("pitch", 14.0))
			var v_len := float(seg["length"])
			var v_wide := float(seg.get("width", 6.0))
			var v_roll := float(seg.get("roll", 50.0))
			var v_drop := float(seg.get("drop", 0.0))
			# The first vee may drop below the start platform, so the rider steps down into the channel
			# instead of catching the ends of its slabs on the platform's edge.
			high = low + fwd * gap + Vector3(0, -v_drop, 0)
			if enclosed and (gap > 0.01 or absf(v_drop) > 0.01):
				_note_gap(shell, low, high, fwd, colors)
			first = false
			var vee := _vee(root, high, heading, v_pitch, v_len, v_wide, v_roll, colors["ramp"])
			if auto_cp:
				(course["checkpoints"] as Array).append(_body_checkpoint(root, vee))
			if enclosed:
				# The room's floor: a plate PLATE_DEPTH under the channel's floor, as wide as the room.
				# Beneath it the walls run down to the plate's underside, so the drop below is never seen.
				var plate_c: Vector3 = vee["mid"] + Vector3(0, -PLATE_DEPTH - 0.5, 0)
				box(root, Vector3(2.0 * OUTER_WALL_OFFSET, 1.0, v_len), plate_c, colors.get("floor", colors["flat"]), vee["rot"])
				_note(shell, vee["mid"], vee["rot"], v_len, v_len, minf(high.y, vee["low"].y) - PLATE_DEPTH - 1.0, maxf(high.y, vee["low"].y) + vee["rise"], true)
			(course["route"] as Array).append(vee["mid"])
			(course["vees"] as Array).append(vee)
			last = vee
			last_pieces = [vee]
			low = vee["low"]
			fwd = _fwd_of(vee["rot"])
			gap = float(seg.get("gap", 0.0))
			prev_pitch = v_pitch
			last_kind = kind
			last_width = float(vee["width"])
			course["last_low"] = low
			course["path_m"] = float(course["path_m"]) + v_len + gap
		else:  # "ramp" or "flat"
			# With auto_checkpoints, every run-out starts with a checkpoint at the end of the ramp before it.
			heading += float(seg.get("turn", 0.0))
			var pitch := float(seg.get("pitch", 50.0)) if kind == "ramp" else 0.0
			var length := float(seg["length"])
			var width := float(seg.get("width", 12.0))
			var color: Variant = colors["flat"] if kind == "flat" else colors["ramp"]
			if not first:
				# A jump falls about gap * tan(pitch) before the next top edge. That top has to sit
				# below the flight line, or the rider flies under it.
				var default_drop := DOWN_STEP + maxf(0.0, gap * tan(deg_to_rad(prev_pitch))) * LANDING_MARGIN
				var drop := float(seg.get("drop", default_drop))
				high = low + fwd * gap + Vector3(0, -drop, 0)
				if enclosed and (gap > 0.01 or absf(drop) > 0.01):
					_note_gap(shell, low, high, fwd, colors)
			first = false

			var pieces := int(seg.get("segs", 1))
			var curve := float(seg.get("curve", 0.0))
			var step := curve / pieces
			# A kicker: the last lip_segs pieces bend from the ramp's pitch up to lip_pitch. A negative
			# lip_pitch rises, so the rider leaves the top of the ramp with speed and flies off it.
			var lip_segs := int(seg.get("lip_segs", 0))
			var lip_pitch := float(seg.get("lip_pitch", pitch))
			var seg_high := high
			last_pieces = []
			for s in pieces:
				var yaw := heading + step * (s + 0.5)
				var piece_pitch := pitch
				if lip_segs > 0 and s >= pieces - lip_segs:
					piece_pitch = lerpf(pitch, lip_pitch, float(s - (pieces - lip_segs) + 1) / float(lip_segs))
				last = _surface(root, seg_high, yaw, piece_pitch, length / pieces, width, color)
				last_pieces.append(last)
				if s == 0 and auto_cp and kind == "ramp" and last_kind == "flat":
					# A surf body after a run-out starts with a checkpoint at its top, so a respawn
					# has a run-up down the body instead of starting on the lip.
					(course["checkpoints"] as Array).append(_body_checkpoint(root, last))
				if enclosed:
					_note(shell, last["mid"], last["rot"], length / pieces, length / pieces, minf(seg_high.y, last["low"].y) - 1.0, maxf(seg_high.y, last["low"].y), kind == "flat" or piece_pitch > 0.0)
				seg_high = last["low"]
				(course["route"] as Array).append(last["mid"])
			heading += curve

			low = last["low"]
			fwd = _fwd_of(last["rot"])
			gap = float(seg.get("gap", 0.0))
			prev_pitch = lip_pitch if lip_segs > 0 else pitch
			last_kind = kind
			last_width = width
			course["last_low"] = low
			course["path_m"] = float(course["path_m"]) + length + gap

	if enclosed:
		_enclose(root, shell, spec, colors)
	return course


## Notes one piece for the enclosure. mid is its centre on the top surface, len its horizontal
## length, length its length along the slope, low_y the bottom the walls reach down to.
static func _note(shell: Dictionary, mid: Vector3, rot: Basis, len: float, length: float, low_y: float, top_y: float, lit: bool) -> void:
	(shell["pieces"] as Array).append({"mid": mid, "rot": rot, "len": len * maxf(rot.y.y, 0.0), "length": length, "low_y": low_y, "lit": lit})
	shell["top_y"] = maxf(float(shell["top_y"]), top_y)


## Notes the air between two pieces, a jump or a step. The walls reach down to the lower end.
static func _note_gap(shell: Dictionary, low: Vector3, high: Vector3, fwd: Vector3, colors: Dictionary) -> void:
	var span := Vector2(high.x - low.x, high.z - low.z).length()
	var along := (high - low).length()
	var rot := Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))
	_note(shell, (low + high) * 0.5, rot, span, along, minf(low.y, high.y) - 1.0, maxf(low.y, high.y), false)


## Lays the outer walls along every noted piece and one roof over the whole course.
static func _enclose(root: Node3D, shell: Dictionary, spec: Dictionary, colors: Dictionary) -> void:
	var roof_y := float(shell["top_y"]) + ROOF_ABOVE
	var wall_mat: Variant = colors.get("wall", colors["flat"])
	var roof_mat: Variant = colors.get("roof", colors["flat"])
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in shell["pieces"]:
		var mid: Vector3 = p["mid"]
		var len := float(p["len"])
		var basis := Basis(Vector3.UP, _yaw_of(p["rot"]))
		var bottom := float(p["low_y"])
		for side in [-1.0, 1.0]:
			var c: Vector3 = mid + basis.x * side * OUTER_WALL_OFFSET
			c.y = (roof_y + bottom) * 0.5
			box(root, Vector3(WALL_THICKNESS, roof_y - bottom, len), c, wall_mat, basis)
		var reach := OUTER_WALL_OFFSET + len * 0.5
		lo = lo.min(Vector2(mid.x - reach, mid.z - reach))
		hi = hi.max(Vector2(mid.x + reach, mid.z + reach))
		if bool(p["lit"]):
			# Warm lanterns hang over the pieces they light, a few metres above the surface.
			var length := float(p["length"])
			var count := maxi(int(round(length / LAMP_SPACING)), 1)
			for k in count:
				var along := -length * 0.5 + length * (float(k) + 0.5) / float(count)
				var lantern := OmniLight3D.new()
				lantern.light_color = Color(1.0, 0.78, 0.5)
				lantern.light_energy = 2.6
				lantern.omni_range = 22.0
				lantern.shadow_enabled = false
				lantern.position = mid + (p["rot"] as Basis) * Vector3(0.0, LAMP_HEIGHT, along)
				root.add_child(lantern)

	var roof_size := Vector3(hi.x - lo.x, ROOF_THICK, hi.y - lo.y)
	var roof_c := Vector3((lo.x + hi.x) * 0.5, roof_y + ROOF_THICK * 0.5, (lo.y + hi.y) * 0.5)
	var roof := box(root, roof_size, roof_c, roof_mat, Basis.IDENTITY)
	roof.set_meta("roof_bottom", roof_y)
	roof.set_meta("roof_size", Vector3(roof_size.x, 0.0, roof_size.z))


## Yaw in radians of a piece's heading: the way its slope runs, seen from above.
static func _yaw_of(rot: Basis) -> float:
	var f := _fwd_of(rot)
	return atan2(-f.x, -f.z)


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


## Checkpoint at the top of a surf body. The respawn sits a few metres down the body, so the
## rider gets a run-up again. The trigger covers the top of the body, where landings arrive.
static func _body_checkpoint(root: Node3D, piece: Dictionary) -> Dictionary:
	var rot: Basis = piece["rot"]
	var high: Vector3 = (piece["mid"] as Vector3) + rot * Vector3(0.0, 0.0, float(piece["length"]) * 0.5)
	var down := rot * Vector3(0.0, 0.0, -2.0)
	var spawn := high + down + rot * Vector3.UP * 0.5
	var area := trigger(root, Vector3(float(piece["width"]), 3.0, 4.0), high + down + Vector3(0, 1.5, 0))
	return {"area": area, "spawn": spawn}


## A triangular channel made of two steep slabs (a vee). high is the top of the floor at the upper
## end, where the slabs meet. The floor runs length metres downhill at pitch. Each slab is wide metres
## across its face and is rolled roll degrees out from the floor, so both faces are steep surf planes
## (never walkable) and the rider slides down the inside. Returns the piece for the builder's chain.
static func _vee(root: Node3D, high: Vector3, yaw_deg: float, pitch_deg: float, length: float, wide: float, roll_deg: float, color: Variant) -> Dictionary:
	var base := Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch_deg))
	var r := deg_to_rad(roll_deg)
	var down := base * Vector3(0, 0, -length * 0.5)
	for side in [-1.0, 1.0]:
		var u := Vector3(side * cos(r), sin(r), 0.0)      # across the slab: outward and up
		var v := Vector3(-side * sin(r), cos(r), 0.0)     # the slab's top normal, into the channel
		var slab_basis := base * Basis(u, v, Vector3(0, 0, side))
		var center := high + base * (u * wide * 0.5 - v * RAMP_THICKNESS * 0.5) + down
		box(root, Vector3(wide, RAMP_THICKNESS, length), center, color, slab_basis)
	return {
		"mid": high + base * Vector3(0, 0, -length * 0.5),
		"rot": base,
		"low": high + base * Vector3(0, 0, -length),
		"length": length,
		"width": 2.0 * wide * cos(r),
		"rise": wide * sin(r),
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
