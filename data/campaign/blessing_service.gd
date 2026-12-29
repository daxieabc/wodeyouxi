extends RefCounted
## All persistent blessing state lives in PlayerStats.chapter_blessing_choices.
## Chapter indices are zero-based. Settlement IDs must be unique per room/attempt.

const RUSH_SPEED := 0.25
const RUSH_SECONDS := 6.0
const PIONEER_ATTACK := 0.15
const PIONEER_SPEED := 0.10
const UNBURDENED_SPEED := 0.10
const UNBURDENED_HEALTH := 8

const DEFINITIONS := [
	{"id": "compound_interest", "chapter": 0, "category": "economy", "name": "复利契约", "description": "立即获得2金币。本局利息上限由3金提高到4金，进入新层前存满40金即可拿满。", "duration": "整局", "badge": 4, "gold": 2},
	{"id": "departure_pack", "chapter": 0, "category": "economy", "name": "出发行囊", "description": "立即获得6金币和本幕3次免费刷新。可以先攒利息，也可以多搜几次一费伙伴。", "duration": "本幕刷新用完即止", "badge": 4, "gold": 6, "rolls": 3},
	{"id": "light_purse", "chapter": 0, "category": "economy", "name": "轻装钱袋", "description": "进入新层前若持有不超过12金币，额外获得2金币。每层一次，本局最多20金币。", "duration": "整局；累计最多20金币", "badge": 4},
	{"id": "woodland_cache", "chapter": 0, "category": "economy", "name": "林间秘藏", "description": "累计赢下5个不同战斗房间后，一次获得20金币。落败不会清空进度。", "duration": "跨幕累计；达成后结束", "badge": 3},
	{"id": "traveling_garden", "chapter": 0, "category": "economy", "name": "随行苗圃", "description": "3株幼苗各占1格备战席，初值1金。每完成一个新战斗房间，每株增值1金，最高6金。仅备战时可出售。", "duration": "本局，3株幼苗", "badge": 16},
	{"id": "starter_pair", "chapter": 0, "name": "结伴报到", "duration": "本幕刷新用完即止", "badge": 1, "rolls": 4, "description": "获得两只同名的一费伙伴和本幕4次免费刷新。再招募一只同名伙伴即可合成二星。", "category": "recruit"},
	{"id": "warm_nest", "chapter": 0, "category": "recruit", "name": "暖巢育成", "description": "候补席点暖巢，预留2只同名库存。1～3费一星伙伴留巢完成3场不同战斗后升二星。最多育成2只，取消返还次数和库存。", "duration": "本局，最多育成2次", "badge": 2},
	{"id": "familiar_faces", "chapter": 0, "category": "recruit", "name": "伙伴引荐", "description": "每个战斗房间前2次招募已有的同名伙伴，少付1金，最低免费。本局最多省18金，送别时扣回折扣。", "duration": "本局，每个战斗节点2次", "badge": 1},
	{"id": "lone_pioneer", "chapter": 0, "category": "formation", "name": "独行先锋", "description": "开战时，上下左右都没有相邻友军的伙伴，本场攻击力＋15%、攻速＋10%。斜角站位不影响。", "duration": "整局；每场开战判定", "badge": 12},
	{"id": "unburdened", "chapter": 0, "category": "formation", "name": "轻装快跑", "description": "开战时，未穿戴单体效果装备的动物获得10%攻速和8点最大生命，持续本场。全队效果装备不影响判定。", "duration": "整局；每场开战判定", "badge": 6, "hover_stats": ["攻速 +10%","生命 +8"], "hover_description": "开战时，未穿戴单体效果装备的动物获得加成，持续本场。"},
	{"id": "orderly_retreat", "chapter": 1, "category": "economy", "name": "重整队伍", "description": "立即获得6金币和本幕2次免费刷新。第二幕、第三幕各有一次非首领战败补给，获得12金币，照常扣士气。", "duration": "每幕一次，持续至本局结束", "badge": 6, "gold": 6, "rolls": 2},
	{"id": "danger_bounty", "chapter": 1, "category": "economy", "name": "危险悬赏", "description": "立即获得本幕3次免费刷新。此后的前3场精英胜利各奖8金币，跨幕累计。", "duration": "跨幕累计，最多24金币", "badge": 14, "rolls": 3},
	{"id": "extra_supplies", "chapter": 1, "category": "growth", "name": "换阵补给", "description": "立即获得12金币和本幕4次免费刷新。适合补齐对子或换掉过渡伙伴。", "duration": "本幕刷新用完即止", "badge": 4, "gold": 12, "rolls": 4},
	{"id": "scar_journal", "chapter": 1, "category": "growth", "name": "行军笔记", "description": "立即获得8经验。此后每完成一个新战斗房间，再得2经验，最多8次。达到10级后停止。", "duration": "跨幕累计，最多24经验", "badge": 14, "xp": 8},
	{"id": "distant_visitors", "chapter": 1, "category": "growth", "name": "远方来客", "description": "获得本幕3次免费刷新。此后商店按领队等级＋1的概率招募，最高按10级。实际等级和人口不变。", "duration": "本局", "badge": 3, "rolls": 3},
	{"id": "coordinated_rush", "chapter": 1, "category": "tactics", "name": "协同突进", "description": "每场开战的前6秒，全体动物攻速＋25%。", "duration": "此后的每场战斗", "badge": 17},
	{"id": "neighbor_watch", "chapter": 1, "category": "tactics", "name": "相邻守望", "description": "开战时，上下左右紧挨至少一名友军的伙伴，本场护甲和魔抗各＋5。", "duration": "此后的每场战斗", "badge": 11},
	{"id": "diverse_company", "chapter": 1, "category": "tactics", "name": "百兽同行", "description": "每激活1个族群，全体伙伴攻击力＋3%、技能强度＋3点，最多计5个。按开战阵容计算，重名伙伴不重复计数。", "duration": "整局；每场开战判定", "badge": 2},
	{"id": "big_and_small", "chapter": 1, "category": "tactics", "name": "大手牵小手", "description": "开战时，1～2费伙伴若上下左右紧挨4～5费伙伴，本场护甲和魔抗各＋8。同一伙伴只触发一次。", "duration": "整局；每场开战判定", "badge": 11},
	{"id": "boundless_company", "chapter": 2, "category": "expansion", "name": "百兽远征", "description": "立即增加1个上阵名额，等级和招募概率不变。领队达到10级后，仍可在商店每花80金再扩充1个名额。", "duration": "本局", "badge": 10},
	{"id": "final_funds", "chapter": 2, "category": "expansion", "name": "终局军费", "description": "立即获得20金币和本幕7次免费刷新。把金币留给关键伙伴，集中搜齐高费卡或三星。", "duration": "本幕刷新用完即止", "badge": 4, "gold": 20, "rolls": 7},
	{"id": "armor_rend", "chapter": 2, "category": "attack", "name": "裂甲利爪", "description": "一名伙伴对同一敌人的第3次普攻命中后，目标护甲降低20%，持续4秒。后续命中刷新时长，不叠加。", "duration": "此后的每场战斗", "badge": 12},
	{"id": "succession", "chapter": 2, "category": "attack", "name": "余烬接力", "description": "每名开场伙伴首次阵亡，其余存活伙伴攻速＋6%、技能强度＋4点。最多5层，持续本场。", "duration": "此后的每场战斗", "badge": 18},
	{"id": "command_echo", "chapter": 2, "category": "attack", "name": "号令回响", "description": "领队技能自动释放时，全体存活伙伴攻速＋20%、护甲和魔抗各＋6，持续6秒。每场至多触发一次。", "duration": "此后的每场战斗", "badge": 13},
	{"id": "final_horn", "chapter": 2, "category": "attack", "name": "决战号角", "description": "首领战中，全体动物攻击力＋12%、技能强度＋12点。普通与精英战不生效。", "duration": "此后的首领战", "badge": 13},
	{"id": "unbroken_line", "chapter": 2, "category": "defense", "name": "不弃防线", "description": "每场首次受到非致命伤害后生命降至35%或以下，获得最大生命12%的护盾，持续4秒。每名伙伴各一次。", "duration": "此后的每场战斗", "badge": 7},
	{"id": "last_stand", "chapter": 2, "category": "defense", "name": "最后守望", "description": "开场上阵至少2只，首次仅余1只时，幸存者回复30%最大生命，并获得35%攻击力和30点技能强度，持续8秒。", "duration": "此后的每场战斗", "badge": 7},
	{"id": "mist_blessing", "chapter": 2, "category": "defense", "name": "雾雨庇佑", "description": "每场开战前6秒，全体动物受到伤害降低25%。", "duration": "此后的每场战斗", "badge": 7},
]
# Resolve already-claimed saves without returning retired choices to the offer pool.
const LEGACY_DEFINITIONS := [
	{"id": "focused_search", "chapter": 2, "category": "economy", "name": "集中搜寻", "description": "本幕前6次手动刷新招募免费，不改变费用概率或候选池。", "duration": "仅第三幕，未用次数不跨幕保留", "badge": 3},
	{"id": "claws_out", "chapter": 0, "category": "tactics", "name": "磨爪出发", "description": "全体动物攻击力＋10。", "duration": "整局", "badge": 12},
	{"id": "spirit_sprout", "chapter": 0, "category": "tactics", "name": "灵性萌发", "description": "全体动物技能强度＋15点，仅强化受技能强度影响的效果。", "duration": "整局", "badge": 15},
	{"id": "sturdy_camp", "chapter": 0, "category": "sustain", "name": "坚实营地", "description": "立即恢复1格士气，最多7格。", "duration": "一次性收益", "badge": 11},
	{"id": "travel_together", "chapter": 0, "category": "sustain", "name": "结伴远行", "description": "全体动物最大生命＋20。", "duration": "整局", "badge": 2},
	{"id": "recruit_scent", "chapter": 0, "category": "economy", "name": "招募嗅觉", "description": "本幕前6次手动刷新招募免费。", "duration": "仅第一幕，未用次数不跨幕保留", "badge": 1},
	{"id": "camp_medics", "chapter": 1, "category": "sustain", "name": "营地医护", "description": "训练营地休息额外恢复1格士气，最多7格。训练不触发。", "duration": "持续至本局结束", "badge": 16},
	{"id": "tide_clear", "chapter": 2, "category": "tactics", "name": "清潮专精", "description": "对非首领敌人的伤害＋10%。首领本体不受影响，首领召唤的普通单位可受影响。", "duration": "持续至本局结束", "badge": 18},
	{"id": "last_supplies", "chapter": 2, "category": "sustain", "name": "最后补给", "description": "立即恢复2格士气，最多7格。", "duration": "一次性收益", "badge": 19},
]

static func get_all() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for definition: Dictionary in DEFINITIONS:
		result.append(definition.duplicate(true))
	return result

# Each act presents three distinct plans. The draw order stays fixed on reload.
const LANES := [
	["economy", "recruit", "formation"],
	["economy", "growth", "tactics"],
	["expansion", "attack", "defense"],
]
const LANE_NAMES := {
	"economy":"经济", "recruit":"追星", "formation":"布阵",
	"growth":"成长", "tactics":"战术", "expansion":"扩军",
	"attack":"进攻", "defense":"防守",
}
const STOCK := preload("res://custom_nodes/recruit_inventory.gd")
const SPECIES := preload("res://data/roster/animal_species.gd")
const PAIR_NOTE := "获得两只一费%s，放入候补席。另得本幕4次免费刷新。再招募一只同名伙伴即可合成二星。"

static func get_definition(id: String) -> Dictionary:
	for definition: Dictionary in DEFINITIONS + LEGACY_DEFINITIONS:
		if definition.id != id: continue
		var result := definition.duplicate(true)
		if id == "starter_pair":
			var first: Dictionary = PlayerStats.chapter_blessing_choices.get("0", {})
			var target := str(first.get("pair_id", ""))
			if not target.is_empty() and target in PlayerStats.candidate_ids:
				var animal := load("res://data/units/%s.tres" % target) as UnitStats
				result.portrait = animal.skin_texture
				result.description = PAIR_NOTE % animal.name
		return result
	return {}

static func _pair_candidate(rng: RandomNumberGenerator) -> String:
	# Only offer an opening pair to an empty expedition. Two copies consume
	# stock and the third must remain obtainable in the regular shop.
	if not PlayerStats.current_units_info.is_empty(): return ""
	var available: Array[String] = []
	for id: String in PlayerStats.candidate_ids:
		if STOCK.remaining(id) < 3: continue
		var animal := load("res://data/units/%s.tres" % id) as UnitStats
		# A one-slot opening must be able to deal damage without a second unit.
		if animal.gold_cost == 1 and animal.get_basic_attack_damage() > 0: available.append(id)
	return available[rng.randi_range(0, available.size()-1)] if not available.is_empty() else ""

static func _eligible(id: String, units: Array[UnitStats], pair_id: String) -> bool:
	match id:
		"starter_pair": return not pair_id.is_empty()
		"scar_journal":
			# Avoid offering an XP plan when most of the grant would be lost.
			return not PlayerStats.is_max_level() and (PlayerStats.level < PlayerStats.MAX_LEVEL - 1 or PlayerStats.get_current_xp_requirement() - PlayerStats.xp >= 24)
		"distant_visitors": return not PlayerStats.is_max_level()
		"orderly_retreat": return PlayerStats.hp > 1
		"neighbor_watch": return units.size() >= 2 and not has("lone_pioneer")
		"big_and_small":
			return not has("lone_pioneer") and units.any(func(unit): return unit.gold_cost <= 2) and units.any(func(unit): return unit.gold_cost >= 4)
		"diverse_company":
			return not SPECIES.active_species_for_ids(units.map(func(unit): return unit.get_unit_id())).is_empty()
		"succession", "last_stand": return units.size() >= 2
		"armor_rend": return units.any(func(unit): return unit.uses_physical_attack())
	return true

static func _draw(chapter: int, map_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("blessings:%d:%d" % [map_seed, chapter])
	var pair_id := _pair_candidate(rng) if chapter == 0 else ""
	var units: Array[UnitStats] = []
	for entry: Dictionary in PlayerStats.current_units_info:
		if entry.get("state") is UnitStats: units.append(entry.state)
	var offers: Array[String] = []
	for lane: String in LANES[chapter]:
		var pool: Array[String] = []
		for definition: Dictionary in DEFINITIONS:
			if definition.chapter == chapter and definition.category == lane and _eligible(definition.id, units, pair_id):
				pool.append(definition.id)
		offers.append(pool[rng.randi_range(0, pool.size()-1)])
	var draw := {"offers":offers, "selected":"", "seed":map_seed}
	if "starter_pair" in offers: draw.pair_id = pair_id
	return draw

static func enter_chapter(chapter: int, map_seed: int) -> Array[Dictionary]:
	if chapter < 0 or chapter >= LANES.size(): return []
	var state: Dictionary = PlayerStats.chapter_blessing_choices
	if chapter > int(state.get("_active_chapter", -1)):
		PlayerStats.free_rerolls = 0
		state["_active_chapter"] = chapter
		PlayerStats.recruit_changed.emit()
	var key := str(chapter)
	var record: Dictionary = state.get(key, {})
	if not record.has("offers"):
		record.merge(_draw(chapter, map_seed), true)
		state[key] = record
	var result: Array[Dictionary] = []
	for id: String in record.offers:
		result.append(get_definition(id))
	return result

static func is_chapter_ready(chapter: int) -> bool:
	var selected := get_selected_for_chapter(chapter)
	return not selected.is_empty() and int(selected.chapter) == chapter

static func get_selected_for_chapter(chapter: int) -> Dictionary:
	var record: Dictionary = PlayerStats.chapter_blessing_choices.get(str(chapter), {})
	return get_definition(str(record.get("selected", "")))

static func choose(chapter: int, id: String) -> bool:
	var key := str(chapter)
	var state: Dictionary = PlayerStats.chapter_blessing_choices
	if int(state.get("_active_chapter", -1)) != chapter or not state.has(key): return false
	var record: Dictionary = state[key]
	if not str(record.get("selected", "")).is_empty() or id not in record.get("offers", []): return false
	if not DEFINITIONS.any(func(item): return item.id == id and item.chapter == chapter): return false
	var definition := get_definition(id)
	var pair_plan := {}
	if id == "starter_pair":
		var target := str(record.get("pair_id", ""))
		if target not in PlayerStats.candidate_ids or not PlayerStats.current_units_info.is_empty() or STOCK.remaining(target) < 3:
			return false
		var animal := load("res://data/units/%s.tres" % target) as UnitStats
		if animal.gold_cost != 1 or animal.get_basic_attack_damage() <= 0: return false
		pair_plan = load("res://custom_nodes/adventure_event_transactions.gd").plan_animals([target, target])
		if not str(pair_plan.error).is_empty(): return false
	# Lock the receipt before emitting wallet, shop or deployment signals.
	record.selected = id
	PlayerStats.blessings.append(id)
	PlayerStats.free_rerolls += int(definition.get("rolls", 0))
	if definition.has("gold"): PlayerStats.gold += int(definition.gold)
	if definition.has("xp"): PlayerStats.xp += int(definition.xp)
	match id:
		"starter_pair":
			load("res://custom_nodes/adventure_event_transactions.gd").commit_animals(pair_plan)
		"boundless_company":
			state[PlayerStats.EXTRA_POPULATION_KEY] = 1
			PlayerStats.player_population_changed.emit()
		"traveling_garden":
			preload("res://custom_nodes/blessing_cultivation.gd").initialize_on_choose(id)
	PlayerStats.recruit_changed.emit()
	return true

static func has(id: String) -> bool:
	return PlayerStats.blessings.has(id)

static func unburdened_eligible(items: Array) -> bool:
	return not items.any(func(item): return item and not item.is_team_equipment())

static func battle_effects(is_boss: bool) -> Dictionary:
	return {
		"ad_flat": 10 if has("claws_out") else 0,
		"ad_percent": 0.12 if is_boss and has("final_horn") else 0.0,
		"ap_flat": (15 if has("spirit_sprout") else 0) + (12 if is_boss and has("final_horn") else 0),
		"max_hp_flat": 20 if has("travel_together") else 0,
		"max_hp_percent": 0.0,
		"opening_attack_speed_percent": RUSH_SPEED if has("coordinated_rush") else 0.0,
		"opening_attack_speed_seconds": RUSH_SECONDS,
		"adjacent_resists": 5 if has("neighbor_watch") else 0,
		"nonboss_damage_percent": 0.10 if has("tide_clear") else 0.0,
		"low_health_shield_percent": 0.12 if has("unbroken_line") else 0.0,
		"low_health_threshold": 0.35,
		"low_health_shield_seconds": 4.0,
	}

static func camp_rest_bonus() -> int:
	return 1 if has("camp_medics") else 0

static func reduce_defeat_damage(chapter: int, settlement_id: String, base_loss: int, _is_boss: bool = false) -> int:
	# Return zero on duplicate settlement. Caller applies this amount and saves once.
	if settlement_id.is_empty() or base_loss <= 0:
		return 0
	var key := str(chapter)
	if not PlayerStats.chapter_blessing_choices.has(key):
		PlayerStats.chapter_blessing_choices[key] = {}
	var record: Dictionary = PlayerStats.chapter_blessing_choices[key]
	if not record.has("defeats"):
		record["defeats"] = {}
	if record.defeats.has(settlement_id):
		return 0
	record.defeats[settlement_id] = base_loss
	return base_loss

static func defeat_gold_bonus(chapter: int, settlement_id: String, is_boss: bool = false) -> int:
	if chapter < 1 or chapter > 2 or is_boss or settlement_id.is_empty() or not has("orderly_retreat"):
		return 0
	var key := str(chapter)
	if not PlayerStats.chapter_blessing_choices.has(key):
		PlayerStats.chapter_blessing_choices[key] = {}
	var record: Dictionary = PlayerStats.chapter_blessing_choices[key]
	if record.get("retreat_used", false): return 0
	record["retreat_used"] = true
	record["retreat_receipt"] = settlement_id
	return 12

static func elite_victory_bonus(chapter: int, settlement_id: String) -> int:
	if chapter < 1 or chapter > 2 or not has("danger_bounty") or settlement_id.is_empty():
		return 0
	var key := str(chapter)
	if not PlayerStats.chapter_blessing_choices.has(key):
		PlayerStats.chapter_blessing_choices[key] = {}
	var record: Dictionary = PlayerStats.chapter_blessing_choices[key]
	if not record.has("elite_rewards"):
		record["elite_rewards"] = []
	var paid_count := 0
	for act in 3:
		var receipts: Dictionary = PlayerStats.chapter_blessing_choices.get(str(act), {})
		paid_count += receipts.get("elite_rewards", []).size()
	if settlement_id in record.elite_rewards or paid_count >= 3:
		return 0
	record.elite_rewards.append(settlement_id)
	return 8

static func _economy_state() -> Dictionary:
	if not PlayerStats.chapter_blessing_choices.get("_economy") is Dictionary:
		PlayerStats.chapter_blessing_choices["_economy"] = {}
	return PlayerStats.chapter_blessing_choices["_economy"]

static func floor_bonus(incoming_gold: int) -> int:
	# Called only once after ExpeditionEconomy commits a strictly new floor.
	if not has("light_purse") or incoming_gold > 12:
		return 0
	var state := _economy_state()
	var reward := mini(2, maxi(0, 20 - int(state.get("purse_paid", 0))))
	state.purse_paid = int(state.get("purse_paid", 0)) + reward
	return reward

static func complete_battle(room_key: String, won: bool) -> int:
	if room_key.is_empty(): return 0
	if has("scar_journal") and not PlayerStats.is_max_level():
		var lessons := _economy_state()
		if not lessons.has("study_rooms"): lessons.study_rooms = []
		if lessons.study_rooms.size() < 8 and room_key not in lessons.study_rooms:
			lessons.study_rooms.append(room_key)
			PlayerStats.xp += 2
	if not won or not has("woodland_cache"): return 0
	var state := _economy_state()
	if state.get("cache_paid", false): return 0
	if not state.has("cache_wins"): state.cache_wins = []
	if room_key in state.cache_wins: return 0
	state.cache_wins.append(room_key)
	if state.cache_wins.size() < 5: return 0
	state.cache_paid = true
	PlayerStats.gold += 20
	return 20

static func mist_protects(_settlement_id: String) -> bool:
	# This blessing now only mitigates animal damage during the opening seconds.
	return false
