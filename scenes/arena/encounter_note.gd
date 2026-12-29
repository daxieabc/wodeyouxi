extends RefCounted
## Read the locked lineup so retries and map previews agree with the battlefield.
const RULES := preload("res://data/enemies/enemy_counter_rules.gd")
const CATALOG := preload("res://data/enemies/enemy_catalog.gd")

static func caption(battle: BattleStats, full := false) -> String:
	if not battle: return ""
	match battle.mechanic_variant:
		"tempo":
			var i := battle.tempo_actor_index
			if i < 0 or i >= battle.enemies.size() or battle.tempo_kind.is_empty(): return ""
			var actor := GameLocale.text(battle.enemies[i].name)
			var skill := GameLocale.text(RULES.LABELS.get(battle.tempo_kind, battle.tempo_kind))
			var percent := roundi(battle.mechanic_multiplier * 100)
			if full:
				return GameLocale.text("%s的%s冷却缩至%d%%，预警时间不变。") % [actor, skill, percent]
			return "%s · %s %s" % [actor, skill, GameLocale.text("冷却 %d%%") % percent]
		"cooperation", "flank_volley", "rear_drain":
			return GameLocale.text(battle.mechanic_preview)
	if PlayerStats.difficulty_level == 1:
		match battle.encounter_id:
			"forest_guided_healer": return GameLocale.text("从侧翼接近后排治疗者")
			"forest_guided_volley": return GameLocale.text("分散站位，减少同时被轰击。")
	return ""

static func marked_skill(battle: BattleStats, grid: UnitGrid, unit: Unit) -> String:
	if not battle: return ""
	if battle.mechanic_variant == "tempo":
		var i := battle.tempo_actor_index
		if i >= 0 and i < battle.enemies_position.size() and grid.units.get(battle.enemies_position[i]) == unit:
			return RULES.LABELS.get(battle.tempo_kind, "")
	elif battle.mechanic_variant == "cooperation" and not battle.mechanic_preview.is_empty():
		var change: Dictionary = CATALOG.encounter_config(battle.encounter_id).get("cooperation", {})
		if unit.stats.get_unit_id() == change.get("replacement_id", ""): return "cooperation"
	return ""
