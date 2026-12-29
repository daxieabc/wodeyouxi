extends RefCounted
## Production rules are compiled from the approved October 11 workbook.
const LABELS := {"seal":"封印", "blink":"闪现", "revive":"回魂", "reanimate":"役魂", "reflect":"反伤", "mend":"疗愈", "ward":"护盾", "rally":"分组号令", "slow":"迟缓", "sunder":"破甲", "blight":"枯萎", "volley":"轰击", "drain":"汲取", "death_burst":"余爆", "pull":"拉取", "siphon":"蚀能", "summon":"召唤", "soul_link":"护魂挽歌", "damage_boost":"催魂战鼓"}
static var _expanded: Dictionary = {}
const FLANK_RADIUS := 1.5 * Arena.CELL_SIZE.x

# Select two distinct rearmost positions, then give the leftmost to the
# left caster. Preview and actual opening casts use the same locked anchors.
static func flank_anchors(centers: Array[Vector2]) -> Array[Vector2]:
	if centers.size() < 2: return centers.duplicate()
	var sorted: Array[Vector2] = centers.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2): return a.y > b.y if a.y != b.y else a.x < b.x)
	var left: Vector2 = sorted[0]
	var right: Vector2 = sorted[1]
	for point: Vector2 in sorted.slice(2):
		if point.y != right.y: break
		right = point
	if right.x < left.x: return [right, left]
	return [left, right]

static func expanded_rules() -> Dictionary:
	if _expanded.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies/enemy_combat_v2.json"))
		if parsed is Dictionary: _expanded = parsed
	return _expanded

static func rules_for_id(id: String) -> Dictionary:
	return expanded_rules().get(id, {}).get("rules", {}).duplicate(true)

static func damage_multiplier(stats: UnitStats) -> float:
	if not stats or stats.team != UnitStats.Team.ENEMY: return 1.0
	# Applies to this enemy's damage, including basic attacks in introductory rooms.
	# Direct heals, shields, control durations and transferred loss are unchanged.
	# Drain/siphon still use actual damage dealt, so their returns naturally fall.
	return float(expanded_rules().get(stats.get_unit_id(), {}).get("damage_multiplier", 1.0))

static func bind_reinforcement(battle: BattleStats) -> void:
	# Rebuild the action override on private arena copies only. The locked
	# battle fields persist both in a save and in a shared expedition.
	if battle.mechanic_variant not in ["flank_volley", "rear_drain"]: return
	if battle.tempo_actor_index < 0 or battle.tempo_actor_index >= battle.enemies.size(): return
	var caster_id := battle.enemies[battle.tempo_actor_index].get_unit_id()
	for i in battle.enemies.size():
		var enemy := battle.enemies[i]
		if enemy.get_unit_id() == caster_id:
			var effect := {"kind":battle.tempo_kind, "cooldown":battle.mechanic_multiplier}
			if battle.mechanic_variant == "flank_volley":
				effect.wing = 0 if battle.enemies_position[i].x < 4 else 1
			enemy.set_meta("reinforced_action", effect)

static func for_stats(stats: UnitStats) -> Dictionary:
	if not stats or stats.team != UnitStats.Team.ENEMY or not stats.counter_skills_enabled:
		return {}
	var rules := rules_for_id(stats.get_unit_id())
	if not stats.has_meta("reinforced_action"): return rules
	var reinforcement: Dictionary = stats.get_meta("reinforced_action")
	for action: Dictionary in rules.get("actions", []):
		if action.kind != reinforcement.kind: continue
		action.interval *= reinforcement.cooldown
		if action.kind == "volley":
			action.radius = FLANK_RADIUS
			action.wing = reinforcement.wing
		elif action.kind == "drain":
			action.target = "rear"
	return rules

static func description(stats: UnitStats) -> String:
	return load("res://scenes/ui/enemy_skill_text.gd").description(stats)

static func description_for_id(id: String) -> String:
	if not expanded_rules().has(id): return ""
	var stats := load("res://data/enemies/%s.tres" % id).duplicate() as UnitStats
	stats.unit_id = id
	return description(stats)

static func boss_params(id: String) -> Dictionary:
	return expanded_rules().get(id, {}).get("boss_params", {}).duplicate(true)

static func mechanism_names(rules: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for key: String in LABELS:
		if rules.has(key): result.append(str(LABELS[key]))
	for action: Dictionary in rules.get("actions", []):
		var label := str(LABELS.get(str(action.kind), action.kind))
		if not result.has(label): result.append(label)
	if rules.has("boss"):
		for label: String in expanded_rules().get(str(rules.boss), {}).get("mechanisms", []):
			if not result.has(label): result.append(label)
	return result

static func encounter_summary(battle: BattleStats) -> String:
	var names: Array[String] = []
	for stats: UnitStats in battle.enemies:
		var rules := for_stats(stats)
		for label: String in mechanism_names(rules):
			if not names.has(label): names.append(label)
	if not battle.blocked_deployment_cells.is_empty(): names.push_front("禁部署")
	return " / ".join(names)

static func configure_encounter(battle: BattleStats, _band: String, _rng: RandomNumberGenerator) -> void:
	# Every authored starting unit keeps its own mechanisms, including opening
	# encounters and boss escorts. Temporary summons/spirits disable their
	# mechanisms when they are created; they never pass through this setup.
	for enemy: UnitStats in battle.enemies:
		enemy.counter_skills_enabled = true
	# Authored v2 mechanics use visible products and cast warnings instead of
	# adding unrelated random restrictions to the player's preparation board.
	battle.blocked_deployment_cells.clear()
