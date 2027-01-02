extends Node3D
## Scene root: sky and lighting, the selected course, the player, music, surf sound, victory
## sound, HUD, scoreboard, the lobby and multiplayer. Keys: 1 / 2 or C pick a course.
## Hold Tab for the scoreboard. L opens the lobby. B toggles auto bunny-hop. Q switches between
## first person (crosshair only) and third person.
## - and = change mouse sensitivity.

const COURSE_MUSIC_PATH := "res://audio/saltwater.mp3"       # on the course: "Saltwater"
const LOBBY_MUSIC_PATH := "res://audio/synthwave_loop.wav"   # in the lobby: synthwave
const SURF_SOUND_PATH := "res://audio/surf_slide_loop.wav"
const CARVE_SOUND_PATH := "res://audio/surf_carve_loop.wav"
const SPLASH_PATH := "res://audio/splash.wav"
const BOOST_PATH := "res://audio/boost.wav"
const SPLASH_AFTER_SEC := 0.25     # time in the air before a landing splashes
const VICTORY_PATH := "res://audio/victory.wav"
const WELCOME_VOICE_PATH := "res://audio/welcome_voice.wav"
const WELCOME_TEXT := "WELCOME TO SURFER'S PARADISE"
const WELCOME_HOLD_SEC := 2.4
const VERSION_PATH := "res://version.txt"
# Best times belong to one layout of the course. Give this file a new name when the course changes.
const BEST_PATH := "user://best_times_leaps.json"
const BOARD_REFRESH_SEC := 0.25
const EARLY_QUIT_MSEC := 60000
const SETTINGS_PATH := "user://settings.cfg"
## What each graphics level turns on. "bounce" is light bouncing between surfaces (SDFGI), the costliest part.
const QUALITY := [
	{"name": "Low", "bounce": false, "ao": false, "msaa": Viewport.MSAA_DISABLED, "shadow": 2048, "scale": 0.75},
	{"name": "Medium", "bounce": false, "ao": true, "msaa": Viewport.MSAA_2X, "shadow": 4096, "scale": 1.0},
	{"name": "High", "bounce": true, "ao": true, "msaa": Viewport.MSAA_4X, "shadow": 8192, "scale": 1.0},
]
const STALL_SPEED := 2.8         # m/s
const STALL_SEC := 0.35

var map_index := 0

var _course_root: Node3D
var _spawn := Vector3.ZERO
var _course: Dictionary = {}
var _stall_time := 0.0
var _ramp := -1              # the furthest ramp touched on this run
var _start_area: Area3D
var _finish_area: Area3D
var _player: SurfPlayer
var _hud: SurfHud
var _scoreboard: SurfScoreboard
var _lobby: SurfLobby
var _net: Net
var _music: AudioStreamPlayer
var _music_in_lobby := false
var _surf_sound: AudioStreamPlayer
var _carve_sound: AudioStreamPlayer
var _splash: AudioStreamPlayer
var _boost_sound: AudioStreamPlayer
var _carving := 0.0            # 0 to 1: how hard the player is turning
var _sound_yaw := 0.0
var _off_ramp_time := 0.0
var _victory: AudioStreamPlayer
var _welcome_voice: AudioStreamPlayer
var _welcome_banner: Label
var _welcome_tween: Tween
var _sky_material: ShaderMaterial
var _env: Environment
var _quality := 1                     # G cycles the graphics quality: index into QUALITY
var _sun: DirectionalLight3D
var _run_running := false
var _run_finished := false
var _run_time := 0.0
var _best: Dictionary = {}   # course name -> best run time in seconds
var _board_refresh_left := 0.0


func _ready() -> void:
	_setup_input()
	_load_settings()
	_setup_environment()
	_apply_quality()
	_setup_music()
	_setup_surf_sound()
	_setup_victory()
	_setup_welcome()
	_load_best_times()

	_player = SurfPlayer.new()
	add_child(_player)
	_player.fell_too_long.connect(_wipe_out)
	_hud = SurfHud.new()
	add_child(_hud)
	_hud.map_selected.connect(_on_map_selected)
	_hud.resume_pressed.connect(_resume)
	_hud.lobby_pressed.connect(_leave_to_lobby)
	_hud.invite_pressed.connect(_invite_from_match)
	_hud.quit_pressed.connect(_quit)
	get_tree().auto_accept_quit = false     # closing the window goes through _quit too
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
	_net.opener.changed.connect(_on_router_answer)

	_lobby = SurfLobby.new()
	_lobby.opener = _net.opener
	_net.join_progress.connect(_lobby.set_status)
	add_child(_lobby)
	_lobby.host_pressed.connect(_on_host_pressed)
	_lobby.host_resumed.connect(_on_host_resumed)
	_lobby.join_pressed.connect(_on_join_pressed)
	_lobby.solo_pressed.connect(_on_solo_pressed)
	_lobby.show_lobby()

	load_map(0)
	_set_mouse_for_ui()


func _process(delta: float) -> void:
	_update_music_for_lobby()
	if _run_running:
		_run_time += delta
	_hud.set_values(_run_time, _run_finished)
	_hud.set_surf(_player.ramp_side(), _player.view_lean(), _player.get_speed_units())
	_hud.set_online(_net.online, _net.names.size())
	_hud.set_controls_visible(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _lobby.visible)
	_update_surf_sound(delta)

	if _scoreboard.visible:
		_board_refresh_left -= delta
		if _board_refresh_left <= 0.0:
			_board_refresh_left = BOARD_REFRESH_SEC
			_scoreboard.show_board(course_titles(), map_index, scoreboard_rows())



## Counts the ramps, and ends the run when you touch the sand.
func _physics_process(delta: float) -> void:
	for jaws: Dictionary in _course.get("jaws", []):
		Blockers.update(jaws, _run_time)
	if _player.ramp > _ramp:
		_ramp = _player.ramp
		_show_progress()
	if _run_finished:
		return                 # after the finish you can walk around the beach
	var pos := _player.global_position
	# Stuck against a ramp at a standstill is over too: there is no way to get going again from there.
	var stalled := _run_running and _ramp >= 0 and _player.velocity.length() < STALL_SPEED
	_stall_time = _stall_time + delta if stalled else 0.0
	if pos.y < Island.height_at(pos.x, pos.z) + 0.05 or _stall_time > STALL_SEC:
		_stall_time = 0.0
		_wipe_out()


## Builds the course and puts the player on its start. The two beach maps share one layout and differ in light; Lost Canopy is its own.
func load_map(index: int) -> void:
	if _course_root:
		remove_child(_course_root)
		_course_root.queue_free()
	_course_root = Node3D.new()
	_course_root.name = "Course"
	add_child(_course_root)

	index = clampi(index, 0, MapList.count() - 1)
	var sunset := MapList.is_sunset(index)
	var jungle := MapList.is_jungle(index)
	SurferModel.dress(get_tree(), jungle)
	_course = MapLostCanopy.build(_course_root) if jungle else MapSunnyShore.build(_course_root, sunset)
	for pad: Area3D in _course["boosts"]:
		pad.body_entered.connect(_on_boost)
	for cap: Array in _course.get("caps", []):
		(cap[0] as Area3D).body_entered.connect(_on_bounce.bind(cap[1]))
	for jaws: Dictionary in _course.get("jaws", []):
		for area: Area3D in jaws["areas"]:
			area.body_entered.connect(_on_crushed)
	map_index = index
	_spawn = _course["spawn"]
	_start_area = _course["start_area"]
	_finish_area = _course["finish_area"]
	_apply_environment(MapLostCanopy.environment() if jungle else MapSunnyShore.environment(sunset))

	_start_area.body_exited.connect(_on_start_area_body_exited)
	_finish_area.body_entered.connect(_on_finish_area_body_entered)

	_hud.set_best(float(_best.get(MapList.name_of(index), -1.0)))
	reset_run()


func course() -> Dictionary:
	return _course


## R: restarts the run from the start deck and clears the timer.
func reset_run() -> void:
	_ramp = -1
	_player.ramp = -1
	_player.teleport_to(_spawn)
	_player.rotation.y = 0.0
	_run_running = false
	_run_finished = false
	_run_time = 0.0
	_show_progress()


## A fall ends the run: back to the start deck, with a fresh clock.
func _wipe_out() -> void:
	reset_run()
	_hud.show_message("Wipeout!")


func _show_progress() -> void:
	_hud.set_map_name("%s   %d / %d" % [MapList.name_of(map_index), _ramp + 1, (_course["ramps"] as Array).size()])


func get_player() -> SurfPlayer:
	return _player


func show_message(text: String) -> void:
	_hud.show_message(text)


func course_count() -> int:
	return MapList.count()


func course_name(index: int) -> String:
	return MapList.name_of(index)


func course_titles() -> Array:
	return MapList.names()


## This player's saved best times, keyed by course index (what the server and scoreboard use).
func local_bests() -> Dictionary:
	var out := {}
	for i in MapList.count():
		if _best.has(MapList.name_of(i)):
			out[i] = float(_best[MapList.name_of(i)])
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


func _record_best() -> void:
	var course_title: String = MapList.name_of(map_index)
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
	var course_title: String = MapList.name_of(course)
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
	if not _start_hosting(player_name, port):
		_lobby.set_status("Could not open a game on this computer. Close any other game or app that uses the network, then try again.")
		return
	_lobby.hide_lobby()
	_set_mouse_for_ui()
	_hud.show_message("Your invite code is at the top right")


## The host went to the lobby and back. A newly picked map opens for everyone.
func _on_host_resumed() -> void:
	if _lobby.selected_map != map_index:
		_net.request_course(_lobby.selected_map)
	_set_mouse_for_ui()


func _start_hosting(player_name: String, port: int) -> bool:
	var err := _net.host(port, player_name)
	if err != OK:
		print("Surfside: could not host (error %d)" % err)
		return false
	_lobby.set_hosting(true)
	_lobby.set_status("")
	_on_router_answer()
	return true


## The router answered, so the code can be new, and the host hears who can join with it.
func _on_router_answer() -> void:
	if not _net.is_hosting():
		return
	var who := _net.opener.explain_short()
	_hud.set_invite_code(_lobby.invite_code(), who)
	if who != "":
		_hud.show_message(who, 3.0)


## Esc menu: opens a solo run to friends without leaving it.
func _invite_from_match() -> void:
	if not _start_hosting(_net.my_name, SurfLobby.DEFAULT_PORT):
		_hud.show_message("Could not open the game to friends")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


## Godot can wait for ever on exit while it is still preparing graphics, in the first moments after the
## start. Everything worth keeping is already saved by then, so simply end the program. The same goes for a
## router that is still being waited for. finish() first closes the port that hosting opened.
func _quit() -> void:
	_net.leave()
	var router_done := _net.opener.finish()
	if not router_done or Time.get_ticks_msec() < EARLY_QUIT_MSEC:
		OS.kill(OS.get_process_id())
	else:
		get_tree().quit()


func _resume() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Esc menu: leaves the match, or closes it for everyone when hosting, and goes back to the lobby.
func _leave_to_lobby() -> void:
	_net.leave()
	_lobby.set_hosting(false)
	_lobby.set_status("")
	_hud.set_invite_code("")
	reset_run()
	_lobby.show_lobby()
	_set_mouse_for_ui()


func _on_join_pressed(player_name: String, targets: Array[Dictionary]) -> void:
	var err := _net.join_any(targets, player_name)
	_lobby.set_hosting(false)        # joining ends a game of our own
	_hud.set_invite_code("")
	if err != OK:
		print("Surfside: could not start a connection (error %d)" % err)
		_lobby.set_status("Could not start a connection. Check the invite code and try again.")


func _on_solo_pressed(player_name: String) -> void:
	_net.leave()
	_lobby.set_hosting(false)
	_hud.set_invite_code("")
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
	_lobby.set_hosting(false)
	_hud.set_invite_code("")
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
		_quality = (_quality + QUALITY.size() - 1) % QUALITY.size()
		_apply_quality()
		_save_settings()
		_hud.show_message("Graphics: %s" % QUALITY[_quality]["name"])

	if event.is_action_pressed("fullscreen"):
		var win := get_window()
		win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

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

## Creates the sky, the sun and the post effects once. Each course then tunes them in _apply_environment.
func _setup_environment() -> void:
	var view := get_viewport()
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)

	_sky_material = ShaderMaterial.new()
	_sky_material.shader = load("res://shaders/sky.gdshader") as Shader
	_sky_material.set_shader_parameter("noise", Island.noise_tex())
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.glow_enabled = true
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.glow_bloom = 0.0
	_env.glow_hdr_luminance_cap = 3.0        # a glint on a wet or glossy edge must not flare across the view
	# contact shadows under plants, props and ramp legs
	_env.ssao_radius = 1.6
	_env.ssao_intensity = 2.0
	_env.ssao_power = 1.5
	# light bouncing between the cliffs, the sand and the ramps (only on High)
	_env.sdfgi_use_occlusion = true
	_env.sdfgi_cascades = 4
	_env.sdfgi_min_cell_size = 0.4
	_env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	# a light sea haze, so far cliffs sit back
	_env.fog_enabled = true
	_env.fog_aerial_perspective = 0.2
	_env.fog_sky_affect = 0.0
	_env.fog_sun_scatter = 0.12
	_env.adjustment_enabled = true

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_normal_bias = 3.0
	_sun.shadow_bias = 0.12
	add_child(_sun)


## Without the bounced light the shade needs a little more sky light, so the levels look alike.
func _apply_quality() -> void:
	var q: Dictionary = QUALITY[_quality]
	var view := get_viewport()
	view.msaa_3d = q["msaa"]
	view.scaling_3d_scale = q["scale"]
	RenderingServer.directional_shadow_atlas_set_size(q["shadow"], true)
	_env.sdfgi_enabled = q["bounce"]
	_env.ssao_enabled = q["ao"]


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_quality = clampi(int(cfg.get_value("graphics", "quality", _quality)), 0, QUALITY.size() - 1)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", _quality)
	cfg.save(SETTINGS_PATH)


## Sets the light of a map. What only the sunset map changes may be left out.
func _apply_environment(e: Dictionary) -> void:
	_sky_material.shader = load(e.get("sky_shader", "res://shaders/sky.gdshader")) as Shader
	_sky_material.set_shader_parameter("zenith", e["sky_zenith"])
	_sky_material.set_shader_parameter("middle", e["sky_middle"])
	_sky_material.set_shader_parameter("horizon", e["sky_horizon"])
	_env.ambient_light_energy = e["ambient"]
	_env.ambient_light_color = e.get("ambient_color", Color.BLACK)
	_env.ambient_light_sky_contribution = e.get("ambient_sky", 1.0)
	_env.sdfgi_energy = e["sdfgi_energy"]
	_env.fog_light_color = e["fog_color"]
	_env.fog_density = e["fog_density"]
	_env.fog_aerial_perspective = e.get("fog_aerial", 0.2)
	_env.fog_sun_scatter = e.get("fog_sun_scatter", 0.12)
	_env.glow_intensity = e["glow"]
	_env.glow_hdr_threshold = e["glow_threshold"]
	_env.tonemap_exposure = e["exposure"]
	_env.tonemap_white = e["white"]
	_env.adjustment_contrast = e["contrast"]
	_env.adjustment_saturation = e["saturation"]
	_sun.rotation_degrees = e["sun_rot"]
	_sun.light_energy = e["sun_energy"]
	_sun.light_color = e["sun_color"]
	_sun.light_specular = e.get("sun_specular", 1.0)
	_sun.light_angular_distance = e["sun_angular"]
	_sun.directional_shadow_max_distance = e["shadow_distance"]


## Synthwave plays in the lobby, "Saltwater" on the course. M pauses it, [ and ] change the volume.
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


## Loads a WAV or MP3 as a stream that loops over the whole file.
func _load_loop_stream(path: String) -> AudioStream:
	var stream := load(path) as AudioStream
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		# loop_end counts sample frames. The import can store compressed bytes, so data.size() / 4 would
		# end the loop early. get_length() is the real length in seconds.
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	return stream


func _setup_surf_sound() -> void:
	_surf_sound = _sound(_load_loop_stream(SURF_SOUND_PATH), -60.0)
	_carve_sound = _sound(_load_loop_stream(CARVE_SOUND_PATH), -60.0)
	_surf_sound.play()
	_carve_sound.play()
	_splash = _sound(load(SPLASH_PATH) as AudioStream, -6.0)
	_boost_sound = _sound(load(BOOST_PATH) as AudioStream, -7.0)


func _sound(stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	return player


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


## Water under the board, in two layers: a soft wash that follows your speed, and spray that comes up when
## you turn hard. Landing on a ramp adds a splash.
func _update_surf_sound(delta: float) -> void:
	var surfing := _player.is_surfing()
	var k := clampf((_player.get_speed_units() - 250.0) / 650.0, 0.0, 1.0)
	var turn := absf(wrapf(_player.rotation.y - _sound_yaw, -PI, PI)) / maxf(delta, 0.001)
	_sound_yaw = _player.rotation.y
	_carving = lerpf(_carving, clampf(turn / 1.6, 0.0, 1.0), 1.0 - exp(-5.0 * delta))
	var spray := clampf(_carving * 0.75 + k * 0.35, 0.0, 1.0)
	_fade(_surf_sound, lerpf(-20.0, -6.0, k) if surfing else -60.0, delta)
	_fade(_carve_sound, lerpf(-34.0, -9.0, spray) if surfing else -60.0, delta)
	_surf_sound.pitch_scale = lerpf(0.88, 1.12, k)
	_carve_sound.pitch_scale = lerpf(0.92, 1.12, spray)
	if surfing:
		if _off_ramp_time > SPLASH_AFTER_SEC and _run_running:
			_splash.volume_db = lerpf(-13.0, -3.0, clampf(_off_ramp_time, 0.0, 1.0))
			_splash.pitch_scale = randf_range(0.92, 1.1)
			_splash.play()
		_off_ramp_time = 0.0
	else:
		_off_ramp_time += delta


## In quickly when the board touches the water, out softly when it leaves.
func _fade(player: AudioStreamPlayer, target_db: float, delta: float) -> void:
	player.volume_db = move_toward(player.volume_db, target_db, (260.0 if target_db > -60.0 else 90.0) * delta)


func _on_boost(body: Node3D) -> void:
	if body == _player:
		_player.boost(SurfCourse.BOOST)
		_boost_sound.play()
		_hud.kick_crosshair()


## A bounce mushroom throws you on to the next ramp.
func _on_bounce(body: Node3D, ramp: Dictionary) -> void:
	if body == _player and _run_running:
		_player.launch(SurfCourse.cap_launch(ramp, _player.global_position))
		_boost_sound.play()
		_hud.kick_crosshair()


func _on_crushed(body: Node3D) -> void:
	if body == _player and _run_running:
		_wipe_out.call_deferred()


func _setup_input() -> void:
	_bind("move_forward", [KEY_W, KEY_UP])
	_bind("move_back", [KEY_S, KEY_DOWN])
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("jump", [KEY_SPACE])
	_bind("reset", [KEY_R])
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
	_bind("fullscreen", [KEY_F11])


func _bind(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
