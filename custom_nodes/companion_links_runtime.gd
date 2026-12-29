extends Node
const LINKS := preload("res://data/roster/animal_links.gd")
const SPECIES := preload("res://data/roster/animal_species.gd")
var active := false
var elapsed := 0.0
var allies: Array = []
var enemies: Array = []
var actors: Array = []
var states: Dictionary = {}
var link_states: Dictionary = {}
var species_states: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _attack_sequence := 0
var _battle_epoch := 0

func prepare_team(new_allies: Array, new_enemies: Array, seed_value := 0) -> void:
	stop(); active = true; elapsed = 0.0; _battle_epoch += 1
	_rng.seed = seed_value
	allies = new_allies.filter(func(x):return _live(x) and x.stats.team==UnitStats.Team.PLAYER and not _temporary(x))
	enemies = new_enemies.filter(func(x):return _live(x) and x.stats.team==UnitStats.Team.ENEMY)
	actors = allies+enemies
	var ids: Array = allies.map(func(x):return x.stats.get_unit_id())
	for species: Dictionary in SPECIES.active_species_for_ids(ids): species_states[species.id] = species
	for definition: Dictionary in _active_link_definitions(ids):
		var high = _choose(str(definition.high_id))
		var low = _choose(str(definition.low_id))
		var state := {"definition":definition,"high":weakref(high),"low":weakref(low),"ready":{},"counts":{},"seen":{},"next_pulse":{}}
		for action: Dictionary in definition.get("actions", []):
			if str(action.event)=="periodic": state.next_pulse[str(action.source_id)] = float(action.interval)
		link_states[definition.id] = state
	for actor in actors:
		actor.set_meta("synergy_combat",weakref(self))
		states[actor.get_instance_id()] = {"actor":weakref(actor),"species":actor.stats.get_unit_id()}
	for actor in allies: _apply_species(actor)

func _active_link_definitions(ids: Array) -> Array:
	return LINKS.active_links_for_ids(ids)

func _choose(id: String) -> Node:
	var members := allies.filter(func(x):return x.stats.get_unit_id()==id)
	members.sort_custom(func(a,b):return _stable_less(a,b) if a.stats.tier==b.stats.tier else a.stats.tier>b.stats.tier)
	return members[0]

func observe_enemy(actor: Node) -> void:
	if not active or not _live(actor) or actor.stats.team!=UnitStats.Team.ENEMY: return
	if not enemies.has(actor): enemies.append(actor)
	if not actors.has(actor): actors.append(actor)
	actor.set_meta("synergy_combat",weakref(self))
	states[actor.get_instance_id()] = {"actor":weakref(actor),"species":actor.stats.get_unit_id()}

func get_active_link_ids() -> Array[String]:
	var result: Array[String] = []
	for id: String in link_states:
		var state: Dictionary = link_states[id]
		if _valid_pair(state) and (_beneficiary(state, _ref(state.high)) or _beneficiary(state, _ref(state.low))): result.append(id)
	return result

func get_active_species_ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(species_states.keys())
	return result

func link_status(id: String, actor: Node = null) -> Dictionary:
	var definition := LINKS.get_link(id)
	var unlocked: bool = is_instance_valid(actor) and actor.stats.tier >= 3 and actor.stats.get_unit_id() in definition.get("beneficiary_ids", [])
	var result := {"active":false,"paired":false,"selected":false,"unlocked":unlocked,"unlocked_count":0,"beneficiary":false,"role":"unbound","status":"missing_partner","partner":null,"text":"未配对 · 缺少上阵搭档"}
	if not link_states.has(id): return result
	var s: Dictionary = link_states[id]
	var high = _ref(s.high)
	var low = _ref(s.low)
	var selected: bool = is_instance_valid(actor) and (actor==high or actor==low)
	var valid := _valid_pair(s)
	var partner: Node = null
	if is_instance_valid(actor): partner = low if actor.stats.get_unit_id()==str(s.definition.high_id) else high
	var unlocked_count := int(_beneficiary(s,high)) + int(_beneficiary(s,low))
	if not is_instance_valid(actor): unlocked = unlocked_count > 0
	result.merge({"paired":true,"selected":selected,"partner":partner,"unlocked":unlocked,"unlocked_count":unlocked_count,"beneficiary":selected and unlocked},true)
	if is_instance_valid(actor) and not selected:
		result.merge({"status":"duplicate","text":"未绑定 · 同种最高星伙伴已占用"},true)
	elif not valid:
		result.merge({"role":"beneficiary" if unlocked else "locked","status":"partner_dead","text":"失效 · 绑定搭档阵亡"},true)
	elif not unlocked:
		result.merge({"role":"locked","status":"star_locked","text":"已配对 · 自身三星解锁" if is_instance_valid(actor) else "已配对 · 三星解锁"},true)
	else:
		result.merge({"active":true,"role":"beneficiary","status":"active","text":"已激活 · 搭档：%s ★%d" % [partner.stats.name,partner.stats.tier] if is_instance_valid(partner) else "已激活 · 搭档连携"},true)
	return result

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not active: return
	elapsed += maxf(0.0,delta)
	for s: Dictionary in link_states.values():
		if not _valid_pair(s): continue
		for action: Dictionary in s.definition.get("actions", []):
			if str(action.event)!="periodic": continue
			var source_id := str(action.source_id)
			if elapsed>=float(s.next_pulse.get(source_id, INF)):
				s.next_pulse[source_id] = elapsed + float(action.interval)
				_apply_action(s, action)

func _species_amount(actor: Node, effect: String) -> float:
	if not active or not is_instance_valid(actor) or actor.stats.team!=UnitStats.Team.PLAYER or not states.has(actor.get_instance_id()): return 0.0
	var amount := 0.0
	for entry: Dictionary in species_states.values():
		if entry.effect==effect: amount += float(entry.amount)
	return amount

func _apply_species(actor: Node) -> void:
	for entry: Dictionary in species_states.values():
		var key := "species_"+str(entry.id)
		var amount := float(entry.amount)
		match str(entry.effect):
			"attack_speed": actor.effects.add_modifier(Modifier.Type.UNIT_ATKSPEED,amount,true,key)
			"attack_damage": actor.effects.add_modifier(Modifier.Type.UNIT_AD,amount,true,key)
			"ability_power": actor.effects.add_modifier(Modifier.Type.UNIT_AP,amount,true,key)
			"max_health": actor.effects.add_modifier(Modifier.Type.UNIT_MAXHEALTH,amount,true,key)
			"opening_mana":
				if actor.stats.max_mana>0: actor.effects.receive_mana(roundi(amount))
			"armor": actor.effects.add_modifier(Modifier.Type.UNIT_ARMOR,amount,false,key)
			"magic_resist": actor.effects.add_modifier(Modifier.Type.UNIT_MAGICRESIST,amount,false,key)
			"opening_shield": actor.effects.add_shield(key,roundi(actor.stats.get_max_health()*amount),8.0,null,true)

func before_attack(actor: Node, _target: Node) -> Dictionary:
	var source: Dictionary = actor.combat_source()
	var damage: float = actor.get_basic_attack_damage()
	_attack_sequence += 1
	var critical := critical_stats(actor)
	var crit := _rng.randf() < critical.x
	source.merge({"normal_attack":true,"damage_kind":actor.stats.get_attack_damage_kind(),"attack_token":_attack_sequence,"ad_snapshot":damage,"crit":crit,"synergy":weakref(self),"link_epoch":_battle_epoch,"attacker_instance":actor.get_instance_id()},true)
	return {"damage":maxf(0.0,damage*(critical.y if crit else 1.0)),"source":source}

func on_attack_released(_actor: Node, _target: Node, _source: Dictionary) -> void:
	pass

func on_hit(_target: Node, _source: Dictionary, _actual := 0) -> void:
	pass # Original and basic-skill events arrive after the animal resolver.

func on_original_hit(actor: Node, packet: Dictionary) -> void:
	var s := _pair(actor)
	if s.is_empty(): return
	var source: Dictionary = packet.get("source", {})
	if not _original(source): return
	var hit_key := "hit:%d:%s" % [actor.get_instance_id(), str(source.get("attack_token", ""))]
	if source.has("attack_token") and s.seen.has(hit_key): return
	if source.has("attack_token"): s.seen[hit_key] = true
	_generic_event(s, actor, "original_hit")

func on_passive_event(_actor: Node, _packet: Dictionary) -> void:
	pass

func on_skill_start(_actor: Node, _context: Dictionary) -> void:
	pass

func on_skill_hit(_actor: Node, _packet: Dictionary) -> void:
	pass

func on_skill_complete(actor: Node, context: Dictionary) -> void:
	var s := _pair(actor)
	if s.is_empty() or context.has("companion_link") or context.get("extra_attack", false): return
	var cast_key := "cast:%d:%d" % [actor.get_instance_id(), int(context.get("cast_id", -1))]
	if context.has("cast_id") and s.seen.has(cast_key): return
	if context.has("cast_id"): s.seen[cast_key] = true
	_generic_event(s, actor, "skill_complete")

func on_base_heal(actor: Node, packet: Dictionary) -> void:
	var s := _pair(actor)
	if s.is_empty() or int(packet.get("effective", 0))<=0: return
	var target = _ref(packet.get("target", null))
	var context: Dictionary = packet.get("context", {})
	if not _live(target) or target.stats.team!=UnitStats.Team.PLAYER or _temporary(target) or context.has("companion_link"): return
	_generic_event(s, actor, "effective_heal")

func skill_range_bonus(_actor: Node) -> float:
	return 0.0



func _beneficiary(s: Dictionary, actor: Node) -> bool:
	return is_instance_valid(actor) and actor in [_ref(s.high),_ref(s.low)] and actor.stats.tier >= 3 and actor.stats.get_unit_id() in s.definition.get("beneficiary_ids", [])

func _generic_event(s: Dictionary, actor: Node, event: String) -> void:
	for action: Dictionary in s.definition.get("actions", []):
		if str(action.source_id)!=actor.stats.get_unit_id() or str(action.event)!=event: continue
		var target = _ref(s.high) if str(action.target_id)==str(s.definition.high_id) else _ref(s.low)
		if not _beneficiary(s,target): continue
		var key := str(action.source_id)
		if event=="original_hit":
			s.counts[key] = int(s.counts.get(key, 0)) + 1
			if int(s.counts[key])<int(action.every): continue
			s.counts[key] = 0
		_apply_action(s, action)

func _apply_action(s: Dictionary, action: Dictionary) -> void:
	if not _valid_pair(s): return
	var actor = _ref(s.high) if str(action.source_id)==str(s.definition.high_id) else _ref(s.low)
	var target = _ref(s.high) if str(action.target_id)==str(s.definition.high_id) else _ref(s.low)
	# A lower-star partner can supply ordinary events. Each bound recipient
	# independently unlocks its own payoff at three stars.
	if not _beneficiary(s,target): return
	var direction := "action_" + str(action.source_id)
	if elapsed<float(s.ready.get(direction, 0.0)): return
	s.ready[direction] = elapsed + float(action.cooldown)
	var amount := float(action.amounts[clampi(target.stats.tier - 1, 0, 2)])
	var duration := float(action.duration)
	var key := "link_" + str(s.definition.id) + "_" + str(action.target_id)
	match str(action.effect):
		"shield": target.effects.add_shield(key, roundi(target.stats.get_max_health()*amount), duration, actor)
		"haste": target.effects.add_strongest_modifier(Modifier.Type.UNIT_ATKSPEED, amount, key, duration)
		"power": target.effects.add_strongest_modifier(Modifier.Type.UNIT_AP, amount, key, duration)
		"heal_bonus": target.effects.add_buff(key, {"partner_heal_bonus":amount}, duration)

func _original(source: Dictionary) -> bool:
	return source.get("normal_attack", false) and not source.get("extra_attack", false) and not source.get("animal_proc", false) and not source.get("dot", false) and not source.get("reflection", false) and not source.get("transfer", false) and not source.has("companion_link")

func _temporary(actor: Node) -> bool:
	return actor.get_meta("temporary_unit", false) or actor.get_meta("enemy_counter_spirit", false) or actor.get_meta("enemy_repeated_product", false)

func _pair(actor: Node) -> Dictionary:
	if not active or not _live(actor): return {}
	for s: Dictionary in link_states.values():
		if _valid_pair(s) and actor in [_ref(s.high),_ref(s.low)]: return s
	return {}

func _valid_pair(s: Dictionary) -> bool:
	return _live(_ref(s.high)) and _live(_ref(s.low))















func critical_stats(actor: Node) -> Vector2:
	return Vector2((.10 if actor.stats.team==UnitStats.Team.PLAYER else 0.0)+_species_amount(actor,"critical"),1.50)

func healing_multiplier(actor: Node) -> float:
	return (1.0+_species_amount(actor,"healing_shield"))*(1.0+actor.effects.strongest("partner_heal_bonus") if is_instance_valid(actor) else 1.0)
func shield_multiplier(actor: Node) -> float: return 1.0+_species_amount(actor,"healing_shield")
func control_duration_multiplier(_actor: Node) -> float: return 1.0
func target_healing_multiplier(_actor: Node,_target: Node) -> float: return 1.0
func damage_multiplier(_source: Dictionary,_target: Node) -> float: return 1.0
func damage_reduction(actor: Node) -> float: return minf(.8,_species_amount(actor,"damage_reduction"))
func after_heal(_actor: Node,_target: Node,_effective: int) -> void: pass
func on_ability_heal(_actor: Node,_target: Node,_cast_id: int) -> void: pass
func on_unit_died(_actor: Node) -> void: pass
func on_rescue(_actor: Node,_target: Node) -> void: pass
func on_area_hit(_actor: Node,_count: int) -> void: pass
func on_kill(_actor: Node) -> void: pass
func cleanse(_actor: Node) -> void: pass
func is_jumping(_actor: Node) -> bool: return false

func _ref(value) -> Node: return value.get_ref() if value is WeakRef else null


func _live(actor) -> bool: return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and not actor.is_dying and actor.stats.health>0
func _stable_less(a: Node,b: Node) -> bool:
	if is_equal_approx(a.global_position.y,b.global_position.y): return a.get_instance_id()<b.get_instance_id() if is_equal_approx(a.global_position.x,b.global_position.x) else a.global_position.x<b.global_position.x
	return a.global_position.y<b.global_position.y

func stop() -> void:
	active = false
	for actor in actors:
		if not is_instance_valid(actor): continue
		if actor.has_meta("synergy_combat") and _ref(actor.get_meta("synergy_combat"))==self: actor.remove_meta("synergy_combat")
		for modifier: Modifier in actor.modifier_handler.modifiers:
			for value: ModifierValue in modifier.values.duplicate():
				if value.source.begins_with("species_") or value.source.begins_with("link_"): modifier.remove_value(value.source)
		for pool in [actor.effects.shields,actor.effects.buffs,actor.effects.debuffs,actor.effects.timed_modifiers]:
			for key in pool.keys():
				if str(key).begins_with("link_") or str(key).begins_with("species_"): pool.erase(key)
	actors.clear(); allies.clear(); enemies.clear(); states.clear(); link_states.clear(); species_states.clear()

func _exit_tree() -> void: stop()
