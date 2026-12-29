extends RefCounted
## An expedition choice belongs to the live UnitStats. The profile contains
## only discovery flags, so selling the animal cannot move or refund a path.
const HERO := preload("res://custom_nodes/hero_progression.gd")
const FIELD := preload("res://scenes/arena/battlefield_layout.gd")
const CATALOG := preload("res://data/roster/evolutions.gd")
const TUTORIAL := preload("res://custom_nodes/battle_tutorial_rules.gd")

static func can_evolve(stats: UnitStats) -> bool:
	if not stats or stats.team != UnitStats.Team.PLAYER or stats.tier != 3 or stats.evolution_branch != -1:
		return false
	var id := stats.get_unit_id()
	return id in HERO.STARTER_IDS or id in HERO.COLLECTION_IDS

static func discovered() -> Dictionary:
	return HERO._read().get_value("collection", "evolutions", {}).duplicate()

static func is_discovered(id: String, branch: int) -> bool:
	return branch in [0, 1] and (int(discovered().get(id, 0)) & (1 << branch)) != 0

static func choose(stats: UnitStats, branch: int, practice := false) -> bool:
	if branch not in [0, 1] or not can_evolve(stats) or ItemHandler.equipment_locked():
		return false
	if PlayerStats.run_finished: return false
	var index := PlayerStats.current_units_info.find_custom(func(entry): return entry.get("state") == stats)
	if index < 0: return false
	if ItemHandler.preparation_locked():
		# The combat formation is already snapshotted. Only a reserve may
		# evolve mid-fight, and only while the simulation is suspended.
		var tree := Engine.get_main_loop() as SceneTree
		var bench := Rect2(FIELD.SAVED_BENCH_ORIGIN, Vector2(FIELD.BENCH_BOUNDS.size) * FIELD.CELL_SIZE)
		var position: Vector2 = PlayerStats.current_units_info[index].get("pos", Vector2.INF)
		if not tree or not tree.paused or not bench.has_point(position): return false
	var id := stats.get_unit_id()
	if CATALOG.branches(id).size() != 2: return false
	if TUTORIAL.active():
		if TUTORIAL.step() != "evolution" or id != "orange_cat": return false
	elif practice:
		return false
	else:
		# A failed write leaves the choice open. Never unlock the other branch
		# or share discoveries with a different archive.
		var config := HERO._read()
		if config.get_meta("storage_error", OK) != OK: return false
		var flags: Dictionary = config.get_value("collection", "evolutions", {}).duplicate()
		var bit := 1 << branch
		var previous := int(flags.get(id, 0))
		if (previous & bit) == 0:
			flags[id] = previous | bit
			config.set_value("collection", "evolutions", flags)
			if HERO._save(config) != OK: return false
	stats.evolution_branch = branch
	PlayerStats.evolutions_changed.emit()
	return true
