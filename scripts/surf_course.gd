class_name SurfCourse
extends RefCounted
## Surfer's Paradise: one ramp at a time, with a jump between each pair, swinging far left and far right.
##
## Every ramp has a single face you can surf. A ramp on the right (side +1, orange) is held with D,
## a ramp on the left (side -1, teal) with A. Let go, or drift too low, and you slide off the bottom
## edge onto the sand below.
##
## The layout is not placed by hand. It is flown: layout() follows a rider along the reference line of
## each face, takes the speed gained or spent on the way, and launches them off the end. The next ramp is then
## put where that flight comes down. So every gap fits the speed you have when you reach it, and
## changing one ramp moves everything after it.
##
## Units are metres. Headings are degrees, 0 = towards -Z, positive = turning left.

const GRAVITY := 20.32           # sv_gravity 800 in metres
const RUN_SPEED := 6.35          # 250 units in metres: how fast a rider leaves the start deck
const ROLL := 50.0               # degrees the face is tipped. Its normal is 0.64 up, so it is never walkable
const HULL_HALF := 0.42          # the rider's box touches the face this far to the side of its centre
const REF_UP := 0.58             # the reference line runs this far up the face (0 = bottom edge, 1 = ridge)
const LAND_IN := 8.0             # m past the ramp's leading end where the planned flight lands
const NOSE := 1.25               # x the landing distance: the leading end falls away over this length, so arriving low still works
const NOSE_DIP := 2.2            # m the face is set back at the very tip of the nose
const SET_DOWN := 1.3            # m each ramp sits below the planned flight, so riders drop onto it rather than run into it
const ENTRY_GAP := 0.25          # m between the start deck and the first ramp
const ENTRY_GROW := 7.0          # m over which the first ramp rises from deck level to its full height
const FIRST_GAP := 3.0           # m from the start deck to the first planned landing
const LANDING_KEPT := 0.911       # share of the speed a landing leaves you with, on top of what the angle costs
const SIDE_ROOM := 0.9           # m the next ramp is moved aside when it stands on the other side
const PLAN_PACE := 0.90          # jumps are laid out for a rider this much slower than a clean one. Slower still, and you fall short
const SCRUB := 0.0003            # share of the speed lost per metre of ramp, to wobbling and steering
const BOOST := 4.2               # m/s a boost pad adds
const BOOST_AT := Vector2(0.52, 0.70)    # where the pad lies, as a share of the ramp's length
const BOOST_UP := Vector2(0.34, 0.86)    # and of its face
const STEP := 1.5                # m between cross-sections
const START_TOP_DECK := 7.0      # m: half the start deck's length
const START_GATE := Vector2(-2.6, 0.8)   # the opening in the start deck's railing, left and right of the centreline
const START_DECK_HALF := 5.0
const FLOOR_CLEAR := 2.6         # m between a ramp's bottom edge and the sand under it
const LOWEST_EDGE := 3.8          # m above the sea: where the lowest bottom edge of all ramps lies
const WAVE_POINTS := 11          # points across a wave's curved face

const RIGHT := 1.0
const LEFT := -1.0

## side, len (m), pitch in and out (degrees down; negative = the end kicks up), curve (degrees the ramp
## bends, always away from its face), face (m from bottom edge to ridge), gap (m to jump after it), kind.
## Optional: boost (a speed pad you need for the jump that follows), hump (degrees of an extra rise and
## fall on the way), bite (share of the face missing from the bottom, halfway along: ride high).
##
## Kinds: "frame" a painted A-frame, "bamboo" a tilted raft, "board" a giant surfboard, pointed at both
## ends, "rock" a slab of sandstone, "wave" a breaking wave whose face curls up over you.
const RAMPS := [
	# drop in, and swing out to the far left
	{"side": RIGHT, "kind": "frame", "len": 44.0, "in": 33.0, "out": -14.0, "curve": 8.0, "face": 9.0, "gap": 14.0},
	{"side": LEFT, "kind": "bamboo", "len": 32.0, "in": 31.1, "out": -27.0, "curve": 24.0, "face": 9.0, "gap": 15.5},
	{"side": RIGHT, "kind": "wave", "len": 46.0, "in": 29.4, "out": -24.3, "curve": 58.0, "face": 9.5, "gap": 16.0},
	{"side": RIGHT, "kind": "frame", "len": 36.0, "in": 32.8, "out": -27.0, "curve": 36.0, "face": 8.5, "gap": 17.0},
	# the first boosted jump, heading due left
	{"side": LEFT, "kind": "board", "len": 34.0, "in": 31.7, "out": -27.0, "curve": 10.0, "face": 9.0, "gap": 28.0, "boost": true},
	{"side": RIGHT, "kind": "rock", "len": 36.0, "in": 33.4, "out": -27.0, "curve": 12.0, "face": 8.5, "gap": 24.0},
	# a long right-hander, all the way across to the far right
	{"side": LEFT, "kind": "wave", "len": 52.0, "in": 19.9, "out": -25.0, "curve": 72.0, "face": 9.5, "gap": 17.0},
	{"side": LEFT, "kind": "bamboo", "len": 38.0, "in": 29.1, "out": -23.7, "curve": 46.0, "face": 8.5, "gap": 17.0},
	{"side": LEFT, "kind": "frame", "len": 52.0, "in": 30.2, "out": -27.0, "curve": 40.0, "face": 8.0, "gap": 18.0, "hump": 8.0},
	{"side": RIGHT, "kind": "board", "len": 32.0, "in": 30.6, "out": -27.0, "curve": 8.0, "face": 9.0, "gap": 18.5},
	# the second boosted jump
	{"side": LEFT, "kind": "rock", "len": 34.0, "in": 34.6, "out": -27.0, "curve": 10.0, "face": 8.0, "gap": 30.0, "boost": true},
	{"side": RIGHT, "kind": "frame", "len": 38.0, "in": 28.9, "out": -27.0, "curve": 10.0, "face": 8.5, "gap": 25.0, "bite": 0.36},
	# and a long left-hander, all the way back
	{"side": RIGHT, "kind": "wave", "len": 52.0, "in": 23.6, "out": -27.0, "curve": 64.0, "face": 9.5, "gap": 17.0},
	{"side": RIGHT, "kind": "bamboo", "len": 38.0, "in": 24.2, "out": -18.6, "curve": 48.0, "face": 8.0, "gap": 17.5},
	{"side": RIGHT, "kind": "rock", "len": 36.0, "in": 31.9, "out": -27.0, "curve": 34.0, "face": 7.5, "gap": 19.0},
	{"side": LEFT, "kind": "board", "len": 32.0, "in": 29.0, "out": -27.0, "curve": 10.0, "face": 8.5, "gap": 19.5},
	# the biggest jump
	{"side": RIGHT, "kind": "bamboo", "len": 34.0, "in": 35.4, "out": -27.0, "curve": 8.0, "face": 8.0, "gap": 32.0, "boost": true},
	{"side": LEFT, "kind": "wave", "len": 54.0, "in": 29.8, "out": -27.0, "curve": 74.0, "face": 10.0, "gap": 26.0},
	{"side": LEFT, "kind": "frame", "len": 50.0, "in": 20.8, "out": -27.0, "curve": 40.0, "face": 7.5, "gap": 19.0, "hump": 8.0},
	# the last wave throws you onto the beach
	{"side": RIGHT, "kind": "wave", "len": 46.0, "in": 27.4, "out": -25.1, "curve": 24.0, "face": 9.5, "gap": 20.0},
]
const CAVE_RAMP := 10            # index of the ramp the cave begins at
const ARCHES := [2, 7, 14, 17]   # indices of the ramps with a rock arch over the jump after them
const INCIDENCE := 4.0           # degrees each ramp is turned into the arriving rider, so they meet the face
const FINISH_SIZE := Vector3(22.0, 0.6, 56.0)
const FINISH_LEAD := 12.0         # m of deck before the planned landing
const FINISH_TOP := 2.2          # m above sea level


static func dir(heading: float) -> Vector3:
	var h := deg_to_rad(heading)
	return Vector3(-sin(h), 0.0, -cos(h))


static func right_of(heading: float) -> Vector3:
	var h := deg_to_rad(heading)
	return Vector3(cos(h), 0.0, -sin(h))


## The whole course as data: the ramps with their cross-section frames, the path the canyon follows,
## and the start and finish. Heights are shifted so the finish deck sits at FINISH_TOP.
## Another map passes its own table of ramps.
static func layout(table: Array = RAMPS) -> Dictionary:
	var ramps: Array = []
	var pos := Vector3(0.0, 0.0, -START_TOP_DECK)      # the rider's feet, at the front edge of the start deck
	var heading := 0.0
	var vel := dir(0.0) * RUN_SPEED
	var gap := FIRST_GAP
	var path: Array = []                               # [feet position, height of the sand under it]
	var pace := PLAN_PACE
	for i in table.size():
		var spec: Dictionary = table[i]
		var side: float = spec["side"]
		var flight := _fly(pos, vel * (1.0 if i == 0 else pace), gap)
		if spec["kind"] == "cap":
			var cap := _cap(spec, flight["pos"], heading, i)
			ramps.append(cap)
			pos = cap["exit_pos"]
			vel = cap["exit_vel"]
			gap = float(spec["gap"])
			pace = 1.0
			continue
		heading += side * INCIDENCE
		var pitch_in := deg_to_rad(float(spec["in"]))
		var along := dir(heading) * cos(pitch_in) + Vector3.DOWN * sin(pitch_in)
		var speed := (flight["vel"] as Vector3).dot(along) * float(spec.get("kept", LANDING_KEPT)) / (1.0 if i == 0 else pace)
		# The first ramp begins right at the deck's edge. The others begin a little before the landing.
		var entry := i == 0
		var land_in := gap - ENTRY_GAP if entry else float(spec.get("land", LAND_IN))
		var set_down := 0.2 if entry else SET_DOWN
		# riders drift low, which on a change of sides is towards the next ramp: give them a little room
		var room := right_of(heading) * side * (SIDE_ROOM if i > 0 and side != float(table[i - 1]["side"]) else 0.0)
		var ramp := _trace(spec, (flight["pos"] as Vector3) + room + Vector3.DOWN * set_down - along * land_in, heading, speed, land_in)
		if entry:
			_grow_from_deck(ramp)
		ramp["index"] = i
		ramps.append(ramp)
		heading += side * float(spec["curve"])
		pos = ramp["exit_pos"]
		vel = ramp["exit_vel"]
		gap = float(spec["gap"])
		pace = float(spec.get("pace", PLAN_PACE))

	# The lowest bottom edge stays clear of the sea. From the last ramp it is one long fall to the beach.
	var lowest := INF
	for ramp in ramps:
		for f in ramp["frames"]:
			lowest = minf(lowest, bottom_y(f, ramp["face"]))
	var shift := Vector3(0.0, LOWEST_EDGE - lowest, 0.0)
	for ramp in ramps:
		for f in ramp["frames"]:
			f["ref"] += shift
		ramp["exit_pos"] += shift
	pos += shift
	vel *= PLAN_PACE
	var t := (vel.y + sqrt(vel.y * vel.y + 2.0 * GRAVITY * maxf(pos.y - FINISH_TOP, 0.0))) / GRAVITY
	var finish := Vector3(pos.x + vel.x * t, FINISH_TOP, pos.z + vel.z * t)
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


## How steeply a ramp runs at t (0 to 1 along it), in radians down. With "mid" it eases into that slope,
## holds it, and eases out: a dive, or a climb if it is negative. "waves" is how many humps there are.
static func _pitch(spec: Dictionary, t: float) -> float:
	var a := float(spec["in"])
	var b := float(spec["out"])
	if spec.has("mid"):
		var m := float(spec["mid"])
		return deg_to_rad(lerpf(a, m, smoothstep(0.0, 0.46, t)) if t < 0.5 else lerpf(m, b, smoothstep(0.52, 1.0, t)))
	return deg_to_rad(lerpf(a, b, t) - float(spec.get("hump", 0.0)) * sin(TAU * t * float(spec.get("waves", 1.0))))


## A bounce cap: a springy mushroom. Wherever and however fast you land on it, it throws you along the
## course with the same speed: "fwd" along and "up" into the air, in m/s.
static func _cap(spec: Dictionary, at: Vector3, heading: float, index: int) -> Dictionary:
	var frames: Array = []
	for k in 3:
		frames.append({
			"ref": at + dir(heading) * (k - 1) * 0.5, "heading": heading, "pitch": 0.0, "toward": Vector3.ZERO, "at": k * 0.5,
			"dip": 0.0, "low": 0.0, "top": 1.0, "kind": "cap", "speed": float(spec["fwd"]),
		})
	return {
		"side": 0.0, "kind": "cap", "face": 1.0, "length": 1.0, "boost": false, "index": index, "gap": float(spec["gap"]),
		"frames": frames, "entry_speed": 0.0, "exit_pos": at, "exit_vel": dir(heading) * float(spec["fwd"]) + Vector3.UP * float(spec["up"]),
	}


## Sweeps one ramp from its leading end. Each frame is a cross-section: ref is where the rider's feet
## run, toward is the level direction into the face, heading and pitch (radians, down) give the way ahead.
## The speed follows from the drop alone, as it does for a Counter-Strike surfer.
static func _trace(spec: Dictionary, start: Vector3, heading: float, entry_speed: float, land_in: float) -> Dictionary:
	var side: float = spec["side"]
	var length: float = spec["len"]
	var kind: String = spec["kind"]
	var steps := maxi(int(round(length / STEP)), 2)
	var ds := length / steps
	var ref := start
	var speed := entry_speed
	var boosted := not spec.has("boost")
	var frames: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		var h := heading + side * float(spec["curve"]) * t
		var edge := _edges(kind, t, float(spec.get("bite", 0.0)), float(spec.get("bites", 1.0)))
		frames.append({
			"ref": ref, "heading": h, "pitch": _pitch(spec, t), "toward": right_of(h) * side, "at": length * t,
			"dip": _nose_dip(length * t, land_in), "low": edge.x, "top": edge.y, "kind": kind, "speed": speed,
		})
		if i < steps:
			var tm := (float(i) + 0.5) / steps
			var hm := heading + side * float(spec["curve"]) * tm
			var pm := _pitch(spec, tm)
			ref += (dir(hm) * cos(pm) + Vector3.DOWN * sin(pm)) * ds
			if length * t >= land_in:
				speed = sqrt(maxf(speed * speed + 2.0 * GRAVITY * ds * sin(pm), 16.0)) * (1.0 - SCRUB * ds)
			if not boosted and tm > BOOST_AT.x:
				speed += BOOST
				boosted = true
	var last: Dictionary = frames[-1]
	var tangent := dir(last["heading"]) * cos(last["pitch"]) + Vector3.DOWN * sin(last["pitch"])
	return {
		"side": side, "kind": kind, "face": float(spec["face"]), "length": length, "boost": spec.has("boost"), "gap": float(spec["gap"]), "block": spec.get("block", {}),
		"frames": frames, "entry_speed": entry_speed,
		"exit_pos": ref, "exit_vel": tangent * speed,
	}


## The bottom and top edge of a ramp at t, as shares of its face. A surfboard is round at the nose and
## narrow at the tail; a bite is a smooth dent in the bottom edge.
static func _edges(kind: String, t: float, bite: float, bites: float = 1.0) -> Vector2:
	if kind == "leaf":
		var l := pow(maxf(1.0 - pow(absf(2.0 * t - 1.0), 3.0), 0.0), 0.5)
		return Vector2(REF_UP * (1.0 - maxf(l, 0.55)), REF_UP + (1.0 - REF_UP) * maxf(l, 0.35))
	if bites > 1.0:
		return Vector2(bite * pow(sin(PI * bites * clampf((t - 0.2) / 0.64, 0.0, 1.0)), 2.0), 1.0)
	if kind == "board":
		var w := pow(maxf(1.0 - pow(absf(2.0 * t - 1.0), 2.6), 0.0), 0.42)
		w = maxf(w, 0.45 if t < 0.5 else 0.60)
		return Vector2(REF_UP * (1.0 - w), REF_UP + (1.0 - REF_UP) * w)
	return Vector2(bite * pow(sin(PI * clampf((t - 0.25) / 0.5, 0.0, 1.0)), 2.0), 1.0)


static func _nose_dip(at: float, land_in: float) -> float:
	var k := clampf(1.0 - at / (land_in * NOSE), 0.0, 1.0)
	return NOSE_DIP * minf(land_in / LAND_IN, 1.0) * k * k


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


## The rider's feet over the gap after a ramp: points every 2 m or so, as {"pos", "heading"}.
static func jump_line(ramps: Array, index: int) -> Array:
	var ramp: Dictionary = ramps[index]
	var pos: Vector3 = ramp["exit_pos"]
	var vel: Vector3 = (ramp["exit_vel"] as Vector3) * PLAN_PACE
	var time := float(ramp["gap"]) / Vector2(vel.x, vel.z).length()
	var n := maxi(int(float(ramp["gap"]) / 2.0), 2)
	var out: Array = []
	for i in range(1, n):
		var t := time * i / n
		out.append({"pos": pos + vel * t + Vector3.DOWN * 0.5 * GRAVITY * t * t, "heading": ramp["frames"][-1]["heading"]})
	return out


## The line the cave is built round: from one ramp, over its jump, to partway along the next.
static func cave_line(ramps: Array) -> Array:
	var out: Array = []
	for f in ramps[CAVE_RAMP]["frames"]:
		out.append({"pos": f["ref"], "heading": f["heading"]})
	out.append_array(jump_line(ramps, CAVE_RAMP))
	for f in ramps[CAVE_RAMP + 1]["frames"]:
		if float(f["at"]) > LAND_IN and float(f["at"]) < 24.0:
			out.append({"pos": f["ref"], "heading": f["heading"]})
	return out


static func _path_length(ramps: Array, finish: Vector3) -> float:
	var total := 0.0
	var prev := Vector3.ZERO
	for ramp in ramps:
		for f in ramp["frames"]:
			total += (f["ref"] as Vector3).distance_to(prev) if prev != Vector3.ZERO else 0.0
			prev = f["ref"]
	return total + prev.distance_to(finish)


## The angle of a wave's face, in radians, m metres up (or down) from the reference line: just too steep
## to stand on at the bottom, and nearly upright at the lip.
static func _wave_angle(m: float, face: float) -> float:
	if m < 0.0:
		return deg_to_rad(lerpf(ROLL, 47.0, clampf(-m / (REF_UP * face), 0.0, 1.0)))
	var k := clampf(m / ((1.0 - REF_UP) * face), 0.0, 1.0)
	return deg_to_rad(lerpf(ROLL, 78.0, pow(k, 1.3)))


## A point on a frame's face. up runs from 0 at the bottom edge to 1 at the ridge, out is metres off the face.
static func face_point(frame: Dictionary, face: float, up: float, out: float = 0.0) -> Vector3:
	var toward: Vector3 = frame["toward"]
	var m := (up - REF_UP) * face
	var r := deg_to_rad(ROLL)
	var along := Vector2(cos(r), sin(r)) * m             # metres into the ramp, metres up
	if frame["kind"] == "wave":
		along = Vector2.ZERO
		for i in 12:
			r = _wave_angle(m * (i + 0.5) / 12.0, face)
			along += Vector2(cos(r), sin(r)) * m / 12.0
		r = _wave_angle(m, face)
	var base := deg_to_rad(ROLL)
	var dipped := (-toward * sin(base) + Vector3.UP * cos(base)) * -float(frame["dip"])
	var normal := -toward * sin(r) + Vector3.UP * cos(r)
	return (frame["ref"] as Vector3) + toward * (HULL_HALF + along.x) + Vector3.UP * along.y + normal * out + dipped


## The lowest point of a ramp at a frame: its bottom edge.
static func bottom_y(frame: Dictionary, face: float) -> float:
	return face_point(frame, face, float(frame["low"])).y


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
	# no underside, and boards are their top sheet only: a hull that slips off an edge must never catch on it
	var n := face_points(ramp) - 1 if is_thin(ramp) else rows[0].size() - 1
	for i in rows.size() - 1:
		for k in n:
			var j := k + 1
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


## How many points of section() lie on the surf face, counted from the bottom edge.
static func face_points(ramp: Dictionary) -> int:
	return WAVE_POINTS if ramp["kind"] == "wave" else 2


## Rafts and surfboards are 0.5 m thick boards. The other kinds are solid and come down the far side.
static func is_thin(ramp: Dictionary) -> bool:
	return ramp["kind"] in ["bamboo", "board", "leaf"]


## Outline of a ramp at one frame: up the face from the bottom edge to the ridge, then the back.
static func section(frame: Dictionary, ramp: Dictionary) -> PackedVector3Array:
	var face: float = ramp["face"]
	var low: float = frame["low"]
	var top: float = frame["top"]
	var out := PackedVector3Array()
	var n := face_points(ramp)
	for i in n:
		out.append(face_point(frame, face, lerpf(low, top, float(i) / (n - 1))))
	if is_thin(ramp):
		out.append(face_point(frame, face, top, -0.5))
		out.append(face_point(frame, face, low, -0.5))
	else:
		# the far side reaches the ground level of an unbitten ramp
		var high := out[n - 1]
		var foot := face_point(frame, face, 0.0)
		out.append(high + (high - foot) * Vector3(1.0, -1.0, 1.0))
		if low > 0.0:
			out.append(foot.lerp(out[n], 0.5))
	return out


## A boost pad's corners on the face: [near low, near high, far low, far high] and the way it points.
static func boost_pad(ramp: Dictionary) -> Array:
	var frames: Array = ramp["frames"]
	var rows: Array = []
	for f in frames:
		var t: float = float(f["at"]) / float(ramp["length"])
		if t >= BOOST_AT.x and t <= BOOST_AT.y:
			rows.append(f)
	return rows


## The trigger over a boost pad. One shape per stretch of face, 1.6 m deep.
static func build_boost(root: Node3D, ramp: Dictionary) -> Area3D:
	var area := Area3D.new()
	area.name = "Boost%d" % (int(ramp["index"]) + 1)
	area.monitorable = false
	var rows := boost_pad(ramp)
	for i in rows.size() - 1:
		var pts := PackedVector3Array()
		for f in [rows[i], rows[i + 1]]:
			for u: float in [BOOST_UP.x, BOOST_UP.y]:
				for out: float in [-0.1, 0.9]:
					pts.append(face_point(f, ramp["face"], u, out))
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var col := CollisionShape3D.new()
		col.shape = shape
		area.add_child(col)
	root.add_child(area)
	return area


## The speed a bounce mushroom gives a rider who touches it at `pos`: wherever that is on the cap, the flight
## ends at the same landing.
static func cap_launch(ramp: Dictionary, pos: Vector3) -> Vector3:
	var speed: Vector3 = ramp["exit_vel"]
	var flat := Vector2(speed.x, speed.z).length()
	var time := maxf(float(ramp["gap"]) / maxf(flat, 1.0), 0.5)
	var miss: Vector3 = (ramp["exit_pos"] as Vector3) - pos
	miss.y = clampf(miss.y, -1.0, 1.0)
	return speed + miss / time
