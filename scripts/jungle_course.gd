class_name JungleCourse
extends RefCounted
## The course of Lost Canopy. Same rules as SurfCourse.RAMPS, more extremes: tiny leaves and a 124 m snake,
## two dives that build speed for two very long jumps, and a climb that spends it again.
##
## Extra columns: mid (the slope a dive or climb holds), pace (share of the planned speed the next jump is laid out for), waves (number of humps), land (m from the ramp's
## start to the landing), bites (number of holes), kept (share of the speed a landing keeps), block (something in the way, see Blockers).
## Kinds: "root" planks grown over by a root, "leaf" a giant leaf, "snake" the stone snake, "cap" a bounce
## mushroom, "log" a wall inside the hollow tree, "stone" the temple.

const R := 1.0
const L := -1.0

const RAMPS := [
	# out of the tree village and across the leaves
	{"side": R, "kind": "root", "len": 40.0, "in": 33.0, "out": -11.2, "curve": 10.0, "face": 9.0, "gap": 10.0},
	{"side": L, "kind": "leaf", "len": 18.0, "in": 21.9, "out": -11.7, "curve": 6.0, "face": 8.5, "gap": 9.5, "land": 5.5},
	{"side": R, "kind": "leaf", "len": 18.0, "in": 18.6, "out": -9.0, "curve": 6.0, "face": 8.5, "gap": 10.0, "land": 5.5},
	{"side": L, "kind": "leaf", "len": 18.0, "in": 22.1, "out": -14.8, "curve": 6.0, "face": 8.5, "gap": 12.5, "land": 5.5, "pace": 0.86},
	# the long snake, and off its head onto the mushroom
	{"side": R, "kind": "snake", "len": 124.0, "in": 25.4, "out": -17.7, "curve": 74.0, "face": 9.0, "gap": 17.0, "hump": 11.0, "waves": 2.0, "pace": 1.0, "kept": 1.010},
	{"side": 0.0, "kind": "cap", "up": 15.0, "fwd": 15.0, "gap": 24.0},
	# through the hollow tree: the right wall first, then the left
	{"side": R, "kind": "log", "len": 28.0, "in": 43.2, "out": -23.2, "curve": 8.0, "face": 7.5, "gap": 9.0, "kept": 0.993},
	{"side": L, "kind": "log", "len": 32.0, "in": 8.0, "out": -9.0, "curve": 42.0, "face": 7.5, "gap": 13.0, "kept": 1.033},
	# the plunge, and the jump over the gorge
	{"side": R, "kind": "stone", "len": 89.5, "in": 23.9, "out": -27.0, "mid": 52.0, "curve": 6.0, "face": 9.5, "gap": 72.0, "pace": 1.0, "kept": 0.916},
	{"side": L, "kind": "stone", "len": 92.0, "in": 24.7, "out": -26.0, "mid": -21.7, "curve": 36.0, "face": 11.0, "gap": 21.0, "land": 15.0, "pace": 0.93, "kept": 0.925},
	# along the temple
	{"side": L, "kind": "stone", "len": 52.0, "in": 27.4, "out": -22.2, "curve": 36.0, "face": 10.0, "gap": 19.0, "bite": 0.27, "bites": 3.0, "pace": 0.93, "kept": 0.928, "land": 10.0},
	{"side": R, "kind": "stone", "len": 48.0, "in": 26.5, "out": -18.2, "curve": 36.0, "face": 9.5, "gap": 16.0, "pace": 0.86, "kept": 0.905, "block": {"kind": "slit", "at": 0.66}},
	# round the back of the temple: a fallen trunk, a long branch and the second snake
	{"side": R, "kind": "root", "len": 74.0, "in": 21.2, "out": -20.2, "curve": 66.0, "face": 9.0, "gap": 20.0, "pace": 0.93, "kept": 0.988, "block": {"kind": "trunk", "at": 0.60}},
	{"side": L, "kind": "log", "len": 74.0, "in": 28.3, "out": -21.1, "curve": 72.0, "face": 9.5, "gap": 19.0, "pace": 0.93, "kept": 0.849, "block": {"kind": "stump", "at": 0.60}},
	{"side": R, "kind": "snake", "len": 96.0, "in": 26.3, "out": -25.8, "curve": 76.0, "face": 9.0, "gap": 18.0, "hump": 10.0, "waves": 2.0, "pace": 0.93, "kept": 1.007},
	{"side": L, "kind": "stone", "len": 50.0, "in": 22.8, "out": -19.2, "curve": 34.0, "face": 9.0, "gap": 18.0, "pace": 0.93, "kept": 1.019},
	{"side": R, "kind": "root", "len": 50.0, "in": 24.7, "out": -21.2, "curve": 40.0, "face": 9.5, "gap": 17.0, "pace": 0.93, "kept": 0.965, "block": {"kind": "jaws", "at": 0.60}},
	# a short steep step, more leaves, and the second mushroom
	{"side": L, "kind": "stone", "len": 26.0, "in": 21.9, "out": -15.0, "curve": 12.0, "face": 8.5, "gap": 12.0, "pace": 0.93, "kept": 0.968},
	{"side": R, "kind": "leaf", "len": 18.0, "in": 14.8, "out": -12.0, "curve": 6.0, "face": 8.5, "gap": 11.0, "land": 5.5, "pace": 0.93, "kept": 0.980},
	{"side": L, "kind": "leaf", "len": 18.0, "in": 15.7, "out": -9.0, "curve": 6.0, "face": 8.5, "gap": 12.0, "land": 5.5, "pace": 0.93, "kept": 0.950},
	{"side": R, "kind": "leaf", "len": 18.0, "in": 21.0, "out": -13.5, "curve": 6.0, "face": 8.5, "gap": 14.0, "land": 5.5, "pace": 0.93, "kept": 0.917},
	{"side": 0.0, "kind": "cap", "up": 13.0, "fwd": 14.0, "gap": 20.0},
	# down beside the waterfall, over the lagoon, and into the stone god's mouth
	{"side": R, "kind": "stone", "len": 88.3, "in": 43.2, "out": -26.0, "mid": 52.0, "curve": 6.0, "face": 9.5, "gap": 68.0, "pace": 1.0, "kept": 0.996},
	{"side": L, "kind": "stone", "len": 60.0, "in": 21.0, "out": -27.0, "curve": 10.0, "face": 9.5, "gap": 26.0, "land": 16.0, "kept": 0.967},
]
