extends RefCounted
## Reading a preparation piece must not apply modifiers to its saved stats.
## Live actors already contain modified max health and their real attack cadence.
static func snapshot(stats: UnitStats, handler: ItemHandler, actor: Node = null) -> Dictionary:
	var live := actor is BattleUnit
	if not live and stats.team == UnitStats.Team.PLAYER:
		var items: Array = handler.equipped_items if is_instance_valid(handler) else []
		var deployed := true
		var room: Room
		if actor is Unit:
			var arena := preload("res://custom_nodes/relic_service.gd").live_arena()
			deployed = arena != null and arena.arena_unit_grid.get_all_units().has(actor)
			if arena and arena.is_ancestor_of(actor): room = arena.loot_room
		var values: Dictionary = preload("res://custom_nodes/camp_training_preview.gd").snapshot({"stats": stats, "items": items, "deployed": deployed, "room":room})
		values.merge({"live": false, "health": values.max_health, "mana": stats.mana, "max_mana": stats.max_mana, "shield": 0})
		return values
	var attacking: bool = actor.can_auto_attack() if live else stats.uses_attack_stats()
	if live and actor.combat_finished: attacking = actor.final_attack_capable
	var health: int = stats.get_max_health() if live else roundi(_value(stats.get_max_health(), Modifier.Type.UNIT_MAXHEALTH, handler, actor))
	var rate: float = 1.0 / actor.get_attack_interval() if live else clampf(_value(stats.attack_speed, Modifier.Type.UNIT_ATKSPEED, handler, actor), 0.4, 3.0)
	var armor := _value(stats.armor, Modifier.Type.UNIT_ARMOR, handler, actor)
	var resistance := _value(stats.magic_resist, Modifier.Type.UNIT_MAGICRESIST, handler, actor)
	if live:
		armor = actor.get_resistance(false)
		resistance = actor.get_resistance(true)
	var result := {
		"live": live, "can_attack": attacking,
		"health": stats.health if live else health, "max_health": health,
		"mana": stats.mana, "max_mana": stats.max_mana,
		"attack": (actor.get_attack_power() if live else _value(stats.get_attack_damage(), Modifier.Type.UNIT_AD, handler, actor)) if stats.uses_physical_attack() else 0.0,
		"attack_speed": rate if attacking else 0.0,
		"power": _value(stats.get_ability_power(), Modifier.Type.UNIT_AP, handler, actor) if stats.uses_ability_power() else 0.0,
		"armor": armor, "magic_resist": resistance,
		"shield": actor.effects.shield_total() if live and actor.effects else 0,
	}
	result["basic_attack"] = stats.get_basic_attack_damage(result.attack,result.power)
	return result

static func _value(base: float, kind: Modifier.Type, handler: ItemHandler, actor: Node) -> float:
	if actor is BattleUnit:
		return actor.modifier_handler.get_modified_value(base, kind)
	var modifier := Modifier.new(kind)
	if is_instance_valid(handler):
		for index in handler.equipped_items.size():
			var item: Item = handler.equipped_items[index]
			if not item or item.is_global() or not item.modifiers.has(kind): continue
			var value := item.modifiers[kind].duplicate() as ModifierValue
			value.source = "inspection_%d" % index
			modifier.add_new_value(value)
	return modifier.get_modified_value(base)
