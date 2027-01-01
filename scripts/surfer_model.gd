class_name SurferModel
extends Node3D
## The surfer seen in third person and on the other players: a tanned, easy-going surfer with blonde hair
## and a red bandana, a red hibiscus shirt, orange boardshorts, pink flip-flops, and a teal board under the
## left arm. Built from generated shapes by SurferParts. Faces along -Z. The board is the child node "board".
## Head parts are on layer 2; everything else is on layer 1.


func _ready() -> void:
	var body := SurferParts.new()
	_build_legs(body)
	_build_torso(body)
	_build_arms(body)
	_build_head(body)
	body.attach(self)

	var board := Node3D.new()
	board.name = "board"
	board.position = Vector3(-0.36, 0.98, -0.55)
	add_child(board)
	var board_parts := SurferParts.new()
	board_parts.add_surfboard("teal", "board_white", "fin")
	board_parts.attach(board)


## Legs, shorts, feet and flip-flops.
func _build_legs(p: SurferParts) -> void:
	for side in [-1.0, 1.0]:
		var s: float = side
		var cx := 0.1 * s
		# Skin from the knee down to the ankle.
		p.add_tube("skin", [Vector3(0.11 * s, 0.62, 0.0), Vector3(0.105 * s, 0.46, 0.0), Vector3(0.1 * s, 0.32, 0.005), Vector3(0.097 * s, 0.15, 0.0), Vector3(0.095 * s, 0.06, 0.0)], [0.08, 0.062, 0.068, 0.05, 0.038], 12, false, false, false)
		# Orange boardshorts from the waist to mid-thigh, with a waistband ring and drawstring cords.
		p.add_tube("shorts", [Vector3(0.1 * s, 0.88, 0.0), Vector3(0.1 * s, 0.72, 0.0), Vector3(0.104 * s, 0.58, 0.0), Vector3(0.106 * s, 0.5, 0.0)], [0.095, 0.098, 0.088, 0.083], 16, false, false, false, Vector2(2.0, 3.0))
		p.add_tube("cream", [Vector3(0.02 * s, 0.865, -0.099), Vector3(0.03 * s, 0.83, -0.118), Vector3(0.035 * s, 0.79, -0.124)], [0.0055], 6, false, false, false)
		# Foot, sole and flip-flop straps.
		p.add_ellipsoid("skin", Vector3(cx, 0.04, -0.045), Vector3(0.046, 0.032, 0.11), 8, 12)
		p.add_ellipsoid("pink", Vector3(cx, 0.011, -0.04), Vector3(0.056, 0.011, 0.135), 6, 12)
		p.add_tube("pink_dark", [Vector3(cx, 0.016, -0.125), Vector3(cx, 0.075, -0.1)], [0.007], 6)
		p.add_tube("pink_dark", [Vector3(cx, 0.075, -0.1), Vector3(cx + 0.022 * s, 0.086, -0.05), Vector3(cx + 0.045 * s, 0.02, 0.02)], [0.006], 6, false, false, false)
		p.add_tube("pink_dark", [Vector3(cx, 0.075, -0.1), Vector3(cx - 0.02 * s, 0.084, -0.05), Vector3(cx - 0.045 * s, 0.02, 0.02)], [0.006], 6, false, false, false)

	# Shorts crotch and the waistband ring that joins the two legs.
	p.add_ellipsoid("shorts", Vector3(0.0, 0.8, 0.0), Vector3(0.115, 0.07, 0.095), 8, 12)
	var waist: Array = []
	for k in 16:
		var a := TAU * float(k) / 16.0
		waist.append(Vector3(0.1 * cos(a), 0.875, 0.097 * sin(a)))
	p.add_tube("shorts", waist, [0.008], 6, true)


## The shirt, open collar, neck and the shoulders.
func _build_torso(p: SurferParts) -> void:
	# Hawaiian shirt, hanging to the hip and up to the collar.
	p.add_tube("shirt", [Vector3(0.0, 0.89, 0.0), Vector3(0.0, 0.98, 0.0), Vector3(0.0, 1.04, 0.0), Vector3(0.0, 1.14, 0.0), Vector3(0.0, 1.26, 0.0), Vector3(0.0, 1.34, 0.0), Vector3(0.0, 1.38, 0.0), Vector3(0.0, 1.41, 0.0)], [Vector2(0.15, 0.1), Vector2(0.145, 0.097), Vector2(0.135, 0.095), Vector2(0.152, 0.108), Vector2(0.165, 0.118), Vector2(0.16, 0.11), Vector2(0.13, 0.1), Vector2(0.075, 0.075)], 20, false, true, true, Vector2(3.0, 2.6))
	# Collar: a ring around the neck opening.
	var collar: Array = []
	for k in 12:
		var a := TAU * float(k) / 12.0
		collar.append(Vector3(0.085 * cos(a), 1.405, 0.08 * sin(a)))
	p.add_tube("collar", collar, [Vector2(0.012, 0.014)], 6, true, false, false)
	# Neck.
	p.add_tube("skin", [Vector3(0.0, 1.34, 0.0), Vector3(0.0, 1.47, 0.0)], [0.052], 12, false, false, false)


## Short sleeves, arms hanging straight down (the left one holds the board), and the hands.
func _build_arms(p: SurferParts) -> void:
	for side in [-1.0, 1.0]:
		var s: float = side
		p.add_tube("shirt", [Vector3(0.19 * s, 1.32, 0.0), Vector3(0.235 * s, 1.22, 0.0), Vector3(0.25 * s, 1.14, 0.0)], [0.072, 0.076, 0.07], 16, false, true, false, Vector2(3.0, 2.0))
		p.add_tube("skin", [Vector3(0.21 * s, 1.3, 0.0), Vector3(0.245 * s, 1.2, 0.0), Vector3(0.262 * s, 1.06, -0.005), Vector3(0.27 * s, 0.93, -0.02)], [0.05, 0.045, 0.04, 0.034], 12, false, false, false)
		var hand_y := 0.9 if s < 0.0 else 0.87
		p.add_ellipsoid("skin", Vector3(0.272 * s, hand_y, -0.03), Vector3(0.036, 0.06, 0.032), 8, 12)


## Head: skull, face, hair in three tones, and the bandana with its knot and tails. Layer 2.
func _build_head(p: SurferParts) -> void:
	p.head_mode = true
	# Skull, nose and ears.
	p.add_ellipsoid("skin", Vector3(0.0, 1.55, -0.005), Vector3(0.095, 0.12, 0.105), 12, 16)
	p.add_ellipsoid("skin", Vector3(0.0, 1.528, -0.105), Vector3(0.014, 0.022, 0.016), 6, 8)
	for s in [-1.0, 1.0]:
		var sx: float = s
		p.add_ellipsoid("skin", Vector3(0.093 * sx, 1.55, 0.0), Vector3(0.016, 0.026, 0.02), 6, 8)
		# Eyes with irises, and brows.
		p.add_ellipsoid("eye_white", Vector3(0.036 * sx, 1.548, -0.095), Vector3(0.017, 0.015, 0.012), 6, 10)
		p.add_ellipsoid("iris", Vector3(0.036 * sx, 1.548, -0.106), Vector3(0.0095, 0.0095, 0.0065), 5, 8)
		p.add_tube("hair_dark", [Vector3(0.012 * sx, 1.58, -0.105), Vector3(0.036 * sx, 1.588, -0.1), Vector3(0.06 * sx, 1.582, -0.087)], [0.0045], 6)
	# Smile.
	p.add_tube("lips", [Vector3(-0.03, 1.512, -0.1), Vector3(-0.015, 1.5, -0.108), Vector3(0.0, 1.497, -0.111), Vector3(0.015, 1.5, -0.108), Vector3(0.03, 1.512, -0.1)], [0.0055], 8)

	# Hair: a cap over the crown, fuller darker volume at the back, and lighter locks that flow back.
	p.add_ellipsoid("hair", Vector3(0.0, 1.64, 0.005), Vector3(0.108, 0.085, 0.118), 12, 16)
	p.add_ellipsoid("hair_dark", Vector3(0.0, 1.57, 0.07), Vector3(0.11, 0.15, 0.052), 10, 14)
	for s in [-1.0, 1.0]:
		var sx: float = s
		p.add_tube("hair_light" if s > 0.0 else "hair", [Vector3(0.05 * sx, 1.72, 0.0), Vector3(0.085 * sx, 1.7, 0.06), Vector3(0.11 * sx, 1.65, 0.13), Vector3(0.12 * sx, 1.56, 0.17)], [0.024, 0.022, 0.018, 0.009], 8)
		p.add_tube("hair", [Vector3(0.1 * sx, 1.62, -0.03), Vector3(0.112 * sx, 1.56, -0.01), Vector3(0.115 * sx, 1.5, 0.015), Vector3(0.112 * sx, 1.46, 0.035)], [0.017, 0.015, 0.011, 0.006], 10)
		p.add_tube("hair_dark", [Vector3(0.07 * sx, 1.6, 0.08), Vector3(0.095 * sx, 1.52, 0.12), Vector3(0.09 * sx, 1.44, 0.14)], [0.02, 0.018, 0.012], 8)
	p.add_tube("hair_light", [Vector3(0.0, 1.73, -0.03), Vector3(0.02, 1.745, 0.02), Vector3(0.01, 1.73, 0.08)], [0.018, 0.018, 0.012], 8)

	# Bandana: a ring across the forehead, a knot at the back and two tails.
	var ring: Array = []
	for k in 24:
		var a := TAU * float(k) / 24.0
		ring.append(Vector3(0.09 * cos(a), 1.61, 0.1 * sin(a)))
	p.add_tube("bandana", ring, [Vector2(0.0075, 0.017)], 8, true, false, false, Vector2(2.0, 1.0))
	p.add_ellipsoid("bandana", Vector3(0.0, 1.61, 0.125), Vector3(0.024, 0.022, 0.022), 6, 10)
	p.add_tube("bandana", [Vector3(0.01, 1.6, 0.14), Vector3(0.035, 1.55, 0.17), Vector3(0.05, 1.47, 0.19)], [0.011, 0.01, 0.007], 8, false, true, true, Vector2(1.0, 4.0))
	p.add_tube("bandana", [Vector3(-0.01, 1.6, 0.14), Vector3(-0.03, 1.54, 0.17), Vector3(-0.045, 1.46, 0.2)], [0.011, 0.01, 0.007], 8, false, true, true, Vector2(1.0, 4.0))
	p.head_mode = false
