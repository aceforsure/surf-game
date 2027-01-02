class_name Blockers
extends RefCounted
## Things that stand in your way on a ramp and leave only a narrow way past. Four kinds:
##   "slit"   a temple wall with one doorway round the middle line
##   "trunk"  a tree fallen across the upper half: pass low
##   "stump"  roots across the lower half: pass high
##   "jaws"   two stone heads that close in and open again. There is always room on the middle line.
## Where things are on a ramp is measured in metres from the middle line: u up the face, n off it.

const AIM := {"slit": 0.3, "trunk": -2.5, "stump": 1.4, "jaws": 0.3}     # u of a rider's feet who passes well
const BODY := Vector2(-0.52, 1.40)          # the rider's own room, in u, measured from the feet
const SLIT_ROOM := 1.15                     # m of room either side of the rider
const TRUNK_FROM := 0.3                     # u where the fallen tree begins
const STUMP_TO := -0.9                      # u where the roots end
const DEPTH := 1.1                          # m along the ramp
const LOG_DEPTH := 2.6                      # the same for the tree and the roots
const JAW_ROOM := Vector2(0.55, 2.7)        # m of room either side: closed, and open
const JAW_SEC := 3.2                        # one round of closing and opening


## The cross-section a blocker stands on: its middle and the directions along, up the face and off it.
static func place(ramp: Dictionary) -> Dictionary:
	var frames: Array = ramp["frames"]
	var f: Dictionary = frames[int(round(float(ramp["block"]["at"]) * (frames.size() - 1)))]
	var along := SurfCourse.dir(f["heading"]) * cos(float(f["pitch"])) + Vector3.DOWN * sin(float(f["pitch"]))
	var r := deg_to_rad(SurfCourse.ROLL)
	var up := (f["toward"] as Vector3) * cos(r) + Vector3.UP * sin(r)
	up = (up - along * up.dot(along)).normalized()
	var off := (-(f["toward"] as Vector3) * sin(r) + Vector3.UP * cos(r))
	off = (off - along * off.dot(along) - up * off.dot(up)).normalized()
	var face: float = ramp["face"]
	return {
		"mid": SurfCourse.face_point(f, face, SurfCourse.REF_UP), "along": along, "up": up, "off": off, "frame": f,
		"low": -SurfCourse.REF_UP * face, "high": (1.0 - SurfCourse.REF_UP) * face,
	}


## The room a slit or the jaws leave, as [from, to] in u.
static func opening(room: float, aim: float) -> Vector2:
	return Vector2(aim + BODY.x - room, aim + BODY.y + room)


## Solid parts as [u from, u to, n from, n to].
static func parts(kind: String, at: Dictionary) -> Array:
	var low: float = at["low"] - 1.5
	var high: float = at["high"] + 3.0
	match kind:
		"slit":
			var o := opening(SLIT_ROOM, AIM["slit"])
			return [[low, o.x, -0.6, 8.0], [o.y, high, -0.6, 8.0], [o.x, o.y, 3.9, 8.0]]
		"trunk":
			return [[TRUNK_FROM, high + 2.0, -0.3, 2.9]]
		"stump":
			return [[low, STUMP_TO, -0.3, 2.9]]
	return []


## Collision for a ramp's blocker. Returns the jaws as movers for update(), or an empty dictionary.
static func build(root: Node3D, ramp: Dictionary) -> Dictionary:
	var kind: String = ramp["block"]["kind"]
	var at := place(ramp)
	var basis := Basis(at["up"], at["off"], (at["up"] as Vector3).cross(at["off"]))
	if kind == "jaws":
		var movers: Array = []
		for s: float in [-1.0, 1.0]:
			var area := MapKit.trigger(root, Vector3(4.5, 5.0, DEPTH + 0.5), at["mid"])
			area.basis = basis
			movers.append(area)
		var jaws := {"areas": movers, "at": at, "index": ramp["index"]}
		update(jaws, 0.0)
		return jaws
	var body := StaticBody3D.new()
	body.name = "Blocker%d" % (int(ramp["index"]) + 1)
	for p: Array in parts(kind, at):
		var box := BoxShape3D.new()
		box.size = Vector3(float(p[1]) - float(p[0]), float(p[3]) - float(p[2]), DEPTH if kind == "slit" else LOG_DEPTH)
		var col := CollisionShape3D.new()
		col.shape = box
		col.position = Vector3((float(p[0]) + float(p[1])) * 0.5, (float(p[2]) + float(p[3])) * 0.5, 0.0)
		body.add_child(col)
	body.transform = Transform3D(basis, at["mid"])
	root.add_child(body)
	return {}


## How much room the jaws leave either side of the rider, `time` seconds into the run.
static func jaw_room(time: float) -> float:
	var k := 0.5 - 0.5 * cos(TAU * time / JAW_SEC)
	return lerpf(JAW_ROOM.x, JAW_ROOM.y, smoothstep(0.1, 0.75, k))


## Moves the jaws to where they are `time` seconds into the run. They keep the run's own clock, so they are
## at the same point of their round every time you come by equally fast.
static func update(jaws: Dictionary, time: float) -> void:
	var o := opening(jaw_room(time), AIM["jaws"])
	var at: Dictionary = jaws["at"]
	for i in 2:
		var u := o.x - 2.25 if i == 0 else o.y + 2.25
		(jaws["areas"][i] as Node3D).position = (at["mid"] as Vector3) + (at["up"] as Vector3) * u + (at["off"] as Vector3) * 2.2
