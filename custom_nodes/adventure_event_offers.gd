extends RefCounted
## Build a small, immutable offer sheet once, from this expedition's actual draft.
## Only scalar fields, arrays and dictionaries are saved, never icons or live units.
const TX := preload("res://custom_nodes/adventure_event_transactions.gd")
const TRAIN := preload("res://custom_nodes/camp_training_rules.gd")
const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const FORGE := preload("res://custom_nodes/equipment_forge.gd")
const SPECIES := preload("res://data/roster/animal_species.gd")
const ECONOMY := preload("res://custom_nodes/expedition_economy.gd")
const RUNTIME := preload("res://custom_nodes/adventure_event_runtime.gd")
const ROLES := {"defense":"前排", "melee":"近战", "ranged":"远程"}
const CATEGORIES := {"physical":"物攻", "defense":"防御", "support":"辅助"}
const RECRUITS := {
	"copy":"追星 · 同名增援", "family":"同族 · 补新成员", "pair":"招募一对新兵",
	"veteran":"高费招募", "expert":"学者的推荐信", "swap":"调换候补"
}

var _room: Room
var _party: Array
var _owned := {}
var _deployed := {}
var _families := {}
var _fulfilled: Dictionary
var _equipment: Array
var _pool: Array = []
var _rng: RandomNumberGenerator

func _init(room: Room) -> void:
	_room = room
	_rng = preload("res://custom_nodes/expedition_random.gd").room_rng(room, "event_offers")
	TX.STOCK.ensure_inventory()
	_party = TX.owned_units()
	_equipment = TX.equipment_entries(true)
	var units: Array = []
	for entry: Dictionary in _party:
		var id := str(entry.stats.get_unit_id())
		_owned[id] = int(_owned.get(id, 0)) + int(entry.stats.tier == 1)
		if not TX.is_deployed(entry.info): continue
		units.append({"key":entry.party_id, "tile":TX.board_tile(entry.info), "id":id, "tier":entry.stats.tier,
			"equipped":entry.info.get("items", []).any(func(item): return item != null)})
		if _deployed.has(id): continue
		_deployed[id] = true
		var family := SPECIES.get_species_for(id)
		if not family.is_empty(): _families[family.id] = int(_families.get(family.id, 0)) + 1
	_fulfilled = RUNTIME.formation_checks(units).fulfilled
	for id: String in PlayerStats.recruit_state.capacity:
		if TX.STOCK.remaining(id) > 0: _pool.append(id)

func _shuffle(values: Array) -> Array:
	var deck := values.duplicate()
	for i in range(deck.size()-1, 0, -1):
		var other := _rng.randi_range(0,i)
		var card: Variant = deck[i]
		deck[i] = deck[other]
		deck[other] = card
	return deck

func draw(candidates: Array) -> Dictionary:
	# Prefer a different decision from the last stop. Skip stories whose featured
	# offer has no legal target, even when the printed chapter would allow it.
	var last := str(PlayerStats.event_progress.get("last_focus",""))
	var previous: Array = []
	var fresh: Array = []
	for entry: Dictionary in _shuffle(candidates):
		if entry.focus == last: previous.append(entry)
		else: fresh.append(entry)
	for entry: Dictionary in fresh + previous:
		var cards := sheet(entry, true)
		if not cards.is_empty(): return {"id":entry.id,"cards":cards}
	return {}

func sheet(entry: Dictionary, require_feature := false) -> Array:
	var cards: Array = []
	for token: String in entry.choices:
		var offer := _offer(token)
		if offer.is_empty():
			if require_feature and cards.is_empty(): return []
			continue
		cards.append(offer)
	if require_feature and cards.size() < 2: return []
	# A forced stop (e.g. lamp route), or an unusually full roster, must never
	# leave the player choosing between a dead reward and leaving empty-handed.
	for reserve: String in ["gold:4", "rolls:3", "front"]:
		if cards.size() >= 2: break
		if cards.any(func(card): return card.id.get_slice(":",0) == reserve.get_slice(":",0)): continue
		var offer := _offer(reserve)
		if not offer.is_empty(): cards.append(offer)
	return cards

func _card(id: String, title: String, icon: String, detail: String, grant: Dictionary) -> Dictionary:
	return {"id":id, "label":title, "icon_kind":icon, "detail":detail, "grant":grant}

func _picker(id: String, title: String, icon: String, detail: String, choices: Array) -> Dictionary:
	if choices.is_empty(): return {}
	var card := _card(id, title, icon, detail, {})
	card["choices"] = choices
	return card

func _offer(token: String) -> Dictionary:
	var key := token.get_slice(":",0)
	var arg := token.get_slice(":",1) if ":" in token else ""
	var count := int(arg)
	if key in RECRUITS or key == "recruit": return _recruit(token,key,arg)
	if key in ["gear","advanced","advanced_free","material","salvage","forge"]: return _equipment_offer(token,key,arg)
	if key in RUNTIME.ORDERS:
		if RUNTIME.has_order(key): return {}
		if key == "kinship" and SPECIES.active_species_for_ids(_deployed.keys()).is_empty(): return {}
		if key == "equipped" and _equipment.is_empty(): return {}
		if key == "close" and PlayerStats.get_population_limit() < 2: return {}
		var order := RUNTIME.order(key)
		return _card(token, order.label, "battle", order.description, {"order":order})
	match key:
		"contract":
			if not RUNTIME.CONTRACTS.has(arg): return {}
			var trial := arg + "_trial"
			var advance := bool(_fulfilled.get(arg, false))
			for prior: Dictionary in PlayerStats.event_progress.get("quests", []):
				if prior.id == trial: return {}
				if prior.id != arg: continue
				if not prior.get("expired", false) and not prior.claimed: return {}
				advance = true
			if advance and _fulfilled.get(trial, false): return {}
			if arg == "kit" and _equipment.size() < 2: return {}
			if arg == "families" and not _can_field_two_families(): return {}
			if arg == "stars" and not _owned.values().any(func(n): return n >= 2) and not _party.any(func(u): return u.stats.tier > 1): return {}
			if arg in ["line","spread"] and PlayerStats.get_population_limit() < 3: return {}
			var quest := RUNTIME.contract(trial if advance else arg)
			var prefix := "挑战 · " if advance else "约定 · "
			return _card("contract:" + str(quest.id),prefix + str(quest.label),"battle",quest.description,{"quest":quest})
		"train":
			var skill := "attack_speed" if arg == "speed" else ("magic_resist" if arg == "resist" else arg)
			var training: Dictionary = TRAIN.DEFINITIONS[skill]
			var choices: Array = []
			for unit: Dictionary in _party:
				if not TRAIN.error(unit,skill).is_empty(): continue
				var grant := {"target":unit.party_id,"unit_id":unit.stats.get_unit_id(),"train":skill}
				choices.append(_card(token+"|"+str(unit.party_id),"%s · %d星" % [unit.stats.name, unit.stats.tier],"training",
					"%s · %s，合成后保留。" % [TX.position_label(unit),training.gain], grant))
			return _picker(token,training.title,"training","选1只伙伴，%s。升星后保留。" % training.gain,choices)
		"bank","gold":
			var gold := 3 + ECONOMY.interest_for(PlayerStats.gold) if key == "bank" else count
			var hint := "下层预计利息 %d → %d 金。" % [ECONOMY.interest_for(PlayerStats.gold), ECONOMY.interest_for(PlayerStats.gold+gold)]
			if key == "bank": hint = "3金加当前一层利息。" + hint
			return _card(token, "领取存款分红" if key == "bank" else "带走路费","coin",hint,{"gold":gold})
		"rolls":
			return _card(token,"多看几轮招募","paw","仅本幕有效，可在战斗商店使用。",{"rolls":count})
		"xp":
			if PlayerStats.is_max_level(): return {}
			var level := PlayerStats.level
			var xp := PlayerStats.xp
			var actual := count
			while level < PlayerStats.MAX_LEVEL and xp+actual >= int(PlayerStats.XP_REQUIREMENTS[level+1]):
				level += 1
				xp -= int(PlayerStats.XP_REQUIREMENTS[level])
			if level == PlayerStats.MAX_LEVEL: actual = -xp
			if actual <= 0: return {}
			var hint := "距离升级还差%d经验。" % (int(PlayerStats.XP_REQUIREMENTS[level+1])-xp-actual) if level < PlayerStats.MAX_LEVEL else "达到满级。"
			if level > PlayerStats.level: hint = "立即升至%d级，上阵上限+%d。" % [level,level-PlayerStats.level]
			return _card(token,"领队进修","training",hint,{"xp":actual})
		"heal":
			if PlayerStats.hp >= PlayerStats.max_hp: return {}
			return _card(token,"全队休整","heart","士气 %d → %d / %d" % [PlayerStats.hp, PlayerStats.hp+count,PlayerStats.max_hp],{"heal":count})
		"acorn":
			var grant := {"gear":"event_harvest_acorn"}
			if not TX.validate(grant).is_empty(): return {}
			return _card(token,"丰收橡果吊坠","gear",TX.ITEMS.SPECIAL.event_harvest_acorn.description,grant)
		"treasure":
			return _card(token,"接下护运图","battle","下一幕首个岔路可选强化战。胜利额外获得%d金币。" % RUNTIME.TREASURE_GOLD,{"treasure":true})
		"key":
			return _card(token,"收下灯钥","paw","墓地入口安排学者见面，可免费选高费伙伴、进阶装备或7金币。",{"key":true})
		"drill":
			return _card(token,"限时集火","battle","15秒击破900生命的训练桩得7金。失败不扣士气，不计战术和约定场次。",{"drill":true})
	return {}

func _can_field_two_families() -> bool:
	if PlayerStats.get_population_limit() < 4: return false
	var available := _owned.keys() + _pool
	var possible := 0
	for family: Dictionary in SPECIES.get_species():
		var count := 0
		for id in family.required_ids:
			if id in available: count += 1
		if count >= int(family.thresholds[0]): possible += 1
	return possible >= 2

func _matches_role(stats: UnitStats, role: String) -> bool:
	if role == "ranged": return stats.attack_range > 1 and stats.uses_attack_stats()
	if stats.attack_range > 1: return false
	var job := str(preload("res://data/roster/animal_passive_rules.gd").get_entry(stats.get_unit_id()).get("role",""))
	var tank := ["前排","护卫","承压","抗压","主坦","守线","顶线","反伤"].any(func(term): return term in job)
	return tank if role == "defense" else not tank and stats.uses_attack_stats()

func _recruit(token: String, key: String, arg: String) -> Dictionary:
	var limit := 2 + _room.chapter_index
	var candidates: Array = []
	var trades := _shuffle(_party.filter(func(unit): return TX.can_exchange(unit.info))) if key == "swap" else []
	for id: String in _shuffle(_pool):
		if key == "copy" and not _owned.has(id): continue
		if key == "pair" and (_owned.has(id) or TX.STOCK.remaining(id) < 2): continue
		if key == "family" and _owned.has(id): continue
		var family := SPECIES.get_species_for(id)
		var count := int(_families.get(family.get("id",""),0))
		if key == "family" and count == 0: continue
		var stats := load("res://data/units/%s.tres" % id) as UnitStats
		if not stats: continue
		var cost := stats.gold_cost
		var priority := int(_owned.get(id, 0)) * 5 + int(_deployed.has(id))
		var hint := str(family.get("name","")) + " · %d费" % cost
		var removals: Array = []
		var title := str(stats.name)
		var price := 0
		var amount := 1
		match key:
			"pair":
				if cost > mini(limit,2) or not stats.uses_attack_stats(): continue
				amount = 2
			"recruit":
				if cost > limit or not _matches_role(stats,arg): continue
			"family":
				if cost > limit: continue
				var activates: bool = count + 1 in family.thresholds
				priority = 20 if activates else count
				hint += " · 上阵凑齐%d种%s" % [count+1, "可升档" if activates else ""]
			"swap":
				var index := trades.find_custom(func(u): return u.stats.get_unit_id() != id and int(u.stats.gold_cost)+1 == cost)
				if index < 0: continue
				var trade: Dictionary = trades[index]
				removals.append(trade.party_id)
				title = "%s → %s" % [trade.stats.name,stats.name]
				hint = "送回%s的%s，换入%s。" % [TX.position_label(trade),trade.stats.name,hint]
			"veteran","expert":
				if cost < (4 if key == "expert" else limit) or cost > limit+1: continue
				if key == "veteran": price = cost-3
				priority += cost
			"copy":
				priority += cost
		candidates.append({"id":id,"title":title,"amount":amount,"hint":hint,"priority":priority,"price":price,"remove":removals})
	candidates.sort_custom(func(a,b): return a.priority > b.priority)
	var choices: Array = []
	var names: Array[String] = []
	for offer: Dictionary in candidates:
		var ids := [offer.id,offer.id] if offer.amount == 2 else [offer.id]
		if PlayerStats.gold < offer.price: continue
		var plan := TX.plan_animals(ids,offer.remove)
		if not plan.error.is_empty(): continue
		var grant := {"animals":ids,"remove_units":offer.remove,"tier":plan.tier,"cost":offer.price,"unit_id":offer.id}
		var outcome := "直接合成%d星" % plan.tier if plan.tier > 1 else "加入备战席"
		var name := str(offer.title) + (" ×2" if offer.amount == 2 else "")
		names.append(name+("升%d星" % plan.tier if plan.tier > 1 else ""))
		choices.append(_card(token+"|"+str(offer.id),name,"paw","%s · %s" % [offer.hint,outcome],grant))
		if choices.size() >= 3: break
	var title := str(RECRUITS.get(key, "")) if key != "recruit" else "招募 · "+str(ROLES[arg])
	var hint := "免费选一组" if key == "pair" else "免费选一只"
	if key == "swap": hint = "送回一星候补，换高一费"
	if key == "veteran": hint = "原价减3金，选一只"
	return _picker(token,title,"paw",hint+"。"+"、".join(names),choices)

func _equipment_offer(token: String, key: String, arg: String) -> Dictionary:
	var choices: Array = []
	var all := {}
	var storage := {}
	for entry: Dictionary in _equipment:
		var id := str(entry.item.id)
		all[id] = true
		if entry.owner == "storage": storage[id] = {"id":id,"index":entry.index}
	var title := ""
	var detail := ""
	if key == "forge" or key == "material":
		var forge := key == "forge"
		title = "免工费合成" if forge else "补齐配方材料"
		detail = "消耗仓库中的两件材料，选一件成品。" if forge else "免费拿一件缺少的基础材料。到酒馆再合成。"
		var offered := {}
		for recipe: Dictionary in _shuffle(FORGE.RECIPES):
			var first := str(recipe.sources[0])
			var second := str(recipe.sources[1])
			var result: Dictionary = GEAR.CATALOG[recipe.result]
			if forge:
				if not storage.has(first) or not storage.has(second): continue
				var cost := "消耗%s和%s。" % [GEAR.CATALOG[first].name, GEAR.CATALOG[second].name]
				choices.append(_card(token+"|"+str(recipe.result),result.name,"gear",cost+str(result.description),
					{"gear":recipe.result,"remove_items":[storage[first],storage[second]]}))
			else:
				if result.grade != 1 or all.has(first) == all.has(second): continue
				var missing := second if all.has(first) else first
				if offered.has(missing): continue
				offered[missing] = true
				var other := first if missing == second else second
				var hint := "和已有的%s可合成%s。" % [GEAR.CATALOG[other].name,result.name]
				var choice := _card(token+"|"+missing,GEAR.CATALOG[missing].name,"gear",hint,{"gear":missing})
				# Preserve the exact pairing chosen by the shuffled offer, separate from its grant.
				choice.recipe_result = recipe.result
				choices.append(choice)
	elif key == "salvage":
		title = "回收闲置装备"
		detail = "选一件仓库里的基础装备，按原价再加2金收购。"
		for id: String in storage:
			var gear: Dictionary = GEAR.CATALOG.get(id,{})
			if gear.get("grade",-1) != 0: continue
			choices.append(_card(token+"|"+id,"交出"+str(gear.name),"gear","仅移除仓库里这一件。",{"remove_items":[storage[id]],"gold":int(gear.price)+2}))
	else:
		var grade := 0 if key == "gear" else 1
		title = ("进阶" if grade else "基础") + str(CATEGORIES.get(arg,"")) + "装备"
		detail = "选一件，按原价减6金购买。" if key == "advanced" else "免费挑一件，放入装备仓库。"
		for id: String in _shuffle(GEAR.CATALOG.keys()):
			var gear: Dictionary = GEAR.CATALOG[id]
			if int(gear.grade) != grade or (not arg.is_empty() and gear.category != arg): continue
			if all.has(id) and GEAR.is_global(id): continue
			var price := int(gear.price)-6 if key == "advanced" else 0
			choices.append(_card(token+"|"+id,gear.name,"gear",gear.description,{"gear":id,"cost":price}))
	choices = choices.filter(func(c): return TX.validate(c.grant).is_empty())
	if key in ["advanced","advanced_free","gear","material"]: choices = choices.slice(0,3)
	if key == "advanced" and not choices.is_empty():
		var costs := choices.map(func(c): return c.grant.cost)
		detail = "付%d至%d金选一件，已优惠6金。" % [costs.min(),costs.max()] if costs.min() != costs.max() else "付%d金选一件，已优惠6金。" % costs.min()
	return _picker(token,title,"gear",detail,choices)
