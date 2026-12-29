extends RefCounted
const DISCOUNT_LIMIT := 18
## Recruitment blessing state belongs to the run, including every visited room's
## consumed quota. Going back to an old node must never create new discounts.

static func _state() -> Dictionary:
	if not PlayerStats.chapter_blessing_choices.get("_recruit") is Dictionary:
		PlayerStats.chapter_blessing_choices["_recruit"] = {}
	return PlayerStats.chapter_blessing_choices["_recruit"]

static func enter_battle_node(room_key: String) -> void:
	if room_key.is_empty(): return
	var state := _state()
	state.room_key = room_key
	if not state.get("purchases") is Dictionary: state.purchases = {}
	if not state.purchases.has(room_key): state.purchases[room_key] = 0

static func effective_level() -> int:
	return clampi(PlayerStats.level + (1 if "distant_visitors" in PlayerStats.blessings else 0), 1, PlayerStats.MAX_LEVEL)

static func _owns(id: String) -> bool:
	# A live army is authoritative: the saved party may still contain a sold
	# animal, or omit a purchase that has not yet been captured by the arena.
	var tree := Engine.get_main_loop() as SceneTree
	var has_live_arena := false
	if tree:
		for shop in tree.get_nodes_in_group("battle_recruit_shops"):
			if not is_instance_valid(shop) or shop.is_queued_for_deletion() or not shop.is_visible_in_tree(): continue
			var arena: Node = shop.get_parent()
			while arena and arena.scene_file_path != "res://scenes/arena/arena.tscn": arena = arena.get_parent()
			# Shop children enter the tree before the arena's @onready grids exist.
			# Until restoration finishes, saved party ownership remains authoritative.
			if not arena or arena.is_queued_for_deletion() or not arena.is_node_ready(): continue
			has_live_arena = true
			for grid in [arena.arena_unit_grid, arena.bench_unit_grid]:
				for unit in grid.get_all_units():
					if is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.is_in_group("units") and unit.stats and unit.stats.get_unit_id() == id:
						return true
	# An animal being cultivated is owned even while inactive; sprouts are not.
	var cultivation: Dictionary = PlayerStats.chapter_blessing_choices.get("_cultivation", {})
	for nest: Dictionary in cultivation.get("nests", []):
		var info: Dictionary = nest.get("info", {})
		var stats := info.get("state") as UnitStats
		if stats and stats.get_unit_id() == id: return true
	if has_live_arena: return false
	for info: Dictionary in PlayerStats.current_units_info:
		var stats := info.get("state") as UnitStats
		if stats and stats.get_unit_id() == id: return true
	return false

static func purchase_price(stats: UnitStats) -> int:
	if not stats: return 0
	var base := maxi(0, stats.gold_cost)
	if "familiar_faces" not in PlayerStats.blessings or not _owns(stats.get_unit_id()): return base
	var state := _state()
	if int(state.get("saved", 0)) >= DISCOUNT_LIMIT: return base
	var room_key := String(state.get("room_key", ""))
	if room_key.is_empty() or int(state.get("purchases", {}).get(room_key, 0)) >= 2: return base
	return maxi(0, base - 1)

static func purchased(stats: UnitStats, charged_price: int) -> void:
	if not stats or charged_price >= stats.gold_cost: return
	var state := _state()
	var room_key := String(state.get("room_key", ""))
	if room_key.is_empty(): return
	state.purchases[room_key] = int(state.purchases.get(room_key, 0)) + 1
	state.saved = int(state.get("saved", 0)) + stats.gold_cost - charged_price

static func purchase_copy(stats: UnitStats, charged_price: int) -> UnitStats:
	var copy := stats.duplicate() as UnitStats
	copy.purchase_discount = maxi(0, stats.gold_cost - charged_price)
	return copy

