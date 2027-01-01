extends SceneTree
## Headless check for the welcome voice and banner that play when this player joins a game.
## Run from the project folder:
##   xvfb-run -a /home/claude/godot-bin --headless --path . --script res://tests/welcome_test.gd
## Prints PASS / FAIL lines and exits with the number of failures.

const VOICE_PATH := "res://audio/welcome_voice.wav"
const BANNER_TEXT := "WELCOME TO SURFER'S PARADISE"

var _main
var _music: AudioStreamPlayer
var _surf: AudioStreamPlayer
var _music_stream: AudioStream
var _music_volume := 0.0
var _surf_stream: AudioStream
var _stage := 0
var _frames := 0
var _wait := 0.0
var _passed := 0
var _total := 0


func _initialize() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	root.add_child(_main)


func _process(delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false   # let the main scene's _ready build the audio players
	if _wait > 0.0:
		_wait -= delta
		return false
	match _stage:
		0:
			var stream := load(VOICE_PATH) as AudioStreamWAV
			_check(stream != null, "voice stream loads", "path=%s" % VOICE_PATH)
			if stream:
				var secs := stream.get_length()
				_check(secs > 1.0 and secs <= 4.0 and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED,
					"voice is 1-4 s and plays once", "length=%.2f s" % secs)
			_check(_main._welcome_voice != null and _main._welcome_voice.stream != null,
				"main scene has the voice player with its stream", "")
			_music = _main._music
			_surf = _main._surf_sound
			_check(_music != null and _music.playing, "music plays before the join", "")
			_check(_surf != null and _surf.playing, "surf sound plays before the join", "")
			_music_stream = _music.stream
			_music_volume = _music.volume_db
			_surf_stream = _surf.stream
			_stage = 1
		1:
			# Press M through the real input handler. This pauses the music player.
			_press_key(KEY_M)
			_check(_music.stream_paused, "M pauses the music", "")
			_stage = 2
		2:
			var music_playing_before := _music.playing
			var music_paused_before := _music.stream_paused
			_main._on_joined()   # the same handler that runs when the join signal fires
			var voice: AudioStreamPlayer = _main._welcome_voice
			var banner: Label = _main._welcome_banner
			_check(banner.text == BANNER_TEXT, "banner text is set on join", "text=%s" % banner.text)
			_check(banner.visible, "banner is visible after join", "")
			_check(voice.playing and not voice.stream_paused,
				"voice plays on join while the music is paused", "voice playing=%s" % voice.playing)
			_check(_music.stream == _music_stream and _music.volume_db == _music_volume,
				"join leaves the music stream and volume alone", "")
			_check(_music.playing == music_playing_before and _music.stream_paused == music_paused_before,
				"join leaves the music's playing and paused state alone",
				"before playing=%s paused=%s, after playing=%s paused=%s"
				% [music_playing_before, music_paused_before, _music.playing, _music.stream_paused])
			_check(_surf.playing and _surf.stream == _surf_stream,
				"join leaves the surf sound playing on the same stream", "")
			_press_key(KEY_M)
			_check(not _music.stream_paused, "M resumes the music", "")
			_stage = 3
			_wait = 1.0
		3:
			_check(_main._welcome_banner.visible, "banner still shown 1 s after join", "")
			_wait = 3.0
			_stage = 4
		4:
			_check(not _main._welcome_banner.visible, "banner hides after its hold and fade", "")
			print("SUMMARY: %d/%d passed" % [_passed, _total])
			quit(_total - _passed)
			return true
	return false


func _press_key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = true
	_main._unhandled_input(ev)


func _check(ok: bool, label: String, detail: String) -> void:
	_total += 1
	if ok:
		_passed += 1
	var suffix := "" if detail == "" else " (%s)" % detail
	print("%s welcome: %s%s" % ["PASS" if ok else "FAIL", label, suffix])
