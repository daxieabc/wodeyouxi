extends Node
## Temporary combat state is owned by the actor and expires in simulation time.
const CONTROL_KEYS := ["stunned", "sealed", "enemy_seal", "enemy_buried", "silenced", "disarmed", "movement_locked", "move_slow", "attack_slow"]
var unit: Node
var shields: Dictionary = {}
var timed_modifiers: Dictionary = {}
var debuffs: Dictionary = {}
var buffs: Dictionary = {}
var healing_over_time: Array[Dictionary] = []
var cast_locked := false
var mage_echo_used := false
var last_stand_used := false
var bear_recovery_used := false
var attack_count := 0
var duel_stacks := 0
var hunter_stacks := 0
var hunter_target := 0
var synergy_levels: Dictionary = {}

func setup(actor: Node) -> void:
	unit = actor

func _physics_process(delta: float) -> void:
	if unit and not unit.is_dying:
		tick(delta)

func tick(delta: float) -> void:
	if unit.combat_finished: return
	for key in shields.keys():
		shields[key].time -= delta
		if shields[key].time <= 0.0:
			shields.erase(key)
	for key in timed_modifiers.keys():
		timed_modifiers[key].time -= delta
		if timed_modifiers[key].time <= 0.0:
			unit.modifier_handler.get_modifier(timed_modifiers[key].type).remove_value(key)
			timed_modifiers.erase(key)
	for key in debuffs.keys():
		debuffs[key].time -= delta
		if debuffs[key].time <= 0.0:
			debuffs.erase(key)
	for key in buffs.keys():
		buffs[key].time -= delta
		if buffs[key].time <= 0.0:
			buffs.erase(key)
	for entry in healing_over_time.duplicate():
		entry.elapsed += delta
		while entry.elapsed >= 1.0 and entry.ticks > 0:
			entry.elapsed -= 1.0
			entry.ticks -= 1
			unit.heal(unit.stats.get_max_health() * entry.ratio, unit.combat_source())
		if entry.ticks <= 0:
			healing_over_time.erase(entry)

func add_modifier(kind: int, amount: float, percent: bool, source: String, duration := -1.0) -> void:
	if unit.combat_finished: return
	var modifier := ModifierValue.from_amount(amount, percent, source)
	unit.modifier_handler.get_modifier(kind).add_new_value(modifier)
	if duration > 0.0:
		timed_modifiers[source] = {"type": kind, "time": duration}

func shield_total() -> int:
	return roundi(shield_points())


func shield_points() -> float:
	var total := 0.0
	for shield in shields.values():
		total += float(shield.amount)
	return total


func add_strongest_modifier(kind: int, amount: float, source: String, duration: float) -> void:
	if unit.combat_finished: return
	# Same named timed support refreshes its lifetime but never downgrades a
	# stronger currently active instance or stacks multiple copies together.
	var current := float(timed_modifiers.get(source, {}).get("amount", 0.0))
	add_modifier(kind, maxf(current, amount), true, source, duration)
	timed_modifiers[source]["amount"] = maxf(current, amount)

func can_add_shield(source: String, amount: int, duration: float) -> bool:
	if unit.combat_finished or amount <= 0 or unit.is_dying:
		return false
	var has_room: bool = shield_points() < roundi(unit.stats.get_max_health() * 0.6)
	if shields.has(source):
		var shield: Dictionary = shields[source]
		var base := float(shield.amount)
		return shield.time < duration - 0.05 or (base < amount and has_room)
	return has_room

func add_shield(source: String, amount: int, duration: float, caster: Node = null, _animal_roster_source := false) -> bool:
	var synergy: Node = unit.get_synergy()
	var multiplier := 1.0
	if synergy and is_instance_valid(caster):
		multiplier = synergy.shield_multiplier(caster)
	amount = roundi(amount * multiplier)
	if not can_add_shield(source, amount, duration):
		return false
	var prior: Dictionary = shields.get(source, {})
	var old := float(prior.get("amount", 0.0))
	var allowed := maxf(0.0, roundi(unit.stats.get_max_health() * 0.6) - shield_points() + old)
	var granted := minf(maxf(old, amount), allowed)
	shields[source] = {"amount": granted, "time": duration}
	if source.begins_with("animal_") and is_instance_valid(caster) and granted > old:
		CombatSounds.skill(caster, "guard")
	return true

func absorb(damage: float, multiplier := 1.0, ledger: Node = null) -> float:
	if unit.combat_finished: return damage
	var remaining := damage
	var keys := shields.keys()
	keys.sort_custom(func(a, b): return shields[a].time < shields[b].time)
	for key in keys:
		var absorbed := minf(remaining * multiplier, float(shields[key].amount))
		remaining = maxf(0.0, remaining - absorbed / multiplier)
		# Count damage stopped by this layer only. Shield stripping never supplies a hit ledger.
		if key == "leader_guard" and is_instance_valid(ledger):
			ledger.record_leader_absorption(absorbed / multiplier)
		shields[key].amount -= absorbed
		if shields[key].amount <= 0:
			shields.erase(key)
		if remaining <= 0:
			break
	return remaining

func add_debuff(id: String, values: Dictionary, duration: float) -> void:
	if unit.combat_finished: return
	var applied := values.duplicate(true)
	if strongest("control_immune") > 0.0:
		for key: String in CONTROL_KEYS: applied.erase(key)
	if not applied.is_empty():
		debuffs[id] = {"values": applied, "time": duration}

func remove_debuff(id: String) -> void:
	debuffs.erase(id)

func add_buff(id: String, values: Dictionary, duration: float) -> void:
	if unit.combat_finished: return
	buffs[id] = {"values": values.duplicate(true), "time": duration}

func strongest(key: String) -> float:
	# A movement phase can suppress existing control without cleansing unrelated
	# damage debuffs. New control is rejected, so it cannot queue up after immunity.
	if key in CONTROL_KEYS and strongest("control_immune") > 0.0: return 0.0
	var value := 0.0
	for debuff in debuffs.values() + buffs.values():
		value = maxf(value, float(debuff["values"].get(key, 0.0)))
	return value

func cleanse() -> bool:
	if unit.combat_finished or debuffs.is_empty():
		return false
	debuffs.clear()
	var synergy: Node = unit.get_synergy()
	if synergy:
		synergy.cleanse(unit)
	return true

func receive_mana(amount: int) -> int:
	if unit.combat_finished or cast_locked or unit.is_dying or unit.stats.max_mana <= 0:
		return 0
	return unit.gain_mana(amount)

func completed_cast() -> void:
	if unit.combat_finished: return
	cast_locked = false

func after_hurt(health_lost := 0) -> void:
	if unit.combat_finished or unit.is_dying:
		return
	var percent: float = unit.stats.get_health_percentage()
	if not last_stand_used and percent <= 0.35:
		last_stand_used = true
		if PlayerStats.blessings.has("unbroken_line") and unit.stats.team == UnitStats.Team.PLAYER:
			add_shield("last_stand", roundi(unit.stats.get_max_health() * 0.12), 4.0)
