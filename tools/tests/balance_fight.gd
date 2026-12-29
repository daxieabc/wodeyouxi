extends SceneTree
## Paired combat snapshots, NOT a run simulator. Launch with --headless
## --audio-driver Dummy --fixed-fps 60 --script res://tools/tests/balance_fight.gd
## -- sample 1,5 20261213,97419 plain,focused
## Nine bosses in the current pool (seed, chapter stride and stage indices):
## -- bosses 1,5 49692,49430,53884 plain,focused,formed 2,5,8 503
## Set APPDATA and LOCALAPPDATA to separate folders under OUT.

const OUT := "res://artifacts/balance_20261213/fight/"
const PARTIES := [
	["turtle1", "orange_cat1"],
	["turtle2", "orange_cat2", "mouse2", "duck1"],
	["turtle2", "orange_cat3", "mouse2", "duck2", "black_bear2"],
	["turtle2", "orange_cat3", "mouse2", "duck2", "black_bear2", "crow2"],
	["turtle3", "orange_cat3", "mouse2", "duck2", "black_bear2", "crow2"],
	["turtle3", "orange_cat3", "mouse3", "duck2", "black_bear2", "crow2", "panda2"],
	["turtle3", "orange_cat3", "mouse3", "duck2", "black_bear2", "crow2", "panda2", "deer2"],
	["turtle3", "orange_cat3", "mouse3", "duck3", "black_bear2", "crow2", "panda2", "deer2"],
	["turtle3", "orange_cat3", "mouse3", "duck3", "black_bear3", "crow2", "panda2", "deer2", "crab2"],
]
## Modest high-cost rolls: no five-cost unit, no three-star above two gold.
## Three bears + paired felines, glires and ungulates with evolved three-star pieces.
const FORMED := [
	["turtle1", "orange_cat1"],
	["black_bear2", "orange_cat2", "mouse2", "rabbit1"],
	["black_bear2", "orange_cat3", "mouse2", "rabbit2", "panda2"],
	["black_bear2", "orange_cat3", "mouse2", "rabbit2", "panda2", "lion1"],
	["black_bear2", "orange_cat3", "mouse3", "rabbit2", "panda2", "lion1"],
	["black_bear2", "orange_cat3", "mouse3", "rabbit2", "panda2", "lion2", "brown_bear1"],
	["black_bear2", "orange_cat3", "mouse3", "rabbit2", "panda2", "lion2", "brown_bear1", "deer2"],
	["black_bear3", "orange_cat3", "mouse3", "rabbit3", "panda2", "lion2", "brown_bear2", "deer2"],
	["black_bear3", "orange_cat3", "mouse3", "rabbit3", "panda2", "lion2", "brown_bear2", "deer2", "cow1"],
]
const FRONT := [Vector2i(3,3),Vector2i(4,3),Vector2i(3,4),Vector2i(4,4),Vector2i(2,3),Vector2i(2,4),Vector2i(5,3),Vector2i(5,4),Vector2i(1,3)]
const SPREAD := [Vector2i(3,3),Vector2i(5,3),Vector2i(3,5),Vector2i(5,5),Vector2i(1,3),Vector2i(1,5),Vector2i(7,3),Vector2i(7,5),Vector2i(0,4)]
const PACK := [Vector2i(3,3),Vector2i(4,4),Vector2i(3,5),Vector2i(5,5),Vector2i(1,3),Vector2i(6,4),Vector2i(5,3),Vector2i(1,5),Vector2i(2,4)]

var player: Node
var chapter
var kinds
var gear
var arena_scene: PackedScene
var out_file: FileAccess
var resolved: Dictionary = {}
var cases := 0
var start := 0
var stride := 7919

func _initialize() -> void:
	_run.call_deferred()

func _numbers(csv: String) -> Array[int]:
	var values: Array[int] = []
	for number in csv.split(","): values.append(int(number))
	return values

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/balance_20261213/fight/") or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		push_error("Use headless, Dummy audio and isolated data under " + OUT)
		quit(90)
		return
	start = Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or not args[0].is_valid_filename():
		push_error("Expected -- label tiers_csv seeds_csv [profiles_csv] [stages_csv] [chapter_seed_stride]")
		quit(91)
		return
	var profiles := args[3].split(",") if args.size() > 3 else PackedStringArray(["plain", "focused"])
	for profile in profiles:
		if profile not in ["plain", "focused", "formed", "lucky", "lean", "steady"]:
			push_error("Unknown formation " + profile)
			quit(91)
			return
	if args.size() > 5: stride = int(args[5])
	var stages: Array = _numbers(args[4]) if args.size() > 4 else range(9)
	player = root.get_node("PlayerStats")
	root.get_node("GameSettings").values.reduce_motion = true
	root.get_node("GameSettings").values.battle_speed = 1.0
	chapter = load("res://data/campaign/chapter_data.gd")
	kinds = load("res://data/room/room.gd").Type
	gear = load("res://custom_nodes/equipment_catalog.gd")
	arena_scene = load("res://scenes/arena/arena.tscn")
	out_file = FileAccess.open(OUT + args[0] + ".jsonl", FileAccess.WRITE)
	if not out_file:
		quit(92)
		return
	for difficulty in _numbers(args[1]):
		for run_seed in _numbers(args[2]):
			var route := _route(run_seed, difficulty)
			for stage in stages:
				for profile in profiles:
					if not await _fight(route[stage], stage, profile, difficulty, run_seed):
						quit(93)
						return
	out_file.close()
	# Allow deferred result sounds to stop on Dummy's real-time mixer before
	# tearing down the last scene during fixed-frame headless comparisons.
	for frame in 10: await process_frame
	for voice in root.find_children("*", "AudioStreamPlayer", true, false): voice.stop()
	OS.delay_msec(150)
	for frame in 10: await process_frame
	print("BALANCE_FIGHT: PASS cases=", cases, " ms=", Time.get_ticks_msec() - start)
	quit(0)

func _reset(run_seed: int, difficulty: int) -> void:
	player.start_new_run(load("res://data/character/warrior.tres"), [] as Array[String], 0, false)
	player.run_id = "balance_fight_%d" % run_seed
	player.difficulty_level = difficulty
	seed(run_seed)

func _route(run_seed: int, difficulty: int) -> Array:
	_reset(run_seed, difficulty)
	var generator = load("res://scenes/map/map_generator.gd").new()
	var snapshots := []
	var power = load("res://data/campaign/encounter_power_curve.gd")
	for act in 3:
		generator.chapter_index = act
		var route = generator.generate_map(run_seed + act * stride, difficulty)
		var room = generator._active(route[0])[0]
		var battles := []
		var middle := -1
		while room:
			if room.type in [kinds.MONSTER,kinds.ELITE,kinds.BOSS]:
				chapter.prepare_room_encounter(room)
				var encounter = chapter.create_encounter(room.battle_stats, act, room)
				if room.type == kinds.ELITE and middle < 0:
					middle = battles.size()
				battles.append({"room": room, "encounter": encounter, "records": player.run_records.duplicate(true)})
				player.run_records["%d:%d:%d" % [act,room.row,room.column]] = {
					"fought":true, "kind":room.type, "enemy_power":power.total(encounter), "encounter_id":encounter.encounter_id}
			# Take one elite if reachable, otherwise follow the center branch.
			var choices: Array = room.next_rooms.duplicate()
			choices.sort_custom(func(a,b): return absi(a.column-3)<absi(b.column-3))
			room = choices.front() if not choices.is_empty() else null
			if middle < 0:
				for option in choices:
					if option.type == kinds.ELITE:
						room = option
						break
		snapshots.append_array([battles[0],battles[middle if middle >= 0 else battles.size()/2],battles.back()])
	generator.free()
	return snapshots

func _deploy(stage: int, profile: String, encounter) -> void:
	# Plain and focused share copies, gold value and first evolution paths.
	# Formed trades the starter pieces for synergies; lucky is an upper bound.
	var lean := profile == "lean"
	var steady := profile == "steady"
	var focused := profile in ["focused", "formed", "lucky"]
	var formed := profile in ["formed", "lucky"]
	var lucky := profile == "lucky"
	var party: Array = (FORMED if formed else PARTIES)[stage].duplicate()
	if lucky:
		if stage >= 2: party[2] = "mouse3"
		if stage >= 4: party[0] = "black_bear3"
		if stage >= 5: party[6] = "brown_bear2"
		if stage == 8: party[8] = "elephant2"
	player.level = party.size()
	player.hp = [3,4,5,5,5,6,6,6,6][stage]
	if lucky: player.hp = mini(7,player.hp + 1) if stage > 0 else 3
	if lean:
		# The three grants are already spent. No combat blessing, additional
		# training or morale bonus. Keep the team at its ordinary population.
		player.hp = 3
		player.blessings.append("departure_pack")
		if stage >= 3: player.blessings.append("extra_supplies")
		if stage >= 6: player.blessings.append("final_funds")
	elif steady:
		# Two early carries, only two camp visits and a mixed blessing draw.
		player.hp = 4
		player.blessings.append("unburdened")
		if stage >= 3: player.blessings.append("extra_supplies")
		if stage >= 6: player.blessings.append("unbroken_line")
	else:
		player.blessings.append("lone_pioneer" if focused else "unburdened")
		if stage >= 3: player.blessings.append("coordinated_rush" if focused else "neighbor_watch")
		if stage >= 6: player.blessings.append("final_horn" if focused else "unbroken_line")
	var blocked: Array = encounter.blocked_deployment_cells.duplicate()
	var layout = load("res://scenes/arena/battlefield_layout.gd")
	for index in party.size():
		var spec: String = party[index]
		var id := spec.left(-1)
		var stats = load("res://data/units/%s.tres" % id).duplicate()
		stats.tier = int(spec.right(1))
		if lean and id != "orange_cat": stats.tier = mini(stats.tier, 2)
		if steady and id not in ["orange_cat","turtle"]: stats.tier = mini(stats.tier, 2)
		stats.reset_health()
		stats.reset_mana()
		stats.personal_training = {}
		if stats.tier == 3: stats.evolution_branch = 0
		var items := []
		if id == ("black_bear" if formed else "turtle") and stage >= 2:
			if not lean: stats.personal_training = {"health":1}
			items.append(gear.create("bastion_heart" if lucky and stage >= 4 else "reed_vest" if stage < 4 else "thorn_shell"))
		if id == ("orange_cat" if focused else "mouse") and stage >= 2:
			if not lean: stats.personal_training = {"attack":1 if steady else 1 + stage/3}
			items.append(gear.create("iron_fang" if stage < 3 and not formed else "hunter_knife" if stage < 6 or lean or steady else "dawn_edge"))
		if stage >= 5 and id == ("panda" if formed else "black_bear"):
			items.append(gear.create("rally_banner"))
		if stage >= 7 and id == ("deer" if formed else "duck"):
			items.append(gear.create("arcane_lens"))
		if lucky and stage >= 5 and id == "rabbit":
			items.append(gear.create("life_blossom"))
		var tile: Vector2i = (PACK if formed else SPREAD if focused else FRONT)[index]
		if tile in blocked:
			var exclusions: Array[Vector2i] = []
			exclusions.assign(blocked)
			tile = layout.nearest_free_anchor(tile,Vector2i.ONE,layout.PLAYER_BOUNDS,exclusions)
		blocked.append(tile)
		player.current_units_info.append({"state":stats, "items":items, "pos":layout.SAVED_BOARD_ORIGIN + Vector2(tile)*64.0, "party_id":id})

func _fight(snapshot: Dictionary, stage: int, profile: String, difficulty: int, run_seed: int) -> bool:
	_reset(run_seed, difficulty)
	player.run_records = snapshot.records.duplicate(true)
	var room = snapshot.room.duplicate(true)
	var encounter = snapshot.encounter.duplicate(true)
	_deploy(stage,profile,encounter)
	var arena = arena_scene.instantiate()
	root.add_child(arena)
	arena.apply_chapter(room.chapter_index)
	arena.set_floor(chapter.display_floor(room))
	arena.set_meta("encounter_kind","boss" if room.type == kinds.BOSS else "elite" if room.type == kinds.ELITE else "normal")
	arena.set_meta("settlement_id",load("res://custom_nodes/adventure_event_runtime.gd").settlement_id(room))
	arena.loot_room = room
	arena.battle_stats = encounter
	arena.prepare_arena()
	await process_frame
	await process_frame
	var handler = arena.get_node("BattleHandler")
	var button = arena.get_node("UI/StartBattleButton")
	if not button.can_start_battle() or arena.arena_unit_grid.get_all_units().size() != PARTIES[stage].size():
		push_error("Invalid deployment at %d %s" % [stage, profile])
		return false
	resolved = {}
	handler.battle_resolved.connect(_result)
	button.pressed.emit()
	for tick in 5400:
		if not resolved.is_empty(): break
		await process_frame
	if resolved.is_empty():
		push_error("Unresolved battle at %d %s" % [stage, profile])
		return false
	var opening: Dictionary = arena.get_meta("opening_power")
	if int(opening.get("allies", 0)) <= 0 or int(opening.get("enemies", 0)) <= 0:
		push_error("Missing or invalid opening power at %d %s" % [stage, profile])
		return false
	resolved.merge({"seed":run_seed,"stride":stride,"n":difficulty,"stage":stage,"chapter":room.chapter_index+1,
		"row":room.row,"profile":profile,"band":encounter.encounter_band,"id":encounter.encounter_id,
		"variant":encounter.mechanic_variant,"foes":encounter.enemies.size(),"allies":opening.allies,
		"enemies":opening.enemies,"seconds":snappedf(handler.elapsed,0.01),"deaths":handler.casualties.size(),
		"grade":arena.get_meta("result_grade","")})
	out_file.store_line(JSON.stringify(resolved))
	out_file.flush()
	cases += 1
	print("FIGHT ", cases," N",difficulty," ",run_seed," ",stage," ",profile," ",encounter.encounter_id," ",opening.allies,"/",opening.enemies," ",resolved.win," ", resolved.loss)
	arena.queue_free()
	await process_frame
	await process_frame
	return true

func _result(won: bool, loss: int) -> void:
	# Survivors are queued for cleanup at settlement. Read them in the signal
	# callback before the frame ends, excluding any terrain or corpses.
	var boss_health := 0
	var boss_max := 0
	for enemy in get_nodes_in_group("enemy_units"):
		if enemy.stats.is_boss and not enemy.is_dying:
			boss_health += maxi(0, enemy.stats.health)
			boss_max += enemy.stats.get_max_health()
	resolved = {"win":won,"loss":loss,"boss_hp":boss_health,"boss_max":boss_max}
