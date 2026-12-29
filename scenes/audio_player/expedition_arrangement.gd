extends RefCounted
## A small sampler following the score's actual playback clock. The music bus,
## fades and ducking are shared with the song, independent of battle speed.
const SCORE := preload("res://assets/music/expedition_score.json")
const INSTRUMENTS := [
	preload("res://assets/sfx/expedition_v2/willow_flute.wav"),
	preload("res://assets/sfx/expedition_v2/dune_lute.wav"),
	preload("res://assets/sfx/expedition_v2/chapel_bell.wav"),
]
const DRUM := preload("res://assets/sfx/expedition_v2/frame_drum.wav")
const ROOT_NOTE := [67, 62, 55]
const GAIN_DB := [-8.0, -6.0, -5.5]
# Two-bar phrases. Each eighth plays the main pitch (1), an answering
# chord tone (2), or a rest. The voices of the previous bar decay naturally.
const PHRASES := [
	[1,0,0,0,2,0,0,0, 0,0,1,0,0,0,0,0],
	[1,0,2,0,1,2,0,0, 1,0,0,2,0,0,1,0],
	[1,0,0,0,0,0,0,0, 0,0,0,0,1,0,0,0],
]
# 0 = rest, 1 = open drum, 2 = soft rim, 3 = light pickup. Keep the
# answering pitches inside the half-bar harmony of the underlying recording.
const PULSE := [1,0,0,0,2,0,0,0, 1,0,0,0,0,0,0,3]
const BOSS_PULSE := [1,0,0,0,2,0,0,0, 1,0,0,0,2,0,0,3]
const TURN_PULSE := [1,0,0,3,2,0,3,0, 1,0,2,0,1,0,0,0]
const TURN_PHRASE := [1,0,2,0,0,0,1,0, 2,0,0,0,1,0,0,0]
const DRUM_GAIN := [0.0, -7.5, -10.0, -13.0]
const DRUM_PITCH := [1.0, 1.0, 1.22, 1.34]
var chapter := 0
var boss := false
var _battle := false
var _drums := false
var _turn_requested := false
var _turn_bar := -1
var _guard_until := 0
var _voices: Array[AudioStreamPlayer] = []
var _levels := PackedFloat32Array()
var _bar := 0
var _next_eighth := 0
var _last_ms := 0.0

func set_battle(active: bool, is_boss := false) -> void:
	if _battle == active and boss == (active and is_boss): return
	_battle = active
	boss = active and is_boss
	_drums = false
	_turn_requested = false
	_turn_bar = -1
	_guard_until = 0

func request_turn() -> void:
	if boss: _turn_requested = true

func guard_warning(until_ms: int) -> void:
	_guard_until = until_ms

func attach(parent: Node) -> void:
	for i in 5:
		var voice := AudioStreamPlayer.new()
		voice.name = "ScoreNote%d" % i
		voice.bus = &"Music"
		parent.add_child(voice)
		_voices.append(voice)
		_levels.append(0.0)

func stop() -> void:
	for voice in _voices: voice.stop()
	_bar = 0
	_next_eighth = 0
	_last_ms = 0.0

func follow(position_ms: float, mix_db: float, entering: bool) -> void:
	for i in _voices.size():
		if _voices[i].playing: _voices[i].volume_db = mix_db + _levels[i]
	if position_ms < _last_ms - 200.0:
		_bar = 0
		_next_eighth = 0
		# A completed turn may not repeat when the track loops during overtime.
		if _turn_bar >= 0: _turn_bar = -2
	_last_ms = position_ms
	# Each row holds start time, dynamics and two pitch classes per half bar.
	# The last row closes the final bar before the unaccompanied coda.
	var bars: Array = SCORE.data
	while _bar + 1 < bars.size() and position_ms >= bars[_bar + 1][0]:
		_bar += 1
		_next_eighth = 0
	if _bar + 1 >= bars.size(): return
	var row: Array = bars[_bar]
	var period := float(bars[_bar + 1][0] - row[0]) / 8.0
	var phase: float = position_ms - row[0]
	var eighth := floori(phase / period)
	if eighth < _next_eighth or eighth >= 8: return
	_next_eighth = eighth + 1
	# A long loading frame should skip old notes, never replay a backlog.
	if not entering or phase - eighth * period > 85.0: return
	var protected_cue := Time.get_ticks_msec() < _guard_until
	if eighth == 0 and _battle and not protected_cue:
		# Ordinary fights enter at a phrase boundary. Bosses can enter on
		# either downbeat. Reserve two complete bars before the coda.
		if boss or _bar % 2 == 0: _drums = true
		if _turn_requested and _turn_bar == -1 and _bar + 2 < bars.size():
			_turn_bar = _bar
	var turning := _turn_bar >= 0 and _bar >= _turn_bar and _bar < _turn_bar + 2
	var step := ((_bar - _turn_bar) if turning else _bar % 2) * 8 + eighth
	var note: int = TURN_PHRASE[step] if turning else PHRASES[chapter][step]
	var dynamics: float = row[1]
	if note > 0 and not protected_cue:
		var pitch: int = row[(2 if eighth < 4 else 4) + note - 1]
		var offset := posmod(pitch - int(ROOT_NOTE[chapter]) + 6, 12) - 6
		var level: float = GAIN_DB[chapter] + dynamics - (2.4 if note == 2 else 0.0)
		_play(INSTRUMENTS[chapter], pow(2.0, offset / 12.0), level, mix_db)
	if not _drums or protected_cue: return
	var pattern: Array = TURN_PULSE if turning else BOSS_PULSE if boss else PULSE
	var strike: int = pattern[step]
	if strike > 0:
		var level: float = DRUM_GAIN[strike] + dynamics - (0.0 if boss else 4.0)
		_play(DRUM, DRUM_PITCH[strike], level, mix_db)

func _play(sample: AudioStream, pitch: float, level: float, mix_db: float) -> void:
	for i in _voices.size():
		var voice := _voices[i]
		if voice.playing: continue
		_levels[i] = level
		voice.stream = sample
		voice.volume_db = mix_db + level
		voice.pitch_scale = pitch
		voice.play()
		return
