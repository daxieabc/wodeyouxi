extends Node
## Battle-owned voices, independent of interface audio and gameplay randomness.
signal cue_played(kind: StringName, palette: String, actor_id: int, stream_path: String)
signal animal_call_played(unit_id: String, actor_id: int, stream_path: String)

const BANK := preload("res://scenes/audio_player/combat_sound_bank.gd")
const EXTRA := preload("res://scenes/audio_player/soundscape_bank.gd")
const ANIMAL_VOICES := preload("res://scenes/audio_player/animal_attack_voice_bank.gd")
const ANIMAL_RULES := preload("res://data/roster/animal_passive_rules.gd")
const IMPACT_WEIGHT := preload("res://data/attack_profiles.gd").Weight
const ORDINARY_VOICES := 6
const VOICE_COUNT := ORDINARY_VOICES + 2
const HIT_RESERVE := 2
const HIT_GAIN_DB := [-4.5, -3.5, -2.5]
const HIT_PITCH := [1.06, 1.0, 0.84]
const ANIMAL_VOICE_COUNT := 3
const PASSIVE_FIRST_MIN_MS := 4000
const PASSIVE_FIRST_MAX_MS := 8000
const PASSIVE_MIN_MS := 8000
const PASSIVE_MAX_MS := 14000
const PASSIVE_GROUP_INTERVAL_MS := 1500
const ANIMAL_VOICE_GAIN_DB := -8.0
# A short, wall-clock gap in the lower priority layers for the boss tell.
const WARNING_HOLD_MS := 250
const WARNING_RELEASE_MS := 120
const WARNING_TRIM_DB := 2.5
const LEADER_CUES := {"warrior": "guard", "ranger": "wind", "wizard": "arcane", "priest": "heal"}
const SIGNATURES := {
	"warrior": preload("res://assets/sfx/expedition_v2/leader_warrior.wav"),
	"ranger": preload("res://assets/sfx/expedition_v2/leader_ranger.wav"),
	"wizard": preload("res://assets/sfx/expedition_v2/leader_wizard.wav"),
	"priest": preload("res://assets/sfx/expedition_v2/leader_priest.wav"),
}
const BOSS_ACCENT := preload("res://assets/sfx/expedition_v2/boss_accent.wav")
var _signature := AudioStreamPlayer.new()
var _boss_accent := AudioStreamPlayer.new()
var _owner: WeakRef
var _owner_id := 0
var _accepting := false
var _voices: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()
var _last_variant: Dictionary = {}
var _next_actor: Dictionary = {}
var _next_group: Dictionary = {}
var _animal_voices: Array[AudioStreamPlayer] = []
var _animal_rng := RandomNumberGenerator.new()
var _animal_last_variant: Dictionary = {}
var _next_passive_call: Dictionary = {}
var _last_animal_cast: Dictionary = {}
var _active_animal_skills: Dictionary = {}
var _next_passive_group := 0
var _warning_until := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	_animal_rng.randomize()
	_signature.name = "LeaderSignature"
	_boss_accent.name = "BossAccent"
	_boss_accent.stream = BOSS_ACCENT
	for accent in [_signature, _boss_accent]:
		accent.bus = &"Combat"
		accent.volume_db = -6.0
		add_child(accent)
	for _index in VOICE_COUNT:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Combat"
		voice.max_polyphony = 1
		voice.volume_db = -5.0
		add_child(voice)
		_voices.append(voice)
	for index in ANIMAL_VOICE_COUNT:
		var voice := AudioStreamPlayer.new()
		voice.name = "AnimalCall%d" % index
		voice.bus = &"Combat"
		voice.max_polyphony = 1
		voice.volume_db = ANIMAL_VOICE_GAIN_DB
		voice.set_meta("animal_attack_voice", true)
		add_child(voice)
		_animal_voices.append(voice)

func _notification(what: int) -> void:
	# Do not resume a stale bark or growl when leaving the pause menu.
	if what == NOTIFICATION_PAUSED:
		_stop_animal_voices()
		_next_passive_call.clear()
		_next_passive_group = 0

func _process(_delta: float) -> void:
	if not _battle_active():
		_stop_animal_voices()
		_next_passive_call.clear()
		return
	for voice in _animal_voices:
		if not voice.playing: continue
		var source: WeakRef = voice.get_meta("source", null)
		if source == null or not _live(source.get_ref()): voice.stop()
	var now := Time.get_ticks_msec()
	if _warning_until > 0: _mix_warning(now)
	_tick_passive_calls(now)

func _warning_trim(now: int) -> float:
	if _warning_until == 0: return 0.0
	return WARNING_TRIM_DB * clampf(1.0 - float(now - _warning_until) / WARNING_RELEASE_MS, 0.0, 1.0)

func _mix_warning(now: int) -> void:
	var trim := _warning_trim(now)
	for voice in _voices:
		if voice.playing and voice.get_meta("kind", &"") in [&"attack", &"hit"]:
			voice.volume_db = float(voice.get_meta("untrimmed_db")) - trim
	for voice in _animal_voices:
		if voice.playing:
			voice.volume_db = float(voice.get_meta("untrimmed_db")) - trim
	if trim == 0.0: _warning_until = 0

func begin_battle(handler: Node) -> void:
	stop()
	var arena := handler.get_parent()
	WorldSounds.set_battle(true, arena != null and arena.get_meta("encounter_kind", "") == "boss")
	_owner = weakref(handler)
	_owner_id = handler.get_instance_id()
	_accepting = true
	var cleanup := stop_for.bind(_owner_id)
	if not handler.tree_exiting.is_connected(cleanup):
		handler.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)

func stop_for(handler_id: int) -> void:
	if handler_id == _owner_id: stop()

func stop() -> void:
	WorldSounds.set_battle(false)
	_warning_until = 0
	_signature.stop()
	_boss_accent.stop()
	_accepting = false
	for voice in _voices: voice.stop()
	_stop_animal_voices()
	_owner = null
	_owner_id = 0
	_next_actor.clear()
	_next_group.clear()
	_last_variant.clear()
	_next_passive_call.clear()
	_last_animal_cast.clear()
	_next_passive_group = 0
	_animal_last_variant.clear()

func finish_for(handler_id: int) -> void:
	if handler_id != _owner_id: return
	_accepting = false
	WorldSounds.set_battle(false)
	_warning_until = 0
	_signature.stop()
	_boss_accent.stop()
	_stop_animal_voices()
	_next_passive_call.clear()
	_last_animal_cast.clear()
	_next_passive_group = 0
	# The last strike can resolve the fight before its first audio sample.
	# Keep this frame's impacts and death cues until scene exit or a new fight.
	for voice in _voices:
		var kind: StringName = voice.get_meta("kind", &"")
		if kind in [&"ally_death", &"enemy_death"]: continue
		if kind == &"hit" and voice.get_meta("hit_frame", -1) == Engine.get_process_frames(): continue
		voice.stop()

func profile_for(stats: Resource) -> Dictionary:
	return BANK.PROFILES.get(stats.get_unit_id(), {"family": "flesh" if stats.team == 1 else "small_mammal", "pitch": 1.0})

func attack(actor: Node) -> void:
	if not _live(actor) or not actor.can_auto_attack(): return
	var profile := profile_for(actor.stats)
	_emit(&"attack", str(profile.family) + "_attack", actor, 0)

func hurt(actor: Node, effective: int, absorbed: int, shield_broken := false, weight: int = -1) -> void:
	if not _live(actor): return
	# Damage arrives immediately before the health write. Bosses use different
	# attack states, so the score uses the first nonlethal half-health crossing.
	if actor.stats.is_boss and effective > 0 and effective < actor.stats.health and _battle_active():
		var hp: int = actor.stats.health
		var maximum: int = actor.stats.get_max_health()
		if 2 * hp > maximum and 2 * (hp - effective) <= maximum:
			MusicPlayer.arrangement.request_turn()
	if shield_broken and effective < actor.stats.health:
		_emit(&"shield_break", "shield_break", actor, 0)
		return
	if effective <= 0 and absorbed <= 0: return
	var palette := "hit_shield" if effective <= 0 else str(profile_for(actor.stats).family) + "_hit"
	_emit(&"hit", palette, actor, 0, clampi(weight, -1, IMPACT_WEIGHT.HEAVY))

func terrain(kind: StringName, actor: Node) -> void:
	_emit(kind, str(kind), actor, 0)

func skill(actor: Node, effect: String) -> void:
	if not _live(actor): return
	_emit(&"skill", "skill_" + effect, actor, 1)

# Damage/heal feedback above is also used by passive and repeated effects.
# Only a committed active cast enters here, once for its whole effect sequence.
func animal_skill(actor: Node, cast_id: int) -> void:
	if not _battle_active() or not _live(actor) or actor.stats.team != 0 or cast_id <= 0: return
	if not _has_active_animal_skill(actor): return
	var actor_id := actor.get_instance_id()
	if cast_id <= int(_last_animal_cast.get(actor_id, 0)): return
	_last_animal_cast[actor_id] = cast_id
	if _emit_animal_call(actor, true):
		_next_passive_group = Time.get_ticks_msec() + PASSIVE_GROUP_INTERVAL_MS

func _has_active_animal_skill(actor: Node) -> bool:
	var id: String = actor.stats.get_unit_id()
	if not _active_animal_skills.has(id):
		_active_animal_skills[id] = not ANIMAL_RULES.get_entry(id).get("active_skill", {}).is_empty()
	return bool(_active_animal_skills[id])

func _tick_passive_calls(now: int) -> void:
	if not _battle_active(): return
	var present := {}
	for actor: Node in get_tree().get_nodes_in_group("player_units"):
		if not _live(actor) or actor.stats.team != 0 or _has_active_animal_skill(actor): continue
		var profile: Dictionary = ANIMAL_VOICES.PROFILES.get(actor.stats.get_unit_id(), {})
		if profile.is_empty() or not bool(profile.get("enabled", true)): continue
		var sound := str(profile.get("sound", ""))
		if not ANIMAL_VOICES.SOUNDS.has(sound) or ANIMAL_VOICES.SOUNDS[sound].is_empty(): continue
		var actor_id := actor.get_instance_id()
		present[actor_id] = true
		if not _next_passive_call.has(actor_id):
			_next_passive_call[actor_id] = now + _animal_rng.randi_range(PASSIVE_FIRST_MIN_MS, PASSIVE_FIRST_MAX_MS)
			continue
		if now < int(_next_passive_call[actor_id]) or now < _next_passive_group: continue
		# Real time keeps accelerated battles quiet too. No queued call survives
		# a busy channel, pause, death or settlement.
		_next_passive_call[actor_id] = now + _animal_rng.randi_range(PASSIVE_MIN_MS, PASSIVE_MAX_MS)
		if _emit_animal_call(actor): _next_passive_group = now + PASSIVE_GROUP_INTERVAL_MS
	for actor_id: int in _next_passive_call.keys():
		if not present.has(actor_id): _next_passive_call.erase(actor_id)

func leader(hero_id: String) -> void:
	if _battle_active() and SIGNATURES.has(hero_id):
		_signature.stream = SIGNATURES[hero_id]
		_signature.play()
	_emit(&"leader", "skill_" + str(LEADER_CUES.get(hero_id, "arcane")), null, 4)

func death(actor: Node) -> void:
	# Health is already zero inside health_reached_zero; _live cannot be used.
	if is_instance_valid(actor): _stop_animal_for(actor.get_instance_id())
	if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.combat_finished or actor.is_dying or actor.stats == null: return
	var ally: bool = actor.stats.team == 0
	var palette := "death_%s_%s" % ["ally" if ally else "enemy", profile_for(actor.stats).family]
	_emit(&"ally_death" if ally else &"enemy_death", palette, actor, 2 if ally else 1)

func warning(actor: Node, effect := "ground", corpse := false) -> void:
	if not is_instance_valid(actor) or actor.stats == null or actor.stats.team != 1: return
	if not corpse and (not _live(actor) or actor.effects.strongest("silenced") > 0.0): return
	if corpse and (not actor.is_inside_tree() or actor.combat_finished): return
	var palette := "warning_boss" if actor.stats.is_boss else "warning_" + effect
	_emit(&"warning", palette, actor, 5 if actor.stats.is_boss else 3)

func death_burst() -> void:
	# A warned corpse can have left the tree before its final explosion.
	_emit(&"skill", "skill_eruption", null, 1)

func _live(actor: Node) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and not actor.is_dying and not actor.combat_finished and actor.stats != null and actor.stats.health > 0

func _battle_active() -> bool:
	if not _accepting or get_tree().paused or _owner == null: return false
	var handler = _owner.get_ref()
	return is_instance_valid(handler) and handler.is_inside_tree() and not handler.is_queued_for_deletion() and not handler._resolved and handler.game_state.is_battling()

func _emit_animal_call(actor: Node, active_cast := false) -> bool:
	if not _battle_active() or not _live(actor) or actor.stats.team != 0: return false
	var unit_id: String = actor.stats.get_unit_id()
	var profile: Dictionary = ANIMAL_VOICES.PROFILES.get(unit_id, {})
	var sound := str(profile.get("sound", ""))
	if profile.is_empty() or not bool(profile.get("enabled", true)) or not ANIMAL_VOICES.SOUNDS.has(sound): return false
	var now := Time.get_ticks_msec()
	var actor_id := actor.get_instance_id()
	var voice: AudioStreamPlayer
	# Animal calls cannot steal weapon/spell/warning channels. Active casts can
	# replace an older call (prefer a passive one), never queue a late voice.
	for candidate in _animal_voices:
		if not candidate.playing:
			voice = candidate
			break
	if voice == null and active_cast:
		for candidate in _animal_voices:
			if voice == null or (not candidate.get_meta("active_cast", false) and voice.get_meta("active_cast", false)):
				voice = candidate
			elif candidate.get_meta("active_cast", false) == voice.get_meta("active_cast", false) and int(candidate.get_meta("started", 0)) < int(voice.get_meta("started", 0)):
				voice = candidate
	if voice == null: return false
	var choices: Array = ANIMAL_VOICES.SOUNDS[sound]
	if choices.is_empty(): return false
	var variant := 0
	if choices.size() > 1:
		var previous := int(_animal_last_variant.get(sound, -1))
		variant = _animal_rng.randi_range(0, choices.size() - 1 if previous < 0 else choices.size() - 2)
		if previous >= 0 and variant >= previous: variant += 1
	_animal_last_variant[sound] = variant
	var cleanup := _stop_animal_for.bind(actor_id)
	if not actor.tree_exiting.is_connected(cleanup): actor.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)
	voice.stop()
	voice.stream = choices[variant]
	# Keep the recorded animal's natural pitch, including during accelerated play.
	voice.pitch_scale = 1.0
	voice.volume_db = clampf(ANIMAL_VOICE_GAIN_DB + float(profile.get("gain_db", 0.0)), -24.0, -5.0)
	voice.set_meta("untrimmed_db", voice.volume_db)
	voice.volume_db -= _warning_trim(now)
	voice.set_meta("source", weakref(actor))
	voice.set_meta("actor_id", actor_id)
	voice.set_meta("active_cast", active_cast)
	voice.set_meta("started", now)
	voice.play()
	animal_call_played.emit(unit_id, actor_id, voice.stream.resource_path)
	return true

func _stop_animal_for(actor_id: int) -> void:
	for voice in _animal_voices:
		if int(voice.get_meta("actor_id", 0)) == actor_id: voice.stop()
	_next_passive_call.erase(actor_id)
	_last_animal_cast.erase(actor_id)

func _stop_animal_voices() -> void:
	for voice in _animal_voices: voice.stop()

func _emit(kind: StringName, palette: String, actor: Node, priority: int, weight: int = -1) -> void:
	if not _battle_active() or (not BANK.SOUNDS.has(palette) and not EXTRA.SOUNDS.has(palette)): return
	var now := Time.get_ticks_msec()
	var actor_id := actor.get_instance_id() if is_instance_valid(actor) else 0
	# Damage over time, ordinary impacts and heavy impacts have distinct limits.
	var contact := kind == &"hit" and weight >= 0
	var heavy_hit := contact and weight == IMPACT_WEIGHT.HEAVY
	var group := str(kind)
	if contact: group = "heavy_hit" if heavy_hit else "contact"
	var boss_warning := kind == &"warning" and palette == "warning_boss"
	if boss_warning: group = "warning_boss"
	var key := "%s:%d" % [group, actor_id]
	# Wall time also limits accelerated battles; per-caster coalescing makes AoE
	# healing/shields one cue and leaves permanent stat changes silent.
	if kind != &"leader" and (now < int(_next_actor.get(key, 0)) or now < int(_next_group.get(group, 0))): return
	var voice := _free_voice(priority, contact, now)
	if voice == null: return
	var choices: Array = BANK.SOUNDS[palette] if BANK.SOUNDS.has(palette) else EXTRA.SOUNDS[palette]
	var variant := 0
	if choices.size() > 1:
		var previous := int(_last_variant.get(palette, -1))
		variant = _rng.randi_range(0, choices.size() - 1 if previous < 0 else choices.size() - 2)
		if previous >= 0 and variant >= previous: variant += 1
		_last_variant[palette] = variant
	_next_actor[key] = now + (650 if priority > 0 else 110)
	_next_group[group] = now + (100 if priority > 0 else 40)
	if contact:
		_next_actor[key] = now + (75 if heavy_hit else 55)
		_next_group[group] = now + (60 if heavy_hit else 30)
	elif kind == &"warning":
		_next_actor[key] = now + 900
		_next_group[group] = now + WARNING_HOLD_MS
		MusicPlayer.arrangement.guard_warning(_next_group[group])
	elif kind in [&"ally_death", &"enemy_death"]:
		_next_actor[key] = now + 60000
		_next_group[group] = now + 160
	voice.stop()
	voice.stream = choices[variant]
	voice.pitch_scale = float(profile_for(actor.stats).pitch) if is_instance_valid(actor) else 1.0
	voice.volume_db = -5.0
	if boss_warning:
		# In overtime the shortest tells last only a third of a second. Put the
		# accent in the first 100 ms and leave the original body underneath it.
		_warning_until = _next_group[group]
		_mix_warning(now)
		_boss_accent.play()
		voice.volume_db = -9.0
		for other in _voices:
			if other.playing and other.get_meta("kind", &"") == &"warning":
				other.volume_db = -11.0
	elif kind == &"warning" and now < int(_next_group.get("warning_boss", 0)):
		voice.volume_db = -11.0
	elif kind == &"leader":
		voice.volume_db = -8.0
	elif kind == &"attack":
		# Melee release and contact share a frame. Leave space for the contact.
		voice.volume_db = -10.0 if actor.stats.is_melee() else -7.0
	elif contact:
		# Keep the victim's material, give the pitch and punch to the attacker.
		voice.pitch_scale *= HIT_PITCH[weight]
		voice.volume_db = HIT_GAIN_DB[weight]
		for other in _voices:
			if other.playing and other.get_meta("kind", &"") == &"hit" and now - int(other.get_meta("started", 0)) < 90:
				voice.volume_db -= 1.0
		voice.set_meta("hit_frame", Engine.get_process_frames())
	elif kind == &"hit":
		voice.volume_db = -7.0
		voice.set_meta("hit_frame", -1)
	elif kind == &"enemy_death": voice.volume_db = -10.0
	elif kind == &"ally_death": voice.volume_db = -4.0
	elif kind in [&"shield_break", &"grass_cover", &"grave_crumble"]:
		_next_actor[key] = now + 1400
		_next_group[group] = now + 650
		voice.pitch_scale = 1.0
		voice.volume_db = -10.0
	if kind in [&"attack", &"hit"]:
		voice.set_meta("untrimmed_db", voice.volume_db)
		voice.volume_db -= _warning_trim(now)
	voice.set_meta("priority", priority)
	voice.set_meta("kind", kind)
	voice.set_meta("started", now)
	voice.play()
	if kind in [&"leader", &"warning", &"ally_death"]:
		MusicPlayer.duck(1.0 if kind == &"leader" else 0.65, 5.0 if kind == &"leader" else 3.0)
	cue_played.emit(kind, palette, actor_id, voice.stream.resource_path)

func _free_voice(priority: int, contact: bool, now: int) -> AudioStreamPlayer:
	# Two voices are reserved for spells. Important casts may replace an older,
	# lower-priority sound; ordinary hits can never interrupt a spell.
	if priority > 0:
		for index in range(ORDINARY_VOICES, VOICE_COUNT):
			if not _voices[index].playing: return _voices[index]
	# Release sounds use the front of the pool. Impacts fill from the back.
	var limit := ORDINARY_VOICES if contact or priority > 0 else ORDINARY_VOICES - HIT_RESERVE
	for index in limit:
		var slot := ORDINARY_VOICES - 1 - index if contact else index
		if not _voices[slot].playing: return _voices[slot]
	if priority == 0 and not contact: return null
	var oldest: AudioStreamPlayer
	for voice in _voices:
		if contact:
			# Recycle only fades. Never queue a sound past its contact frame.
			var previous: StringName = voice.get_meta("kind", &"")
			if previous not in [&"attack", &"hit"]: continue
			if now - int(voice.get_meta("started", 0)) < (65 if previous == &"attack" else 110): continue
		else:
			# Prefer dropping a hit over an earlier warning or signature.
			var rank := int(voice.get_meta("priority", 0))
			if rank >= priority: continue
			if oldest != null:
				var previous_rank := int(oldest.get_meta("priority", 0))
				if rank > previous_rank: continue
				if rank < previous_rank: oldest = voice
		if oldest == null or int(voice.get_meta("started", 0)) < int(oldest.get_meta("started", 0)): oldest = voice
	return oldest
