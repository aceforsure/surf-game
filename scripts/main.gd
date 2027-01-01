extends Node3D
## Scene root: sky and lighting, the selected course, the player, music, surf sound, victory
## sound, HUD, scoreboard, the lobby and multiplayer. Keys: 1 / 2 or C pick a course.
## Hold Tab for the scoreboard. L opens the lobby. B toggles auto bunny-hop. Q switches between
## first person (crosshair only) and third person.
## - and = change mouse sensitivity.

const KILL_HEIGHT := -15.0
const COURSE_MUSIC_PATH := "res://audio/ukulele_loop.wav"    # on the course: Hawaii ukulele
const LOBBY_MUSIC_PATH := "res://audio/synthwave_loop.wav"   # in the lobby: synthwave
const SURF_SOUND_PATH := "res://audio/surf_slide_loop.wav"
const VICTORY_PATH := "res://audio/victory.wav"
const WELCOME_VOICE_PATH := "res://audio/welcome_voice.wav"
const WELCOME_TEXT := "WELCOME TO SURFER'S PARADISE"
const WELCOME_HOLD_SEC := 2.4
const VERSION_PATH := "res://version.txt"
const BEST_PATH := "user://best_times.json"
const MAP_NAMES := ["Surfer's Paradise"]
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
var _music_in_lobby := false
var _surf_sound: AudioStreamPlayer
var _victory: AudioStreamPlayer
var _welcome_voice: AudioStreamPlayer
var _welcome_banner: Label
var _welcome_tween: Tween
var _sky_material: ProceduralSkyMaterial
var _env: Environment
var _gi_on := true                    # G toggles SDFGI global illumination
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D     # unshadowed warm fill that lights the sealed room (see _setup_environment)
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
	_setup_welcome()
	_load_best_times()

	_player = SurfPlayer.new()
	add_child(_player)
	_player.glided_off_sideways.connect(_on_glided_off_sideways)
	_player.fell_too_long.connect(go_to_checkpoint)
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
	_update_music_for_lobby()
	if _run_running:
		_run_time += delta
	_hud.set_values(_player.get_speed_units(), _run_time, _run_finished)
	_hud.set_online(_net.online, _net.names.size())
	_hud.set_controls_visible(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _lobby.visible)
	_update_surf_sound(delta)

	if _scoreboard.visible:
		_board_refresh_left -= delta
		if _board_refresh_left <= 0.0:
			_board_refresh_left = BOARD_REFRESH_SEC
			_scoreboard.show_board(course_titles(), map_index, scoreboard_rows())

	# Falling off the course sends you back to your last checkpoint. The timer keeps running.
	if _player.global_position.y < KILL_HEIGHT:
		go_to_checkpoint()


## Builds the course and puts the player on its start. There is one course, Surfer's Paradise.
func load_map(index: int) -> void:
	if _course_root:
		remove_child(_course_root)
		_course_root.queue_free()
	_course_root = Node3D.new()
	_course_root.name = "Course"
	add_child(_course_root)

	index = 0
	var course: Dictionary = MapSunnyShore.build(_course_root)
	BeachProps.build(_course_root)
	BeachSea.build(_course_root)
	var env: Dictionary = MapSunnyShore.environment()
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


## R: restarts the run from the start platform, clears the timer and forgets the checkpoint.
func reset_run() -> void:
	_checkpoint_pos = _spawn
	_player.teleport_to(_spawn)
	_run_running = false
	_run_finished = false
	_run_time = 0.0
	_hud.show_message("Back to the start")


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
	if _lobby.selected_map != map_index:
		load_map(_lobby.selected_map)
	var err := _net.host(port, player_name)
	if err != OK:
		print("Surfside: could not host (error %d)" % err)
		_lobby.set_status("Could not open a game on this computer. Close any other game or app that uses the network, then try again.")
		return
	_lobby.hide_lobby()
	_set_mouse_for_ui()
	_hud.show_message("Hosting. Press L to see your invite code.")


func _on_join_pressed(player_name: String, ip: String, port: int) -> void:
	var err := _net.join(ip, port, player_name)
	if err != OK:
		print("Surfside: could not start a connection (error %d)" % err)
		_lobby.set_status("Could not start a connection. Check the invite code and try again.")
		return
	_lobby.set_status("Connecting to your friend...")


func _on_solo_pressed(player_name: String) -> void:
	_net.leave()
	if _lobby.selected_map != map_index:
		load_map(_lobby.selected_map)
	_net.my_name = Net.clean_name(player_name)
	_lobby.hide_lobby()
	_set_mouse_for_ui()


func _on_joined() -> void:
	_lobby.hide_lobby()
	_set_mouse_for_ui()
	_play_welcome()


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
	if event.is_action_pressed("toggle_view"):
		_player.toggle_view()
	if event.is_action_pressed("map_1"):
		_net.request_course(0)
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

	if event.is_action_pressed("toggle_gi"):
		_gi_on = not _gi_on
		if _env:
			_env.sdfgi_enabled = _gi_on
		_hud.show_message("Global illumination %s" % ("on" if _gi_on else "off"))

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

## Creates the sky, the lights and the post effects once. Each course then tunes them in _apply_environment.
## Costs are rough guesses for a GTX 1060 at 1080p, not measurements: MSAA 2x about 1 ms, sun shadows
## (2 cascades) about 1.5 ms, SSIL about 1 ms, volumetric fog about 2 ms, the fill light and ACES almost nothing.
func _setup_environment() -> void:
	# 2x MSAA smooths the walls and palm edges. It costs less than TAA, which smears fast surf motion.
	get_viewport().msaa_3d = Viewport.MSAA_2X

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
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Screen-space AO: contact shadows under palms and props, and in the room's corners.
	_env.ssao_enabled = true
	_env.ssao_power = 1.5
	_env.ssao_detail = 0.5
	# Screen-space indirect light: the sand and wall colours bounce into the tunnel.
	_env.ssil_enabled = true
	_env.ssil_radius = 5.0
	_env.ssil_intensity = 1.0
	_env.sdfgi_use_occlusion = true
	# Volumetric fog carries the light shafts and the lantern glow. Depth fog is off, and SSR is left off (costly).
	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_detail_spread = 2.0
	_env.volumetric_fog_sky_affect = 0.3
	_env.fog_enabled = false
	_env.adjustment_enabled = true

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	# Sun: the golden-hour key light, with soft edges (light_angular_distance) and two shadow cascades.
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.2      # the near cascade, sharp, covers the first 60 m
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_blur = 1.5
	add_child(_sun)

	# Fill: an unshadowed warm light. The roof keeps the sun out of the room, so this lights the tunnel's
	# floor and walls instead. It draws no sun in the sky and adds nothing to the fog.
	_fill = DirectionalLight3D.new()
	_fill.shadow_enabled = false
	_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_fill.light_volumetric_fog_energy = 0.0
	add_child(_fill)


func _apply_environment(e: Dictionary) -> void:
	_sky_material.sky_top_color = e["sky_top"]
	_sky_material.sky_horizon_color = e["sky_horizon"]
	_sky_material.ground_horizon_color = e["ground_horizon"]
	_sky_material.ground_bottom_color = e["ground_bottom"]

	_env.ambient_light_energy = e["ambient"]
	_env.ssao_radius = e["ssao_radius"]
	_env.ssao_intensity = e["ssao_intensity"]
	_env.volumetric_fog_albedo = e["fog_color"]
	_env.volumetric_fog_density = e["fog_density"]
	_env.volumetric_fog_length = e["fog_length"]
	_env.volumetric_fog_anisotropy = e["fog_anisotropy"]
	_env.volumetric_fog_ambient_inject = e["fog_ambient"]
	_env.glow_intensity = e["glow"]
	_env.glow_bloom = e["glow_bloom"]
	_env.glow_hdr_threshold = e["glow_threshold"]
	_env.tonemap_exposure = e["exposure"]
	_env.tonemap_white = e["tonemap_white"]
	_env.adjustment_contrast = e["contrast"]
	_env.adjustment_saturation = e["saturation"]
	_env.sdfgi_enabled = _gi_on
	_env.sdfgi_energy = e["sdfgi_energy"]
	_env.sdfgi_cascades = e["sdfgi_cascades"]

	_sun.shadow_enabled = e["sun_shadows"]
	_sun.directional_shadow_max_distance = e["shadow_distance"]
	_sun.rotation_degrees = e["sun_rot"]
	_sun.light_energy = e["sun_energy"]
	_sun.light_color = e["sun_color"]
	_sun.light_angular_distance = e["sun_angular"]
	_sun.light_volumetric_fog_energy = e["sun_shaft"]

	_fill.rotation_degrees = e["fill_rot"]
	_fill.light_energy = e["fill_energy"]
	_fill.light_color = e["fill_color"]

	if _water_mat:
		_water_mat.set_shader_parameter("deep_color", e["water_deep"])
		_water_mat.set_shader_parameter("shallow_color", e["water_shallow"])
		_water_mat.set_shader_parameter("foam_color", e["water_foam"])


## Synthwave plays in the lobby, the Hawaii ukulele on the course. M pauses it, [ and ] change the volume.
func _setup_music() -> void:
	var stream := _load_loop_stream(LOBBY_MUSIC_PATH)
	if stream == null:
		push_warning("Music not found: %s" % LOBBY_MUSIC_PATH)
		return
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.volume_db = -10.0
	add_child(_music)
	_music.play()
	_music_in_lobby = true


## Swaps the music when the lobby opens or closes. Pause and volume carry over.
func _update_music_for_lobby() -> void:
	if _music == null or _lobby == null or _lobby.visible == _music_in_lobby:
		return
	var path := LOBBY_MUSIC_PATH if _lobby.visible else COURSE_MUSIC_PATH
	var stream := _load_loop_stream(path)
	if stream == null:
		return
	var paused := _music.stream_paused
	var volume := _music.volume_db
	_music_in_lobby = _lobby.visible
	_music.stream = stream
	_music.play()
	_music.stream_paused = paused
	_music.volume_db = volume


## Loads a WAV as a stream that loops over the whole file.
func _load_loop_stream(path: String) -> AudioStreamWAV:
	var stream := load(path) as AudioStreamWAV
	if stream == null:
		return null
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	# loop_end counts sample frames. The import stores QOA, so stream.data holds compressed bytes
	# and data.size() / 4 would end the loop early. get_length() is the real length in seconds.
	stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
	return stream


func _setup_surf_sound() -> void:
	var stream := _load_loop_stream(SURF_SOUND_PATH)
	if stream == null:
		push_warning("Surf sound not found: %s" % SURF_SOUND_PATH)
		return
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


# ---- Welcome voice and banner ---------------------------------------------------------------

## Its own player, so M (music pause) and [ ] (music volume) and the surf sound do not touch it.
## The banner sits on its own layer above the HUD and uses a separate label, so the small HUD
## messages do not replace it.
func _setup_welcome() -> void:
	_welcome_voice = AudioStreamPlayer.new()
	_welcome_voice.name = "WelcomeVoice"
	_welcome_voice.stream = load(WELCOME_VOICE_PATH) as AudioStream
	_welcome_voice.volume_db = -3.0
	add_child(_welcome_voice)
	if _welcome_voice.stream == null:
		push_warning("Welcome voice not found: %s" % WELCOME_VOICE_PATH)

	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_welcome_banner = Label.new()
	_welcome_banner.text = WELCOME_TEXT
	_welcome_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_welcome_banner.offset_top = 140.0
	_welcome_banner.offset_bottom = 240.0
	_welcome_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_welcome_banner.add_theme_font_size_override("font_size", 60)
	_welcome_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_welcome_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_welcome_banner.add_theme_constant_override("outline_size", 10)
	_welcome_banner.visible = false
	layer.add_child(_welcome_banner)


## Runs once each time this player joins a game: the voice line, then the banner for a few seconds.
func _play_welcome() -> void:
	if _welcome_voice and _welcome_voice.stream:
		_welcome_voice.play()
	if _welcome_banner == null:
		return
	_welcome_banner.modulate.a = 1.0
	_welcome_banner.visible = true
	if _welcome_tween and _welcome_tween.is_valid():
		_welcome_tween.kill()
	_welcome_tween = create_tween()
	_welcome_tween.tween_interval(WELCOME_HOLD_SEC)
	_welcome_tween.tween_property(_welcome_banner, "modulate:a", 0.0, 0.8)
	_welcome_tween.tween_callback(func(): _welcome_banner.visible = false)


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
	_bind("toggle_view", [KEY_Q])
	_bind("map_1", [KEY_1])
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
	_bind("toggle_gi", [KEY_G])


func _bind(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
