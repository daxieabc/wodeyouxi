extends RefCounted
## Explicit blacksmith recipes for finished equipment; never used by auto-equip.

const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const DIFFICULTY := preload("res://custom_nodes/difficulty_rules.gd")
const GAME_STATE := preload("res://data/game_state/game_state.tres")
const COMBAT_LOOT := preload("res://custom_nodes/combat_loot.gd")
const RECIPES := [
	{"id":"hunter_knife","result":"hunter_knife","sources":["iron_fang","wind_feather"],"fee":2},
	{"id":"storm_clasp","result":"storm_clasp","sources":["wind_feather","bark_shield"],"fee":2},
	{"id":"arcane_lens","result":"arcane_lens","sources":["ember_stone","dusk_cloak"],"fee":2},
	{"id":"thorn_shell","result":"thorn_shell","sources":["reed_vest","bark_shield"],"fee":2},
	{"id":"moon_ward","result":"moon_ward","sources":["dusk_cloak","reed_vest"],"fee":2},
	{"id":"rally_banner","result":"rally_banner","sources":["dawn_bell","iron_fang"],"fee":2},
	{"id":"herb_lantern","result":"herb_lantern","sources":["spring_flask","ember_stone"],"fee":2},
	{"id":"clearwater_pendant","result":"clearwater_pendant","sources":["dawn_bell","spring_flask"],"fee":2},
	{"id":"dawn_edge","result":"dawn_edge","sources":["hunter_knife","moon_ward"],"fee":4},
	{"id":"tempest_pinion","result":"tempest_pinion","sources":["storm_clasp","hunter_knife"],"fee":4},
	{"id":"archmage_crown","result":"archmage_crown","sources":["arcane_lens","moon_ward"],"fee":4},
	{"id":"bastion_heart","result":"bastion_heart","sources":["thorn_shell","moon_ward"],"fee":4},
	{"id":"guardian_standard","result":"guardian_standard","sources":["thorn_shell","rally_banner"],"fee":4},
	{"id":"life_blossom","result":"life_blossom","sources":["herb_lantern","clearwater_pendant"],"fee":4},
	{"id":"eclipse_orb","result":"eclipse_orb","sources":["arcane_lens","clearwater_pendant"],"fee":4},
	{"id":"lionheart_seal","result":"lionheart_seal","sources":["hunter_knife","rally_banner"],"fee":4},
]
static var _committing := false

static func recipes() -> Array:
	return RECIPES.duplicate(true)

static func recipe_for_result(id: String) -> Dictionary:
	for recipe: Dictionary in RECIPES:
		if recipe.result == id: return recipe.duplicate(true)
	return {}

static func recipes_using(id: String) -> Array[Dictionary]:
	var matching: Array[Dictionary] = []
	for recipe: Dictionary in RECIPES:
		if id in recipe.sources: matching.append(recipe.duplicate(true))
	return matching

static func format_recipe(id: String) -> String:
	var recipe := recipe_for_result(id)
	if recipe.is_empty(): return ""
	return "%s + %s · 基础工费 %d 金币" % [GEAR.CATALOG[recipe.sources[0]].name,GEAR.CATALOG[recipe.sources[1]].name,recipe.fee]

static func effective_fee(recipe: Dictionary) -> int:
	return DIFFICULTY.equipment_price(int(recipe.get("fee",0)),PlayerStats.difficulty_level)

static func _room_error(room: Room) -> String:
	if _committing: return "上一笔锻造正在完成。"
	if not room or room.type != Room.Type.SHOP or room.expedition_completed: return "请在酒馆装备商人处合成装备。"
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return "本次远征已经结束。"
	if GAME_STATE.is_battling(): return "战斗中无法锻造。"
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.paused: return "请先返回游戏。"
	if PlayerStats.gambling_active or room.blackjack.get("phase","") == "playing": return "请先结算当前牌局。"
	return ""

static func _loose_indices(id: String) -> Array[int]:
	var equipped: Array = []
	for unit: Dictionary in PlayerStats.current_units_info:
		equipped.append_array(unit.get("items",[]))
	var matching: Array[int] = []
	for index in PlayerStats.bench_items_info.size():
		var item: Variant = PlayerStats.bench_items_info[index].get("item")
		if item is Item and item.id == id and not item in equipped: matching.append(index)
	return matching

static func worn_materials(id: String) -> Array[Dictionary]:
	var matching: Array[Dictionary] = []
	for index in PlayerStats.current_units_info.size():
		var record: Dictionary = PlayerStats.current_units_info[index]
		var stats := record.get("state") as UnitStats
		if not stats: continue
		for item in record.get("items", []):
			if item is Item and str(item.id) == id:
				matching.append({"unit_index":index, "party_id":str(record.get("party_id", "")), "name":stats.name, "tier":stats.tier, "item_token":str(item.get_instance_id()), "id":id, "item":item})
	return matching

static func _first_free_saved_tile(inventory: Array[Dictionary]) -> Vector2i:
	# Mirror Arena's reservation order: keep explicit cells first, then reserve
	# cells for newly bought items that have not yet appeared in a battle scene.
	var capacity := COMBAT_LOOT.saved_storage_capacity(inventory)
	var occupied := {}
	var pending := 0
	for record: Dictionary in inventory:
		var tile: Variant = record.get("tile")
		if tile is Vector2i and tile.x >= 0 and tile.x < 4 and tile.y >= 0 and not occupied.has(tile): occupied[tile] = true
		else: pending += 1
	for _index in pending:
		for slot in capacity:
			var tile := Vector2i(slot % 4, slot / 4)
			if not occupied.has(tile): occupied[tile] = true; break
	# Removing a worn item can expand storage by one eight-cell page, just like
	# the battle inventory. No purchase is required and existing cells stay put.
	for slot in capacity + 8:
		var tile := Vector2i(slot % 4, slot / 4)
		if not occupied.has(tile): return tile
	return Vector2i(-1, -1)

static func unequip_material(room: Room, unit_index: int, item_token: String) -> Dictionary:
	var error := _room_error(room)
	if not error.is_empty(): return {"ok":false, "message":error}
	if unit_index < 0 or unit_index >= PlayerStats.current_units_info.size() or item_token.length() > 32 or not item_token.is_valid_int() or int(item_token) == 0:
		return {"ok":false, "message":"动物或装备已变化，请重新选择材料。"}
	var unit_record: Dictionary = PlayerStats.current_units_info[unit_index]
	var worn: Array = unit_record.get("items", [])
	var item_index := -1
	for index in worn.size():
		if worn[index] is Item and str(worn[index].get_instance_id()) == item_token: item_index = index; break
	if item_index < 0: return {"ok":false, "message":"这件装备已不在该动物身上。"}
	# A physical instance must occur only once in the whole saved inventory.
	# Reject stale/aliased snapshots instead of silently duplicating a material.
	var identities := {}
	var all_items: Array = []
	for record: Dictionary in PlayerStats.current_units_info: all_items.append_array(record.get("items", []))
	for record: Dictionary in PlayerStats.bench_items_info: all_items.append(record.get("item"))
	for candidate in all_items:
		if not candidate is Item or identities.has(candidate.get_instance_id()): return {"ok":false, "message":"装备归属已变化，请重新打开商人界面。"}
		identities[candidate.get_instance_id()] = true
	var item: Item = worn[item_index]
	var next_worn := worn.duplicate()
	next_worn.remove_at(item_index)
	var next_record := unit_record.duplicate()
	next_record.items = next_worn
	var next_party := PlayerStats.current_units_info.duplicate()
	next_party[unit_index] = next_record
	var next_storage := PlayerStats.bench_items_info.duplicate()
	next_storage.append({"item":item, "tile":_first_free_saved_tile(next_storage)})
	_committing = true
	# Copy containers only: keep the physical item, UnitStats, training and
	# permanent growth unchanged. Both ownership arrays publish before returning.
	PlayerStats.current_units_info = next_party
	PlayerStats.bench_items_info = next_storage
	_committing = false
	return {"ok":true, "message":"%s已卸下并放入装备仓库。" % item.name, "item":item}

static func preview(room: Room, recipe_id: String) -> Dictionary:
	var recipe := recipe_for_result(recipe_id)
	if recipe.is_empty(): return {"ok":false,"message":"没有这条装备配方。","materials":[],"token":[],"fee":0}
	var materials: Array[Dictionary] = []
	var indices: Array[int] = []
	var token: Array = []
	var missing := false
	for id: String in recipe.sources:
		var found := _loose_indices(id)
		materials.append({"id":id,"name":GEAR.CATALOG[id].name,"owned":found.size(),"required":1})
		if found.is_empty():
			missing = true
		else:
			var index: int = found[0]
			indices.append(index)
			var record: Dictionary = PlayerStats.bench_items_info[index]
			token.append([index,record.item.get_instance_id(),record.get("tile"),record.get("pos")])
	var fee := effective_fee(recipe)
	var error := _room_error(room)
	if error.is_empty() and missing: error = "未穿戴材料不足；已穿戴装备请先卸下。"
	if error.is_empty() and PlayerStats.gold < fee: error = "金币不足，需要 %d 金币工费。" % fee
	return {"ok":error.is_empty(),"message":error,"recipe":recipe,"materials":materials,"indices":indices,"token":token,"fee":fee,"item":GEAR.create(recipe.result)}

static func craft(room: Room, recipe_id: String, expected_token: Array = []) -> Dictionary:
	# Recompute ownership from the authoritative loose inventory on every click.
	var plan := preview(room,recipe_id)
	if not plan.ok: return {"ok":false,"message":plan.message}
	if not expected_token.is_empty() and expected_token != plan.token:
		return {"ok":false,"message":"材料位置已变化，请重新选择配方。"}
	var first: int = plan.indices[0]
	var second: int = plan.indices[1]
	var output: Item = plan.item
	var result_record: Dictionary = PlayerStats.bench_items_info[first].duplicate()
	result_record.item = output
	var next_inventory: Array[Dictionary] = []
	for index in PlayerStats.bench_items_info.size():
		if index == first: next_inventory.append(result_record)
		elif index != second: next_inventory.append(PlayerStats.bench_items_info[index])
	_committing = true
	# The gold setter emits synchronously: commit inventory first so every
	# observer/checkpoint sees both consumed materials and the unique new item.
	PlayerStats.bench_items_info = next_inventory
	PlayerStats.gold -= int(plan.fee)
	_committing = false
	return {"ok":true,"message":"合成%s，消耗两件材料与 %d 金币。" % [output.name,plan.fee],"item":output}
