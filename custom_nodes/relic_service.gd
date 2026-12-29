extends RefCounted
## Physical equipment ownership and read-only deployment queries.
const LAYOUT := preload("res://scenes/arena/battlefield_layout.gd")

static func unique_team_items(items: Array) -> Array[Item]:
	var result: Array[Item] = []
	var seen: Dictionary = {}
	for value in items:
		var item := value as Item
		if not item or not item.is_team_equipment() or seen.has(String(item.id)): continue
		var canonical: Item = load("res://custom_nodes/equipment_catalog.gd").create(String(item.id))
		if not canonical: continue
		seen[String(item.id)] = true
		result.append(canonical)
	return result

static func live_arena() -> Arena:
	var tree := Engine.get_main_loop() as SceneTree
	if not tree: return null
	for shop in tree.get_nodes_in_group("battle_recruit_shops"):
		if not is_instance_valid(shop) or shop.is_queued_for_deletion(): continue
		var ancestor: Node = shop.get_parent()
		while ancestor and not ancestor is Arena: ancestor = ancestor.get_parent()
		if ancestor and not ancestor.is_queued_for_deletion(): return ancestor as Arena
	return null

static func is_saved_deployed(info: Dictionary) -> bool:
	var position: Variant = info.get("pos")
	if not (position is Vector2 or position is Vector2i): return false
	var saved := Vector2(position)
	if not saved.is_finite(): return false
	var tile := Vector2i(((saved - LAYOUT.SAVED_BOARD_ORIGIN) / LAYOUT.CELL_SIZE).floor())
	return LAYOUT.PLAYER_BOUNDS.has_point(tile)

static func deployed_team_items() -> Array[Item]:
	var items: Array = []
	var arena := live_arena()
	if arena:
		# Current grid membership wins over the previous capture/save, including
		# an empty board after the last wearer moves to the reserve bench.
		for unit: Unit in arena.arena_unit_grid.get_all_units():
			if is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.stats.team == UnitStats.Team.PLAYER:
				items.append_array(unit.item_handler.equipped_items)
	else:
		for info: Dictionary in PlayerStats.current_units_info:
			var stats := info.get("state") as UnitStats
			if stats and stats.team == UnitStats.Team.PLAYER and is_saved_deployed(info):
				items.append_array(info.get("items", []))
	return unique_team_items(items)

static func owned_ids() -> Array[String]:
	var items: Array = []
	var arena := live_arena()
	if arena:
		for grid: UnitGrid in [arena.arena_unit_grid, arena.bench_unit_grid]:
			for unit: Unit in grid.get_all_units():
				if is_instance_valid(unit) and not unit.is_queued_for_deletion(): items.append_array(unit.item_handler.equipped_items)
		for node in arena.item_bench.unit_grid.units.values():
			if is_instance_valid(node) and not node.is_queued_for_deletion() and node is BenchItem: items.append(node.item)
	else:
		for info: Dictionary in PlayerStats.current_units_info: items.append_array(info.get("items", []))
		for info: Dictionary in PlayerStats.bench_items_info: items.append(info.get("item"))
	var result: Array[String] = []
	for item: Item in unique_team_items(items): result.append(String(item.id))
	return result

static func owns_global(id: String) -> bool:
	# Informational ownership only. Duplicate physical equipment is permitted.
	return id in owned_ids()
