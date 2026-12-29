extends Node
## Team effects follow living carriers' actual equipment. A dead carrier's final
## inventory remains a battle-local snapshot, matching the existing death rule.
const STATE = preload("res://data/game_state/game_state.tres")
var active := false
var allies: Array[WeakRef] = []
var active_relics: Dictionary = {}
var elapsed := 0.0
var aura_elapsed := 0.0
var ledger: Node
var events: Array[Dictionary] = []
var carriers: Array[Dictionary] = []
var relic_memory: Dictionary = {}

func prepare(players: Array, _enemies: Array) -> void:
	stop()
	events.clear()
	active = true
	elapsed = 0.0
	aura_elapsed = 0.0
	ledger = get_parent().combat_statistics if get_parent() is BattleHandler else null
	for actor: BattleUnit in players:
		if _live(actor):
			allies.append(weakref(actor))
			carriers.append({"actor": weakref(actor), "items": actor.item_handler.equipped_items.duplicate()})
	sync_equipment()

func sync_equipment() -> void:
	if not active: return
	var items: Array = []
	for carrier: Dictionary in carriers:
		var actor := carrier.actor.get_ref() as BattleUnit
		if _live(actor): carrier.items = actor.item_handler.equipped_items.duplicate()
		items.append_array(carrier.items)
	var next: Dictionary = {}
	for canonical: Item in preload("res://custom_nodes/relic_service.gd").unique_team_items(items):
		var id := String(canonical.id)
		if not relic_memory.has(id):
			relic_memory[id] = {"item": canonical, "next": elapsed + float(canonical.effect_data.get("period", 0.0)), "ledger_id": 0, "opening_used": false}
			if is_instance_valid(ledger): relic_memory[id].ledger_id = ledger.register_global_relic(canonical)
		next[id] = relic_memory[id]
	for id: String in active_relics:
		if not next.has(id): _remove_effects(id, active_relics[id].item.effect_data)
	var added: Array[String] = []
	for id: String in next:
		if active_relics.has(id): continue
		added.append(id)
		var data: Dictionary = next[id].item.effect_data
		for actor: BattleUnit in _living_allies():
			for stat: Array in data.get("team_stats", []):
				actor.effects.add_modifier(int(stat[0]), float(stat[1]), bool(stat[2]), _source_key(id))
	active_relics = next
	# All health bonuses must be installed before any shield is sized.
	for id: String in added:
		var entry: Dictionary = active_relics[id]
		var data: Dictionary = entry.item.effect_data
		if data.has("opening_shield") and not entry.opening_used:
			entry.opening_used = true
			for actor: BattleUnit in _living_allies():
				actor.effects.add_shield(_source_key(id), roundi(actor.stats.get_max_health() * float(data.opening_shield)), float(data.duration))
	_refresh_enemy_effects()

func refresh_equipment() -> void:
	sync_equipment()

func _remove_effects(id: String, data: Dictionary) -> void:
	for reference: WeakRef in allies:
		var actor := reference.get_ref() as BattleUnit
		if not is_instance_valid(actor) or not is_instance_valid(actor.effects): continue
		for stat: Array in data.get("team_stats", []): actor.modifier_handler.get_modifier(int(stat[0])).remove_value(_source_key(id))
		actor.effects.shields.erase(_source_key(id))
	if is_inside_tree():
		for actor: BattleUnit in get_tree().get_nodes_in_group("enemy_units"):
			if is_instance_valid(actor.effects): actor.effects.remove_debuff(_source_key(id))

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not active or not STATE.is_battling(): return
	elapsed += maxf(0.0, delta)
	aura_elapsed += maxf(0.0, delta)
	if aura_elapsed >= 1.0:
		aura_elapsed = fmod(aura_elapsed, 1.0)
		_refresh_enemy_effects()
	for id: String in active_relics:
		var entry: Dictionary = active_relics[id]
		var data: Dictionary = entry.item.effect_data
		if not data.has("period") or elapsed + 0.00001 < float(entry.next): continue
		# A paused/resumed or large-delta frame cannot bank burst healing.
		entry.next = elapsed + float(data.period)
		if data.has("heal"):
			var candidates := _living_allies().filter(func(actor): return actor.stats.health < actor.stats.get_max_health())
			_sort_by_health(candidates)
			for index in mini(candidates.size(), int(data.get("targets", 1))):
				var target := candidates[index] as BattleUnit
				var restored := target.heal(target.stats.get_max_health() * float(data.heal), _combat_source(id))
				events.append({"id": id, "kind": "heal", "target": target.get_instance_id(), "amount": restored})
		if data.has("cleanse"):
			var candidates := _living_allies().filter(func(actor): return not actor.effects.debuffs.is_empty())
			_sort_by_health(candidates)
			for index in mini(candidates.size(), int(data.get("targets", 2))):
				var target := candidates[index] as BattleUnit
				if target.effects.cleanse(): events.append({"id": id, "kind": "cleanse", "target": target.get_instance_id()})

func _refresh_enemy_effects() -> void:
	if not is_inside_tree(): return
	for id: String in active_relics:
		var data: Dictionary = active_relics[id].item.effect_data
		if not data.has("shred"): continue
		# Newly raised enemy ghosts are included; the effect is not tied to a
		# preparation array, a holder, or a local distance check.
		for actor: BattleUnit in get_tree().get_nodes_in_group("enemy_units"):
			if _live(actor): actor.effects.add_debuff(_source_key(id), {"magic_resist_reduction": float(data.shred)}, 1.2)

func _living_allies() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for reference: WeakRef in allies:
		var actor := reference.get_ref() as BattleUnit
		if _live(actor): result.append(actor)
	return result

func _sort_by_health(candidates: Array) -> void:
	candidates.sort_custom(func(a: BattleUnit, b: BattleUnit):
		return a.get_instance_id() < b.get_instance_id() if is_equal_approx(a.stats.get_health_percentage(), b.stats.get_health_percentage()) else a.stats.get_health_percentage() < b.stats.get_health_percentage())

func _combat_source(id: String) -> Dictionary:
	var source := {"id": int(active_relics[id].ledger_id), "team": UnitStats.Team.PLAYER, "global_relic": id}
	if is_instance_valid(ledger): source.ledger = weakref(ledger)
	return source

func _source_key(id: String) -> String:
	return "global_relic_" + id

func stop() -> void:
	active = false
	for id: String in active_relics: _remove_effects(id, active_relics[id].item.effect_data)
	allies.clear()
	active_relics.clear()
	carriers.clear()
	relic_memory.clear()
	ledger = null

func _exit_tree() -> void:
	stop()

func _live(actor: BattleUnit) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and not actor.is_dying and actor.stats.health > 0
