extends "res://custom_nodes/companion_links_runtime.gd"
## Species bonuses and individual three-star branches. Counters belong to the
## combat instance, never to the saved piece or to another animal of its kind.
const EVOLUTIONS := preload("res://data/roster/evolutions.gd")
const SUPPORT := ["heal", "regen", "shield", "mana", "cleanse", "guard", "fury", "haste", "swift", "evade", "leech"]
const DOT := ["poison", "burn", "burn_ap"]
const PREFIX := "evolution_"
var _forms: Dictionary = {}
var _timers: Array[Dictionary] = []
var _rescuers: Array[Dictionary] = []
var _pulses: Dictionary = {}


func _active_link_definitions(_ids: Array) -> Array:
	return []


func prepare_team(new_allies: Array, new_enemies: Array, seed_value := 0) -> void:
	super.prepare_team(new_allies, new_enemies, seed_value)
	for actor: BattleUnit in allies:
		if actor.stats.tier != 3: continue
		var route := EVOLUTIONS.effects_for(actor.stats.get_unit_id(), actor.stats.evolution_branch)
		if route.is_empty(): continue
		var state := {"owner": weakref(actor), "route": route, "hits": 0, "used": false}
		_forms[actor.get_instance_id()] = state
		match route.trigger:
			"timer":
				state["next"] = float(route.every)
				_timers.append(state)
			"rescue": _rescuers.append(state)
	for state: Dictionary in _forms.values():
		if state.route.trigger == "start": _activate(state, null)


func stop() -> void:
	if not _forms.is_empty():
		for actor in actors:
			if not is_instance_valid(actor): continue
			for pool: Dictionary in [actor.effects.buffs, actor.effects.debuffs, actor.effects.shields]:
				for key in pool.keys():
					if str(key).begins_with(PREFIX): pool.erase(key)
	_forms.clear()
	_timers.clear()
	_rescuers.clear()
	_pulses.clear()
	super.stop()


func tick(delta: float) -> void:
	if not active: return
	super.tick(delta)
	if _forms.is_empty(): return
	# Process existing effects first so a newly triggered periodic heal never
	# produces a free tick on the application frame.
	if not _pulses.is_empty(): _tick_pulses()
	for state: Dictionary in _timers:
		if not active: return
		while elapsed + 0.00001 >= state.next and _live(_ref(state.owner)):
			state.next += state.route.every
			_activate(state, null)
			if not active: return


func _form(actor: Node) -> Dictionary:
	if not is_instance_valid(actor): return {}
	# A terrain / leader effect may carry a non-unit source.
	var state: Dictionary = _forms.get(actor.get_instance_id(), {})
	return state if not state.is_empty() and _live(actor) else {}


func _primary(source: Dictionary) -> bool:
	return source.get("normal_attack", false) and not source.get("extra_attack", false) \
		and not source.get("animal_proc", false) and not source.get("dot", false) \
		and not source.get("transfer", false) and not source.get("reflection", false) \
		and not source.get("reflected", false) and not source.has("evolution")


func avoids_attack(target: Node, source: Dictionary, native_chance: float) -> bool:
	if _forms.is_empty() or not _primary(source): return false
	var chance: float = target.effects.strongest("evolution_evade")
	# This roll only receives attacks that survived the native dodge roll.
	return chance > 0.0 and _rng.randf() < chance / maxf(chance, 1.0 - native_chance)


func outgoing_multiplier(actor: Node) -> float:
	if _forms.is_empty(): return 1.0
	return (1.0 + actor.effects.strongest("evolution_fury")) * (1.0 - actor.effects.strongest("evolution_weaken"))


func damage_multiplier(source: Dictionary, target: Node) -> float:
	if _forms.is_empty(): return 1.0
	var outgoing := 1.0 if source.get("transfer", false) else float(source.get("evolution_multiplier", 1.0))
	return outgoing * (1.0 - target.effects.strongest("evolution_guard"))


func attack_speed_multiplier(actor: Node) -> float:
	if _forms.is_empty(): return 1.0
	var state: Dictionary = _forms.get(actor.get_instance_id(), {})
	return (1.0 + actor.effects.strongest("evolution_haste")) * (1.0 + float(state.get("charge", 0)) * 0.04)


func movement_speed_multiplier(actor: Node) -> float:
	return 1.0 if _forms.is_empty() else 1.0 + actor.effects.strongest("evolution_stride")


func on_hit(target: Node, source: Dictionary, actual := 0) -> void:
	if _forms.is_empty() or source.get("team", -1) == target.stats.team: return
	var actor := _ref(source.get("actor"))
	if target.stats.team == UnitStats.Team.PLAYER and _live(target):
		var defender := _form(target)
		if actual > 0 and target.stats.get_health_percentage() <= 0.5:
			_once(defender, "half", target)
			for rescuer: Dictionary in _rescuers:
				_once(rescuer, "rescue", target)
		if _primary(source): _count(defender, "hurt", actor)
		return
	if not _primary(source): return
	var state := _form(actor)
	if state.is_empty(): return
	var route: Dictionary = state.route
	var leech: float = actor.effects.strongest("evolution_leech")
	if leech > 0.0 and actual > 0:
		actor.heal(actual * leech, _source(actor, route))
	match route.trigger:
		"ember_cat":
			state.hits += 1
			if _live(target): _pulse(actor, target, route)
			if state.hits % route.every == 0:
				for other in _targets(actor, target, "splash", 2):
					if not active or not _live(actor): break
					_strike(actor, other, route, actor.get_attack_power() * 0.30)
		"volt_cat":
			if state.get("last") != target.get_instance_id() and elapsed > float(state.get("retain_until", -1.0)):
				state.charge = 0
			state.last = target.get_instance_id()
			state.charge = mini(5, int(state.get("charge", 0)) + 1)
			_count(state, "volt_cat", target)
		"hit": _count(state, "hit", target)


func _once(state: Dictionary, trigger: String, target: Node) -> void:
	if state.is_empty() or state.used or state.route.trigger != trigger: return
	state.used = true
	_activate(state, target)


func _count(state: Dictionary, trigger: String, target: Node) -> void:
	if state.is_empty() or state.route.trigger != trigger: return
	state.hits += 1
	if state.hits % state.route.every == 0: _activate(state, target)


func on_skill_complete(actor: Node, context: Dictionary) -> void:
	var state := _form(actor)
	if state.is_empty() or state.route.trigger != "cast": return
	if context.has("cast_id"):
		if state.get("cast_id") == context.cast_id: return
		state.cast_id = context.cast_id
	_count(state, "cast", _ref(context.get("target")))


func after_heal(actor: Node, target: Node, effective: int) -> void:
	if _forms.is_empty() or effective <= 0 or target.stats.team != UnitStats.Team.PLAYER: return
	_count(_form(actor), "heal", target)


func on_unit_died(target: Node) -> void:
	if _forms.is_empty() or target.stats.team != UnitStats.Team.ENEMY: return
	# A burning enemy can die to a teammate or the last burn tick. Pass the
	# flame on once per living fire cat, before retiring the victim's pulses.
	for key in _pulses.keys():
		var pulse: Dictionary = _pulses.get(key, {})
		if pulse.is_empty() or _ref(pulse.target) != target: continue
		_pulses.erase(key)
		if pulse.route.trigger != "ember_cat" or not target.effects.debuffs.has(pulse.status): continue
		var cat := _ref(pulse.source.actor)
		if _live(cat):
			for other in _targets(cat, target, "splash", 1):
				_pulse(cat, other, pulse.route)
	if _temporary(target) or target.get_meta("terrain_summon", false) or target.get_meta("event_dummy", false): return
	var source: Dictionary = target.get_meta("lethal_source", {})
	var state := _form(_ref(source.get("actor")))
	if state.is_empty(): return
	if state.route.trigger == "volt_cat": state.retain_until = elapsed + state.route.duration
	_count(state, "kill", target)


func _targets(actor: Node, victim: Node, mode: String, count: int) -> Array:
	if mode == "self": return [actor]
	if mode == "victim": return [victim] if _live(victim) else []
	var friends := mode in ["friends", "ally", "weak", "back"]
	var centre := victim if mode in ["cluster", "splash"] and is_instance_valid(victim) else actor
	var origin: Vector2 = centre.get_battle_center()
	var choices: Array = []
	for other in (allies if friends else enemies):
		if not _live(other) or other.get_meta("terrain_structure", false): continue
		if mode in ["ally", "back"] and other == actor: continue
		if mode == "splash" and other == victim: continue
		choices.append(other)
	choices.sort_custom(func(a, b):
		if mode in ["weak", "wounded"]:
			var ratio_a: float = a.stats.get_health_percentage()
			var ratio_b: float = b.stats.get_health_percentage()
			if not is_equal_approx(ratio_a, ratio_b): return ratio_a < ratio_b
		var da := origin.distance_squared_to(a.get_battle_center())
		var db := origin.distance_squared_to(b.get_battle_center())
		if is_equal_approx(da, db): return _stable_less(a, b)
		return da > db if mode in ["back", "far"] else da < db)
	return choices.slice(0, count)


func _activate(state: Dictionary, victim: Node) -> void:
	var actor := _ref(state.owner)
	if not active or not _live(actor): return
	var route: Dictionary = state.route
	for target in _targets(actor, victim, route.target, route.count):
		if not active or not _live(actor): return
		if not _live(target) or (target.stats.team == actor.stats.team) != (route.effect in SUPPORT): continue
		_apply(actor, target, route)


func _source(actor: Node, route: Dictionary) -> Dictionary:
	var source: Dictionary = actor.combat_source()
	source.merge({"evolution": route.name, "no_mana": true, "damage_kind": "magic"}, true)
	if route.effect in ["physical", "pierce"]: source.damage_kind = "physical"
	if route.effect == "pierce": source.shield_damage_multiplier = 2.0
	return source


func _strike(actor: Node, target: Node, route: Dictionary, amount: float) -> void:
	if not _live(target): return
	var before: float = target.stats.health + target.effects.shield_points()
	target._on_hurt(amount, _source(actor, route))
	if _live(target) and before > target.stats.health + target.effects.shield_points():
		_flash(target, route.element)


func _scale(actor: Node, route: Dictionary) -> float:
	if route.effect in ["arcane", "burn_ap"]:
		return actor.modifier_handler.get_modified_value(actor.stats.get_ability_power(), Modifier.Type.UNIT_AP) * route.power
	return actor.get_attack_power() * route.power


func _apply(actor: Node, target: Node, route: Dictionary) -> void:
	var effect: String = route.effect
	var power: float = route.power
	var duration: float = route.duration
	var key := "%s%s_%d" % [PREFIX, effect, actor.get_instance_id()]
	var effects: Node = target.effects
	match effect:
		"physical", "magic", "arcane", "pierce":
			_strike(actor, target, route, _scale(actor, route))
			return
		"burn", "burn_ap", "poison", "regen":
			_pulse(actor, target, route)
			return
		"shield":
			if not effects.add_shield(key, roundi(target.stats.get_max_health() * power), duration, actor): return
		"heal":
			if target.heal(target.stats.get_max_health() * power, _source(actor, route)) <= 0: return
		"cleanse":
			effects.cleanse()
			effects.add_buff(key, {"control_immune": 1.0}, duration)
		"mana":
			if effects.receive_mana(roundi(power)) <= 0: return
		"guard", "fury", "haste", "evade", "leech":
			effects.add_buff(key, {PREFIX + effect: power}, duration)
		"swift":
			effects.add_buff(key, {"evolution_haste": power, "evolution_stride": power}, duration)
		"weaken":
			effects.add_debuff(key, {"evolution_weaken": power}, duration)
		"slow", "frost":
			var slow := minf(0.15, power) if target.stats.is_boss else power
			var values := {"attack_slow": slow}
			if effect == "frost": values.move_slow = slow
			effects.add_debuff(key, values, duration)
		"stun":
			effects.add_debuff(key, {"attack_slow": 0.15} if target.stats.is_boss else {"stunned": 1.0}, duration)
		"sunder":
			effects.add_debuff(key, {"armor_reduction": power, "magic_resist_reduction": power}, duration)
		"wound":
			effects.add_debuff(key, {"healing_reduction": power}, duration)
		_: return
	if effect in SUPPORT or effects.debuffs.has(key): _flash(target, route.element)


func _flash(target: Node, element: String) -> void:
	if target.feedback: target.feedback.show_evolution(element)


# Refresh duration without resetting the next second boundary. Fast attacks
# must never postpone the first tick indefinitely. The actor's packet keeps
# its ledger and damage snapshot even if the caster subsequently dies.
func _pulse(actor: Node, target: Node, route: Dictionary) -> void:
	var status := "%s%s_%d" % [PREFIX, route.effect, actor.get_instance_id()]
	var key := "%d_%s" % [target.get_instance_id(), status]
	var previous: Dictionary = _pulses.get(key, {})
	var healing: bool = route.effect == "regen"
	var amount: float = target.stats.get_max_health() * route.power if healing else _scale(actor, route)
	var source := _source(actor, route)
	source.dot = true
	var layers := mini(3, int(previous.get("layers", 0)) + 1) if route.effect == "poison" else 1
	_pulses[key] = {"target": weakref(target), "status": status, "route": route, "source": source,
		"next": previous.get("next", elapsed + 1.0), "ticks": int(route.duration), "layers": layers, "amount": amount}
	# The pulse scheduler expires the marker after its last tick. A normal
	# cleanse can also remove it without waiting for the next timer update.
	if healing: target.effects.add_buff(status, {"evolution_regen": amount}, INF)
	else: target.effects.add_debuff(status, {PREFIX + route.effect: amount}, INF)
	if previous.is_empty() or layers > int(previous.layers): _flash(target, route.element)


func cleanse(actor: Node) -> void:
	for key in _pulses.keys():
		var pulse: Dictionary = _pulses[key]
		if pulse.route.effect in DOT and _ref(pulse.target) == actor:
			_pulses.erase(key)


func _tick_pulses() -> void:
	for key in _pulses.keys():
		var pulse: Dictionary = _pulses.get(key, {})
		if pulse.is_empty(): continue
		var target := _ref(pulse.target)
		if not _live(target):
			_pulses.erase(key)
			continue
		var healing: bool = pulse.route.effect == "regen"
		var pool: Dictionary = target.effects.buffs if healing else target.effects.debuffs
		if not pool.has(pulse.status):
			_pulses.erase(key)
			continue
		while pulse.next <= elapsed + 0.00001 and pulse.ticks > 0:
			pulse.next += 1.0
			pulse.ticks -= 1
			if healing: target.heal(pulse.amount, pulse.source)
			else: target._on_hurt(pulse.amount * pulse.layers, pulse.source)
			if not active: return
			if not _live(target) or not _pulses.has(key): break
			if pulse.ticks == 0:
				pool.erase(pulse.status)
				_pulses.erase(key)
