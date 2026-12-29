extends RefCounted
## Catalog facts come from playable resources; design skills remain a separate reference.

const DATA_PATH := "res://data/roster/animal_catalog.json"
const LINKS := preload("res://data/roster/animal_links.gd")
const PASSIVES := preload("res://data/roster/animal_passive_rules.gd")
const ENEMY_CATALOG := preload("res://data/enemies/enemy_catalog.gd")
const ENEMIES := {
	"zombie": {"description": "在林间与荒野游荡的普通僵尸。近身攻击，是远征中最常见的敌人。", "tags": ["僵尸", "近战"], "skill": "普通攻击：靠近动物后挥击，造成攻击力对应的伤害。没有主动技能。"},
	"zombie_brute": {"description": "体格沉重的僵尸。生命与单次攻击高于普通僵尸，攻击节奏较慢，适合用前排抵挡。", "tags": ["僵尸", "重装"], "skill": "普通攻击：近距离重击。没有主动技能。"},
	"zombie_spitter": {"description": "躲在后排喷吐的僵尸。生命较低，但射程较远；绕开前排接近它能减少队伍受到的远程伤害。", "tags": ["僵尸", "远程"], "skill": "普通攻击：向目标喷出弹丸，弹丸命中后造成攻击力对应的伤害。没有主动技能。"},
	"skull_boss": {"description": "守在章节终点的骸骨君王。占据2×2格，由两名盾尸保护，以王杖重击形成范围威胁；盾尸全灭后进入孤王阶段。", "tags": ["首领", "阶段战斗"], "skill": ""},
}
static var _animals: Array[Dictionary] = []
static var _enemies: Array[Dictionary] = []

static func get_animals() -> Array[Dictionary]:
	if _animals.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if not parsed is Array:
			push_error("Animal catalog is missing or invalid: " + DATA_PATH)
			return []
		for source: Dictionary in parsed:
			var entry: Dictionary = source.duplicate(true)
			entry["category"] = "animals"
			entry["resource_path"] = "res://data/units/%s.tres" % entry.id
			entry["tags"] = Array(Trait.get_trait_names(LINKS.get_traits_for(str(entry.id))))
			entry["playable_passives"] = PASSIVES.get_passives(str(entry.id))
			entry["balance_role"] = PASSIVES.get_entry(str(entry.id)).get("role","")
			entry["description"] = "%s。可通过招募上阵；备战时三只同种同星动物合成升星。每张选卡提供九份一星库存，可合成一只三星动物。" % entry.balance_role
			_animals.append(entry)
	return _animals.duplicate(true)

static func get_enemies() -> Array[Dictionary]:
	# Unknown cards deliberately do not retain portraits. Keep immutable catalogue
	# facts so typing in their search field never reloads entire base sprite sheets.
	if not _enemies.is_empty(): return _enemies.duplicate(true)
	var result: Array[Dictionary] = []
	for id: String in ENEMIES:
		var path := "res://data/enemies/%s.tres" % id
		var stats := UnitStats.get_template(id, true)
		var entry: Dictionary = ENEMIES[id].duplicate(true)
		entry.merge({"id": id, "name": stats.name, "category": "enemies", "cost": 0, "resource_path": path, "design_skills": []})
		result.append(entry)
	for source: Dictionary in ENEMY_CATALOG.get_expansion():
		var entry: Dictionary = source.duplicate(true)
		entry.merge({"category": "enemies", "cost": 0, "resource_path": "res://data/enemies/%s.tres" % entry.id, "design_skills": []})
		result.append(entry)
	_enemies = result
	return _enemies.duplicate(true)
