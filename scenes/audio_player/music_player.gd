extends Node

const MENU_TRACK := preload("res://assets/music/main_menu_breeze.wav")
const EXPEDITION_TRACK := preload("res://assets/music/battle_wind.wav")
# 48 kHz stereo. Keep the intro on first play, then return to the pickup at
# matching near-zero samples after the last chord, before the silent tail.
const MENU_PICKUP_FRAME := 5885
const MENU_CADENCE_FRAME := 8693864
var arrangement := preload("res://scenes/audio_player/expedition_arrangement.gd").new()

@onready var player: AudioStreamPlayer = $AudioStreamPlayer
const BASE_DB := -16.0
const CROSSFADE_SECONDS := 0.85
var _voices: Array[AudioStreamPlayer] = []
var _gains: Array[float] = [0.0, 0.0]
var _targets: Array[float] = [0.0, 0.0]
var _duck_db := 0.0
var _duck_target := 0.0
var _duck_until := 0
var _last_ms := 0


func _ready() -> void:
	# Only use the measured points for this arrangement. A replacement clip
	# should keep its own import settings until its cadence has been checked.
	var menu: AudioStreamWAV = MENU_TRACK
	if menu.mix_rate == 48000 and roundi(menu.get_length() * menu.mix_rate) == 8841332:
		menu.loop_begin = MENU_PICKUP_FRAME
		menu.loop_end = MENU_CADENCE_FRAME
	var second := AudioStreamPlayer.new()
	second.name = "CrossfadeVoice"
	second.bus = &"Music"
	add_child(second)
	_voices.assign([player, second])
	arrangement.attach(self)
	_last_ms = Time.get_ticks_msec()
	play_menu()

func _exit_tree() -> void:
	# The autoload outlives all gameplay scenes. Retire both tracks before
	# teardown, including the voice fading out during a scene change.
	arrangement.stop()
	for voice in _voices:
		voice.stop()
		voice.stream = null
	# Dummy uses a separate, wall-clock mixer even in accelerated runs.
	# Allow the last buffers to drain without delaying real audio devices.
	if AudioServer.get_driver_name() == "Dummy":
		OS.delay_msec(150)


func play_menu() -> void:
	arrangement.set_battle(false)
	_play_track(MENU_TRACK)


func play_expedition() -> void:
	_play_track(EXPEDITION_TRACK)


func _play_track(track: AudioStream) -> void:
	# Navigation within the same music context must not restart the song.
	if player.stream == track and player.playing:
		return
	var destination := 0
	# Reuse an outgoing copy when rapidly navigating back; never restart it.
	for i in _voices.size():
		if _voices[i].stream == track and _voices[i].playing: destination = i; break
		if _voices[i] != player: destination = i
	player = _voices[destination]
	if not player.playing or player.stream != track:
		player.stop()
		_gains[destination] = 0.0
		player.stream = track
		player.volume_db = -80.0
		player.play()
	for i in _voices.size(): _targets[i] = 1.0 if i == destination else 0.0

func duck(duration := 1.2, attenuation_db := 5.0) -> void:
	_duck_until = maxi(_duck_until, Time.get_ticks_msec() + roundi(duration * 1000))
	_duck_target = minf(_duck_target, -clampf(attenuation_db, 0.0, 9.0))

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var seconds := maxf(0.0, float(now - _last_ms) / 1000.0)
	_last_ms = now
	if now >= _duck_until: _duck_target = 0.0
	_duck_db = move_toward(_duck_db, _duck_target, seconds * (45.0 if _duck_target < _duck_db else 9.0))
	for i in _voices.size():
		_gains[i] = move_toward(_gains[i], _targets[i], seconds / CROSSFADE_SECONDS)
		_voices[i].volume_db = BASE_DB + linear_to_db(maxf(_gains[i], 0.0001)) + _duck_db
		if _targets[i] == 0.0 and _gains[i] == 0.0:
			if _voices[i].playing:
				_voices[i].stop()
				if _voices[i].stream == EXPEDITION_TRACK: arrangement.stop()
		elif _voices[i].stream == EXPEDITION_TRACK and _voices[i].playing:
			var at := _voices[i].get_playback_position() + AudioServer.get_time_since_last_mix()
			arrangement.follow(at * 1000.0, _voices[i].volume_db, _targets[i] > 0.0)
