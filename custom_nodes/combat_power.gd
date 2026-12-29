extends RefCounted
## A read-only estimate calibrated by tools/build_combat_ratings.gd.
## The simulator runs offline; showing a tooltip never starts or mutates combat.
const TABLE_PATH := "res://data/balance/combat_ratings.json"
const EXPLANATION := "从我方视角比较当前上阵阵容的强弱，不包含备选席。站位、技能和族群加成会影响实际结果，态势仅供参考。"
static var _table: Dictionary = {}

static func entries() -> Dictionary:
	if _table.is_empty() and FileAccess.file_exists(TABLE_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
		if parsed is Dictionary: _table = parsed.get("entries", {})
	return _table

static func key_for(stats: UnitStats) -> String:
	return "%s:%s:%d" % ["player" if stats.team == UnitStats.Team.PLAYER else "enemy", stats.get_unit_id(), stats.tier]

static func effective_health(values: Dictionary) -> float:
	var mitigation := 0.5 * 100.0 / (100.0 + maxf(0, values.armor)) + 0.5 * 100.0 / (100.0 + maxf(0, values.magic_resist))
	return maxf(1, values.max_health) / mitigation

static func estimate(stats: UnitStats, handler: ItemHandler = null, actor: Node = null) -> int:
	if stats == null: return 0
	var values: Dictionary = preload("res://custom_nodes/unit_inspection.gd").snapshot(stats, handler, actor)
	return estimate_snapshot(stats, values)

static func estimate_snapshot(stats: UnitStats, values: Dictionary) -> int:
	var row: Dictionary = entries().get(key_for(stats), {})
	if row.is_empty():
		# Future uncatalogued units still get a stat-based estimate, never a zero.
		return maxi(1, roundi(10 * sqrt(effective_health(values) * maxf(0.5, 1.3 * _basic_damage(stats,values) * values.attack_speed))))
	var base: Dictionary = row.baseline
	var health_ratio := effective_health(values) / effective_health(base)
	var base_dps := _basic_damage(stats,base) * float(base.attack_speed)
	var strike_ratio := _basic_damage(stats,values) * float(values.attack_speed) / base_dps if base_dps > 0 else 1.0
	var magic_ratio := maxf(0.0, float(values.power)) / float(base.power) if float(base.power) > 0 else 1.0
	var score: float = row.score
	var offense_ratio := magic_ratio
	if float(base.attack_speed) > 0:
		# Samples do not attribute every passive proc to AD/AP separately. Use a
		# conservative blend instead of presenting an exact per-skill prediction.
		var support_share := (float(row.healing) + 0.6 * float(row.absorbed)) / maxf(1.0, float(row.damage) + float(row.healing) + 0.6 * float(row.absorbed))
		offense_ratio = lerpf(strike_ratio, magic_ratio, 0.25 + 0.6 * support_share)
	# Unused AP in old measurements contributed no damage or healing. Removing
	# that placeholder must not lower the score or let AP buffs inflate it.
	if not stats.uses_ability_power():
		offense_ratio = strike_ratio if stats.uses_attack_stats() else 1.0
	if stats.team == UnitStats.Team.ENEMY and not stats.counter_skills_enabled:
		score = row.get("core_score", 10 * sqrt(effective_health(base) * maxf(0.5, 1.3 * base.attack * base.attack_speed)))
		offense_ratio = strike_ratio
	return maxi(1, roundi(score * sqrt(maxf(0.01, health_ratio * offense_ratio))))

static func _basic_damage(stats: UnitStats, values: Dictionary) -> float:
	# Always recompute from current AP/AD so copied snapshots cannot carry stale DPS.
	return stats.get_basic_attack_damage(float(values.attack),float(values.power))

static func team_total(units: Array) -> int:
	var total := 0
	for unit in units:
		if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_in_group("units"): continue
		total += estimate(unit.stats, unit.item_handler, unit)
	return total
