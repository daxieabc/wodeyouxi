extends RefCounted
## Owned-copy comparisons, with no actors, writes, purchases or combat triggers.
const RULES := preload("res://custom_nodes/camp_training_rules.gd")
const BONUSES := preload("res://custom_nodes/battle_bonuses.gd")
const TEAM_GEAR := preload("res://custom_nodes/relic_service.gd")
const METRICS := ["max_health", "attack", "attack_speed", "power", "armor", "magic_resist"]

static func owned_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in PlayerStats.current_units_info.size():
		var info: Dictionary = PlayerStats.current_units_info[index]
		var stats := info.get("state") as UnitStats
		if not stats or stats.team != UnitStats.Team.PLAYER or stats.get_unit_id().is_empty(): continue
		result.append({"key": str(index), "index": index, "id": stats.get_unit_id(), "stats": stats,
			"party_id": str(info.get("party_id", "")),
			"items": info.get("items", []).duplicate(), "pos": info.get("pos", Vector2.ZERO), "deployed": TEAM_GEAR.is_saved_deployed(info)})
	return result

static func compare(entry: Dictionary, kind: String) -> Dictionary:
	var before := snapshot(entry)
	var reason := RULES.error(entry, kind)
	var after := snapshot(entry, kind) if reason.is_empty() else before.duplicate()
	var delta: Dictionary = {}
	for metric: String in METRICS:
		delta[metric] = after.get(metric, 0) - before.get(metric, 0)
	return {"before": before, "after": after, "delta": delta, "trainable": reason.is_empty(), "can_train": reason.is_empty(), "reason": reason}

static func snapshot(entry: Dictionary, proposed_training := "") -> Dictionary:
	var stats := entry.get("stats") as UnitStats
	if not stats: return {}
	var modifiers: Dictionary = {}
	for kind in range(Modifier.Type.NO_MODIFIER): modifiers[kind] = Modifier.new(kind)
	var items: Array = entry.get("items", [])
	for index in items.size():
		var item := items[index] as Item
		if not item or item.is_global(): continue
		for kind: int in item.modifiers:
			if not modifiers.has(kind): continue
			var value := item.modifiers[kind].duplicate() as ModifierValue
			value.source = "camp_equipment_%d" % index
			modifiers[kind].add_new_value(value)
	for row: Array in BONUSES.permanent_modifiers(stats, proposed_training, entry.get("room")):
		_add_modifier(modifiers, row)
	var team_items: Array = TEAM_GEAR.deployed_team_items() if entry.get("deployed", true) else []
	for canonical: Item in team_items:
		for row: Array in canonical.effect_data.get("team_stats", []):
			_add_modifier(modifiers, [row[0], row[1], row[2], "global_relic_" + String(canonical.id)])
	var attacking := stats.uses_attack_stats()
	var base_health := stats.max_health[stats.tier - 1] + stats.permanent_health
	var flat_health := stats.get_max_health() - base_health
	var adjusted_health := roundi(modifiers[Modifier.Type.UNIT_MAXHEALTH].get_modified_value(base_health))
	var result := {
		"max_health": maxi(1, adjusted_health) + flat_health,
		"attack": modifiers[Modifier.Type.UNIT_AD].get_modified_value(stats.get_attack_damage()) if stats.uses_physical_attack() else 0.0,
		"attack_speed": clampf(modifiers[Modifier.Type.UNIT_ATKSPEED].get_modified_value(stats.attack_speed), 0.4, 3.0) if attacking else 0.0,
		"power": maxf(0.0, modifiers[Modifier.Type.UNIT_AP].get_modified_value(stats.get_ability_power())) if stats.uses_ability_power() else 0.0,
		"armor": modifiers[Modifier.Type.UNIT_ARMOR].get_modified_value(stats.armor),
		"magic_resist": modifiers[Modifier.Type.UNIT_MAGICRESIST].get_modified_value(stats.magic_resist),
		"can_attack": attacking,
	}
	result["basic_attack"] = stats.get_basic_attack_damage(result.attack,result.power)
	return result

static func _add_modifier(modifiers: Dictionary, row: Array) -> void:
	var value := ModifierValue.from_amount(float(row[1]), bool(row[2]), str(row[3]))
	modifiers[int(row[0])].add_new_value(value)
