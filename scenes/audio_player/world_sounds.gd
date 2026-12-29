extends Node
## Quiet scene ambience and occasional animal personality; no gameplay RNG.
signal personality_played(unit_id: String, sound: String)
const BANK := preload("res://scenes/audio_player/soundscape_bank.gd")
const ANIMAL_VOICES := preload("res://scenes/audio_player/animal_attack_voice_bank.gd")
const BIOMES := ["forest", "desert", "graveyard"]
const DETAILS := {
	"forest": preload("res://assets/sfx/expedition_v2/forest_warbler.wav"),
	"desert": preload("res://assets/sfx/expedition_v2/desert_sand.wav"),
	"graveyard": preload("res://assets/sfx/expedition_v2/graveyard_leaves.wav"),
	"camp": preload("res://assets/sfx/expedition_v2/camp_embers.wav"),
	"tavern": preload("res://assets/sfx/expedition_v2/tavern_cups.wav"),
}
var context := ""
var _owner: WeakRef
var _owner_id := 0
var _chapter := 0
var _battle := false
var _ambient: Array[AudioStreamPlayer] = []
var _gains: Array[float] = [0.0, 0.0]
var _targets: Array[float] = [0.0, 0.0]
var _calls: AudioStreamPlayer
var _detail: AudioStreamPlayer
var _next_detail := 0
var _rng := RandomNumberGenerator.new()
var _next_call := 0
var _species_until: Dictionary = {}
var _last_variant: Dictionary = {}
var _last_ms := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_last_ms = Time.get_ticks_msec()
	for i in 2:
		var voice := AudioStreamPlayer.new()
		voice.name = "Environment%d" % i
		voice.bus = &"Ambience"
		voice.volume_db = -80.0
		add_child(voice)
		_ambient.append(voice)
	_detail = AudioStreamPlayer.new()
	_detail.name = "PassingDetail"
	_detail.bus = &"Ambience"
	add_child(_detail)
	_calls = AudioStreamPlayer.new()
	_calls.name = "AnimalPersonality"
	_calls.bus = &"Interface"
	_calls.volume_db = -10.0
	add_child(_calls)

func begin_run(owner_node: Node, chapter: int) -> void:
	_owner = weakref(owner_node)
	_owner_id = owner_node.get_instance_id()
	var cleanup := end_run.bind(_owner_id)
	if not owner_node.tree_exiting.is_connected(cleanup): owner_node.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)
	show_map(chapter)

func end_run(owner_id: int) -> void:
	if owner_id != _owner_id: return
	_owner = null
	_owner_id = 0
	set_battle(false)
	set_context("")
	_calls.stop()
	_species_until.clear()
	_next_call = 0

func show_map(chapter: int) -> void:
	_chapter = clampi(chapter, 0, BIOMES.size() - 1)
	MusicPlayer.arrangement.chapter = _chapter
	set_battle(false)
	set_context(BIOMES[_chapter])

func show_room(room_type: int, chapter: int) -> void:
	_chapter = clampi(chapter, 0, BIOMES.size() - 1)
	MusicPlayer.arrangement.chapter = _chapter
	set_battle(false)
	# Room.Type: TREASURE and CAMPFIRE both use the production camp screen.
	set_context("camp" if room_type in [2, 3] else "tavern" if room_type == 4 else BIOMES[_chapter])

func set_battle(active: bool, boss := false) -> void:
	MusicPlayer.arrangement.set_battle(active, boss)
	if _battle == active: return
	_battle = active
	if active:
		_calls.stop()
		_detail.stop()
	else:
		_next_detail = Time.get_ticks_msec() + _rng.randi_range(4000, 8500)

func set_context(next: String) -> void:
	if next == context: return
	context = next
	_detail.stop()
	_next_detail = Time.get_ticks_msec() + _rng.randi_range(2900, 6900)
	_targets.assign([0.0, 0.0])
	if next.is_empty(): return
	var key := "ambient_" + next
	if not BANK.SOUNDS.has(key): context = ""; return
	var index := 0 if _gains[0] <= _gains[1] else 1
	for i in 2:
		if str(_ambient[i].get_meta("context", "")) == next and _ambient[i].playing:
			index = i
			break
	var voice := _ambient[index]
	if not voice.playing or str(voice.get_meta("context", "")) != next:
		voice.stop()
		var stream: AudioStreamWAV = BANK.SOUNDS[key][0].duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		voice.stream = stream
		voice.set_meta("context", next)
		_gains[index] = 0.0
		voice.volume_db = -80.0
		# Different entry points keep even short return visits from repeating.
		voice.play(_rng.randf() * stream.get_length())
	_targets[index] = 1.0

func personality(stats: Resource) -> void:
	if stats == null or stats.team != 0 or get_tree().paused or _battle: return
	var now := Time.get_ticks_msec()
	var id: String = stats.get_unit_id()
	if now < _next_call or now < int(_species_until.get(id, 0)): return
	var profile: Dictionary = ANIMAL_VOICES.PROFILES.get(id, {})
	if profile.is_empty() or not bool(profile.get("enabled", true)): return
	var sound := str(profile.get("sound", ""))
	var choices: Array = ANIMAL_VOICES.SOUNDS.get(sound, [])
	if choices.is_empty(): return
	var previous := int(_last_variant.get(sound, -1))
	var variant := 0
	if choices.size() > 1:
		variant = _rng.randi_range(0, choices.size() - 1 if previous < 0 else choices.size() - 2)
		if previous >= 0 and variant >= previous: variant += 1
	_last_variant[sound] = variant
	_next_call = now + 4000
	_species_until[id] = now + 12000
	_calls.stream = choices[variant]
	_calls.pitch_scale = 1.0
	_calls.volume_db = clampf(-10.0 + float(profile.get("gain_db", 0.0)), -24.0, -5.0)
	_calls.play()
	personality_played.emit(id, sound)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var seconds := maxf(0.0, float(now - _last_ms) / 1000.0)
	_last_ms = now
	_calls.stream_paused = get_tree().paused
	if not _battle and not get_tree().paused and now >= _next_detail and DETAILS.has(context):
		# A single loose detail over the continuous bed. Never queue during combat.
		_detail.stream = DETAILS[context]
		_detail.pitch_scale = _rng.randf_range(0.96, 1.04)
		_detail.volume_db = _rng.randf_range(-9.0, -6.0)
		_detail.play()
		_next_detail = now + _rng.randi_range(8600, 19200)
	for i in 2:
		_gains[i] = move_toward(_gains[i], _targets[i], seconds / 1.2)
		_ambient[i].volume_db = -9.0 + linear_to_db(maxf(_gains[i], .0001)) - (5.0 if _battle else 0.0)
		if _targets[i] == 0.0 and _gains[i] == 0.0: _ambient[i].stop()
