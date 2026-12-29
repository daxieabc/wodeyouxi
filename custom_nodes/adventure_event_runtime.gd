extends RefCounted
## Evaluate opening deployment once. Replaying a saved settlement cannot advance
## contracts, consume a second order charge or pay equipment income twice.
const CHAPTERS := preload("res://data/campaign/chapter_data.gd")
const SPECIES := preload("res://data/roster/animal_species.gd")
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")
const BATTLE_LIMIT := 60.0
const ORDER_BATTLES := 3
const CONTRACT_BATTLES := 2
const CONTRACT_GOLD := 7
const TRIAL_GOLD := 10
const DRILL_GOLD := 7
const TREASURE_GOLD := 9
const ORDERS := {
	"front": ["前排坚守", "第一排伙伴护甲和魔抗各+8"],
	"back": ["后排齐射", "最后一排伙伴攻速+15%"],
	"solo": ["散兵突进", "上下左右没有友军的伙伴攻击力+15%、法强+15"],
	"close": ["并肩防守", "上下左右有友军的伙伴护甲和魔抗各+6"],
	"equipped": ["披挂上阵", "携带装备的伙伴最大生命+12%"],
	"kinship": ["族群呼应", "已激活族群的成员攻速+12%"],
}
const CONTRACTS := {
	"stars": ["双星领队", "上阵至少2只二星或三星伙伴"],
	"families": ["两族同行", "同时激活至少2个族群"],
	"line": ["列队出发", "同一横排上阵至少3只伙伴"],
	"spread": ["分散站位", "上阵至少3只伙伴，所有伙伴上下左右都没有友军"],
	"kit": ["整装待发", "至少2只上阵伙伴各带装备"],
	"stars_trial": ["双星纵队", "同一列有至少2只二星或三星伙伴"],
	"families_trial": ["两翼联军", "激活至少2个族群，最左列和最右列均有伙伴"],
	"line_trial": ["一字长阵", "第一排至少3只伙伴，且占据该排两端"],
	"spread_trial": ["疏阵远射", "最后一排至少3只伙伴，全队上下左右互不相邻"],
	"kit_trial": ["披甲先锋", "第一排两端各有1只携带装备的伙伴"],
}

static func order(id: String) -> Dictionary:
	if not ORDERS.has(id): return {}
	var rule: Array = ORDERS[id]
	return {"id": id, "label": rule[0], "remaining": ORDER_BATTLES,
		"description": "接下来%d战按开战站位判定，%s。" % [ORDER_BATTLES, rule[1]]}

static func has_order(id: String) -> bool:
	for effect: Dictionary in PlayerStats.event_progress.get("effects", []):
		if effect.id == id and _active(effect): return true
	return false

static func contract(id: String) -> Dictionary:
	if not CONTRACTS.has(id): return {}
	var rule: Array = CONTRACTS[id]
	var trial := id.ends_with("_trial")
	var gold := TRIAL_GOLD if trial else CONTRACT_GOLD
	var detail := "%d战内，开战时%s并赢下该战，可领%d金币。" if trial else "接下来%d战内，任一场开战时%s。无论胜负，战后可领%d金币。"
	return {"id": id, "label": rule[0], "remaining": CONTRACT_BATTLES,
		"description": detail % [CONTRACT_BATTLES, rule[1], gold],
		"reward": {"gold": gold}, "ready": false, "claimed": false}

static func settlement_id(room: Room) -> String:
	return "%d:%d:%d:%d:event:%d" % [room.chapter_index, room.row, room.column, room.battle_retry_count, int(room.event_state.get("battle_serial", 0))]

static func is_dummy(room: Room) -> bool:
	return room != null and not room.event_state.get("dummy", {}).is_empty()

static func battle_limit(room: Room) -> float:
	return float(room.event_state.get("dummy", {}).get("seconds", BATTLE_LIMIT)) if room else BATTLE_LIMIT

static func _piece_key(actor, tile: Vector2i) -> String:
	var id := str(actor.get_meta("party_id", ""))
	return id if not id.is_empty() else "%d,%d" % [tile.x, tile.y]

# Use the live grid for a preview and the battle actors' locked deployment for
# the actual opening. Do not use bench pieces, eventual summons or saved positions.
static func _formation(positions: Dictionary) -> Dictionary:
	var units: Array = []
	var acorn := false
	for actor in positions:
		var equipped := false
		for item: Item in actor.item_handler.equipped_items:
			if not item: continue
			equipped = true
			if item.id == &"event_harvest_acorn": acorn = true
		var tile: Vector2i = positions[actor]
		units.append({"key":_piece_key(actor, tile), "tile":tile, "id":actor.stats.get_unit_id(), "tier":actor.stats.tier, "equipped":equipped})
	var opening := formation_checks(units)
	opening.acorn = acorn
	return opening

# Offers use the saved board only to skip objectives already met. Settlement
# always recomputes the same conditions from the actual opening deployment.
static func formation_checks(units: Array) -> Dictionary:
	var ids: Array[String] = []
	var occupied: Array[Vector2i] = []
	for unit: Dictionary in units:
		ids.append(unit.id)
		occupied.append(unit.tile)
	var families := SPECIES.active_species_for_ids(ids)
	var targets := {"front": [], "back": [], "solo": [], "close": [], "equipped": [], "kinship": []}
	var row_counts := {}
	var stars := 0
	var veteran_columns := {}
	var flanks := {}
	var corners := {}
	for unit: Dictionary in units:
		var tile: Vector2i = unit.tile
		var key: String = unit.key
		if tile.y == BOARD.PLAYER_FIRST_ROW: targets.front.append(key)
		if tile.y == BOARD.ROWS - 1: targets.back.append(key)
		row_counts[tile.y] = int(row_counts.get(tile.y, 0)) + 1
		if unit.tier >= 2:
			stars += 1
			veteran_columns[tile.x] = int(veteran_columns.get(tile.x, 0)) + 1
		if tile.x == 0 or tile.x == BOARD.COLUMNS - 1:
			flanks[tile.x] = true
			if tile.y == BOARD.PLAYER_FIRST_ROW: corners[tile.x] = unit.equipped
		var adjacent := false
		for offset: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if tile + offset in occupied:
				adjacent = true
				break
		targets["close" if adjacent else "solo"].append(key)
		if unit.equipped: targets.equipped.append(key)
		for family: Dictionary in families:
			if unit.id in family.required_ids:
				targets.kinship.append(key)
				break
	var fulfilled := {
		"stars": stars >= 2, "families": families.size() >= 2,
		"line": row_counts.values().any(func(count): return count >= 3),
		"spread": units.size() >= 3 and targets.close.is_empty(),
		"kit": targets.equipped.size() >= 2,
		"stars_trial": veteran_columns.values().any(func(count): return count >= 2),
		"families_trial": families.size() >= 2 and flanks.size() == 2,
		"line_trial": targets.front.size() >= 3 and corners.size() == 2,
		"spread_trial": targets.back.size() >= 3 and targets.close.is_empty(),
		"kit_trial": corners.size() == 2 and not corners.values().has(false),
	}
	return {"targets": targets, "fulfilled": fulfilled}

static func _apply_order(actor, id: String) -> void:
	var source := "event_" + id
	match id:
		"front", "close":
			var bonus := 8.0 if id == "front" else 6.0
			actor.effects.add_modifier(Modifier.Type.UNIT_ARMOR, bonus, false, source + "_armor")
			actor.effects.add_modifier(Modifier.Type.UNIT_MAGICRESIST, bonus, false, source + "_resist")
		"back", "kinship":
			actor.effects.add_modifier(Modifier.Type.UNIT_ATKSPEED, 0.15 if id == "back" else 0.12, true, source)
		"solo":
			actor.effects.add_modifier(Modifier.Type.UNIT_AD, 0.15, true, source + "_attack")
			actor.effects.add_modifier(Modifier.Type.UNIT_AP, 15.0, false, source + "_power")
		"equipped":
			actor.effects.add_modifier(Modifier.Type.UNIT_MAXHEALTH, 0.12, true, source)

static func _active(offer: Dictionary) -> bool:
	return int(offer.get("remaining", 0)) > 0 and not offer.get("ready", false) and not offer.get("claimed", false)

static func begin_battle(room: Room, players: Array, enemies: Array, key: String) -> Dictionary:
	if not room: return {}
	if is_dummy(room):
		for actor in enemies:
			actor.set_meta("event_dummy", true)
			actor.stats.counter_skills_enabled = false
			actor.stats.ability = null
			actor.stats.max_mana = 0
			actor.stats.mana = 0
			actor.unit_ai.enabled = false
		return {}
	if key.is_empty(): key = settlement_id(room)
	var progress: Dictionary = PlayerStats.event_progress
	var receipts: Dictionary = progress.get("battle_receipts", {})
	var receipt: Dictionary = receipts.get(key, {})
	if receipt.get("settled", false): return {}
	var positions := {}
	for actor in players:
		if not is_instance_valid(actor): continue
		var tile: Vector2i = actor.get_meta("deployment_tile", Vector2i(-1,-1))
		if BOARD.PLAYER_BOUNDS.has_point(tile): positions[actor] = tile
	if receipt.is_empty():
		room.event_state.erase("contract_note")
		var opening := _formation(positions)
		receipt = {"targets": {}, "checks": {}, "acorn": opening.acorn, "settled": false}
		for effect: Dictionary in progress.get("effects", []):
			if _active(effect) and ORDERS.has(effect.id):
				receipt.targets[effect.id] = opening.targets[effect.id]
		for quest: Dictionary in progress.get("quests", []):
			if _active(quest) and CONTRACTS.has(quest.id):
				receipt.checks[quest.id] = opening.fulfilled[quest.id]
		receipts[key] = receipt
		progress["battle_receipts"] = receipts
	for actor in positions:
		var target := _piece_key(actor, positions[actor])
		for id: String in receipt.targets:
			if target in receipt.targets[id]: _apply_order(actor, id)
	return receipt

static func finish_battle(room: Room, won: bool, key: String) -> Dictionary:
	if not room or is_dummy(room): return {}
	if key.is_empty(): key = settlement_id(room)
	var progress: Dictionary = PlayerStats.event_progress
	var receipt: Dictionary = progress.get("battle_receipts", {}).get(key, {})
	if receipt.is_empty() or receipt.get("settled", false): return {}
	receipt.settled = true
	var result := {"gold": 0, "ready": [], "expired": []}
	var effects: Array = progress.get("effects", [])
	for effect: Dictionary in effects:
		if receipt.targets.has(effect.id) and _active(effect):
			effect.remaining = int(effect.remaining) - 1
	progress["effects"] = effects.filter(_active)
	var updates: Array[String] = []
	for quest: Dictionary in progress.get("quests", []):
		if not _active(quest) or not receipt.checks.has(quest.id): continue
		quest.remaining = int(quest.remaining) - 1
		if receipt.checks[quest.id] and (won or not str(quest.id).ends_with("_trial")):
			quest.ready = true
			result.ready.append(quest.label)
			updates.append("%s达成，可领%d金币" % [quest.label, quest.reward.gold])
		elif quest.remaining == 0:
			quest.expired = true
			result.expired.append(quest.label)
			updates.append("%s已到期" % quest.label)
		else:
			updates.append("%s未达成，还剩%d战" % [quest.label, quest.remaining])
	if not updates.is_empty():
		room.event_state["contract_note"] = "\n".join(updates)
		result["contract_note"] = room.event_state.contract_note
	if won and PlayerStats.hp > 0:
		if receipt.acorn: result.gold += 1
		if int(room.event_state.get("treasure_bonus", 0)) > 0 and not room.event_state.get("treasure_claimed", false):
			result.gold += int(room.event_state.treasure_bonus)
			room.event_state["treasure_claimed"] = true
		if result.gold > 0: PlayerStats.gold += int(result.gold)
	return result

static func pending_options() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest: Dictionary in PlayerStats.event_progress.get("quests", []):
		if quest.get("ready", false) and not quest.get("claimed", false):
			result.append({"id": "pending:" + str(quest.id), "label": "%s · 领取%d金币" % [quest.label, quest.reward.gold],
				"reward": quest.reward.duplicate(true), "enabled": true, "detail": str(quest.description)})
	return result

static func claim_pending(id: String, selection: Dictionary = {}) -> Dictionary:
	return load("res://custom_nodes/adventure_event_service.gd").claim_pending(id, selection)

static func status_summary(grid: UnitGrid = null, include_ready := true) -> Array[String]:
	var result: Array[String] = []
	var positions := {}
	if grid:
		for tile: Vector2i in grid.get_all_occupied_tiles():
			var actor = grid.units[tile]
			if BOARD.PLAYER_BOUNDS.has_point(tile) and is_instance_valid(actor) and not actor.is_queued_for_deletion():
				positions[actor] = tile
	var opening := _formation(positions) if grid else {}
	for quest: Dictionary in PlayerStats.event_progress.get("quests", []):
		if quest.get("claimed", false): continue
		if quest.get("ready", false) and include_ready:
			result.append("%s已达成 · 可领%d金币" % [quest.label, quest.reward.gold])
		elif _active(quest) and CONTRACTS.has(quest.id):
			var check := ""
			if grid: check = "已满足" if opening.fulfilled[quest.id] else "未满足"
			var condition: String = CONTRACTS[quest.id][1]
			if str(quest.id).ends_with("_trial"):
				if grid and opening.fulfilled[quest.id]: check = "布阵就绪"
				condition = "%s并获胜" % condition
			result.append("%s%s · 剩%d战 · %s" % [quest.label, check, quest.remaining, condition])
	for effect: Dictionary in PlayerStats.event_progress.get("effects", []):
		if not _active(effect) or not ORDERS.has(effect.id): continue
		var count := " · %d只受益" % opening.targets[effect.id].size() if grid else ""
		result.append("%s%s · 剩%d战 · %s" % [effect.label, count, effect.remaining, ORDERS[effect.id][1]])
	if PlayerStats.event_progress.get("lantern_key", false): result.append("灯钥 · 墓地首个事件可找到猫头鹰学者")
	if PlayerStats.event_progress.get("treasure_map", false): result.append("獾王的护运图 · 下一幕可选强化战，胜利额外%d金币" % TREASURE_GOLD)
	return result

static func forced_event_for_chapter(chapter: int) -> String:
	return "owl_council" if chapter == 2 and PlayerStats.event_progress.get("lantern_key", false) else ""

static func prepare_event_room(room: Room) -> void:
	if not room or room.type != Room.Type.EVENT or not room.event_state.is_empty(): return
	var forced := forced_event_for_chapter(room.chapter_index)
	if forced.is_empty() and room.event_kind == "owl_council": room.event_kind = ""
	if not forced.is_empty():
		room.event_kind = forced
		# The event service owns preparation and all rewards. Setting event_kind
		# here makes the first actually visited event independent of route choice.

static func install_scholar_route(data: Array[Array], chapter: int) -> bool:
	if chapter != 2 or not PlayerStats.event_progress.get("lantern_key", false) or data.size() < 3: return false
	var opening: Room
	for room: Room in data[0]:
		if not room.next_rooms.is_empty(): opening = room; break
	if not opening: return false
	for target: Room in opening.next_rooms:
		if int(target.event_state.get("treasure_bonus", 0)) > 0:
			# Keep the optional treasure battle intact. Its first following event
			# still fulfils the key promise on every continuation of this branch.
			for after_treasure: Room in target.next_rooms:
				after_treasure.type = Room.Type.EVENT
				after_treasure.event_kind = "owl_council"
		else:
			target.type = Room.Type.EVENT
			target.event_kind = "owl_council"
	return true

static func install_treasure_route(data: Array[Array], chapter: int) -> bool:
	var progress: Dictionary = PlayerStats.event_progress
	if not progress.get("treasure_map", false) or chapter <= int(progress.get("treasure_map_chapter", chapter - 1)) or data.size() < 3: return false
	# The generated first fork has multiple destinations reachable from the sole
	# opening room. Mark one existing branch; every other branch stays optional.
	var opening: Room
	for room: Room in data[0]:
		if not room.next_rooms.is_empty(): opening = room; break
	if not opening or opening.next_rooms.size() < 2: return false
	var target: Room = opening.next_rooms[0]
	target.type = Room.Type.MONSTER
	target.event_state = {"treasure_bonus": TREASURE_GOLD}
	target.battle_stats = CHAPTERS.make_room_encounter(target, 99)
	target.battle_stats.encounter_locked = true
	target.battle_stats.encounter_name = "獾王秘藏守卫"
	for enemy: UnitStats in target.battle_stats.enemies:
		for index in enemy.max_health.size(): enemy.max_health[index] = roundi(enemy.max_health[index] * 1.2)
		for index in enemy.attack_damage.size(): enemy.attack_damage[index] = roundi(enemy.attack_damage[index] * 1.1)
	progress["treasure_map"] = false
	progress["treasure_destination"] = "%d:%d:%d" % [chapter, target.row, target.column]
	return true
