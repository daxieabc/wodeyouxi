extends RefCounted
## Initial-lineup bounties and fixed room/grade morale penalties.
const CATALOG := preload("res://data/enemies/enemy_catalog.gd")
const BASE_GOLD := 4
const WEIGHTS := {"ordinary": 1, "specialist": 2, "elite": 4, "boss": 12}
static var _names: Dictionary = {}

static func enemy_kind(stats: UnitStats) -> String:
	if not stats: return "ordinary"
	if stats.is_boss: return "boss"
	var id := stats.get_unit_id()
	# A duplicated Resource may no longer have its original resource_path.
	# Resolve the original named enemies as well as explicit generated IDs.
	if id.is_empty(): id = _id_for_name(stats.name)
	for pool: Array in CATALOG.BOSS_POOLS:
		if id in pool: return "boss"
	for pool: Array in CATALOG.ELITE_IDS:
		if id in pool: return "elite"
	if CATALOG.get_cost(id) > 1.0 or stats.body_size == UnitStats.BodySize.LARGE:
		return "specialist"
	return "ordinary"

static func _id_for_name(enemy_name: String) -> String:
	if _names.is_empty():
		_names = {"普通僵尸": "zombie", "重装僵尸": "zombie_brute", "喷吐僵尸": "zombie_spitter"}
		for entry: Dictionary in CATALOG.get_expansion(): _names[str(entry.name)] = str(entry.id)
	return str(_names.get(enemy_name, ""))

static func weight(stats: UnitStats) -> int:
	return int(WEIGHTS[enemy_kind(stats)])

static func victory_gold(enemies: Array) -> int:
	var bounty := 0
	for enemy: UnitStats in enemies:
		if enemy: bounty += weight(enemy)
	return BASE_GOLD + bounty if bounty > 0 else 0

static func surviving_damage(enemies: Array) -> int:
	var damage := 0
	for unit in enemies:
		if is_instance_valid(unit) and unit.get_meta("terrain_structure", false): continue
		if not is_instance_valid(unit) or not unit.stats or unit.is_dying or unit.is_queued_for_deletion() or unit.stats.health <= 0:
			continue
		# Revived slivers are weaker summons, never another full elite/boss bill.
		damage += 1 if unit.get_meta("enemy_counter_spirit", false) else weight(unit.stats)
	return damage

static func defeat_damage(_enemies: Array, kind: String, _extra_damage := 0, grade := "") -> int:
	return preload("res://custom_nodes/morale_rules.gd").defeat_loss(kind, grade)

static func reward_description(enemies: Array) -> String:
	var counts := {"ordinary": 0, "specialist": 0, "elite": 0, "boss": 0}
	for enemy: UnitStats in enemies:
		if enemy: counts[enemy_kind(enemy)] += 1
	var names := {"ordinary": "普通", "specialist": "强化／特殊", "elite": "精英", "boss": "首领"}
	var parts := PackedStringArray()
	for kind: String in counts:
		if counts[kind] > 0: parts.append("%s %d×%d" % [names[kind], counts[kind], WEIGHTS[kind]])
	return "基础%d金币＋敌阵赏金：%s\n胜利共%d金币；普通／精英失利减半，向下取整。\n战斗中的召唤与复活不增加赏金。" % [BASE_GOLD, "、".join(parts), victory_gold(enemies)]
