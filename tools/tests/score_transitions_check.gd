extends SceneTree
## Exercise the real MusicPlayer/CombatSounds with an isolated profile and Dummy.
class Fight extends Node:
	var _resolved := false
	var game_state = load("res://data/game_state/game_state.gd").new()

var checks := 0
var failures := 0
var cues := []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", detail)
		failures += 1

func _actor(path: String) -> Node:
	var actor = load("res://scenes/battle_unit/battle_unit.tscn").instantiate()
	actor.stats = load(path).duplicate()
	root.add_child(actor)
	actor.stats.reset_health()
	return actor

func _strike(score, bar: int, eighth: int) -> bool:
	# Isolate each note so the playback clock, not the machine's frame rate,
	# determines which beat the scheduler sees.
	for voice in score._voices: voice.stop()
	var bars: Array = score.SCORE.data
	var at := lerpf(bars[bar][0], bars[bar+1][0], eighth / 8.0)
	score.follow(at + 1.0, -16.0, true)
	return score._voices.any(func(v): return v.playing and v.stream == score.DRUM)

func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or not OS.get_user_data_dir().replace("\\","/").contains("/artifacts/"):
		printerr("Run with Dummy and an isolated userdata directory under artifacts.")
		quit(2)
		return
	var music = root.get_node("MusicPlayer")
	var menu: AudioStreamWAV = music.player.stream
	_check(menu.loop_mode == AudioStreamWAV.LOOP_FORWARD and menu.loop_begin == 5885 and menu.loop_end == 8693864, "measured menu cadence")
	music.player.seek(menu.loop_end / float(menu.mix_rate) - .12)
	await create_timer(.45).timeout
	var position: float = music.player.get_playback_position()
	print("MENU playback after internal loop ",position)
	_check(music.player.playing and position > .2 and position < 1.5, "menu pickup reached without silent tail")
	music.set_process(false)
	var score = music.arrangement
	var sounds = root.get_node("CombatSounds")
	var world = root.get_node("WorldSounds")
	world.begin_run(music, 0)
	var holder := Node.new()
	root.add_child(holder)
	var fight := Fight.new()
	fight.game_state.current_phase = fight.game_state.Phase.BATTLE
	holder.add_child(fight)
	var cat := _actor("res://data/units/orange_cat.tres")
	var enemy := _actor("res://data/enemies/goblin_raider.tres")
	var chief := _actor("res://data/enemies/goblin_king.tres")
	sounds.cue_played.connect(func(_kind, palette, _who, _path): cues.append(palette))
	for chapter in 3:
		world.show_map(chapter)
		score.stop()
		_check(not _strike(score, 0, 0), "no drums on map")
		sounds.begin_battle(fight)
		_check(not _strike(score, 0, 4) and not _strike(score, 1, 0), "hold for next phrase")
		_check(_strike(score, 2, 0), "ordinary downbeat")
		_check(not _strike(score, 2, 0), "no repeated downbeat")
		sounds.finish_for(fight.get_instance_id())
		_check(not _strike(score, 2, 4), "percussion stops on resolution")
	holder.set_meta("encounter_kind","boss")
	for speed in [1.0, 3.0]:
		Engine.time_scale = speed
		var heard := 0
		for first_boss in [false, true]:
			cues.clear()
			score.stop()
			sounds.begin_battle(fight)
			_check(_strike(score, 0, 0), "boss downbeat")
			# Fill all attack, impact, call and spell slots before the tell.
			for i in 4:
				sounds._next_actor.clear()
				sounds._next_group.clear()
				sounds.attack(cat)
			sounds.hurt(enemy, 1, 0, false, 0)
			sounds.hurt(enemy, 1, 0, false, 2)
			for i in 3: sounds._emit_animal_call(cat, true)
			sounds.skill(cat, "guard")
			sounds.warning(chief if first_boss else enemy)
			sounds.warning(enemy if first_boss else chief)
			sounds.warning(chief)
			_check(cues.count("warning_boss") == 1 and cues.count("warning_ground") == 1, "one tell per caster despite crowding")
			heard += cues.count("warning_boss")
			_check(sounds._boss_accent.playing and sounds._warning_until > 0, "boss cue opens space")
			var quiet: Array = sounds._voices.filter(func(v): return v.playing and v.get_meta("kind") in [&"hit", &"attack"])
			quiet.append_array(sounds._animal_voices)
			_check(quiet.size() == 8, "five impacts/attacks and three animal calls remain")
			for voice in quiet:
				_check(is_equal_approx(voice.volume_db, float(voice.get_meta("untrimmed_db")) - 2.5), "existing voice duck")
			sounds._emit_animal_call(cat,true)
			_check(sounds._animal_voices.all(func(v): return is_equal_approx(v.volume_db, float(v.get_meta("untrimmed_db")) - 2.5)), "new call also ducks")
			var hp: int = chief.stats.health
			sounds.hurt(chief, hp, 0)
			_check(not score._turn_requested, "no flourish on lethal hit")
			sounds.hurt(chief, hp - 1, 0)
			_check(score._turn_requested, "boss crossing queues turn")
			_check(not _strike(score, 1, 0) and score._turn_bar == -1, "warning defers the turn")
			sounds._mix_warning(sounds._warning_until + 60)
			_check(is_equal_approx(quiet[0].volume_db, float(quiet[0].get_meta("untrimmed_db")) - 1.25), "gradual recovery")
			sounds._mix_warning(sounds._warning_until + 120)
			_check(quiet.all(func(v): return is_equal_approx(v.volume_db, float(v.get_meta("untrimmed_db")))), "restore gains")
			score.guard_warning(0)
			_check(_strike(score, 2, 0) and score._turn_bar == 2, "variation starts on downbeat")
			_check(_strike(score, 2, 3) and _strike(score, 3, 2), "two bar pattern")
			sounds.hurt(chief, hp - 1, 0)
			_check(not _strike(score, 4, 3) and score._turn_bar == 2, "does not repeat after a heal")
			_check(_strike(score, 0, 0) and not _strike(score, 0, 3), "no repeat after track loop")
			sounds.finish_for(fight.get_instance_id())
			_check(not _strike(score, 0, 4) and not score._turn_requested, "no carry into retry")
		print("CROWDED speed=", speed," unique boss cues=",heard,"/2")
	Engine.time_scale = 1.0
	sounds.stop()
	score.stop()
	world.end_run(music.get_instance_id())
	holder.free()
	cat.free()
	enemy.free()
	chief.free()
	music.player.stop()
	# Retire the queued stop commands on the Dummy mixer thread.
	await create_timer(1.85).timeout
	print("SCORE checks=",checks," failures=",failures)
	quit(failures)
