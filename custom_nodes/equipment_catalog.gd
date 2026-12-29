extends RefCounted
## Shared equipment definitions for merchant, forge, combat and field guide.
const GRADE_NAMES := ["基础", "进阶", "核心"]
const GRADE_COLORS := [Color("749e78"), Color("658cba"), Color("c09447")]
const CATALOG := {
	"iron_fang": {"name":"铁牙护爪","grade":0,"category":"physical","price":4,"stats":[[3,0.12,true]],"description":"攻击力+12%。"},
	"wind_feather": {"name":"轻风羽扣","grade":0,"category":"physical","price":4,"stats":[[2,0.12,true]],"description":"攻速+12%。"},
	"ember_stone": {"name":"火种晶石","grade":0,"category":"support","price":5,"stats":[[4,12,false]],"description":"法术强度+12。"},
	"reed_vest": {"name":"苇叶软甲","grade":0,"category":"defense","price":5,"stats":[[0,0.15,true]],"description":"最大生命+15%。"},
	"bark_shield": {"name":"橡木圆盾","grade":0,"category":"defense","price":5,"stats":[[5,8,false]],"description":"护甲+8。"},
	"dusk_cloak": {"name":"夜色斗篷","grade":0,"category":"defense","price":5,"stats":[[6,8,false]],"description":"魔抗+8。"},
	"dawn_bell": {"name":"晨光铃","grade":0,"category":"support","price":6,"stats":[],"effect":{"opening_shield":0.08,"duration":5.0},"description":"全队获得各自8%最大生命护盾，持续5秒，每战一次。同名不叠加。"},
	"spring_flask": {"name":"回春药壶","grade":0,"category":"support","price":6,"stats":[[0,0.08,true]],"effect":{"self_heal":0.04,"period":5.0},"description":"最大生命+8%；每5秒恢复自身4%最大生命。"},
	"hunter_knife": {"name":"饮血猎刃","grade":1,"category":"physical","price":12,"stats":[[3,0.18,true],[2,0.08,true]],"description":"攻击力+18%、攻速+8%；普攻实际生命伤害的15%转为自身治疗。","effect":{"lifesteal":0.15}},
	"storm_clasp": {"name":"连雷护手","grade":1,"category":"physical","price":13,"stats":[[2,0.18,true],[5,4,false]],"description":"攻速+18%、护甲+4；每第4次普攻命中，对附近另一敌人造成60%本次普攻伤害的魔法伤害。","effect":{"chain_every":4,"chain_ratio":0.6,"chain_radius":144.0}},
	"arcane_lens": {"name":"潮汐透镜","grade":1,"category":"support","price":14,"stats":[[4,20,false],[6,5,false]],"description":"法强+20、魔抗+5；每秒额外回复2法力。","effect":{"mana_regen":2.0}},
	"thorn_shell": {"name":"荆棘甲","grade":1,"category":"defense","price":14,"stats":[[0,0.18,true],[5,8,false]],"description":"最大生命+18%、护甲+8；受普攻命中时反弹6点魔法伤害，远程攻击反弹3点。反伤不触发反伤。","effect":{"reflect":6.0,"reflect_ranged_ratio":0.5}},
	"moon_ward": {"name":"清心月符","grade":1,"category":"defense","price":14,"stats":[[6,12,false],[0,0.1,true]],"description":"魔抗+12、最大生命+10%；生命首次低于35%时净化自身，并免疫控制3秒，每战一次。","effect":{"panic_cleanse":true,"threshold":0.35,"control_immunity":3.0}},
	"rally_banner": {"name":"猎群战旗","grade":1,"category":"support","price":14,"stats":[],"effect":{"team_stats":[[3,0.08,true]]},"description":"全队攻击力+8%。同名不叠加。"},
	"herb_lantern": {"name":"萤草灯","grade":1,"category":"support","price":15,"stats":[],"effect":{"heal":0.08,"targets":1,"period":6.0},"description":"每6秒治疗生命比例最低的一名友军，恢复目标8%最大生命。同名不叠加。"},
	"clearwater_pendant": {"name":"净流挂坠","grade":1,"category":"support","price":16,"stats":[],"effect":{"cleanse":true,"targets":2,"period":8.0},"description":"每8秒净化最多两名有负面状态的友军。同名不叠加。"},
	"dawn_edge": {"name":"破晓守誓刃","grade":2,"category":"physical","price":32,"stats":[[3,0.35,true],[2,0.12,true]],"effect":{"last_stand":0.2,"threshold":0.35,"duration":5.0,"lifesteal":0.2},"description":"攻击力+35%、攻速+12%；普攻吸血20%。生命首次低于35%时获得20%最大生命护盾，持续5秒，每战一次。"},
	"tempest_pinion": {"name":"闪跃翼刃","grade":2,"category":"physical","price":31,"stats":[[2,0.2,true]],"effect":{"blink":true,"blink_haste":0.35,"blink_duration":4.0},"description":"攻速+20%；首次穿戴时闪跃到最远敌人附近的空格，额外攻速+35%，持续4秒，每战一次。"},
	"archmage_crown": {"name":"星辉法冠","grade":2,"category":"support","price":34,"stats":[[4,40,false],[0,0.2,true]],"description":"法强+40、最大生命+20%；每秒额外回复3法力。","effect":{"mana_regen":3.0}},
	"bastion_heart": {"name":"磐石之心","grade":2,"category":"defense","price":34,"stats":[[0,0.3,true],[5,18,false]],"description":"最大生命+30%、护甲+18；每次受到伤害减少4点，至少受到1点。","effect":{"flat_reduction":4.0}},
	"guardian_standard": {"name":"守望旌旗","grade":2,"category":"defense","price":34,"stats":[],"effect":{"team_stats":[[5,5,false],[6,5,false]]},"description":"全队护甲与魔抗+5。同名不叠加。"},
	"life_blossom": {"name":"春生花冠","grade":2,"category":"support","price":37,"stats":[],"effect":{"team_stats":[[0,0.12,true]],"heal":0.04,"targets":1,"period":5.0},"description":"全队最大生命+12%；每5秒治疗生命比例最低的一名友军，恢复目标4%最大生命。同名不叠加。"},
	"eclipse_orb": {"name":"蚀月法球","grade":2,"category":"support","price":36,"stats":[],"effect":{"shred":0.1},"description":"所有敌人魔抗降低10%；新出现的敌人也受影响。同名不叠加。"},
	"lionheart_seal": {"name":"雄狮战印","grade":2,"category":"physical","price":32,"stats":[],"effect":{"team_stats":[[3,0.05,true],[2,0.08,true]]},"description":"全队攻击力+5%、攻速+8%。同名不叠加。"},
}
const LEGACY_IDS := {
	"training_sword":"iron_fang", "sword":"iron_fang", "vital_charm":"reed_vest", "swift_ring":"wind_feather", "gloves":"wind_feather", "ring":"ember_stone", "ring_ring":"arcane_lens",
	"tavern_claw_0":"iron_fang", "tavern_claw_1":"hunter_knife", "tavern_feather_0":"wind_feather", "tavern_feather_1":"storm_clasp", "tavern_amulet_0":"ember_stone", "tavern_amulet_1":"arcane_lens", "tavern_shell_0":"reed_vest", "tavern_shell_1":"thorn_shell", "tavern_ward_0":"bark_shield", "tavern_ward_1":"moon_ward",
}

static func is_global(id: String) -> bool:
	return String(LEGACY_IDS.get(id, id)) in Item.GLOBAL_IDS

## Only request preview textures for transient UI entries. Persisted items must
## keep the external icon path so a save never embeds the shared preview atlas.
static func create(id: String, preview := false) -> Item:
	var resolved: String = LEGACY_IDS.get(id, id)
	if not CATALOG.has(resolved): return null
	var definition: Dictionary = CATALOG[resolved]
	var item := Item.new()
	item.id = StringName(resolved)
	item.name = definition.name
	item.grade = definition.grade
	item.scope = "global" if is_global(resolved) else "unit"
	item.description = "%s装备 · %s\n%s" % [GRADE_NAMES[item.grade], "全队效果" if item.is_team_equipment() else "单体效果", definition.description]
	if preview:
		item.sprite_texture = preload("res://data/roster/unit_portraits.gd").get_equipment_preview(resolved)
	if item.sprite_texture == null:
		item.sprite_texture = load("res://assets/equipment/icons/%s.tres" % resolved)
	item.effect_data = definition.get("effect", {}).duplicate(true)
	for stat in definition.stats:
		var value := ModifierValue.from_amount(float(stat[1]), bool(stat[2]))
		item.modifiers[stat[0]] = value
	return item

static func make_offer(id: String) -> Dictionary:
	var definition: Dictionary = CATALOG[id]
	var price: int = definition.price
	price = preload("res://custom_nodes/difficulty_rules.gd").equipment_price(price, PlayerStats.difficulty_level)
	return {"id":id,"base":id,"kind":"equipment","grade":definition.grade,"price":price,"price_version":2,"sold":false}

static func _pick(chapter: int, rng: RandomNumberGenerator, excluded: Array, category: String = "any", elite := false, boss := false) -> String:
	var roll := rng.randf()
	var probabilities: Array = [[0.85,0.15,0.0],[0.30,0.60,0.10],[0.10,0.55,0.35]][clampi(chapter,0,2)]
	if elite: probabilities = [[0.30,0.70,0.0],[0.05,0.65,0.30],[0.0,0.35,0.65]][clampi(chapter,0,2)]
	var grade := 0 if roll < probabilities[0] else 1 if roll < probabilities[0] + probabilities[1] else 2
	if boss: grade = 2 if chapter >= 2 else maxi(1, grade)
	var available: Array = CATALOG.keys().filter(func(id): return id not in excluded)
	var options: Array = available.filter(func(id): return CATALOG[id].grade == grade and (category == "any" or CATALOG[id].category == category))
	if options.is_empty(): options = available.filter(func(id): return CATALOG[id].grade == grade)
	if options.is_empty(): options = available.filter(func(id): return not boss or CATALOG[id].grade >= 1)
	if options.is_empty(): return ""
	return options[rng.randi_range(0,options.size()-1)]

static func tavern_offers(chapter: int, rng: RandomNumberGenerator, existing: Array = []) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	var chosen: Array = []
	for offer: Dictionary in existing:
		if offer.get("kind") == "equipment": chosen.append(offer.get("id", ""))
	var categories := ["physical", "defense", "support", "any", "any", "any"]
	for index in range(chosen.size(), categories.size()):
		var category: String = categories[index]
		var materials: Array = CATALOG.keys().filter(func(key): return key not in chosen and CATALOG[key].grade == 0 and CATALOG[key].category == category)
		var id: String = materials[rng.randi_range(0,materials.size()-1)] if index < 3 and not materials.is_empty() else _pick(chapter,rng,chosen,category)
		if id.is_empty(): break
		chosen.append(id)
		offers.append(make_offer(id))
	return offers

static func loot_offer(chapter: int, rng: RandomNumberGenerator, boss := false) -> Dictionary:
	var id := _pick(chapter,rng,[],"any",true,boss)
	return make_offer(id) if not id.is_empty() else {}

static func from_offer(offer: Dictionary, preview := false) -> Item:
	var id: String = offer.get("id", "")
	if CATALOG.has(id): return create(id, preview)
	return create("tavern_%s_%d" % [offer.get("base", "claw"), int(offer.get("grade", 0))], preview)

static func migrate_item(item: Item) -> Item:
	if item and LEGACY_IDS.has(String(item.id)):
		var replacement := create(LEGACY_IDS[String(item.id)])
		replacement.equip_index = item.equip_index
		return replacement
	if item and CATALOG.has(String(item.id)):
		# Embedded current-ID items retain their identity and effects while receiving current art.
		item.scope = "global" if is_global(String(item.id)) else "unit"
		item.description = create(String(item.id)).description
		item.sprite_texture = load("res://assets/equipment/icons/%s.tres" % item.id)
	return item

static func migrate_player_inventory() -> void:
	# Refresh physical item data in place; wearing and storage are never redirected.
	for info: Dictionary in PlayerStats.current_units_info:
		var retained: Array[Item] = []
		for item in info.get("items", []):
			if not item is Item: continue
			retained.append(migrate_item(item))
		info.items = retained
	for index in range(PlayerStats.bench_items_info.size() - 1, -1, -1):
		var info: Dictionary = PlayerStats.bench_items_info[index]
		if not info.get("item") is Item: continue
		info.item = migrate_item(info.item)

static func migrate_room(room: Room) -> bool:
	var changed := false
	# Removed consumables in legacy saves must not occupy stock or block rewards.
	for index in range(room.npc_stock.size() - 1, -1, -1):
		if room.npc_stock[index].get("kind") == "potion":
			room.npc_stock.remove_at(index)
			changed = true
	if not room.pending_potion.is_empty() or room.potion_loot_rolled or room.battle_potions_used != 0:
		room.pending_potion = ""
		room.potion_loot_rolled = false
		room.battle_potions_used = 0
		changed = true
	if room.pending_equipment:
		var pending := room.pending_equipment
		var previous_texture := pending.sprite_texture
		room.pending_equipment = migrate_item(room.pending_equipment)
		changed = changed or pending != room.pending_equipment or previous_texture != room.pending_equipment.sprite_texture
	# Rooms retain physical loot outside the party inventory, including equipment
	# that a saved enemy has not dropped yet. Refresh art without rerolling receipts.
	for record: Dictionary in room.ground_equipment:
		var item := record.get("item") as Item
		if not item: continue
		var previous_texture := item.sprite_texture
		record.item = migrate_item(item)
		changed = changed or record.item != item or record.item.sprite_texture != previous_texture
	if room.battle_stats:
		for enemy: UnitStats in room.battle_stats.enemies:
			if not enemy: continue
			for index in enemy.drop_items.size():
				var item := enemy.drop_items[index]
				if not item: continue
				var previous_texture := item.sprite_texture
				enemy.drop_items[index] = migrate_item(item)
				changed = changed or item != enemy.drop_items[index] or previous_texture != enemy.drop_items[index].sprite_texture
	for index in room.npc_stock.size():
		var offer: Dictionary = room.npc_stock[index]
		if offer.get("kind") == "equipment" and CATALOG.has(offer.get("id", "")) and int(offer.get("price_version",0)) < 2:
			var repriced := make_offer(offer.id)
			repriced.sold = offer.get("sold",false)
			room.npc_stock[index] = repriced
			changed = true
		if offer.get("kind") != "equipment" or CATALOG.has(offer.get("id", "")): continue
		var item := from_offer(offer)
		if not item: continue
		var replacement := make_offer(String(item.id))
		replacement.sold = offer.get("sold", false)
		room.npc_stock[index] = replacement
		changed = true
	return changed
