extends SceneTree
## Silent component regression. Run with --headless --audio-driver Dummy.
const BANK := preload("res://scenes/audio_player/combat_sound_bank.gd")

class Fight extends Node:
	var _resolved := false
	var game_state = load("res://data/game_state/game_state.gd").new()

var failures := 0
var sounds: Node

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok: failures += 1

func _actor(path: String) -> Node:
	var actor = load("res://scenes/battle_unit/battle_unit.tscn").instantiate()
	actor.stats = load(path)
	root.add_child(actor)
	actor.stats.reset_health()
	return actor

func _playing(kind: StringName) -> Array:
	return sounds._voices.filter(func(v): return v.playing and v.get_meta("kind", &"") == kind)

func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		push_error("Run the sound check with --audio-driver Dummy")
		quit(2)
		return
	sounds = root.get_node("CombatSounds")
	var profiles = load("res://data/attack_profiles.gd")
	var fight := Fight.new()
	fight.game_state.current_phase = fight.game_state.Phase.BATTLE
	root.add_child(fight)
	var cat := _actor("res://data/units/orange_cat.tres")
	var enemy := _actor("res://data/enemies/goblin_raider.tres")
	var last_pitch := 10.0
	var last_db := -10.0
	for weight in [profiles.Weight.LIGHT, profiles.Weight.MEDIUM, profiles.Weight.HEAVY]:
		sounds.begin_battle(fight)
		sounds.attack(cat)
		var strike: Dictionary = cat.combat_source()
		strike.normal_attack = true
		strike.strike_weight = weight
		enemy._on_hurt(1, strike)
		var attack := _playing(&"attack")
		var hit := _playing(&"hit")
		_check(attack.size() == 1 and hit.size() == 1, "independent release and impact %d" % weight)
		if attack.is_empty() or hit.is_empty(): continue
		var voice: AudioStreamPlayer = hit[0]
		_check(voice.pitch_scale < last_pitch and voice.volume_db > last_db and voice.volume_db < 0.0
			and voice.volume_db > attack[0].volume_db, "bounded punch and deeper pitch %d" % weight)
		_check(voice.stream in BANK.SOUNDS.goblin_hit, "contact retains victim material")
		last_db = voice.volume_db
		last_pitch = voice.pitch_scale

	sounds.begin_battle(fight)
	var secondary: Dictionary = cat.combat_source()
	secondary.dot = true
	enemy._on_hurt(1, secondary)
	sounds.hurt(enemy, 1, 0)
	var quiet := _playing(&"hit")
	_check(quiet.size() == 1 and quiet[0].volume_db == -7.0, "unweighted and periodic hits stay quiet")
	sounds.hurt(enemy, 1, 0, false, profiles.Weight.LIGHT)
	_check(_playing(&"hit").size() == 2, "periodic effects cannot gate a direct strike")

	sounds.begin_battle(fight)
	for i in sounds.ORDINARY_VOICES:
		sounds._next_actor.clear()
		sounds._next_group.clear()
		sounds.attack(cat)
	var released := _playing(&"attack")
	_check(released.size() == sounds.ORDINARY_VOICES - sounds.HIT_RESERVE, "reserve contact slots")
	sounds.hurt(enemy, 1, 0, false, profiles.Weight.LIGHT)
	sounds.hurt(enemy, 1, 0, false, profiles.Weight.LIGHT)
	sounds.hurt(enemy, 2, 0, false, profiles.Weight.HEAVY)
	_check(_playing(&"hit").size() == 2, "coalesce repeats but retain simultaneous heavy hit")
	_check(_playing(&"hit").all(func(v): return v.volume_db < last_db), "trim overlapping impact peaks")
	sounds.warning(enemy)
	sounds.skill(cat, "guard")
	_check(_playing(&"warning").size() == 1 and _playing(&"skill").size() == 1, "protect warning and skill")
	if not released.is_empty():
		var now := Time.get_ticks_msec()
		released[0].set_meta("started", now - 130)
		_check(sounds._free_voice(0, true, now) == released[0], "recycle old attack in saturated mix")
	sounds.finish_for(fight.get_instance_id())
	_check(_playing(&"hit").size() == 2 and _playing(&"attack").is_empty(), "settlement preserves final contact")
	sounds.stop()
	_check(sounds._voices.all(func(v): return not v.playing), "no residual sounds on exit")
	cat.free()
	enemy.free()
	fight.free()
	# Allow the dummy mixer to retire stopped WAV playbacks.
	root.get_node("MusicPlayer").player.stop()
	await process_frame
	await create_timer(.85).timeout
	quit(failures)
