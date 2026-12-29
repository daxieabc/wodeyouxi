extends SceneTree
## Compare the same locked formation and history with and without the escort map.
## The room budget, the actual scaled enemy party and the payout must agree.
var failures := 0
var player
var chapters
var curve
var journey
var difficulty

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/balance_20261213/"):
		quit(90)
		return
	player = root.get_node("PlayerStats")
	chapters = load("res://data/campaign/chapter_data.gd")
	curve = load("res://data/campaign/encounter_power_curve.gd")
	journey = load("res://custom_nodes/adventure_event_runtime.gd")
	difficulty = load("res://custom_nodes/difficulty_rules.gd")
	var generator = load("res://scenes/map/map_generator.gd").new()
	generator.chapter_index = 1
	for tier in range(6):
		player.difficulty_level = tier
		for sample in range(2):
			player.run_records = {}
			player.event_progress = {"treasure_map":true, "treasure_map_chapter":0}
			player.hp = 5
			var graph: Array[Array] = generator.generate_map(49037 + sample*131, tier)
			if not journey.install_treasure_route(graph,1):
				_check(false, "missing fork")
				continue
			var opening: Resource = graph[0][3]
			var guard: Resource = opening.next_rooms[0]
			var normal: Resource = chapters.make_room_encounter(guard,99)
			_check(guard.battle_stats.encounter_id == normal.encounter_id and guard.battle_stats.encounter_locked, "locked formation")
			var bonus: int = guard.event_state.treasure_bonus
			_check(bonus == journey.TREASURE_GOLD and bonus > 0 and opening.next_rooms[1].event_state.get("treasure_bonus",0)==0, "only one optional route")
			# Low and high prior power exercise the map-row and previous-fight bounds.
			var previous := 900 if sample == 0 else 3300
			player.run_records["1:0:3"] = {"kind":opening.type, "fought":true, "enemy_power":previous, "won":sample==0}
			var last_row: int = chapters.map_room_count(1)-1
			guard.event_state.erase("treasure_bonus")
			var target: int = curve.minimum_power(guard,player.run_records,last_row)
			var regular: int = curve.total(chapters.create_encounter(normal,1,guard))
			guard.event_state["treasure_bonus"] = bonus
			chapters.prepare_room_encounter(guard)
			var special_target: int = curve.minimum_power(guard,player.run_records,last_row)
			var actual: int = curve.total(chapters.create_encounter(guard.battle_stats,1,guard))
			var step := ceili(curve.STEP[1]*difficulty.pressure(tier))
			print("ESCORT N",tier," previous=",previous," regular=",regular," guard=",actual," targets=",target,"/",special_target," step=",step)
			_check(special_target-target == step and actual >= special_target and actual>regular, "escort should add exactly one step and exceed same formation")
			var next_room: Resource = guard.next_rooms[0]
			next_room.type = guard.type
			next_room.battle_stats = chapters.make_room_encounter(next_room,99)
			var gold: int = player.gold
			for won in [false,true]:
				var key := "escort_" + str(won)
				journey.begin_battle(guard,[],[],key)
				journey.finish_battle(guard,won,key)
				journey.finish_battle(guard,won,key)
				_check(player.gold == gold + (bonus if won else 0), "one payout on victory only")
				player.run_records["1:1:%d" % guard.column] = {"kind":guard.type, "fought":true, "enemy_power":actual, "won":won}
				var after: int = curve.total(chapters.create_encounter(next_room.battle_stats,1,next_room))
				_check(after >= actual + step, "following room must advance after win or loss")
			journey.begin_battle(guard,[],[],"another_receipt")
			journey.finish_battle(guard,true,"another_receipt")
			_check(player.gold == gold + bonus, "a distinct receipt cannot claim this guard twice")
	generator.free()
	print("BALANCE_TREASURE pairs=12 failures=",failures)
	quit(int(failures>0))

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)
