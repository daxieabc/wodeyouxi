extends RefCounted

const RULES = preload("res://scenes/roster_selector/roster_rules.gd")
const INVENTORY = preload("res://custom_nodes/recruit_inventory.gd")
const BLESSING = preload("res://custom_nodes/blessing_recruit.gd")
const BATTLEFIELD = preload("res://scenes/arena/battlefield_layout.gd")
const MERGE_LOCATION = preload("res://custom_nodes/unit_merge_location.gd")
const CARD_COUNT := 5
const BENCH_ORIGIN := Vector2(320, 640)
const BENCH_CAPACITY := 10

static func enter_floor(floor_key: String, battle_node_key := "") -> void:
	BLESSING.enter_battle_node(battle_node_key if not battle_node_key.is_empty() else floor_key)
	INVENTORY.ensure_inventory()
	INVENTORY.validate_offers()
	var state := PlayerStats.recruit_state
	if state.get("floor_key", "") == floor_key and state.get("offers", []).size() == CARD_COUNT:
		return
	if state.get("locked", false) and state.get("offers", []).size() == CARD_COUNT:
		state.floor_key = floor_key
		state.locked = false
	else:
		state.floor_key = floor_key
		_generate()
	PlayerStats.recruit_changed.emit()

static func ensure_offers() -> void:
	INVENTORY.ensure_inventory()
	if PlayerStats.recruit_state.get("offers", []).size() != CARD_COUNT:
		if can_reroll():
			enter_floor("0:0")
		else:
			# A first visit to camp cannot secretly roll an initial panel. The
			# formal battle-room entry will supply its floor key and real offers.
			PlayerStats.recruit_state.offers = ["", "", "", "", ""]
			PlayerStats.recruit_state.bought = [false, false, false, false, false]
	INVENTORY.validate_offers()

static func _generate(manual_refresh := false) -> void:
	INVENTORY.ensure_inventory()
	var state := PlayerStats.recruit_state
	if preload("res://custom_nodes/battle_tutorial_rules.gd").active():
		state.offers = ["duck", "crow", "turtle", "", ""]
		state.bought = [false, false, false, false, false]
		state.locked = false
		return
	var rng := RandomNumberGenerator.new()
	if state.has("rng_state"):
		rng.seed = int(state.rng_seed)
		rng.state = int(state.rng_state)
	else:
		rng = preload("res://custom_nodes/expedition_random.gd").rng("recruit")
		state.rng_seed = rng.seed
	var by_cost: Array[Array] = [[], [], [], [], []]
	var available_stock := {}
	var selection_weights := {}
	for entry: Dictionary in RULES.animals():
		var available := INVENTORY.remaining(String(entry.id))
		if available > 0:
			by_cost[int(entry.cost) - 1].append(String(entry.id))
			available_stock[String(entry.id)] = available
			selection_weights[String(entry.id)] = INVENTORY.selection_weight(String(entry.id))
	var offers: Array[String] = []
	for index in CARD_COUNT:
		var weights := PackedFloat32Array(PlayerStats.ROLL_CHANCES[BLESSING.effective_level()])
		for cost in by_cost.size():
			if by_cost[cost].is_empty(): weights[cost] = 0.0
		if weights[0] + weights[1] + weights[2] + weights[3] + weights[4] <= 0.0:
			offers.append("")
			continue
		var cost := rng.rand_weighted(weights)
		var available: Array = by_cost[cost]
		var stock_weights := PackedFloat32Array()
		# Reserve physical copies below, without reducing an eligible animal's
		# original drafted weight after either purchases or another visible offer.
		for id: String in available: stock_weights.append(float(selection_weights[id]))
		var id := String(available[rng.rand_weighted(stock_weights)])
		offers.append(id)
		available_stock[id] -= 1
		if available_stock[id] <= 0: by_cost[cost].erase(id)
	state.offers = offers
	state.bought = [false, false, false, false, false]
	state.locked = false
	state.rng_state = rng.state

static func get_offers() -> Array[UnitStats]:
	ensure_offers()
	var offers: Array[UnitStats] = []
	for id: String in PlayerStats.recruit_state.offers:
		offers.append(null if id.is_empty() else UnitStats.get_template(id))
	return offers

static func is_bought(index: int) -> bool:
	var bought: Array = PlayerStats.recruit_state.get("bought", [])
	return index < 0 or index >= bought.size() or bool(bought[index])

static func mark_bought(index: int) -> bool:
	var offers: Array = PlayerStats.recruit_state.get("offers", [])
	if index < 0 or index >= offers.size() or not INVENTORY.claim_offer(index, String(offers[index])):
		return false
	PlayerStats.recruit_changed.emit()
	return true

static func set_locked(locked: bool) -> void:
	if not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("lock"): return
	if PlayerStats.gambling_active:
		return
	ensure_offers()
	PlayerStats.recruit_state.locked = locked
	PlayerStats.recruit_changed.emit()

static func reroll(force_free := false) -> bool:
	if not can_reroll():
		return false
	if not force_free:
		if PlayerStats.animal_free_refresh:
			PlayerStats.animal_free_refresh = false
		elif PlayerStats.free_rerolls > 0:
			PlayerStats.free_rerolls -= 1
		elif PlayerStats.gold >= reroll_price():
			PlayerStats.gold -= reroll_price()
		else:
			return false
	_generate(true)
	PlayerStats.recruit_changed.emit()
	return true

static func can_reroll() -> bool:
	if not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("refresh"): return false
	var tree := Engine.get_main_loop() as SceneTree
	if not tree or tree.paused or PlayerStats.gambling_active or PlayerStats.run_finished:
		return false
	var phase := load("res://data/game_state/game_state.tres") as GameState
	if phase.current_phase not in [GameState.Phase.PREPARATION, GameState.Phase.BATTLE]:
		return false
	# Phase is shared and may still say PREPARATION on the map. Require a live,
	# visible shop inside the production Arena, not an offboard shop or old view.
	for shop in tree.get_nodes_in_group("battle_recruit_shops"):
		if not is_instance_valid(shop) or shop.is_queued_for_deletion() or not shop.is_visible_in_tree(): continue
		var node: Node = shop.get_parent()
		while node:
			if node.scene_file_path == "res://scenes/arena/arena.tscn":
				if node.is_queued_for_deletion() or not node.is_visible_in_tree(): break
				var reward := node.get_node_or_null("BattleReward") as CanvasItem
				if reward and reward.is_visible_in_tree(): break
				return true
			node = node.get_parent()
	return false

static func reroll_price() -> int:
	if PlayerStats.animal_free_refresh: return 0
	return preload("res://custom_nodes/difficulty_rules.gd").reroll_price(PlayerStats.difficulty_level)

static func grant_animal_refresh() -> void:
	PlayerStats.animal_free_refresh = true
	PlayerStats.animal_refresh_shop = ""
	PlayerStats.recruit_changed.emit()

static func begin_battle_shop(room_key: String) -> void:
	if not PlayerStats.animal_free_refresh: return
	if PlayerStats.animal_refresh_shop.is_empty():
		PlayerStats.animal_refresh_shop = room_key
	elif PlayerStats.animal_refresh_shop != room_key:
		PlayerStats.animal_free_refresh = false
		PlayerStats.animal_refresh_shop = ""

static func purchase_offboard(index: int) -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if PlayerStats.gambling_active or (tree and tree.paused) or is_bought(index):
		return false
	var unit := get_offers()[index]
	var price := BLESSING.purchase_price(unit)
	if not unit or PlayerStats.gold < price or not INVENTORY.can_claim_offer(index, unit.get_unit_id()):
		return false
	var plan := plan_purchase(PlayerStats.current_units_info, PlayerStats.bench_items_info, BLESSING.purchase_copy(unit, price))
	if not plan.error.is_empty():
		return false
	if not INVENTORY.claim_offer(index, unit.get_unit_id()):
		return false
	var party: Array[Dictionary] = []
	var upgraded_tier := 0
	for info: Dictionary in plan.party:
		var source := int(info.get("source_index", -1))
		if source >= 0 and int(info.state.tier) > int(PlayerStats.current_units_info[source].state.tier):
			upgraded_tier = maxi(upgraded_tier, int(info.state.tier))
		info.erase("source_index")
		party.append(info)
	PlayerStats.current_units_info = party
	PlayerStats.bench_items_info.assign(plan.items)
	PlayerStats.gold -= price
	BLESSING.purchased(unit, price)
	PlayerStats.recruit_changed.emit()
	if upgraded_tier >= 2: UISounds.upgrade(upgraded_tier)
	return true

static func plan_purchase(current: Array[Dictionary], current_items: Array[Dictionary], unit: UnitStats, incoming_tier := 1, board_origin := BATTLEFIELD.SAVED_BOARD_ORIGIN, bench_origin := BATTLEFIELD.SAVED_BENCH_ORIGIN, storage_capacity := -1, blocked_board_cells: Array[Vector2i] = [], bench_only := false) -> Dictionary:
	# Work exclusively on copies until all reserve and equipment checks pass.
	var party: Array[Dictionary] = []
	var items: Array[Dictionary] = current_items.duplicate(true)
	var merges: Array[Dictionary] = []
	for index in current.size():
		var source: Dictionary = current[index]
		var copy := source.duplicate()
		copy.state = source.state.duplicate()
		copy.items = source.get("items", []).duplicate()
		copy.source_index = index
		party.append(copy)
	var new_unit: UnitStats = unit.duplicate()
	new_unit.tier = clampi(incoming_tier, 1, 3)
	party.append({"state": new_unit, "pos": Vector2(-1, -1), "items": [], "source_index": -1})
	var item_db := load("res://data/items/item_db.tres") as ItemDB
	var capacity := storage_capacity if storage_capacity >= 0 else preload("res://custom_nodes/combat_loot.gd").saved_storage_capacity(current_items)
	for tier in [1, 2]:
		var matching := party.filter(func(info: Dictionary):
			var in_reserve: bool = info.source_index == -1 or BATTLEFIELD.BENCH_BOUNDS.has_point(Vector2i(((info.pos - bench_origin) / BATTLEFIELD.CELL_SIZE).floor()))
			return info.state.unit_id == new_unit.unit_id and info.state.tier == tier and (not bench_only or in_reserve))
		# Buying into a full reserve first combines the incoming, unequipped copy
		# with an existing pair, retaining an existing location as the survivor.
		if bench_only and matching.size() >= 3:
			for info: Dictionary in matching:
				if info.source_index == -1:
					matching.erase(info)
					matching.insert(2, info)
					break
		while matching.size() >= 3:
			var positions := matching.slice(0, 3).map(func(info: Dictionary): return info.pos)
			var bench_rect := Rect2(bench_origin, Vector2(BATTLEFIELD.BENCH_BOUNDS.size) * BATTLEFIELD.CELL_SIZE)
			var preferred := MERGE_LOCATION.preferred_index(positions, bench_rect)
			matching.push_front(matching.pop_at(preferred))
			var survivor: Dictionary = matching[0]
			var upgraded: UnitStats = survivor.state.duplicate()
			upgraded.tier += 1
			var overflow: Array[Dictionary] = []
			var equipped: Array[Item] = []
			equipped.assign(survivor.items)
			for consumed: Dictionary in [matching[1], matching[2]]:
				upgraded.permanent_attack += consumed.state.permanent_attack
				upgraded.permanent_health += consumed.state.permanent_health
				upgraded.permanent_healing += consumed.state.permanent_healing
				upgraded.permanent_power += consumed.state.permanent_power
				upgraded.purchase_discount += consumed.state.purchase_discount
				upgraded.merge_personal_training(consumed.state)
				for item: Item in consumed.items:
					if not item:
						continue
					var recipe := item_db.get_recipe_for_new_item(equipped, item)
					if recipe and recipe.result:
						var index := Item.find_item(equipped, recipe.get_other_source_item(item))
						equipped[index] = recipe.result.duplicate(true)
					elif equipped.size() < ItemHandler.get_item_limit(upgraded):
						equipped.append(item)
					else:
						overflow.append({"item": item})
			if not overflow.is_empty() and items.size() + overflow.size() > capacity:
				if not bench_only: return {"error": "装备区已满，无法接收合成后溢出的装备。"}
				# An optional cascade must not block a legal reserve purchase. Keep
				# these stars and their relics until storage space becomes available.
				matching = matching.slice(3)
				continue
			survivor.state = upgraded
			merges.append({"survivor":int(survivor.source_index),"consumed":[int(matching[1].source_index),int(matching[2].source_index)]})
			for consumed: Dictionary in [matching[1], matching[2]]:
				party.erase(consumed)
			items.append_array(overflow)
			survivor.items = equipped
			matching = matching.slice(3)
	for info: Dictionary in party:
		if info.source_index != -1:
			continue
		var position := first_free_position(party, board_origin, bench_origin, info.state.footprint, blocked_board_cells, bench_only)
		if position == Vector2(-1, -1):
			if bench_only: return {"error": "备战席已满，该动物无法在备战席合成。"}
			return {"error": "候补席和己方棋盘均已满，需要腾出位置或凑成三合一。"}
		info.pos = position
	return {"error": "", "party": party, "items": items, "merges": merges}

static func first_free_position(party: Array[Dictionary], board_origin := BATTLEFIELD.SAVED_BOARD_ORIGIN, bench_origin := BATTLEFIELD.SAVED_BENCH_ORIGIN, footprint := Vector2i.ONE, blocked_board_cells: Array[Vector2i] = [], bench_only := false) -> Vector2:
	# Offboard purchases use canonical save coordinates; a live transaction
	# supplies the current arena origins. Both use only the friendly 8x3 half.
	var occupied: Array[Array] = [[], []]
	var cultivation_path := "res://custom_nodes/blessing_cultivation.gd"
	if ResourceLoader.exists(cultivation_path):
		var cultivation = load(cultivation_path)
		occupied[0].append_array(cultivation.reserved_bench_cells())
	var bounds: Array[Rect2i] = [BATTLEFIELD.BENCH_BOUNDS, BATTLEFIELD.PLAYER_BOUNDS]
	var origins: Array[Vector2] = [bench_origin, board_origin]
	for info: Dictionary in party:
		var position: Vector2 = info.get("pos", Vector2(-1, -1))
		var stats := info.get("state") as UnitStats
		if not stats or position == Vector2(-1, -1): continue
		for area in 2:
			var anchor := Vector2i(((position - origins[area]) / BATTLEFIELD.CELL_SIZE).floor())
			if not bounds[area].has_point(anchor): continue
			for y in maxi(1, stats.footprint.y):
				for x in maxi(1, stats.footprint.x):
					occupied[area].append(anchor + Vector2i(x, y))
			break
	footprint = footprint.max(Vector2i.ONE)
	for area in (1 if bench_only else 2):
		for y in range(bounds[area].position.y, bounds[area].end.y - footprint.y + 1):
			for x in range(bounds[area].position.x, bounds[area].end.x - footprint.x + 1):
				var anchor := Vector2i(x, y)
				var free := true
				for fy in footprint.y:
					for fx in footprint.x:
						var cell := anchor + Vector2i(fx, fy)
						if occupied[area].has(cell) or (area == 1 and blocked_board_cells.has(cell)): free = false
				if free: return origins[area] + Vector2(anchor) * BATTLEFIELD.CELL_SIZE
	return Vector2(-1, -1)
