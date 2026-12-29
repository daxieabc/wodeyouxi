extends RefCounted

const BLESSINGS := preload("res://data/campaign/blessing_service.gd")

## Persistent, position-independent modifiers shared by combat and camp previews.
## Rows are [Modifier.Type, amount, percent, source]; previews may supply a
## proposed training without changing the actual per-run training dictionary.
static func permanent_modifiers(stats: UnitStats, proposed_training := "", room: Room = null) -> Array[Array]:
	var result: Array[Array] = []
	if PlayerStats.design_version != "expedition_v0.3": return result
	if stats.team == UnitStats.Team.PLAYER:
		const MORALE := preload("res://custom_nodes/morale_rules.gd")
		result.append_array(MORALE.modifier_rows(MORALE.combat_value(PlayerStats.hp, room)))
	if PlayerStats.animal_health_bonus > 0.0:
		result.append([Modifier.Type.UNIT_MAXHEALTH, PlayerStats.animal_health_bonus, true, "apothecary_vigor"])
	var medicine_types := {"attack":Modifier.Type.UNIT_AD, "armor":Modifier.Type.UNIT_ARMOR,
		"power":Modifier.Type.UNIT_AP, "speed":Modifier.Type.UNIT_ATKSPEED, "resist":Modifier.Type.UNIT_MAGICRESIST}
	for key: String in medicine_types:
		var amount := float(PlayerStats.apothecary_bonuses.get(key,0.0))
		if amount > 0:
			result.append([medicine_types[key],amount,key in ["attack","speed"],"apothecary_"+key])
	var hero: String = PlayerStats.hero_id
	if hero == "warrior":
		result.append([Modifier.Type.UNIT_MAXHEALTH, 0.08, true, "hero_hp"])
	elif hero == "ranger":
		result.append([Modifier.Type.UNIT_AD, 0.08, true, "hero_ad"])
		if stats.attack_range >= 3:
			result.append([Modifier.Type.UNIT_ATKSPEED, 0.08, true, "hero_as"])
	elif hero == "wizard" and stats.uses_ability_power():
		result.append([Modifier.Type.UNIT_AP, 15, false, "hero_ap"])
	# Old camps recorded one String. Legacy species that merge identities may
	# carry distinct already-paid trainings. Preserve each old grant once;
	# new, repeatable investments are stored separately on the individual copy.
	var training: Variant = PlayerStats.training_by_id.get(stats.get_unit_id(), "")
	var training_values: Array = training if training is Array else [training]
	for kind in training_values:
		match kind:
			"attack": result.append([Modifier.Type.UNIT_AD, 0.08, true, "training_attack"])
			"health": result.append([Modifier.Type.UNIT_MAXHEALTH, 0.10, true, "training_health"])
			"power": result.append([Modifier.Type.UNIT_AP, 10, false, "training_power"])
	result.append_array(preload("res://custom_nodes/camp_training_rules.gd").modifier_rows(stats, proposed_training))
	for id: String in PlayerStats.blessings:
		match id:
			"claws_out": result.append([Modifier.Type.UNIT_AD, 10, false, id])
			"spirit_sprout": result.append([Modifier.Type.UNIT_AP, 15, false, id])
			"travel_together": result.append([Modifier.Type.UNIT_MAXHEALTH, 20, false, id])
	return result

static func apply(unit: BattleUnit, tile: Vector2i, _tracker: TraitTracker, is_boss: bool, room: Room = null) -> void:
	if PlayerStats.design_version != "expedition_v0.3": return
	var fx: Node = unit.effects
	for row: Array in permanent_modifiers(unit.stats, "", room):
		fx.add_modifier(row[0], row[1], row[2], row[3])
	if PlayerStats.hero_id == "warrior" and tile.y in [3, 4]:
		fx.add_modifier(Modifier.Type.UNIT_ARMOR, 4, false, "hero_front")
		fx.add_modifier(Modifier.Type.UNIT_MAGICRESIST, 4, false, "hero_front")
	for id: String in PlayerStats.blessings:
		match id:
			"coordinated_rush": fx.add_modifier(Modifier.Type.UNIT_ATKSPEED, BLESSINGS.RUSH_SPEED, true, id, BLESSINGS.RUSH_SECONDS)
			"final_horn":
				if is_boss:
					fx.add_modifier(Modifier.Type.UNIT_AD, 0.12, true, id)
					fx.add_modifier(Modifier.Type.UNIT_AP, 12, false, id)
	unit.set_meta("deployment_tile", tile)

static func apply_opening(allies: Array) -> void:
	for unit: BattleUnit in allies:
		if PlayerStats.hero_id == "wizard" and unit.stats.max_mana > 0:
			unit.gain_mana(roundi(unit.stats.max_mana * 0.2))
		var tile: Vector2i = unit.get_meta("deployment_tile", Vector2i(-100, -100))
		var adjacent := false
		for other: BattleUnit in allies:
			if unit == other: continue
			var offset: Vector2i = other.get_meta("deployment_tile", Vector2i.ZERO) - tile
			if absi(offset.x) + absi(offset.y) == 1: adjacent = true
		if adjacent and PlayerStats.blessings.has("neighbor_watch"):
			unit.effects.add_modifier(Modifier.Type.UNIT_ARMOR, 5, false, "neighbor_watch")
			unit.effects.add_modifier(Modifier.Type.UNIT_MAGICRESIST, 5, false, "neighbor_watch")
