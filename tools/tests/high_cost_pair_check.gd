extends "res://tools/tests/balance_fight.gd"
## Fixed opponent, positions and equipment. Only the untrained, unequipped
## front (panda) or rear (crow) slot changes. This is a component regression.
const ROOT := "res://artifacts/release_1215/balance/"
const REPLACEMENTS := ["tiger", "elephant", "polar_bear", "orca", "golden_monkey", "red_crowned_crane", "blue_whale"]
var selected := ""
var fixed_party := {}
var probe := ""

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/release_1215/balance/") or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		push_error("Isolated test profile, headless and Dummy required")
		quit(90)
		return
	start = Time.get_ticks_msec()
	player = root.get_node("PlayerStats")
	root.get_node("GameSettings").values.reduce_motion = true
	root.get_node("GameSettings").values.battle_speed = 2.0
	chapter = load("res://data/campaign/chapter_data.gd")
	kinds = load("res://data/room/room.gd").Type
	gear = load("res://custom_nodes/equipment_catalog.gd")
	arena_scene = load("res://scenes/arena/arena.tscn")
	stride = 503
	out_file = FileAccess.open(ROOT + "pairs.jsonl", FileAccess.WRITE)
	if not out_file:
		quit(92)
		return
	var tests := ["baseline"]
	for id in REPLACEMENTS:
		for tier in [1,2]:
			tests.append(id+str(tier))
	# Duplicate the starting lineup to measure timing/target selection variance.
	tests.append("control")
	for run_seed in [49561,49692,50085]:
		var route := _route(run_seed, 2)
		for stage in [7,8]:
			fixed_party.clear()
			var initial := {}
			for variant in tests:
				selected = variant
				var settled := await _fight(route[stage],stage,"steady",2,run_seed)
				if not settled or not resolved.has("team") or not probe.is_empty():
					push_error("Invalid matched test: " + probe)
					quit(93)
					return
				if selected == "baseline":
					initial = resolved
				elif resolved.id != initial.id or resolved.enemies != initial.enemies or (selected == "control" and resolved.allies != initial.allies):
					push_error("Opening power or encounter differs from the paired control")
					quit(94)
					return
	out_file.close()
	root.get_node("MusicPlayer").player.stop()
	await create_timer(1.85).timeout
	print("HIGH_COST_PAIRS: PASS cases=", cases, " ms=", Time.get_ticks_msec() - start)
	quit(0)

func _deploy(stage: int, profile: String, encounter) -> void:
	super._deploy(stage,profile,encounter)
	for info: Dictionary in player.current_units_info:
		var id: String = info.party_id
		if selected == "baseline":
			fixed_party[id] = info.pos
		elif not fixed_party.has(id) or info.pos != fixed_party[id]:
			probe = "Inconsistent position for " + id
	if selected in ["baseline", "control"]: return
	var id := selected.left(-1)
	var stats = load("res://data/units/%s.tres" % id).duplicate()
	var original := "panda" if stats.is_melee() else "crow"
	for info: Dictionary in player.current_units_info:
		if info.party_id != original: continue
		if not info.items.is_empty() or not info.state.personal_training.is_empty() or int(stats.gold_cost) != 5:
			probe = "Item, training or cost mismatch"
			return
		stats.tier = int(selected.right(1))
		stats.reset_health()
		stats.reset_mana()
		info.state = stats
		info.party_id = id
		return
	probe = "Missing source slot " + original

func _result(won: bool, loss: int) -> void:
	super._result(won, loss)
	var arena := root.get_node("Arena")
	var ledger = arena.get_node("BattleHandler").combat_statistics
	var team := {}
	for row: Dictionary in ledger.records.values():
		if row.temporary: continue
		team[row.unit_id] = [row.tier,row.damage,row.taken,row.healing,row.absorbed]
	if team.size() != fixed_party.size() or (selected not in ["baseline","control"] and not team.has(selected.left(-1))):
		probe = "Incorrect fighters " + str(team)
	resolved["swap"] = selected
	resolved["team"] = team
