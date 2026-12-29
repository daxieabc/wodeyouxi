extends RefCounted
## Read-only forecasts use distinct deployed identities and actual merge tiers.
const SPECIES := preload("res://data/roster/animal_species.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const PROGRESS := preload("res://custom_nodes/hero_progression.gd")
static var _traits: Dictionary = {}

# Personal bookmarks are independent of the two tracked species and the
# recommended pool. The run already saves and resets guidance_state.
static func is_target(id: String) -> bool:
	return id in PlayerStats.guidance_state.get("recruit_targets", [])

static func toggle_target(id: String) -> void:
	if id.is_empty(): return
	var targets: Array = PlayerStats.guidance_state.get("recruit_targets", [])
	if id in targets: targets.erase(id)
	else: targets.append(id)
	PlayerStats.guidance_state["recruit_targets"] = targets
	PlayerStats.recruit_changed.emit()

static func matchup_hints(battle: BattleStats, deployed: Array) -> Dictionary:
	var hints := {}
	if not battle: return hints
	var rules := preload("res://data/enemies/enemy_counter_rules.gd")
	for enemy: UnitStats in battle.enemies:
		if enemy.is_boss: hints.tiger = "首领战 · 连咬范围内生命上限最高的敌人"
		for skill in rules.mechanism_names(rules.for_stats(enemy)):
			match skill:
				"护盾": hints.beagle = "敌方有盾 · 普攻蓄力削盾"
				"轰击": hints.red_crowned_crane = "敌方有轰击 · 危急时群体急救"
				"枯萎": hints.elephant = "敌方有枯萎 · 为附近伙伴提供护盾"
				"破甲": hints.polar_bear = "敌方有破甲 · 开盾并减少普攻伤害"
				"召唤":
					hints.blue_whale = "敌方会召唤 · 优先轰击临时随从"
					hints.gorilla = "敌方会召唤 · 横扫缴械临时随从"
	for stats: UnitStats in deployed:
		if not stats.uses_attack_stats(): continue
		if not stats.is_melee(): hints.golden_monkey = "已有远程伙伴 · 靠近可触发协射"
		if stats.uses_magic_attack(): hints.orca = "已有魔法普攻 · 降低目标魔抗"
	return hints

static func trait_for(id: String) -> Trait:
	if _traits.is_empty():
		for entry: Dictionary in SPECIES.get_species():
			_traits[entry.id] = SPECIES.get_trait_for(entry.required_ids[0])
	return _traits.get(id)

static func tracked_ids() -> Array[String]:
	var result: Array[String] = []
	for id in PlayerStats.guidance_state.get("formation_targets", []):
		var link := trait_for(str(id))
		if link and not result.has(str(id)) and result.size() < 2:
			result.append(str(id))
	return result

static func toggle_track(id: String) -> bool:
	var targets := tracked_ids()
	if id in targets:
		targets.erase(id)
	elif targets.size() < 2 and trait_for(id):
		targets.append(id)
	else:
		return false
	PlayerStats.guidance_state["formation_targets"] = targets
	return true

static func unique_ids(deployed: Array) -> Array[String]:
	var result: Array[String] = []
	for stats in deployed:
		if stats is UnitStats and stats.team == UnitStats.Team.PLAYER and stats.get_unit_id() not in result:
			result.append(stats.get_unit_id())
	return result

static func member_count(link: Trait, ids: Array[String]) -> int:
	var count := 0
	for id: String in link.required_ids:
		if id in ids: count += 1
	return count

static func forecast(offer: UnitStats, owned: Array, deployed: Array, unlocked_ids: Variant = null) -> Dictionary:
	var result := {"upgrade_tier": 0, "activates": [], "tracked_match": false}
	if not offer or offer.team != UnitStats.Team.PLAYER: return result
	var unlocked: Array[String] = PROGRESS.get_unlocked_ids() if unlocked_ids == null else unlocked_ids
	if PROGRESS.REPLACEMENTS.canonical_id(offer.get_unit_id()) not in unlocked: return result
	var id := offer.get_unit_id()
	var tiers := {1: 1, 2: 0}
	for stats in owned:
		if stats is UnitStats and stats.get_unit_id() == id and stats.tier in tiers:
			tiers[stats.tier] += 1
	if tiers[1] >= 3:
		result.upgrade_tier = 3 if tiers[2] + int(tiers[1] / 3) >= 3 else 2
	var ids := unique_ids(deployed)
	var tracked := tracked_ids()
	# Only the ten members of an explicitly chosen recommendation are marked.
	# Filling out the shop pool does not add members or auto-track a species.
	var team: Dictionary = PlayerStats.guidance_state.get("recommended_team", {})
	for link: Trait in offer.traits:
		if link.kind != "species": continue
		if link.link_id in tracked: result.tracked_match = true
		var before := member_count(link, ids)
		if LINKS.matches(PlayerStats.hero_id, id):
			result["leader_count"] = mini(before, LINKS.REQUIRED)
		if id in team.get("ids", []) and not link.unit_requirements.is_empty():
			var goal := link.next_requirement(before)
			result["recommendation"] = {"name": team.name, "species": link.name, "count": mini(before, goal), "goal": goal}
		var after := before + int(id not in ids)
		if link.get_level(after) > link.get_level(before):
			result.activates.append({"id": link.link_id, "name": link.name, "level": link.get_level(after), "count": after, "kind": link.kind})
	return result

static func missing_partners(link: Trait, deployed: Array) -> String:
	var ids := unique_ids(deployed)
	var names: PackedStringArray = []
	for id: String in link.required_ids:
		if id in ids: continue
		var stats := UnitStats.get_template(id)
		var suffix := "（未解锁）" if not PROGRESS.is_unlocked("", id) else "（未入本局招募池）" if id not in PlayerStats.candidate_ids else ""
		names.append(stats.name + suffix)
	return "、".join(names)
