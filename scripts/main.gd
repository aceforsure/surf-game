extends Node3D
## Scene root: sky and lighting, the selected course, the player, music, surf sound, victory
## sound, HUD, scoreboard, the lobby and multiplayer. Keys: 1 / 2 or C pick a course.
## Hold Tab for the scoreboard. L opens the lobby. B toggles auto bunny-hop.
## - and = change mouse sensitivity.

const KILL_HEIGHT := -15.0
const MUSIC_PATH := "res://audio/synthwave_loop.wav"
const SURF_SOUND_PATH := "res://audio/surf_slide_loop.wav"
const VICTORY_PATH := "res://audio/victory.wav"
const VERSION_PATH := "res://version.txt"
const BEST_PATH := "user://best_times.json"
const MAP_NAMES := ["Sunny Shore", "Jungle Run"]
const BOARD_REFRESH_SEC := 0.25

var route: Array = []        # the current course's route points (the test bot follows these)
var map_index := 0

var _course_root: Node3D
var _spawn := Vector3.ZERO
var _checkpoint_pos := Vector3.ZERO
var _start_area: Area3D
var _finish_area: Area3D
var _water_mat: ShaderMaterial
var _player: SurfPlayer
var _hud: SurfHud
var _scoreboard: SurfScoreboard
var _lobby: SurfLobby
var _net: Net
var _music: AudioStreamPlayer
var _surf_sound: AudioStreamPlayer
var _victory: AudioStreamPlayer
var _sky_material: ProceduralSkyMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _run_running := false
var _run_finished := false
var _run_time := 0.0
var _best: Dictionary = {}   # course name -> best run time in seconds
var _board_refresh_left := 0.0


func _ready() -> void:
	_setup_input()
	_setup_environment()
	_setup_music()
	_setup_surf_sound()
	_setup_victory()
	_load_best_times()

	_player = SurfPlayer.new()
	add_child(_player)
	_player.glided_off_sideways.connect(_on_glided_off_sideways)
	_hud = SurfHud.new()
	add_child(_hud)
	_hud.map_selected.connect(_on_map_selected)
	_hud.set_sensitivity(_player.sensitivity)
	_hud.set_auto_bhop(_player.auto_bhop)
	_hud.set_version(_read_version())

	_scoreboard = SurfScoreboard.new()
	add_child(_scoreboard)

	_net = Net.new()
	_net.name = "Net"   # the same name on every machine: multiplayer messages find it by this path
	add_child(_net)
	_net.status_changed.connect(_hud.show_message)
	_net.joined.connect(_on_joined)
	_net.connection_lost.connect(_on_connection_lost)
	_net.lead_taken.connect(_on_lead_taken)

	_lobby = SurfLobby.new()
	add_child(_lobby)
	_lobby.host_pressed.connect(_on_host_pressed)
	_lobby.join_pressed.connect(_on_join_pressed)
	_lobby.solo_pressed.connect(_on_solo_pressed)
	_lobby.show_lobby()

	load_map(0)
	_set_mouse_for_ui()


func _process(delta: float) -> void:
	if _run_running:
		_run_time += delta
	_hud.set_values(_player.get_speed_units(), _run_time, _run_finished)
	_hud.set_online(_net.online, _net.names.size())
	_update_surf_sound(delta)

	if _scoreboard.visible:
		_board_refresh_left -= delta
		if _board_refresh_left <= 0.0:
			_board_refresh_left = BOARD_REFRESH_SEC
			_scoreboard.show_board(course_titles(), map_index, scoreboard_rows())

	# Falling off the course sends you back to your last checkpoint. The timer keeps running.
	if _player.global_position.y < KILL_HEIGHT:
		go_to_checkpoint()


## Builds map `index` (0 = Sunny Shore, 1 = Jungle Run) and puts the player on its start.
func load_map(index: int) -> void:
	if _course_root:
		remove_child(_course_root)
		_course_root.queue_free()
	_course_root = Node3D.new()
	_course_root.name = "Course"
	add_child(_course_root)

	var course: Dictionary
	var env: Dictionary
	if index == 1:
		course = MapJungle.build(_course_root)
		env = MapJungle.environment()
	else:
		index = 0
		course = MapSunnyShore.build(_course_root)
		env = MapSunnyShore.environment()
	map_index = index
	route = course["route"]
	_spawn = course["spawn"]
	_start_area = course["start_area"]
	_finish_area = course["finish_area"]
	_water_mat = course["water_material"]
	_apply_environment(env)

	_start_area.body_exited.connect(_on_start_area_body_exited)
	_finish_area.body_entered.connect(_on_finish_area_body_entered)
	for cp in course["checkpoints"]:
		(cp["area"] as Area3D).body_entered.connect(_on_checkpoint_entered.bind(cp["spawn"]))

	_hud.set_map_name(MAP_NAMES[index])
	_hud.set_best(float(_best.get(MAP_NAMES[index], -1.0)))
	reset_run()


## Restarts the run from the start platform and clears the timer.
func reset_run() -> void:
	_checkpoint_pos = _spawn
	_player.teleport_to(_spawn)
	_run_running = false
	_run_finished = false
	_run_time = 0.0


## Falling off a sideways obstacle restarts the run from the beginning, not the checkpoint.
func _on_glided_off_sideways() -> void:
	reset_run()
	_hud.show_message("Fell off. Back to the start.")


## Puts the player back on the last checkpoint. The run timer keeps going.
func go_to_checkpoint() -> void:
	_player.teleport_to(_checkpoint_pos)
	_hud.show_message("Back to checkpoint")


func get_player() -> SurfPlayer:
	return _player


func show_message(text: String) -> void:
	_hud.show_message(text)


func course_count() -> int:
	return MAP_NAMES.size()


func course_name(index: int) -> String:
	return MAP_NAMES[index]


func course_titles() -> Array:
	return MAP_NAMES.duplicate()


## This player's saved best times, keyed by course index (what the server and scoreboard use).
func local_bests() -> Dictionary:
	var out := {}
	for i in MAP_NAMES.size():
		if _best.has(MAP_NAMES[i]):
			out[i] = float(_best[MAP_NAMES[i]])
	return out


## One row per player for the scoreboard. Solo play shows just this player.
func scoreboard_rows() -> Array:
	var rows: Array = []
	if _net.online:
		for id in _net.names:
			rows.append({"name": _net.names[id], "bests": _net.bests.get(id, {}), "me": id == _net.my_id()})
	else:
		rows.append({"name": _net.my_name, "bests": local_bests(), "me": true})
	return rows


func _on_start_area_body_exited(body: Node3D) -> void:
	if body == _player and not _run_running and not _run_finished:
		_run_running = true
		_run_time = 0.0


func _on_finish_area_body_entered(body: Node3D) -> void:
	if body == _player and _run_running:
		_run_running = false
		_run_finished = true
		_record_best()
		_net.report_finish(map_index, _run_time)


func _on_checkpoint_entered(body: Node3D, spawn: Vector3) -> void:
	if body == _player and spawn != _checkpoint_pos:
		_checkpoint_pos = spawn
		_hud.show_message("Checkpoint")


func _record_best() -> void:
	var course_title: String = MAP_NAMES[map_index]
	var previous := float(_best.get(course_title, -1.0))
	if previous < 0.0 or _run_time < previous:
		_best[course_title] = _run_time
		_save_best_times()
		_hud.set_best(_run_time)
		_hud.show_message("New best!")
		# Solo play has no one to overtake, so the first run on a course gets the fanfare.
		# Online, the server decides about the lead and _on_lead_taken plays it.
		if previous < 0.0 and not _net.online:
			_play_victory()
	else:
		_hud.show_message("Finished")


## The server found that someone took the fastest time on a course. Everyone hears the fanfare.
func _on_lead_taken(course: int, id: int, seconds: float) -> void:
	_play_victory()
	var course_title: String = MAP_NAMES[course]
	if id == _net.my_id():
		_hud.show_message("You take the lead on %s: %.2f s" % [course_title, seconds])
	else:
		var taker: String = _net.names.get(id, "Someone")
		_hud.show_message("%s takes the lead on %s: %.2f s" % [taker, course_title, seconds])


func _load_best_times() -> void:
	if not FileAccess.file_exists(BEST_PATH):
		return
	var file := FileAccess.open(BEST_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_best = parsed


func _save_best_times() -> void:
	var file := FileAccess.open(BEST_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_best))


func _read_version() -> String:
	return FileAccess.get_file_as_string(VERSION_PATH).strip_edges()


# ---- Menus, lobby and multiplayer -----------------------------------------------------------

func _on_map_selected(index: int) -> void:
	_net.request_course(index)
	_set_mouse_for_ui()


func _on_host_pressed(player_name: String, port: int) -> void:
	var err := _net.host(port, player_name)
	if err != OK:
		_lobby.set_status("Could not host on port %d (error %d). Is another program using it?" % [port, err])
		return
	_lobby.hide_lobby()
	_set_mouse_for_ui()
	_hud.show_message("Hosting on port %d. Friends join with your IP address." % port)


func _on_join_pressed(player_name: String, ip: String, port: int) -> void:
	var err := _net.join(ip, port, player_name)
	if err != OK:
		_lobby.set_status("Could not start a connection to %s (error %d)." % [ip, err])
		return
	_lobby.set_status("Connecting to %s:%d..." % [ip, port])


func _on_solo_pressed(player_name: String) -> void:
	_net.leave()
	_net.my_name = Net.clean_name(player_name)
	_lobby.hide_lobby()
	_set_mouse_for_ui()


func _on_joined() -> void:
	_lobby.hide_lobby()
	_set_mouse_for_ui()


func _on_connection_lost(reason: String) -> void:
	_lobby.show_lobby()
	_lobby.set_status(reason)
	_set_mouse_for_ui()
	_hud.show_message(reason)


func _toggle_menu() -> void:
	_hud.toggle_menu()
	_set_mouse_for_ui()


func _toggle_lobby() -> void:
	_lobby.visible = not _lobby.visible
	_set_mouse_for_ui()


func _set_scoreboard(open: bool) -> void:
	if open:
		_board_refresh_left = BOARD_REFRESH_SEC
		_scoreboard.show_board(course_titles(), map_index, scoreboard_rows())
	else:
		_scoreboard.hide_board()


func _set_mouse_for_ui() -> void:
	var ui_open: bool = _lobby.visible or _hud.is_menu_open()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if ui_open else Input.MOUSE_MODE_CAPTURED


func _change_sensitivity(step: float) -> void:
	_player.sensitivity = clampf(_player.sensitivity + step, 0.5, 8.0)
	_hud.set_sensitivity(_player.sensitivity)


func _change_music_volume(step_db: float) -> void:
	if _music:
		_music.volume_db = clampf(_music.volume_db + step_db, -40.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset"):
		reset_run()
	if event.is_action_pressed("checkpoint"):
		go_to_checkpoint()
	if event.is_action_pressed("map_1"):
		_net.request_course(0)
	if event.is_action_pressed("map_2"):
		_net.request_course(1)
	if event.is_action_pressed("toggle_menu"):
		_toggle_menu()
	if event.is_action_pressed("scoreboard"):
		_set_scoreboard(true)
	if event.is_action_released("scoreboard"):
		_set_scoreboard(false)
	if event.is_action_pressed("lobby"):
		_toggle_lobby()
	if event.is_action_pressed("auto_bhop"):
		_player.auto_bhop = not _player.auto_bhop
		_hud.set_auto_bhop(_player.auto_bhop)
	if event.is_action_pressed("sens_down"):
		_change_sensitivity(-0.25)
	if event.is_action_pressed("sens_up"):
		_change_sensitivity(0.25)

	if event.is_action_pressed("toggle_music") and _music:
		_music.stream_paused = not _music.stream_paused
	if event.is_action_pressed("music_up"):
		_change_music_volume(2.0)
	if event.is_action_pressed("music_down"):
		_change_music_volume(-2.0)

	if event.is_action_pressed("release_mouse") and not _lobby.visible and not _hud.is_menu_open():
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Clicking the game takes the mouse back, unless a menu or the lobby is open.
	var click := event as InputEventMouseButton
	if click and click.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and not _hud.is_menu_open() and not _lobby.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---- Environment, music, surf sound and victory sound ----------------------------------------

## Creates the sky, the light and the post effects once. Each course then tunes them in _apply_environment.
func _setup_environment() -> void:
	_sky_material = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky_material

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_hdr_threshold = 1.0
	_env.glow_bloom = 0.05
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.ssao_enabled = true
	_env.ssao_radius = 1.2
	_env.ssao_intensity = 1.2
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.35    # keep the sky's own colours; fog mostly softens the distance
	_env.adjustment_enabled = true

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 300.0
	_sun.shadow_blur = 1.5
	add_child(_sun)


func _apply_environment(e: Dictionary) -> void:
	_sky_material.sky_top_color = e["sky_top"]
	_sky_material.sky_horizon_color = e["sky_horizon"]
	_sky_material.ground_horizon_color = e["ground_horizon"]
	_sky_material.ground_bottom_color = e["ground_bottom"]

	_env.ambient_light_energy = e["ambient"]
	_env.fog_light_color = e["fog_color"]
	_env.fog_density = e["fog_density"]
	_env.glow_intensity = e["glow"]
	_env.tonemap_white = e["tonemap_white"]
	_env.adjustment_contrast = e["contrast"]
	_env.adjustment_saturation = e["saturation"]

	_sun.rotation_degrees = e["sun_rot"]
	_sun.light_energy = e["sun_energy"]
	_sun.light_color = e["sun_color"]

	if _water_mat:
		_water_mat.set_shader_parameter("deep_color", e["water_deep"])
		_water_mat.set_shader_parameter("shallow_color", e["water_shallow"])
		_water_mat.set_shader_parameter("foam_color", e["water_foam"])


func _setup_music() -> void:
	var stream := load(MUSIC_PATH) as AudioStreamWAV
	if stream == null:
		push_warning("Music not found: %s" % MUSIC_PATH)
		return
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 4  # 16-bit stereo: 4 bytes per frame
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.volume_db = -10.0
	add_child(_music)
	_music.play()


func _setup_surf_sound() -> void:
	var stream := load(SURF_SOUND_PATH) as AudioStreamWAV
	if stream == null:
		push_warning("Surf sound not found: %s" % SURF_SOUND_PATH)
		return
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 4  # 16-bit stereo: 4 bytes per frame
	_surf_sound = AudioStreamPlayer.new()
	_surf_sound.stream = stream
	_surf_sound.volume_db = -60.0
	add_child(_surf_sound)
	_surf_sound.play()


func _setup_victory() -> void:
	var stream := load(VICTORY_PATH) as AudioStream
	if stream == null:
		push_warning("Victory sound not found: %s" % VICTORY_PATH)
		return
	_victory = AudioStreamPlayer.new()
	_victory.stream = stream
	_victory.volume_db = -4.0
	add_child(_victory)


func _play_victory() -> void:
	if _victory:
		_victory.play()


## Fades the surf sound in while sliding on a surf plane, louder and higher-pitched with speed.
func _update_surf_sound(delta: float) -> void:
	if _surf_sound == null:
		return
	var k := clampf(_player.get_speed_units() / 400.0, 0.0, 1.0)
	var target_db := lerpf(-40.0, -8.0, k) if _player.is_surfing() else -60.0
	_surf_sound.volume_db = move_toward(_surf_sound.volume_db, target_db, 60.0 * delta)
	_surf_sound.pitch_scale = lerpf(0.8, 1.3, k)


func _setup_input() -> void:
	_bind("move_forward", [KEY_W, KEY_UP])
	_bind("move_back", [KEY_S, KEY_DOWN])
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("jump", [KEY_SPACE])
	_bind("reset", [KEY_R])
	_bind("checkpoint", [KEY_E])
	_bind("map_1", [KEY_1])
	_bind("map_2", [KEY_2])
	_bind("toggle_menu", [KEY_C])
	_bind("scoreboard", [KEY_TAB])
	_bind("lobby", [KEY_L])
	_bind("auto_bhop", [KEY_B])
	_bind("sens_down", [KEY_MINUS])
	_bind("sens_up", [KEY_EQUAL])
	_bind("release_mouse", [KEY_ESCAPE])
	_bind("toggle_music", [KEY_M])
	_bind("music_up", [KEY_BRACKETRIGHT])
	_bind("music_down", [KEY_BRACKETLEFT])


func _bind(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
