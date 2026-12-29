extends RefCounted
## Preview and final confirmation share the same physical inventory checks.
const RECRUIT := preload("res://custom_nodes/recruit_service.gd")
const STOCK := preload("res://custom_nodes/recruit_inventory.gd")
const TRAIN := preload("res://custom_nodes/camp_training_rules.gd")
const RUNTIME := preload("res://custom_nodes/adventure_event_runtime.gd")
const ITEMS := preload("res://custom_nodes/adventure_event_items.gd")
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")
const LOOT := preload("res://custom_nodes/combat_loot.gd")

static func owned_units() -> Array:
	var result: Array = []
	for i in PlayerStats.current_units_info.size():
		var info: Dictionary = PlayerStats.current_units_info[i]
		var stats := info.get("state") as UnitStats
		if not stats or stats.team != UnitStats.Team.PLAYER: continue
		if str(info.get("party_id", "")).is_empty(): info.party_id = "event_%s_%d" % [PlayerStats.run_id, stats.get_instance_id()]
		result.append({"index":i, "stats":stats, "party_id":info.party_id, "info":info})
	return result

static func find_unit(party_id: String) -> Dictionary:
	for entry: Dictionary in owned_units():
		if entry.party_id == party_id: return entry
	return {}

static func board_tile(info: Dictionary) -> Vector2i:
	return Vector2i(((Vector2(info.get("pos", Vector2.ZERO)) - BOARD.SAVED_BOARD_ORIGIN) / BOARD.CELL_SIZE).floor())

static func is_deployed(info: Dictionary) -> bool:
	return BOARD.PLAYER_BOUNDS.has_point(board_tile(info))

static func position_label(entry: Dictionary) -> String:
	var info: Dictionary = entry.info
	if is_deployed(info):
		var cell := board_tile(info)
		return "上阵%d列%d排" % [cell.x+1,cell.y-BOARD.PLAYER_FIRST_ROW+1]
	var cell := Vector2i(((Vector2(info.pos)-BOARD.SAVED_BENCH_ORIGIN)/BOARD.CELL_SIZE).floor())
	return "备战席%d" % (cell.x+1)

static func can_exchange(info: Dictionary) -> bool:
	var stats := info.get("state") as UnitStats
	if not stats or stats.tier != 1 or not info.get("items", []).is_empty(): return false
	var cell := Vector2i(((Vector2(info.pos) - BOARD.SAVED_BENCH_ORIGIN) / BOARD.CELL_SIZE).floor())
	return BOARD.BENCH_BOUNDS.has_point(cell) and not TRAIN.is_trained(stats) \
		and stats.permanent_attack == 0 and stats.permanent_power == 0 and stats.permanent_health == 0 and stats.permanent_healing == 0

static func plan_animals(ids: Array, remove_ids: Array = []) -> Dictionary:
	STOCK.ensure_inventory()
	var party: Array[Dictionary] = PlayerStats.current_units_info.duplicate(true)
	var items: Array[Dictionary] = PlayerStats.bench_items_info.duplicate(true)
	var delta := {}
	var tier := 1
	for party_id: String in remove_ids:
		var index := party.find_custom(func(entry): return str(entry.get("party_id", "")) == party_id)
		if index < 0 or not can_exchange(party[index]): return {"error":"只能调换备战席上未培养、未穿装备的一星伙伴。"}
		var old_id := str(party[index].state.get_unit_id())
		delta[old_id] = int(delta.get(old_id, 0)) - 1
		party.remove_at(index)
	for id: String in ids:
		delta[id] = int(delta.get(id, 0)) + 1
	for id: String in delta:
		if STOCK.remaining(id) < int(delta[id]) or STOCK.owned(id) + int(delta[id]) < 0:
			return {"error":"本局可招募的数量不足。"}
	for id: String in ids:
		var fresh := (load("res://data/units/%s.tres" % id) as UnitStats).duplicate() as UnitStats
		fresh.tier = 1
		fresh.personal_training = {}
		fresh.purchase_discount = 0
		var plan := RECRUIT.plan_purchase(party, items, fresh)
		if not str(plan.error).is_empty(): return plan
		party.assign(plan.party)
		items.assign(plan.items)
		for entry: Dictionary in party:
			if entry.source_index == -1:
				if is_deployed(entry): return {"error":"备战席已满，只能接收能直接合成的伙伴。"}
				entry.party_id = "event_%s_%d" % [PlayerStats.run_id, entry.state.get_instance_id()]
			elif entry.state.get_unit_id() == id and plan.merges.any(func(m): return m.survivor == entry.source_index):
				tier = maxi(tier, entry.state.tier)
			entry.erase("source_index")
	return {"error":"", "party":party, "items":items, "delta":delta, "tier":tier}

static func commit_animals(plan: Dictionary) -> void:
	PlayerStats.current_units_info.assign(plan.party)
	PlayerStats.bench_items_info.assign(plan.items)
	for id: String in plan.delta:
		PlayerStats.recruit_state.owned_copies[id] = STOCK.owned(id) + int(plan.delta[id])
	STOCK.validate_offers()
	PlayerStats.recruit_changed.emit()

static func equipment_entries(include_worn := false) -> Array:
	var result: Array = []
	for i in PlayerStats.bench_items_info.size():
		var item := PlayerStats.bench_items_info[i].get("item") as Item
		if item: result.append({"item":item, "index":i, "owner":"storage"})
	if include_worn:
		for unit: Dictionary in owned_units():
			for item: Item in unit.info.get("items", []):
				if item: result.append({"item":item, "owner":unit.party_id})
	return result

static func validate(action: Dictionary) -> String:
	if PlayerStats.gold < int(action.get("cost", 0)): return "还需%d金币。" % (int(action.cost) - PlayerStats.gold)
	if action.has("quest") and PlayerStats.event_progress.get("quests", []).any(func(q): return q.id == action.quest.id):
		return "该约定已接取。"
	if action.has("order") and RUNTIME.has_order(action.order.id):
		return "该战术已生效。"
	if action.has("xp") and PlayerStats.is_max_level(): return "领队等级已满。"
	if action.has("heal") and PlayerStats.hp >= PlayerStats.max_hp: return "士气已满。"
	if action.has("train"):
		var target := find_unit(action.target)
		if target.is_empty() or target.stats.get_unit_id() != action.unit_id: return "受训伙伴已离队。"
		return TRAIN.error(target, action.train)
	if action.has("animals"):
		var plan := plan_animals(action.animals, action.get("remove_units", []))
		if not plan.error.is_empty(): return plan.error
		if plan.tier != action.tier: return "合成结果有变化，请重新选择。"
	var removal: Array = action.get("remove_items", [])
	for slot: Dictionary in removal:
		var index := int(slot.index)
		if index < 0 or index >= PlayerStats.bench_items_info.size(): return "所需装备不在仓库。"
		var item := PlayerStats.bench_items_info[index].get("item") as Item
		if not item or str(item.id) != slot.id: return "材料已变动，请重新选择。"
	if action.has("gear") and PlayerStats.bench_items_info.size() - removal.size() >= LOOT.saved_storage_capacity(PlayerStats.bench_items_info):
		return "装备仓库已满。"
	return ""

static func commit_equipment(action: Dictionary) -> void:
	var indices: Array = action.get("remove_items", []).map(func(slot): return int(slot.index))
	indices.sort()
	indices.reverse()
	for index in indices: PlayerStats.bench_items_info.remove_at(index)
	if action.has("gear"): PlayerStats.bench_items_info.append({"item":ITEMS.create(action.gear)})
