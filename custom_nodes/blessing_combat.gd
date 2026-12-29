extends Node
## Battle-only blessing state. Opening predicates and original deployments are
## locked before AI starts; packet ownership rejects callbacks from older fights.
const SPECIES := preload("res://data/roster/animal_species.gd")
const BLESSINGS := preload("res://data/campaign/blessing_service.gd")
const PREFIX := "blessing_combat_"
var active := false
var allies: Array = []
var actors: Array = []
var _blessings: Array[String] = []
var _originals: Dictionary = {}
var _allied_ids: Dictionary = {}
var _dead_originals: Dictionary = {}
var _hit_counts: Dictionary = {}
var _seen_hits: Dictionary = {}
var _epoch := 0
var _attack_sequence := 0
var _succession_stacks := 0
var _last_stand_used := false
var _starting_count := 0

func prepare(new_allies: Array, new_enemies: Array) -> void:
	stop()
	if PlayerStats.design_version != "expedition_v0.3": return
	active = true
	_epoch += 1
	_blessings.assign(PlayerStats.blessings)
	allies = new_allies.filter(func(unit): return _live(unit) and unit.stats.team == UnitStats.Team.PLAYER)
	actors = allies.duplicate()
	for enemy in new_enemies:
		if is_instance_valid(enemy) and not actors.has(enemy): actors.append(enemy)
	var ids: Array = []
	for unit in allies:
		unit.set_meta("blessing_combat",weakref(self))
		_allied_ids[unit.get_instance_id()] = true
		ids.append(unit.stats.get_unit_id())
		if not unit.get_meta("summoned",false) and not unit.get_meta("is_summon",false):
			_originals[unit.get_instance_id()] = true
	for enemy in new_enemies:
		if is_instance_valid(enemy): enemy.set_meta("blessing_combat",weakref(self))
	_starting_count = _originals.size()
	var species_count := mini(5,SPECIES.active_species_for_ids(ids).size())
	for unit in allies:
		var neighbors: Array = allies.filter(func(other): return other != unit and _adjacent(unit,other))
		if _has("lone_pioneer") and neighbors.is_empty():
			_add(unit,Modifier.Type.UNIT_AD,BLESSINGS.PIONEER_ATTACK,true,"lone_pioneer")
			_add(unit,Modifier.Type.UNIT_ATKSPEED,BLESSINGS.PIONEER_SPEED,true,"lone_pioneer")
		if _has("unburdened") and BLESSINGS.unburdened_eligible(unit.item_handler.equipped_items):
			_add(unit,Modifier.Type.UNIT_ATKSPEED,BLESSINGS.UNBURDENED_SPEED,true,"unburdened")
			_add(unit,Modifier.Type.UNIT_MAXHEALTH,BLESSINGS.UNBURDENED_HEALTH,false,"unburdened")
		if _has("diverse_company") and species_count > 0:
			_add(unit,Modifier.Type.UNIT_AD,species_count * .03,true,"diverse_company")
			_add(unit,Modifier.Type.UNIT_AP,species_count * 3,false,"diverse_company")
		if _has("big_and_small") and unit.stats.gold_cost in [1,2] and neighbors.any(func(other): return other.stats.gold_cost in [4,5]):
			_add(unit,Modifier.Type.UNIT_ARMOR,8,false,"big_and_small")
			_add(unit,Modifier.Type.UNIT_MAGICRESIST,8,false,"big_and_small")
		if _has("mist_blessing"):
			unit.effects.add_buff(PREFIX+"mist_blessing",{"damage_reduction":.25},6.0)

func tag_attack(source: Dictionary) -> Dictionary:
	if not active or not source.get("normal_attack",false): return source
	var actor_ref := source.get("actor") as WeakRef
	var attacker = actor_ref.get_ref() if actor_ref else null
	if not is_instance_valid(attacker) or not _allied_ids.has(attacker.get_instance_id()): return source
	_attack_sequence += 1
	source["blessing_combat"] = weakref(self)
	source["blessing_epoch"] = _epoch
	source["blessing_attack_token"] = _attack_sequence
	source["blessing_attacker"] = attacker.get_instance_id()
	return source

func incoming_multiplier(target: Node) -> float:
	if not active or not allies.has(target) or not _live(target): return 1.0
	var mist: Dictionary = target.effects.buffs.get(PREFIX+"mist_blessing",{})
	return 1.0 - float(mist.get("values",{}).get("damage_reduction",0.0))

func on_hit(target: Node, source: Dictionary) -> void:
	if not active or not _has("armor_rend") or not _live(target) or target.stats.team != UnitStats.Team.ENEMY: return
	var controller_ref := source.get("blessing_combat") as WeakRef
	if not source.get("normal_attack",false) or not controller_ref or controller_ref.get_ref() != self or int(source.get("blessing_epoch",-1)) != _epoch: return
	var attacker_id := int(source.get("blessing_attacker",0))
	if not _allied_ids.has(attacker_id): return
	var token := int(source.get("blessing_attack_token",-1))
	if token < 0: return
	var pair := "%d:%d" % [attacker_id,target.get_instance_id()]
	var hit_key := "%s:%d" % [pair,token]
	if _seen_hits.has(hit_key): return
	_seen_hits[hit_key] = true
	_hit_counts[pair] = int(_hit_counts.get(pair,0)) + 1
	if int(_hit_counts[pair]) >= 3:
		if not actors.has(target): actors.append(target)
		target.effects.add_debuff(PREFIX+"armor_rend",{"armor_reduction":.20},4.0)

func on_unit_died(unit: Node) -> void:
	if not active or not is_instance_valid(unit) or not allies.has(unit): return
	if not unit.is_dying and unit.stats.health > 0: return
	var id := unit.get_instance_id()
	var first_original := _originals.has(id) and not _dead_originals.has(id)
	# Claim before modifier/healing signals: callbacks can finish combat or reenter.
	if first_original: _dead_originals[id] = true
	var survivors := allies.filter(_live)
	if _has("succession") and first_original and _succession_stacks < 5:
		_succession_stacks += 1
		for survivor in survivors:
			if not active: return
			_add(survivor,Modifier.Type.UNIT_ATKSPEED,_succession_stacks * .06,true,"succession")
			_add(survivor,Modifier.Type.UNIT_AP,_succession_stacks * 4,false,"succession")
	if _has("last_stand") and not _last_stand_used and _starting_count >= 2 and survivors.size() == 1:
		_last_stand_used = true
		var survivor: Node = survivors[0]
		survivor.heal(survivor.stats.get_max_health() * .30)
		if not active or not _live(survivor): return
		_add(survivor,Modifier.Type.UNIT_AD,.35,true,"last_stand",8.0)
		_add(survivor,Modifier.Type.UNIT_AP,30,false,"last_stand",8.0)

func on_leader_cast() -> void:
	if not active or not _has("command_echo"): return
	for unit in allies.filter(_live):
		if not active: return
		_add(unit,Modifier.Type.UNIT_ATKSPEED,.20,true,"command_echo",6.0)
		_add(unit,Modifier.Type.UNIT_ARMOR,6,false,"command_echo",6.0)
		_add(unit,Modifier.Type.UNIT_MAGICRESIST,6,false,"command_echo",6.0)

func stop() -> void:
	active = false
	var previous := actors.duplicate()
	allies.clear()
	actors.clear()
	_blessings.clear()
	_originals.clear()
	_allied_ids.clear()
	_dead_originals.clear()
	_hit_counts.clear()
	_seen_hits.clear()
	_attack_sequence = 0
	_succession_stacks = 0
	_last_stand_used = false
	_starting_count = 0
	for unit in previous:
		if not is_instance_valid(unit): continue
		if unit.has_meta("blessing_combat"):
			var reference := unit.get_meta("blessing_combat") as WeakRef
			if reference and reference.get_ref() == self: unit.remove_meta("blessing_combat")
		if not is_instance_valid(unit.effects): continue
		for modifier: Modifier in unit.modifier_handler.modifiers:
			for value: ModifierValue in modifier.values.duplicate():
				if value.source.begins_with(PREFIX): modifier.remove_value(value.source)
		for collection in [unit.effects.timed_modifiers,unit.effects.buffs,unit.effects.debuffs]:
			for key: String in collection.keys():
				if key.begins_with(PREFIX): collection.erase(key)

func _exit_tree() -> void:
	stop()

func _has(id: String) -> bool:
	return _blessings.has(id)

func _add(unit: Node, kind: int, amount: float, percent: bool, id: String, duration := -1.0) -> void:
	if active and _live(unit):
		unit.effects.add_modifier(kind,amount,percent,PREFIX+id+"_%d" % kind,duration)

func _adjacent(first: Node, second: Node) -> bool:
	if not first.has_meta("deployment_tile") or not second.has_meta("deployment_tile"): return false
	var offset: Vector2i = first.get_meta("deployment_tile") - second.get_meta("deployment_tile")
	return absi(offset.x) + absi(offset.y) == 1

func _live(unit: Variant) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and not unit.is_dying and not unit.combat_finished and unit.stats.health > 0
