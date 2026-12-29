extends Node
## Periodic effects use simulation time; no equipment effect creates a normal attack.
const STATE = preload("res://data/game_state/game_state.tres")
var unit: BattleUnit
var item_id := ""
var config: Dictionary = {}
var elapsed := 0.0
var aura_elapsed := 0.0
var ramp_stacks := 0
var low_health_used := false
var active := true
var physical_item: Item
var memory: Dictionary = {}
var source_key := ""

func setup(actor: BattleUnit, id: String, data: Dictionary, item: Item = null) -> void:
	unit = actor
	item_id = id
	config = data.duplicate(true)
	physical_item = item
	memory = item.combat_state if item else {}
	source_key = "equipment_special_%s_%s" % [id, item.get_instance_id() if item else get_instance_id()]
	elapsed = float(memory.get("period_elapsed", 0.0))
	ramp_stacks = int(memory.get("ramp_stacks", 0))
	low_health_used = bool(memory.get("low_health_used", false))
	add_to_group("equipment_effects")
	unit.died.connect(_on_owner_died)
	if config.has("opening_shield") and not memory.get("opening_used", false):
		memory.opening_used = true
		for ally in _allies():
			ally.effects.add_shield(source_key, roundi(ally.stats.get_max_health() * config.opening_shield), config.duration, unit)
	if ramp_stacks > 0 and config.has("ramp"):
		unit.effects.add_modifier(Modifier.Type.UNIT_AD, float(config.ramp) * ramp_stacks, true, source_key + "_ramp")
	_refresh_auras()

func _physics_process(delta: float) -> void:
	tick(delta)

func _live(actor) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and not actor.is_dying and actor.stats.health > 0

func _allies() -> Array:
	return get_tree().get_nodes_in_group("player_units" if unit.stats.team == UnitStats.Team.PLAYER else "enemy_units").filter(func(actor): return _live(actor))

func _nearby(allies := true) -> Array:
	var group := "player_units" if (unit.stats.team == UnitStats.Team.PLAYER) == allies else "enemy_units"
	return get_tree().get_nodes_in_group(group).filter(func(actor): return _live(actor) and unit.get_battle_center().distance_to(actor.get_battle_center()) <= float(config.get("radius",128.0)))

func tick(delta: float) -> void:
	if not active or not _live(unit) or not STATE.is_battling(): return
	if config.get("blink", false) and not memory.get("blink_used", false) and unit.can_act(): _blink()
	if float(config.get("mana_regen", 0.0)) > 0.0: unit.gain_mana(float(config.mana_regen) * maxf(0.0, delta))
	if config.has("last_stand") and not low_health_used and unit.stats.get_health_percentage() < float(config.threshold):
		low_health_used = true
		memory.low_health_used = true
		unit.effects.add_shield(source_key, roundi(unit.stats.get_max_health() * config.last_stand), config.duration, unit)
	_try_panic_cleanse()
	aura_elapsed += maxf(0.0,delta)
	if aura_elapsed >= 1.0:
		aura_elapsed = fmod(aura_elapsed,1.0)
		_refresh_auras()
		if config.has("shred"):
			for enemy in _nearby(false): enemy.effects.add_debuff("equipment_" + item_id, {"magic_resist_reduction":float(config.shred)}, 1.2)
	if not config.has("period"): return
	elapsed += maxf(0.0,delta)
	while elapsed >= float(config.period) and _live(unit):
		elapsed -= float(config.period)
		_trigger_periodic()
	memory.period_elapsed = elapsed

func _trigger_periodic() -> void:
	if config.has("self_heal"):
		unit.heal(unit.stats.get_max_health() * float(config.self_heal), unit.combat_source())
	if config.has("heal"):
		var candidates := _nearby().filter(func(actor): return actor.stats.health < actor.stats.get_max_health())
		candidates.sort_custom(func(a,b):
			if is_equal_approx(a.stats.get_health_percentage(), b.stats.get_health_percentage()): return a.combat_id < b.combat_id
			return a.stats.get_health_percentage() < b.stats.get_health_percentage())
		# Every carrier gets the item's base healing. Only animals whose own
		# skills use AP scale it with their effective spell power.
		var power := 1.0
		if unit.stats.uses_ability_power():
			power = clampf(unit.modifier_handler.get_modified_value(unit.stats.ability_power, Modifier.Type.UNIT_AP),0.0,250.0) / 100.0
		for index in mini(candidates.size(),int(config.targets)):
			candidates[index].heal(unit.stats.get_max_health() * float(config.heal) * power, unit.combat_source())
	if config.has("cleanse"):
		unit.effects.cleanse()
		for ally in _nearby():
			if ally != unit and not ally.effects.debuffs.is_empty():
				ally.effects.cleanse()
				break
	if config.has("ramp"):
		ramp_stacks = mini(ramp_stacks + 1,int(config.stacks))
		memory.ramp_stacks = ramp_stacks
		unit.effects.add_modifier(Modifier.Type.UNIT_AD, float(config.ramp) * ramp_stacks,true,source_key + "_ramp")

func before_damage(source: Dictionary, amount: float) -> float:
	if not active or not _live(unit) or source.get("transfer", false): return amount
	var reduction := float(config.get("flat_reduction", 0.0))
	return maxf(1.0, amount - reduction) if reduction > 0.0 and amount > 0.0 else amount

func on_normal_attack_hit(target: BattleUnit, source: Dictionary, life_damage: int, attack_damage := -1.0) -> void:
	if not active or not _live(unit) or unit.combat_finished or not _ordinary_attack(source): return
	if life_damage > 0 and config.has("lifesteal"):
		unit.heal(float(life_damage) * float(config.lifesteal), _source("lifesteal"))
	if not config.has("chain_every"): return
	var attacks := int(memory.get("attack_count", 0)) + 1
	memory.attack_count = attacks
	if attacks % maxi(1, int(config.chain_every)) != 0: return
	var candidates := _opponents().filter(func(other): return other != target and other.get_battle_center().distance_to(target.get_battle_center()) <= float(config.get("chain_radius", 144.0)))
	candidates.sort_custom(func(a, b):
		var da: float = a.get_battle_center().distance_squared_to(target.get_battle_center())
		var db: float = b.get_battle_center().distance_squared_to(target.get_battle_center())
		return a.get_instance_id() < b.get_instance_id() if is_equal_approx(da, db) else da < db)
	if candidates.is_empty(): return
	var packet := _source("chain")
	packet.damage_kind = "magic"
	packet.extra_attack = true
	packet.no_mana = true
	packet.attack_direction = (candidates[0].get_battle_center() - target.get_battle_center()).normalized()
	var base := attack_damage if attack_damage >= 0.0 else unit.get_basic_attack_damage()
	candidates[0]._on_hurt(base * float(config.get("chain_ratio", 0.6)), packet)

func on_damage_taken(source: Dictionary, _life_damage: int) -> void:
	if not active or not _live(unit) or unit.combat_finished: return
	_try_panic_cleanse()
	if not config.has("reflect") or not _ordinary_attack(source): return
	var reference := source.get("actor") as WeakRef
	var attacker := reference.get_ref() as BattleUnit if reference else null
	if not _live(attacker) or attacker.stats.team == unit.stats.team: return
	var amount := float(config.reflect)
	if not attacker.stats.is_melee(): amount *= float(config.get("reflect_ranged_ratio", 0.5))
	var packet := _source("reflect")
	packet.damage_kind = "magic"
	packet.reflected = true
	packet.no_mana = true
	attacker._on_hurt(amount, packet)

func _ordinary_attack(source: Dictionary) -> bool:
	return bool(source.get("normal_attack", false)) and not source.get("extra_attack", false) and not source.get("reflection", false) and not source.get("reflected", false) and not source.has("equipment_effect") and not source.has("companion_link")

func _source(kind: String) -> Dictionary:
	var packet := unit.combat_source()
	packet.equipment_effect = item_id
	packet.equipment_kind = kind
	return packet

func _try_panic_cleanse() -> void:
	if not config.get("panic_cleanse", false) or memory.get("panic_used", false): return
	if unit.stats.get_health_percentage() > float(config.get("threshold", 0.35)): return
	memory.panic_used = true
	unit.effects.cleanse()
	unit.effects.add_buff(source_key + "_immunity", {"control_immune": 1.0}, float(config.get("control_immunity", 3.0)))

func _opponents() -> Array:
	return get_tree().get_nodes_in_group("enemy_units" if unit.stats.team == UnitStats.Team.PLAYER else "player_units").filter(func(actor): return _live(actor))

func _blink() -> void:
	var enemies := _opponents()
	enemies.sort_custom(func(a, b):
		var da: float = unit.get_battle_center().distance_squared_to(a.get_battle_center())
		var db: float = unit.get_battle_center().distance_squared_to(b.get_battle_center())
		return a.get_instance_id() < b.get_instance_id() if is_equal_approx(da, db) else da > db)
	if enemies.is_empty(): return
	var target := enemies[0] as BattleUnit
	var radius := unit.stats.get_body_radius() + target.stats.get_body_radius() + 8.0
	var destination := UnitNavigation.NO_POSITION
	for ring in [radius, radius + 22.0, radius + 44.0]:
		for sample in 16:
			var point: Vector2 = target.get_battle_center() + Vector2.from_angle(PI * 0.5 + TAU * sample / 16.0) * float(ring)
			if UnitNavigation.can_occupy_position(unit, point):
				destination = point
				break
		if destination != UnitNavigation.NO_POSITION: break
	if destination == UnitNavigation.NO_POSITION or not UnitNavigation.teleport_unit(unit, destination): return
	memory.blink_used = true
	unit.effects.add_modifier(Modifier.Type.UNIT_ATKSPEED, float(config.get("blink_haste", 0.35)), true, source_key + "_haste", float(config.get("blink_duration", 4.0)))
	var was_enabled := unit.unit_ai.enabled
	if was_enabled:
		unit.unit_ai.enabled = false
		unit.unit_ai.enabled = true
	unit.skin.face_direction(target.get_battle_center() - unit.get_battle_center())

func detach() -> void:
	if not active: return
	active = false
	memory.period_elapsed = elapsed
	if is_instance_valid(unit) and is_instance_valid(unit.effects):
		for key in [source_key + "_ramp", source_key + "_haste"]:
			for kind in [Modifier.Type.UNIT_AD, Modifier.Type.UNIT_ATKSPEED]: unit.modifier_handler.get_modifier(kind).remove_value(key)
			unit.effects.timed_modifiers.erase(key)
		unit.effects.shields.erase(source_key)
		unit.effects.buffs.erase(source_key + "_immunity")
	_refresh_auras()

func _refresh_auras() -> void:
	if not config.has("aura") or not is_inside_tree() or not is_instance_valid(unit): return
	for target in _allies():
		var supported := false
		for effect in get_tree().get_nodes_in_group("equipment_effects"):
			if effect.active and effect.item_id == item_id and effect._live(effect.unit) and effect.unit.stats.team == target.stats.team and effect.unit.get_battle_center().distance_to(target.get_battle_center()) <= float(effect.config.get("radius",128.0)):
				supported = true
				break
		for stat in config.aura:
			var source := "equipment_aura_%s_%d" % [item_id,stat[0]]
			if supported: target.effects.add_modifier(stat[0],stat[1],stat[2],source)
			else: target.modifier_handler.get_modifier(stat[0]).remove_value(source)

func _on_owner_died(_actor) -> void:
	active = false
	_refresh_auras()

func _exit_tree() -> void:
	detach()
