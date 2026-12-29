class_name ExpeditionServices
extends RefCounted

enum TrainingChoice {RECRUIT, UPGRADE, HEAL, REST, SKIP}

const BENCH_ORIGIN := Vector2(320, 640)
const BENCH_CAPACITY := 10
const RECRUIT = preload("res://custom_nodes/recruit_service.gd")
const PRODUCTS := {
	&"short_sword": {"name": "磨刃护爪", "price": 6, "description": "标准装备 · 攻击力 +12%。", "item": "res://data/items/training_sword.tres"},
	&"vital_charm": {"name": "苇编护甲", "price": 6, "description": "标准装备 · 最大生命 +15%。", "item": "res://data/items/vital_charm.tres"},
	&"swift_ring": {"name": "疾风羽扣", "price": 6, "description": "标准装备 · 攻速 +12%。", "item": "res://data/items/swift_ring.tres"},
	&"gamble": {"name": "幸运硬币", "price": 5, "description": "押 5 金币：50% 返还 10 金币，50% 返还 0。每处酒馆限一次。"},
}


static func prepare_room(room: Room) -> bool:
	if room.rules_version >= 3:
		return preload("res://custom_nodes/expedition_v03.gd").prepare(room)
	if room.type == Room.Type.TREASURE and room.recruit_unit_id == &"":
		var candidates: Array[String] = []
		for entry: Dictionary in RECRUIT.RULES.animals():
			if int(entry.cost) == 3 and RECRUIT.INVENTORY.remaining(String(entry.id)) >= 3:
				candidates.append(String(entry.id))
		if not candidates.is_empty():
			var rng := RandomNumberGenerator.new()
			rng.seed = room.room_seed + 1951
			room.recruit_unit_id = candidates[rng.randi_range(0, candidates.size() - 1)]
			return true
	return false


static func recruit_stats(room: Room) -> UnitStats:
	if RECRUIT.INVENTORY.capacity(String(room.recruit_unit_id)) <= 0:
		return null
	var stats := load("res://data/units/%s.tres" % room.recruit_unit_id).duplicate() as UnitStats
	if not stats or stats.gold_cost != 3: return null
	stats.tier = 2
	stats.team = UnitStats.Team.PLAYER
	return stats


static func empty_bench_slot() -> int:
	var occupied: Array[int] = []
	for info in PlayerStats.current_units_info:
		var position: Variant = info.get("pos")
		if not position is Vector2 or not Rect2(BENCH_ORIGIN, Vector2(640, 64)).has_point(position):
			continue
		occupied.append(floori((position.x - BENCH_ORIGIN.x) / 64.0))
	for index in BENCH_CAPACITY:
		if index not in occupied:
			return index
	return -1


static func item_count() -> int:
	var count := 0
	for info in PlayerStats.bench_items_info:
		if info.get("item") is Item:
			count += 1
	return count


static func upgrade_candidates() -> Array[int]:
	var candidates: Array[int] = []
	for index in PlayerStats.current_units_info.size():
		var stats = PlayerStats.current_units_info[index].get("state")
		if stats is UnitStats and stats.tier < 3 and RECRUIT.INVENTORY.remaining(stats.get_unit_id()) >= RECRUIT.INVENTORY.copies_for_tier(stats.tier) * 2:
			candidates.append(index)
	return candidates


static func training_error(room: Room, choice: int, unit_index := -1) -> String:
	if room.expedition_completed or room.expedition_choice != -1:
		return "本房间的奖励已领取。"
	if choice == TrainingChoice.REST:
		if room.type != Room.Type.CAMPFIRE:
			return "这里不是休息营地。"
	elif room.type != Room.Type.TREASURE:
		return "这里没有训练奖励。"
	match choice:
		TrainingChoice.RECRUIT:
			prepare_room(room)
			var recruit := recruit_stats(room)
			if not recruit or RECRUIT.INVENTORY.remaining(recruit.get_unit_id()) < 3:
				return "本局候选池没有足够的蓝色动物库存（需要3份）。"
			var plan := RECRUIT.plan_purchase(PlayerStats.current_units_info, PlayerStats.bench_items_info, recruit, 2)
			if not plan.error.is_empty(): return plan.error
		TrainingChoice.UPGRADE:
			if unit_index not in upgrade_candidates():
				return "请选择未满三星且库存足够的同伴；升二星需2份，升三星需6份。"
		TrainingChoice.HEAL, TrainingChoice.REST:
			if PlayerStats.hp >= PlayerStats.max_hp:
				return "士气已满。"
		_:
			return "无法选择这项奖励。"
	return ""


static func choose_training(room: Room, choice: int, unit_index := -1) -> Dictionary:
	var error := training_error(room, choice, unit_index)
	if not error.is_empty():
		return {"ok": false, "message": error}
	var message := ""
	match choice:
		TrainingChoice.RECRUIT:
			prepare_room(room)
			var stats := recruit_stats(room)
			if not stats:
				return {"ok": false, "message": "招募奖励不可用。"}
			var plan := RECRUIT.plan_purchase(PlayerStats.current_units_info, PlayerStats.bench_items_info, stats, 2)
			if not plan.error.is_empty() or not RECRUIT.INVENTORY.claim_direct(stats.get_unit_id(), 3):
				return {"ok": false, "message": "招募空间或动物库存已变化，请重新选择。"}
			stats.reset_health()
			stats.reset_mana()
			var party: Array[Dictionary] = []
			for info: Dictionary in plan.party:
				info.erase("source_index")
				party.append(info)
			PlayerStats.current_units_info = party
			PlayerStats.bench_items_info.assign(plan.items)
			message = "二星%s加入了备战席。" % stats.name
		TrainingChoice.UPGRADE:
			var info: Dictionary = PlayerStats.current_units_info[unit_index]
			var stats := info["state"].duplicate() as UnitStats
			if not RECRUIT.INVENTORY.claim_direct(stats.get_unit_id(), RECRUIT.INVENTORY.copies_for_tier(stats.tier) * 2):
				return {"ok": false, "message": "动物库存不足，无法升星。"}
			stats.tier += 1
			stats.reset_health()
			info["state"] = stats
			message = "%s已升为%s星，装备与位置保留。" % [stats.name, stats.tier]
		TrainingChoice.HEAL, TrainingChoice.REST:
			var restored := PlayerStats.heal(preload("res://custom_nodes/expedition_v03.gd").rest_amount())
			message = "休整完毕，恢复了 %d 格士气。" % restored
	room.expedition_choice = choice
	PlayerStats.recruit_changed.emit()
	return {"ok": true, "message": message}


static func purchase_error(room: Room, product: StringName) -> String:
	if room.type != Room.Type.SHOP or room.expedition_completed:
		return "这处酒馆已经打烊。"
	if not PRODUCTS.has(product):
		return "商品不存在。"
	if String(product) in room.shop_purchases or (product == &"gamble" and room.gamble_used):
		return "本房间已购买或使用过。"
	if PlayerStats.gold < int(PRODUCTS[product]["price"]):
		return "金币不足。"
	if PRODUCTS[product].has("item") and item_count() >= preload("res://custom_nodes/combat_loot.gd").saved_storage_capacity(PlayerStats.bench_items_info):
		return "物品备战区已满，无法购买。"
	return ""


static func buy(room: Room, product: StringName) -> Dictionary:
	var error := purchase_error(room, product)
	if not error.is_empty():
		return {"ok": false, "message": error}
	var offer: Dictionary = PRODUCTS[product]
	var item: Item
	if offer.has("item"):
		item = load(offer["item"]).duplicate(true) as Item
		if not item:
			return {"ok": false, "message": "这件装备暂时无法交付。"}
	var message := ""
	PlayerStats.gold -= int(offer["price"])
	match product:
		&"gamble":
			room.gamble_used = true
			room.gamble_won = preload("res://custom_nodes/expedition_random.gd").room_rng(room, "legacy_gamble").randi_range(0, 1) == 1
			if room.gamble_won:
				PlayerStats.gold += 10
			message = "赢了！返还 10 金币，净赚 5 金币。" if room.gamble_won else "这次没有赢，失去 5 金币。"
		_:
			# New equipment takes a free position after saved arrangements are restored.
			PlayerStats.bench_items_info.append({"item": item})
			message = "%s已送到物品备战区，可在下一处战场装备。" % item.name
	var purchases := room.shop_purchases
	purchases.append(String(product))
	room.shop_purchases = purchases
	return {"ok": true, "message": message}
