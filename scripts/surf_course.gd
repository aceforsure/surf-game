class_name SurfCourse
extends RefCounted
## Surfer's Paradise: one ramp at a time, alternating sides, with a jump between each pair.
##
## Every ramp has a single face you can surf. A ramp on the right (side +1, orange) is held with D,
## a ramp on the left (side -1, teal) with A. Let go, or drift too low, and you slide off the bottom
## edge onto the sand below.
##
## The layout is not placed by hand. It is flown: layout() follows a rider along the reference line of
## each face, takes the speed gained from the drop, and launches them off the end. The next ramp is then
## put where that flight comes down. So every gap fits the speed you have when you reach it, and
## changing one ramp moves everything after it.
##
## Units are metres. Headings are degrees, 0 = towards -Z, positive = turning left.

const GRAVITY := 20.32           # sv_gravity 800 in metres
const RUN_SPEED := 8.128         # sv_maxspeed 320 in metres: how fast a rider leaves the start deck
const ROLL := 50.0               # degrees the face is tipped. Its normal is 0.64 up, so it is never walkable
const HULL_HALF := 0.42          # the rider's box touches the face this far to the side of its centre
const REF_UP := 0.58             # the reference line runs this far up the face (0 = bottom edge, 1 = ridge)
const LAND_IN_MAX := 7.0             # m past the ramp's leading end where the planned flight lands
const NOSE := 1.2                 # x the landing distance: the leading end falls away over this length, so arriving low still works
const NOSE_DIP := 2.6            # m the face is set back at the very tip of the nose
const SET_DOWN := 1.0             # m each ramp sits below the planned flight, so riders drop onto it rather than run into it
const ENTRY_GAP := 0.25          # m between the start deck and the first ramp
const ENTRY_GROW := 7.0         # m over which the first ramp rises from deck level to its full height
const FIRST_GAP := 4.0           # m from the start deck to the first planned landing
const PLAN_SPEED := Vector2(13.0, 14.5)   # m/s: the plan counts on at most this much speed, first ramp to last.
                                          # A clean rider has more and lands further along the face
const LANDING_KEPT := 0.975      # share of the speed a landing leaves you with
const SPEED_KEPT := 0.4          # share of the drop's energy a rider really keeps (they wobble and scrub some)
const STEP := 1.5                # m between cross-sections
const START_TOP_DECK := 7.0      # m: half the start deck's length
const START_GATE := Vector2(-2.6, 0.8)   # the opening in the start deck's railing, left and right of the centreline
const START_DECK_HALF := 5.0
const FLOOR_CLEAR := 2.6         # m between a ramp's bottom edge and the sand under it

const RIGHT := 1.0
const LEFT := -1.0

## side, len (m), pitch in and out (degrees down; negative = the end kicks up), curve (degrees the ramp
## bends, always away from its face), face (m from bottom edge to ridge), gap (m to jump after it),
## kind ("frame" = triangular A-frame, "slab" = a single tilted board).
const RAMPS := [
	# drop in
	{"side": RIGHT, "len": 32.0, "in": 16.0, "out": 5.0, "curve": 8.0, "face": 9.0, "gap": 5.5, "kind": "frame"},
	{"side": LEFT, "len": 27.0, "in": 8.0, "out": 2.0, "curve": 16.0, "face": 9.0, "gap": 6.5, "kind": "frame"},
	# a long left, then a long right
	{"side": RIGHT, "len": 28.0, "in": 8.0, "out": 1.0, "curve": 26.0, "face": 9.0, "gap": 7.0, "kind": "slab"},
	{"side": RIGHT, "len": 30.0, "in": 8.0, "out": 0.0, "curve": 30.0, "face": 8.5, "gap": 7.5, "kind": "frame"},
	{"side": LEFT, "len": 38.0, "in": 9.0, "out": 0.0, "curve": 54.0, "face": 8.5, "gap": 8.0, "kind": "slab"},
	# right, left, right: three short ones in a row
	{"side": RIGHT, "len": 20.0, "in": 9.0, "out": -1.0, "curve": 10.0, "face": 8.5, "gap": 7.5, "kind": "frame"},
	{"side": LEFT, "len": 20.0, "in": 9.0, "out": -1.0, "curve": 10.0, "face": 8.5, "gap": 7.5, "kind": "slab"},
	{"side": RIGHT, "len": 20.0, "in": 9.0, "out": -1.0, "curve": 10.0, "face": 8.5, "gap": 8.0, "kind": "frame"},
	# the big sweep
	{"side": RIGHT, "len": 42.0, "in": 9.0, "out": 0.0, "curve": 58.0, "face": 8.0, "gap": 9.5, "kind": "frame"},
	{"side": LEFT, "len": 28.0, "in": 9.0, "out": -1.0, "curve": 28.0, "face": 7.5, "gap": 10.5, "kind": "frame"},
	{"side": RIGHT, "len": 25.0, "in": 8.0, "out": -2.0, "curve": 14.0, "face": 7.2, "gap": 11.5, "kind": "slab"},
	# hard right, and hard left again
	{"side": LEFT, "len": 30.0, "in": 9.0, "out": -1.0, "curve": 40.0, "face": 7.0, "gap": 10.5, "kind": "frame"},
	{"side": LEFT, "len": 40.0, "in": 9.0, "out": 0.0, "curve": 44.0, "face": 7.0, "gap": 9.0, "kind": "slab"},
	{"side": RIGHT, "len": 32.0, "in": 9.0, "out": -1.0, "curve": 38.0, "face": 6.8, "gap": 11.5, "kind": "frame"},
	# two big jumps
	{"side": LEFT, "len": 24.0, "in": 9.0, "out": -3.0, "curve": 10.0, "face": 6.6, "gap": 14.0, "kind": "frame"},
	{"side": RIGHT, "len": 24.0, "in": 9.0, "out": -3.0, "curve": 10.0, "face": 6.6, "gap": 14.0, "kind": "slab"},
	# the last bends, tighter and narrower
	{"side": LEFT, "len": 36.0, "in": 10.0, "out": -1.0, "curve": 50.0, "face": 6.4, "gap": 12.0, "kind": "frame"},
	{"side": RIGHT, "len": 40.0, "in": 9.0, "out": -1.0, "curve": 56.0, "face": 6.4, "gap": 12.5, "kind": "slab"},
	{"side": LEFT, "len": 34.0, "in": 10.0, "out": -4.0, "curve": 18.0, "face": 7.0, "gap": 17.0, "kind": "frame"},
]
const INCIDENCE := 4.0           # degrees each ramp is turned into the arriving rider, so they meet the face
const FINISH_SIZE := Vector3(20.0, 0.6, 52.0)
const FINISH_LEAD := 8.0         # m of deck before the planned landing
const FINISH_TOP := 2.2          # m above sea level


static func dir(heading: float) -> Vector3:
	var h := deg_to_rad(heading)
	return Vector3(-sin(h), 0.0, -cos(h))


static func right_of(heading: float) -> Vector3:
	var h := deg_to_rad(heading)
	return Vector3(cos(h), 0.0, -sin(h))


## The whole course as data: the ramps with their cross-section frames, the path the canyon follows,
## and the start and finish. Heights are shifted so the finish deck sits at FINISH_TOP.
static func layout() -> Dictionary:
	var ramps: Array = []
	var pos := Vector3(0.0, 0.0, -START_TOP_DECK)      # the rider's feet, at the front edge of the start deck
	var heading := 0.0
	var vel := dir(0.0) * RUN_SPEED
	var gap := FIRST_GAP
	var path: Array = []                               # [feet position, height of the sand under it]
	for i in RAMPS.size():
		var spec: Dictionary = RAMPS[i]
		var side: float = spec["side"]
		var flight := _fly(pos, vel, gap)
		heading += side * INCIDENCE
		var pitch_in := deg_to_rad(float(spec["in"]))
		var along := dir(heading) * cos(pitch_in) + Vector3.DOWN * sin(pitch_in)
		var speed := (flight["vel"] as Vector3).dot(along) * LANDING_KEPT
		# The first ramp begins right at the deck's edge. The others begin a little before the landing.
		var entry := i == 0
		var land_in := gap - ENTRY_GAP if entry else clampf(gap - 1.5, 2.0, LAND_IN_MAX)
		var set_down := 0.2 if entry else SET_DOWN
		var ramp := _trace(spec, (flight["pos"] as Vector3) + Vector3.DOWN * set_down - along * land_in, heading, speed, land_in, lerpf(PLAN_SPEED.x, PLAN_SPEED.y, float(i) / (RAMPS.size() - 1)))
		if entry:
			_grow_from_deck(ramp)
		ramp["index"] = i
		ramps.append(ramp)
		heading += side * float(spec["curve"])
		pos = ramp["exit_pos"]
		vel = ramp["exit_vel"]
		gap = float(spec["gap"])

	var landing := _fly(pos, vel, gap)
	var shift := Vector3(0.0, FINISH_TOP - (landing["pos"] as Vector3).y, 0.0)
	for ramp in ramps:
		for f in ramp["frames"]:
			f["ref"] += shift
		ramp["exit_pos"] += shift
	var finish := (landing["pos"] as Vector3) + shift
	return {
		"ramps": ramps,
		"start_top": shift.y,
		"finish": finish,
		"finish_heading": heading,
		"length": _path_length(ramps, finish),
	}


## Free flight over `gap` metres of ground.
static func _fly(pos: Vector3, vel: Vector3, gap: float) -> Dictionary:
	var flat := Vector3(vel.x, 0.0, vel.z)
	var t := gap / flat.length()
	return {"pos": pos + vel * t + Vector3.DOWN * 0.5 * GRAVITY * t * t, "vel": vel + Vector3.DOWN * GRAVITY * t, "time": t}


## Sweeps one ramp from its leading end. Each frame is a cross-section: ref is where the rider's feet
## run, toward is the level direction into the face, heading and pitch (radians, down) give the way ahead.
static func _trace(spec: Dictionary, start: Vector3, heading: float, entry_speed: float, land_in: float, speed_cap: float) -> Dictionary:
	var side: float = spec["side"]
	var length: float = spec["len"]
	var steps := maxi(int(round(length / STEP)), 2)
	var ds := length / steps
	var ref := start
	var frames: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		var h := heading + side * float(spec["curve"]) * t
		var pitch := deg_to_rad(lerpf(float(spec["in"]), float(spec["out"]), t))
		frames.append({"ref": ref, "heading": h, "pitch": pitch, "toward": right_of(h) * side, "at": length * t, "dip": _nose_dip(length * t, land_in), "top": 1.0})
		if i < steps:
			var tm := (float(i) + 0.5) / steps
			var hm := heading + side * float(spec["curve"]) * tm
			var pm := deg_to_rad(lerpf(float(spec["in"]), float(spec["out"]), tm))
			ref += (dir(hm) * cos(pm) + Vector3.DOWN * sin(pm)) * ds
	var drop := start.y - ref.y - land_in * sin(deg_to_rad(float(spec["in"])))
	var exit_speed := sqrt(maxf(entry_speed * entry_speed + 2.0 * GRAVITY * drop * SPEED_KEPT, 16.0))
	exit_speed = minf(exit_speed, speed_cap)
	var last: Dictionary = frames[-1]
	var tangent := dir(last["heading"]) * cos(last["pitch"]) + Vector3.DOWN * sin(last["pitch"])
	return {
		"side": side, "kind": spec["kind"], "face": float(spec["face"]), "length": length,
		"frames": frames, "entry_speed": entry_speed,
		"exit_pos": ref, "exit_vel": tangent * exit_speed,
	}


static func _nose_dip(at: float, land_in: float) -> float:
	var k := clampf(1.0 - at / (land_in * NOSE), 0.0, 1.0)
	return NOSE_DIP * (land_in / LAND_IN_MAX) * k * k


## The first ramp has no nose. Its top edge starts level with the deck and rises smoothly to full height,
## so you roll off the boards straight onto the face.
static func _grow_from_deck(ramp: Dictionary) -> void:
	var frames: Array = ramp["frames"]
	for f in frames:
		f["dip"] = 0.0
	var below: float = -(frames[0]["ref"] as Vector3).y        # the deck is at height 0 until the layout is shifted
	var level: float = REF_UP + below / sin(deg_to_rad(ROLL)) / float(ramp["face"]) - 0.01
	for f in frames:
		var k := smoothstep(0.0, 1.0, float(f["at"]) / ENTRY_GROW)
		f["top"] = lerpf(level, 1.0, k)


static func _path_length(ramps: Array, finish: Vector3) -> float:
	var total := 0.0
	var prev := Vector3.ZERO
	for ramp in ramps:
		for f in ramp["frames"]:
			total += (f["ref"] as Vector3).distance_to(prev) if prev != Vector3.ZERO else 0.0
			prev = f["ref"]
	return total + prev.distance_to(finish)


## A point on a frame's face. up runs from 0 at the bottom edge to 1 at the ridge, out is metres off the face.
static func face_point(frame: Dictionary, face: float, up: float, out: float = 0.0) -> Vector3:
	var r := deg_to_rad(ROLL)
	var toward: Vector3 = frame["toward"]
	var slope := toward * cos(r) + Vector3.UP * sin(r)
	var normal := -toward * sin(r) + Vector3.UP * cos(r)
	return (frame["ref"] as Vector3) + toward * HULL_HALF + slope * (up - REF_UP) * face + normal * (out - float(frame["dip"]))


## The lowest point of a ramp at a frame: its bottom edge.
static func bottom_y(frame: Dictionary, face: float) -> float:
	return face_point(frame, face, 0.0).y


## Collision for one ramp: its outer skin as one continuous surface. Solid blocks set end to end would
## hide a wall at every joint, and a fast rider can catch on one and stop dead.
static func build_collision(root: Node3D, ramp: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Ramp%d" % (int(ramp["index"]) + 1)
	body.set_meta("ramp", ramp["index"])
	var rows: Array[PackedVector3Array] = []
	for f in ramp["frames"]:
		rows.append(section(f, ramp))
	var faces := PackedVector3Array()
	var n := rows[0].size()
	for i in rows.size() - 1:
		for k in n:
			var j := (k + 1) % n
			faces.append_array([rows[i][k], rows[i][j], rows[i + 1][j], rows[i][k], rows[i + 1][j], rows[i + 1][k]])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	root.add_child(body)
	return body


## Railings round the start deck, funnelling to a gate, so every run begins on the first ramp's face.
## Returns each rail as [start, end] on the deck's floor.
static func start_rails(top: float) -> Array:
	var w := START_DECK_HALF - 0.15
	var z := START_TOP_DECK - 0.15
	var mouth := 0.5       # z where the rails start to close in towards the gate
	return [
		[Vector3(-w, top, z), Vector3(w, top, z)],
		[Vector3(-w, top, z), Vector3(-w, top, mouth)], [Vector3(-w, top, mouth), Vector3(START_GATE.x, top, -z)],
		[Vector3(w, top, z), Vector3(w, top, mouth)], [Vector3(w, top, mouth), Vector3(START_GATE.y, top, -z)],
	]


static func build_rail_collision(root: Node3D, top: float) -> void:
	for rail in start_rails(top):
		var a: Vector3 = rail[0]
		var b: Vector3 = rail[1]
		var body := StaticBody3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 3.0, a.distance_to(b) + 0.2)
		var col := CollisionShape3D.new()
		col.shape = box
		body.add_child(col)
		body.transform = Transform3D(Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)), (a + b) * 0.5 + Vector3.UP * 1.5)
		root.add_child(body)


## Outline of a ramp at one frame: bottom edge, ridge, then the back. An A-frame comes down the other
## side to the same height; a slab is a board 0.5 m thick.
static func section(frame: Dictionary, ramp: Dictionary) -> PackedVector3Array:
	var face: float = ramp["face"]
	var low := face_point(frame, face, 0.0)
	var top: float = frame["top"]
	var high := face_point(frame, face, top)
	if ramp["kind"] == "frame":
		return PackedVector3Array([low, high, high + (high - low) * Vector3(1.0, -1.0, 1.0)])
	return PackedVector3Array([low, high, face_point(frame, face, top, -0.5), face_point(frame, face, 0.0, -0.5)])
