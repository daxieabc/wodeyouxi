extends Node
## One record per combatant. Both teams' snapshots survive actor cleanup.
signal changed

var records: Dictionary = {}
var enemy_records: Dictionary = {}
var relic_records: Dictionary = {}
var leader_record: Dictionary = {}
var wanted_history: Array[Dictionary] = []
const LEADER_ID := -1000000
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")
var elapsed := 0.0
var restored_summary: Dictionary = {}
var _death_order := 0
var active := false
var has_battle := false

func begin_battle() -> void:
	records.clear()
	enemy_records.clear()
	relic_records.clear()
	leader_record.clear()
	wanted_history.clear()
	elapsed = 0.0
	_death_order = 0
	restored_summary = {}
	active = true
	has_battle = true
	changed.emit()

func register_unit(actor: BattleUnit, unit: Unit, start_cell := Vector2i(-1, -1)) -> void:
	var id := unit.get_instance_id() if unit else actor.get_instance_id()
	var stats: UnitStats = unit.stats if unit else actor.stats
	actor.combat_statistics = self
	actor.combat_id = id
	records[id] = {"id": id, "name": stats.name, "tier": stats.tier,
		"unit_id": stats.get_unit_id(), "party_id": str(actor.get_meta("party_id", "")),
		"is_front": unit != null and start_cell.y == BOARD.PLAYER_FIRST_ROW,
		"portrait": stats.get_portrait(), "damage": 0, "healing": 0, "taken": 0, "absorbed": 0,
		"dead": false, "sources": {}, "permanent_attack": 0, "permanent_health": 0, "permanent_healing": 0, "permanent_power":0, "temporary":unit == null, "order": records.size()}
	changed.emit()

func register_enemy_unit(actor: BattleUnit) -> void:
	var id := actor.get_instance_id()
	actor.combat_statistics = self
	actor.combat_id = id
	enemy_records[id] = {"id": id, "name": actor.stats.name, "tier": actor.stats.tier,
		"portrait": actor.stats.get_portrait(), "damage": 0, "healing": 0, "taken": 0, "absorbed": 0,
		"dead": false, "sources": {}, "order": enemy_records.size(), "spirit": actor.get_meta("enemy_counter_spirit", false)}
	changed.emit()

func record_effect(id: int, metric: String, amount: int, recipient := "") -> void:
	if not active or amount < 0 or metric not in ["damage", "healing"]:
		return
	if id == LEADER_ID and not leader_record.is_empty():
		# Preserve cast order even when healing reduction cancels the first heal.
		if metric == "healing":
			leader_record.heal_targets.append({"name": recipient, "amount": amount})
		leader_record[metric] += amount
		changed.emit()
		return
	if amount == 0: return
	if enemy_records.has(id):
		enemy_records[id][metric] += amount
		changed.emit()
		return
	if relic_records.has(id):
		relic_records[id][metric] += amount
		return
	if not records.has(id): return
	records[id][metric] += amount
	changed.emit()

func register_global_relic(item: Item) -> int:
	var id := -(relic_records.size() + 1)
	relic_records[id] = {"id": id, "relic_id": String(item.id), "name": item.name, "damage": 0, "healing": 0}
	return id

func register_leader(hero_id: String, skill_name: String, link_count := 0) -> int:
	var character: CharacterStats = load("res://data/character/%s.tres" % hero_id)
	leader_record = {"id": LEADER_ID, "hero_id": hero_id, "name": character.character_name, "skill": skill_name,
		"link_count": link_count,
		"damage": 0, "healing": 0, "heal_targets": [], "shield_granted": 0, "shield_absorbed": 0.0}
	changed.emit()
	return LEADER_ID

func record_leader_cast(seconds: float, affected: int, alive := -1) -> void:
	# A lethal cast may have closed the damage ledger during its hit callbacks.
	if leader_record.is_empty() or leader_record.has("cast_time"): return
	leader_record.cast_time = snappedf(seconds, 0.1)
	leader_record.affected = affected
	if alive >= 0: leader_record.alive = alive
	var first := INF
	for actor: Dictionary in records.values():
		if not actor.temporary and actor.has("death_time"): first = minf(first, actor.death_time)
	if first < seconds:
		var gap := snappedf(seconds - first, 0.1)
		if gap > 0.0: leader_record["first_gap"] = gap
	changed.emit()

func record_wanted(target: BattleUnit) -> void:
	if not active or not is_instance_valid(target): return
	# Record only committed marks, never the target of a cancelled windup.
	wanted_history.append({"name":target.stats.name, "unit_id":target.stats.get_unit_id(),
		"party_id":str(target.get_meta("party_id", "")), "tier":target.stats.tier, "time":snappedf(elapsed, 0.1)})

func record_leader_shield(amount: int) -> void:
	if not active or leader_record.is_empty() or amount <= 0: return
	leader_record.shield_granted += amount
	changed.emit()

func record_leader_absorption(blocked: float) -> void:
	if not active or leader_record.is_empty() or blocked <= 0.0: return
	leader_record.shield_absorbed += blocked
	changed.emit()

func finish_battle() -> void:
	if active:
		active = false
		changed.emit()

func record_incoming(id: int, health_lost: int, shield_absorbed: int, source: Dictionary, lethal := false) -> void:
	if not active: return
	var record: Dictionary = records.get(id, enemy_records.get(id, {}))
	if record.is_empty(): return
	record.taken += maxi(0, health_lost)
	record.absorbed += maxi(0, shield_absorbed)
	if health_lost > 0:
		var detail := _source_detail(source)
		if lethal and records.has(id):
			# Don't confuse the last hit with the attacker's cumulative damage.
			record.finisher = {"name": detail.name, "kind": detail.kind, "amount": health_lost}
		var key := "%s:%s:%s" % [source.get("id", 0), detail.name, detail.kind]
		if not record.sources.has(key): record.sources[key] = detail
		record.sources[key].amount += health_lost
	if health_lost > 0 or shield_absorbed > 0: changed.emit()

func record_death(id: int, world_at := Vector2.INF) -> void:
	if not active: return
	var record: Dictionary = records.get(id, enemy_records.get(id, {}))
	if record.is_empty() or record.dead: return
	record.dead = true
	if records.has(id):
		record.death_time = elapsed
		var area := get_node_or_null("../GameArea") as Node2D
		if area and world_at.is_finite(): record.fell_at = area.to_local(world_at)
		record.death_order = _death_order
		_death_order += 1
	changed.emit()

# Summons can receive a leader skill but do not count towards front-line survival.
func battle_summary() -> Dictionary:
	if not restored_summary.is_empty(): return restored_summary
	if not has_battle or records.is_empty(): return {}
	var first: Dictionary = {}
	var front_count := 0
	var front_remaining := 0
	var front_time := 0.0
	for record: Dictionary in records.values():
		if record.get("temporary", false): continue
		if record.has("death_order") and (first.is_empty() or record.death_order < first.death_order):
			first = {"name":record.name, "tier":record.tier, "time":record.death_time, "death_order":record.death_order}
			if record.has("fell_at"): first.fell_at = record.fell_at
			if record.has("finisher"): first.finisher = record.finisher.duplicate()
			first.sources = get_damage_sources(record.id, 3)
		if not record.get("is_front", false): continue
		front_count += 1
		if record.dead: front_time = maxf(front_time, record.get("death_time", 0.0))
		else: front_remaining += 1
	return {"duration":elapsed, "first":first, "front_count":front_count,
		"front_remaining":front_remaining, "front_time":elapsed if front_remaining > 0 else front_time,
		"leader":leader_record.duplicate(true), "wanted":wanted_history.duplicate(true)}

func record_growth(id: int, property: String, amount: int) -> void:
	# Called only after the growth service commits the original piece's reward.
	if not active or not records.has(id) or amount <= 0 or property not in ["permanent_attack", "permanent_health", "permanent_healing", "permanent_power"]: return
	records[id][property] += amount
	changed.emit()

func _source_detail(source: Dictionary) -> Dictionary:
	var id := int(source.get("id", 0))
	var owner: Dictionary = enemy_records.get(id, records.get(id, relic_records.get(id, {})))
	if id == LEADER_ID: owner = leader_record
	var name := str(owner.get("name", source.get("name", "未知来源")))
	var damage_kind := str(source.get("damage_kind", "physical"))
	var kind := {"physical": "物理", "magic": "魔法", "true": "真实"}.get(damage_kind, "其他") as String
	var effect := str(source.get("counter_kind", ""))
	var effects := {"reflect": "反伤", "volley": "轰击", "drain": "汲取", "death_burst": "死亡余爆"}
	var action := str(effects.get(effect, "技能"))
	if source.has("evolution"): action = str(source.evolution)
	elif bool(source.get("normal_attack", false)): action = "普攻"
	elif source.get("reflection", false): action = "反伤"
	elif source.has("companion_link"): action = "搭档连携"
	elif source.get("animal_proc", false): action = "动物被动"
	return {"name": name, "kind": "%s·%s" % [action, kind], "amount": 0}

func get_damage_sources(id: int, limit := 3, include_leader := true) -> Array:
	var sources: Dictionary = records.get(id, enemy_records.get(id, {})).get("sources", {})
	var leader_prefix := "%d:" % LEADER_ID
	var result: Array = []
	for key: String in sources:
		if include_leader or not key.begins_with(leader_prefix):
			result.append(sources[key])
	result.sort_custom(func(a: Dictionary, b: Dictionary): return a.amount > b.amount)
	return result.slice(0, maxi(0, limit)).duplicate(true)

func get_casualties() -> Array:
	return records.values().filter(func(record): return record.get("dead", false))

func get_growth_records() -> Array:
	return records.values().filter(func(record): return record.get("permanent_attack", 0) > 0 or record.get("permanent_health", 0) > 0 or record.get("permanent_healing", 0) > 0 or record.get("permanent_power",0)>0)

func get_sorted_records(metric: String, enemy_side := false) -> Array:
	var result := enemy_records.values() if enemy_side else records.values()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.get(metric, 0) > b.get(metric, 0) if a.get(metric, 0) != b.get(metric, 0) else a.order < b.order)
	return result
