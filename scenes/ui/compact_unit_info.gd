extends RefCounted
## Shared presentation data. Numeric attributes always come from UnitInspection.
const PASSIVES = preload("res://data/roster/animal_passive_rules.gd")
const LINKS = preload("res://scenes/traits/link_text.gd")
const ENEMY_SKILLS = preload("res://scenes/ui/enemy_skill_text.gd")
const BADGES := preload("res://data/roster/species_badges.gd")
const METRICS := {"health":"生命", "attack":"攻击力", "attack_speed":"攻速", "armor":"护甲", "magic_resist":"魔抗", "power":"法术强度", "range":"攻击距离", "mana":"法力", "shield":"护盾"}
static var _icons: Dictionary = {}

static func icon(key: String) -> Texture2D:
	if not _icons.has(key): _icons[key] = load("res://assets/ui/compact/%s.svg" % key)
	return _icons[key]

static func trait_icon(trait_data: Trait, unlocked: Array[String]) -> Texture2D:
	if not LINKS.is_known(trait_data, unlocked): return icon("unknown")
	var badge := trait_data.icon as Texture2D
	if not badge: badge = BADGES.for_species(trait_data.link_id)
	return badge if badge else icon("species")

static func role_keys(stats: UnitStats) -> Array[String]:
	var result: Array[String] = []
	if stats.team == UnitStats.Team.ENEMY:
		var enemy: Dictionary = preload("res://data/enemies/enemy_counter_rules.gd").for_stats(stats)
		result.append("damage")
		if enemy.has("reflect") or stats.armor >= 20: result.append("tank")
		if enemy.has("revive") or enemy.has("reanimate") or enemy.has("heal"): result.append("heal")
		return result
	var role: String = str(PASSIVES.get_entry(stats.get_unit_id()).get("role_key","damage"))
	result.append(role)
	if result.is_empty(): result.append("damage")
	return result

static func skill_description(stats: UnitStats) -> String:
	var result: String = PASSIVES.description_for(stats.get_unit_id(), stats.tier) if stats.team == UnitStats.Team.PLAYER else ENEMY_SKILLS.description(stats)
	if stats.team == UnitStats.Team.PLAYER and stats.get_unit_id() == "crab":
		result += "\n" + GameLocale.format("已积累锻造进度：%d", [int(PlayerStats.animal_utility_state.get("forge_progress", 0))])
	if result.is_empty(): result = "按自身攻击距离进行普通攻击。" if not stats.ability else "主动技能在法力蓄满后释放。"
	return result

static func trait_description(trait_data: Trait, unlocked: Array[String]) -> String:
	var text := LINKS.description(trait_data, unlocked)
	if not LINKS.is_known(trait_data, unlocked): return GameLocale.text(text)
	return GameLocale.text(text.get_slice("\n", 0)) + "\n" + GameLocale.text("同族群的不同动物上阵计数；全队受益。")

static func number(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value
