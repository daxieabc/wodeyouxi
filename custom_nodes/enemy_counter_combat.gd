extends Node2D
## Battle-only enemy mechanics. All schedules use simulated time and owned
## pieces are never removed or mutated by control, resurrection or possession.
const RULES := preload("res://data/enemies/enemy_counter_rules.gd")
const WARNING_MARKS := preload("res://components/enemy_skill_marks.gd")
const BATTLE_FX := preload("res://components/pixelfx_battle.gd")
const TELEGRAPH_SEAL := 1.0
const TELEGRAPH_BLINK := 0.8
const SPIRIT_LIFETIME := 14.0
const ACTION_LABELS := RULES.LABELS
const ACTION_WARNING := 1.0

var handler: BattleHandler
var active := false
var states: Array[Dictionary] = []
var pending: Array[Dictionary] = []
var sealed: Array[Dictionary] = []
var spirits: Array[Dictionary] = []
var _warning_tails: Array[Dictionary] = []
var captions: Array[Dictionary] = []
var observed: Array[WeakRef] = []
var claimed_corpses: Dictionary = {}
var events: Array[Dictionary] = []
var channels: Array[Dictionary] = []
var summons: Array[Dictionary] = []
var cumulative_damage: Dictionary = {}
var skill_poses: Dictionary = {}
var boss_combat: Node2D
var elapsed := 0.0
var rng := RandomNumberGenerator.new()
var tempo_actor: WeakRef
var tempo_kind := ""

func prepare(battle_handler: BattleHandler, players: Array, enemies: Array) -> void:
	stop()
	events.clear()
	handler = battle_handler
	active = true
	elapsed = 0.0
	rng.seed = hash(str(battle_handler.get_parent().get_meta("settlement_id", "battle")))
	z_index = 110
	for actor: BattleUnit in players + enemies:
		observe_actor(actor)
	var anchors: Array[Vector2] = []
	for enemy: BattleUnit in enemies:
		var rules := RULES.for_stats(enemy.stats)
		if rules.is_empty(): continue
		var schedules: Array[Dictionary] = []
		for action: Dictionary in rules.get("actions", []):
			if action.kind == "volley" and action.has("wing") and not players.is_empty():
				if anchors.is_empty():
					var formation: Array[Vector2] = []
					for partner: BattleUnit in players: formation.append(partner.get_battle_center())
					anchors = RULES.flank_anchors(formation)
				action.opening_impact = anchors[mini(action.wing, anchors.size() - 1)]
			schedules.append({"action": action.duplicate(true), "timer": 0.0, "casts": 0, "group": 0})
		states.append({"actor": weakref(enemy), "rules": rules, "schedules": schedules, "blinks": 0, "soul_ready_at": 0.0, "casts": 0, "summon_casts": 0, "summon_timer": 0.0})
	_select_tempo_mechanism()
	# Active mechanics start ready. The first battle tick begins their cast;
	# their normal cooldown only starts after a valid action is initiated.
	# Conditional effects (healing, resurrection, pulls) wait for a valid target.
	boss_combat = preload("res://custom_nodes/enemy_boss_combat.gd").new()
	add_child(boss_combat)
	boss_combat.prepare(self, enemies)

func observe_actor(actor: BattleUnit) -> void:
	if not is_instance_valid(actor): return
	actor.set_meta("enemy_counter_combat", weakref(self))
	if not actor.died.is_connected(_on_unit_died): actor.died.connect(_on_unit_died)
	for reference: WeakRef in observed:
		if reference.get_ref() == actor: return
	observed.append(weakref(actor))

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not active or not is_instance_valid(handler) or not handler.game_state.is_battling(): return
	if get_tree().paused or delta <= 0.0: return
	elapsed += delta
	for i in range(_warning_tails.size() - 1, -1, -1):
		_warning_tails[i].release_age += delta
		if _warning_tails[i].release_age >= WARNING_MARKS.FADE_SECONDS:
			_warning_tails.remove_at(i)
	_tick_channels(delta)
	_tick_summons(delta)
	if is_instance_valid(boss_combat): boss_combat.tick(delta)
	for entry: Dictionary in captions.duplicate():
		entry.time -= delta
		var actor := _actor(entry)
		var label := entry.label as Label
		if not _live(actor) or entry.time <= 0.0:
			label.queue_free()
			captions.erase(entry)
		else:
			_position_caption(label, actor)
	for entry: Dictionary in sealed.duplicate():
		var actor := _actor(entry)
		entry.time -= delta
		if not _live(actor) or entry.time <= 0.0 or actor.effects.strongest("enemy_seal") <= 0.0:
			sealed.erase(entry)
			if _live(actor):
				actor.effects.debuffs.erase("enemy_seal")
				actor.unit_ai.enabled = true
	for entry: Dictionary in spirits.duplicate():
		entry.time -= delta
		var actor := _actor(entry)
		if not _live(actor): spirits.erase(entry)
		elif entry.time <= 0.0:
			spirits.erase(entry)
			actor.stats.health = 0
	for entry: Dictionary in pending.duplicate():
		if entry.kind != "death_burst" and not _can_cast(_actor(entry)):
			_end_skill_pose(entry, true)
			_resume(_actor(entry))
			pending.erase(entry)
			continue
		entry.time -= delta
		if entry.time > 0.0: continue
		pending.erase(entry)
		# Corpse warnings carry their own snapshot and intentionally outlive the
		# death animation. They still disappear when the battle service stops.
		if entry.kind == "death_burst":
			_complete_burst(entry)
			continue
		if not _live(_actor(entry)): continue
		if entry.kind == "seal": _complete_seal(entry)
		elif entry.kind == "blink": _complete_blink(entry)
		elif entry.kind == "summon": _complete_summon(entry)
		elif entry.kind == "order_strike": _issued_attack(_actor(entry), float(entry.get("power", 1.0)))
		else: _complete_action(entry)
		if entry.get("paused", false) and not channels.any(func(channel: Dictionary): return _actor(channel) == _actor(entry)): _resume(_actor(entry))
	for state: Dictionary in states:
		var actor := _actor(state)
		if not _live(actor): continue
		var rules: Dictionary = state.rules
		for schedule: Dictionary in state.schedules:
			schedule.timer -= delta
			if schedule.timer > 0.0: continue
			if not _can_cast(actor) or _busy(actor): continue
			var action: Dictionary = schedule.action.duplicate(true)
			action["group"] = int(schedule.group)
			var begun := _schedule_action(actor, action)
			if not begun and str(action.kind) == "rally":
				# Keep the opening order ready until its troops can actually attack.
				# Only an absent group skips its turn; an out-of-range group waits.
				if not _rally_group_exists(actor, int(schedule.group)):
					schedule.group = 1-int(schedule.group)
					schedule.timer = 0.0 if int(schedule.casts) == 0 else float(action.get("interval",12.0))*_tempo_multiplier(actor,str(action.kind))
			if begun:
				schedule.action.erase("opening_impact")
				schedule.casts += 1
				schedule.group = 1 - int(schedule.group)
				schedule.timer = float(action.get("interval", 12.0)) * _tempo_multiplier(actor,str(action.kind))
				if str(action.kind) == "blink": state.blinks += 1
		if rules.has("summon"):
			state.summon_timer -= delta
			var summon: Dictionary = rules.summon
			if state.summon_timer <= 0.0 and _can_cast(actor) and not _busy(actor) and _owned_summons(actor).size() < int(summon.get("active_cap", 2)):
				var entry := {"kind":"summon", "actor":weakref(actor), "time":float(summon.get("warning", 1.0)), "rules":summon, "state":state, "paused":true}
				pending.append(entry)
				_pause(actor)
				_begin_skill_pose(entry, Vector2.DOWN)


func _schedule_action(actor: BattleUnit, action: Dictionary) -> bool:
	match str(action.kind):
		"seal":
			_begin_seal(actor, float(action.power))
			return _busy(actor)
		"blink":
			_begin_blink(actor)
			return _busy(actor)
		_:
			return _begin_action(actor, action)

func _select_tempo_mechanism() -> void:
	tempo_actor = null
	tempo_kind = ""
	var battle: Resource = handler.get_parent().get("battle_stats")
	if not battle or battle.mechanic_variant != "tempo": return
	var index := int(battle.tempo_actor_index)
	var kind := str(battle.tempo_kind)
	if index < 0 or index >= battle.enemies.size() or index >= battle.enemies_position.size() or kind.is_empty(): return
	var slot: Vector2i = battle.enemies_position[index]
	var spawn_slot := "%d:%d"%[slot.x,slot.y]
	var enemy_id: String = battle.enemies[index].get_unit_id()
	for state: Dictionary in states:
		var actor := _actor(state)
		if not _live(actor) or actor.get_meta("enemy_spawn_slot","") != spawn_slot or actor.stats.get_unit_id() != enemy_id: continue
		var supported: bool = kind=="summon" and state.rules.has("summon")
		for schedule: Dictionary in state.schedules:
			if str(schedule.action.kind)==kind: supported = true
		if supported:
			tempo_actor = state.actor
			tempo_kind = kind
		return

func _tempo_multiplier(actor: BattleUnit, kind: String) -> float:
	var battle: Resource = handler.get_parent().get("battle_stats")
	if battle and battle.get("mechanic_variant") == "tempo" and tempo_actor and tempo_actor.get_ref()==actor and tempo_kind==kind:
		return float(battle.get("mechanic_multiplier"))
	return 1.0


func _begin_action(caster: BattleUnit, rules: Dictionary) -> bool:
	if not active or not _can_cast(caster) or get_tree().paused: return false
	var kind := str(rules.get("kind", rules.get("action", "")))
	if not ACTION_LABELS.has(kind): return false
	var support := kind in ["mend", "ward", "rally", "soul_link", "damage_boost"]
	var targets: Array[BattleUnit] = []
	targets.assign(handler._living_units(&"enemy_units" if support else &"player_units"))
	if kind == "mend" and str(rules.get("target", "")) == "self": targets.assign([caster])
	if kind == "mend" and is_instance_valid(boss_combat): targets.assign(boss_combat.healing_targets(caster, targets))
	if kind == "mend": targets = targets.filter(func(actor: BattleUnit): return actor.stats.health < actor.stats.get_max_health())
	if kind in ["soul_link", "damage_boost", "rally"]:
		targets = targets.filter(func(actor: BattleUnit): return actor != caster)
	if kind == "rally":
		var melee_group := int(rules.get("group", 0)) == 0
		targets = targets.filter(func(actor: BattleUnit): return actor.stats.is_melee() == melee_group and not actor.stats.is_boss)
		var opponents := handler._living_units(&"player_units")
		targets = targets.filter(func(actor: BattleUnit): return actor.can_auto_attack() and opponents.any(func(opponent: BattleUnit): return actor.detect_range.is_unit_in_range(opponent, actor.global_position)))
	if kind == "pull":
		for target: BattleUnit in targets:
			if caster.detect_range.is_unit_in_range(target, caster.global_position): return false
		targets = targets.filter(func(target: BattleUnit): return caster.get_battle_center().distance_to(target.get_battle_center()) <= float(rules.get("range", 320.0)))
	if kind == "ward" and rules.get("injured_only", false): targets = targets.filter(func(target: BattleUnit): return target.stats.health < target.stats.get_max_health())
	if targets.is_empty(): return false
	var power := float(rules.get("power", rules.get(kind, 0.0)))
	if kind == "volley" and rules.has("opening_impact"):
		var opening: Vector2 = rules.opening_impact
		targets.sort_custom(func(a: BattleUnit, b: BattleUnit):
			return opening.distance_squared_to(a.get_battle_center()) < opening.distance_squared_to(b.get_battle_center()))
	elif kind == "drain" and rules.get("target", "") == "rear":
		# Lock the intercept when showing the warning. A melee guard may walk
		# forward during the windup without exposing the protected animal.
		var rear := _rear_target(caster, targets)
		var guard := _adjacent_guard(rear, targets)
		targets[0] = guard if guard else rear
		if guard: power *= 0.5
	elif kind in ["soul_link", "damage_boost"]:
		targets.sort_custom(func(a: BattleUnit,b: BattleUnit): return a.stats.get_max_health() > b.stats.get_max_health())
	elif support:
		targets.sort_custom(func(a: BattleUnit, b: BattleUnit): return a.stats.get_health_percentage() < b.stats.get_health_percentage())
	elif kind == "blight":
		targets.sort_custom(func(a: BattleUnit, b: BattleUnit): return a.stats.health > b.stats.health)
	elif kind == "siphon":
		targets.sort_custom(func(a: BattleUnit,b: BattleUnit):
			if (a.stats.mana > 0) != (b.stats.mana > 0): return a.stats.mana > 0
			return caster.get_battle_center().distance_squared_to(a.get_battle_center()) < caster.get_battle_center().distance_squared_to(b.get_battle_center()))
	else:
		targets.sort_custom(func(a: BattleUnit, b: BattleUnit): return caster.get_battle_center().distance_squared_to(a.get_battle_center()) < caster.get_battle_center().distance_squared_to(b.get_battle_center()))
	var target := targets[0] as BattleUnit
	var recipients: Array[WeakRef] = []
	var limit := int(rules.get("recipients", 2)) if kind in ["ward", "rally"] else 1
	for index in mini(targets.size(), limit): recipients.append(weakref(targets[index]))
	var duration := float(rules.get("warning", ACTION_WARNING))
	var entry := {"kind":kind, "actor":weakref(caster), "target":weakref(target), "targets":recipients, "position":target.get_battle_center(), "time":duration, "power":power, "rules":rules.duplicate(true)}
	if rules.has("opening_impact"): entry.position = rules.opening_impact
	if kind == "pull": entry["direction"] = (target.get_battle_center()-caster.get_battle_center()).normalized()
	if kind in ["rally", "soul_link", "damage_boost"]:
		_pause(caster)
		entry["paused"] = true
	pending.append(entry)
	_begin_skill_pose(entry, entry.position - caster.get_battle_center())
	if not support: CombatSounds.warning(caster, "ground" if kind == "volley" else "control")
	events.append({"kind": kind + "_warning", "caster": caster.get_instance_id(), "target": target.get_instance_id()})
	return true

func _rear_target(caster: BattleUnit, targets: Array[BattleUnit]) -> BattleUnit:
	var rear := targets[0]
	var origin := caster.get_battle_center()
	for candidate: BattleUnit in targets:
		if candidate.stats.is_melee() != rear.stats.is_melee():
			if not candidate.stats.is_melee(): rear = candidate
		elif origin.distance_squared_to(candidate.get_battle_center()) > origin.distance_squared_to(rear.get_battle_center()):
			rear = candidate
	return rear

func _adjacent_guard(rear: BattleUnit, targets: Array[BattleUnit]) -> BattleUnit:
	var guard: BattleUnit
	var nearest := Arena.CELL_SIZE.x * 1.5 # Includes the four diagonal neighbors.
	for candidate: BattleUnit in targets:
		if candidate == rear or not candidate.stats.is_melee(): continue
		var distance := rear.get_battle_center().distance_to(candidate.get_battle_center())
		if distance <= nearest:
			nearest = distance
			guard = candidate
	return guard


func _rally_group_exists(caster: BattleUnit, group: int) -> bool:
	for ally: BattleUnit in handler._living_units(&"enemy_units"):
		if ally != caster and not ally.stats.is_boss and ally.stats.is_melee() == (group == 0): return true
	return false


func _complete_action(entry: Dictionary) -> void:
	var caster := _actor(entry)
	if not _can_cast(caster):
		_end_skill_pose(entry, true)
		return
	var target := (entry.target as WeakRef).get_ref() as BattleUnit
	var kind := str(entry.kind)
	var power := float(entry.power)
	var rules: Dictionary = entry.get("rules", {})
	var source := caster.combat_source()
	source.damage_kind = "magic"
	source.counter_kind = kind
	if kind == "volley":
		var radius := float(rules.get("radius", 64.0))
		_release_action(entry)
		CombatSounds.skill(caster, "eruption")
		BATTLE_FX.play(handler, "quake", entry.position, clampf(radius * 1.55, 38.0, 144.0))
		_blast(entry.position, radius, skill_damage(caster, power), source)
	elif kind == "pull":
		_release_action(entry)
		_complete_pull(entry)
	elif kind in ["soul_link", "damage_boost"]:
		_begin_channel(entry, target, float(rules.get("duration", 5.0)))
	elif kind == "rally":
		var released := false
		for reference: WeakRef in entry.targets:
			var ally := reference.get_ref() as BattleUnit
			if not _live(ally) or ally.get_meta("enemy_order_until", 0.0) > elapsed: continue
			if not released:
				_release_action(entry)
				released = true
			ally.set_meta("enemy_order_until", elapsed + 2.0)
			var strikes := 2 if ally.stats.is_melee() else 1
			for strike in strikes: pending.append({"kind":"order_strike", "actor":weakref(ally), "time":.15 + .3*strike if ally.stats.is_melee() else .8, "power":.65 if ally.stats.is_melee() else .85})
		if not released: _end_skill_pose(entry, true)
	elif kind == "ward":
		# Lock recipients when telegraphing, not when the spell lands. A dead
		# recipient is skipped, never replaced by an unannounced target.
		var released := false
		for reference: WeakRef in entry.targets:
			var ally := reference.get_ref() as BattleUnit
			if not _live(ally): continue
			if not released:
				_release_action(entry)
				released = true
			CombatSounds.skill(caster, "guard" if kind == "ward" else "wind")
			ally.effects.add_shield("enemy_ward", roundi(ally.stats.get_max_health() * power), float(rules.get("duration", 5.0)), caster)
		if not released: _end_skill_pose(entry, true)
	elif _live(target):
		_release_action(entry)
		if kind != "mend": CombatSounds.skill(caster, "frost" if kind == "slow" else "arcane")
		match kind:
			"mend":
				var healing_power: float = boss_combat.healing_power(caster,power) if is_instance_valid(boss_combat) else power
				if target.heal(target.stats.get_max_health() * healing_power, source) > 0:
					CombatSounds.skill(caster, "heal")
			"slow": target.effects.add_debuff("enemy_slow", {"attack_slow": power}, _ordinary_control_duration(target,float(rules.get("duration", 4.0))))
			"sunder": target.effects.add_debuff("enemy_sunder", {"armor_reduction": power}, float(rules.get("duration", 5.0)))
			"blight": target.effects.add_debuff("enemy_blight", {"healing_reduction": power}, float(rules.get("duration", 6.0)))
			"drain":
				var before := target.stats.health
				target._on_hurt(skill_damage(caster, power), source)
				caster.heal(maxi(0, before - target.stats.health), source)
			"siphon":
				var before := target.stats.health
				var mana_before := target.stats.mana
				target._on_hurt(skill_damage(caster, power), source)
				if not active or not _live(caster): return
				var stolen := mini(mana_before, mini(target.stats.mana, mini(maxi(0,before-target.stats.health), int(rules.get("mana_cap",18)))))
				target.stats.mana -= stolen
				caster.stats.mana += stolen
	else:
		_end_skill_pose(entry, true)
		return
	events.append({"kind": kind, "caster": caster.get_instance_id()})
	activate(caster, kind)


func _blast(center: Vector2, radius: float, amount: float, source: Dictionary) -> void:
	for target: BattleUnit in handler._living_units(&"player_units"):
		# A casualty can end the run during an area hit. Do not apply later
		# targets after the commander result has already been committed.
		if not active or not handler.game_state.is_battling(): break
		if target.get_battle_center().distance_to(center) <= radius:
			target._on_hurt(amount, source)


func _complete_burst(entry: Dictionary) -> void:
	_finish_action_warning(entry)
	CombatSounds.death_burst()
	BATTLE_FX.play(handler, "quake", entry.position, 112.0)
	_blast(entry.position, 72.0, entry.amount, entry.source)
	events.append({"kind": "death_burst", "position": entry.position})
	# The last enemy's shorter death clip may already have left the tree.
	# No further actor-exit signal will arrive to settle this final impact.
	if is_instance_valid(handler): handler._check_battle_result.call_deferred()

func has_pending_death_bursts() -> bool:
	if not active: return false
	for entry: Dictionary in pending:
		if entry.kind == "death_burst": return true
	return false

func highest_priority_player() -> BattleUnit:
	var players := handler._living_units(&"player_units")
	players.sort_custom(func(a: BattleUnit, b: BattleUnit):
		if a.stats.tier != b.stats.tier: return a.stats.tier > b.stats.tier
		if a.stats.gold_cost != b.stats.gold_cost: return a.stats.gold_cost > b.stats.gold_cost
		if a.stats.rarity != b.stats.rarity: return a.stats.rarity > b.stats.rarity
		return a.get_instance_id() < b.get_instance_id())
	return players[0] as BattleUnit if not players.is_empty() else null

func _begin_seal(caster: BattleUnit, duration: float) -> void:
	if not _can_cast(caster): return
	var target := highest_priority_player()
	if not _live(target) or target.effects.strongest("enemy_seal") > 0.0: return
	# Another caster cannot stack a second pending seal on the same animal.
	for warning: Dictionary in pending:
		if warning.kind == "seal" and warning.target.get_ref() == target: return
	var entry := {"kind": "seal", "actor": weakref(caster), "target": weakref(target), "time": TELEGRAPH_SEAL, "duration": duration}
	pending.append(entry)
	_begin_skill_pose(entry, target.get_battle_center() - caster.get_battle_center())
	CombatSounds.warning(caster, "control")
	events.append({"kind": "seal_warning", "target": target.get_instance_id()})

func _complete_seal(entry: Dictionary) -> void:
	var target := (entry.target as WeakRef).get_ref() as BattleUnit
	if not _live(target) or target.effects.strongest("enemy_seal") > 0.0:
		_end_skill_pose(entry, true)
		return
	_release_action(entry)
	var caster := _actor(entry)
	var duration := _ordinary_control_duration(target,float(entry.duration))
	target.effects.add_debuff("enemy_seal", {"enemy_seal": 1.0, "disarmed": 1.0, "silenced": 1.0}, duration)
	CombatSounds.skill(caster, "arcane")
	# Stop the current cast/attack state too; restoring AI resumes its ordinary
	# targeting. The original inventory animal and its stats remain untouched.
	target.unit_ai.enabled = false
	UnitNavigation.stop_unit(target)
	target.skin.play_action(&"idle")
	sealed.append({"actor": weakref(target), "time": duration, "duration": duration})
	events.append({"kind": "seal", "target": target.get_instance_id(), "duration": duration})
	activate(caster, "seal")

func _begin_blink(caster: BattleUnit) -> void:
	if not _can_cast(caster): return
	var players := handler._living_units(&"player_units")
	if players.is_empty(): return
	players.sort_custom(func(a: BattleUnit, b: BattleUnit):
		return caster.global_position.distance_squared_to(a.global_position) > caster.global_position.distance_squared_to(b.global_position))
	var target := players[0] as BattleUnit
	var destination := _clear_point(caster, target.get_battle_center(), caster.stats.get_body_radius() + target.stats.get_body_radius() + 8.0)
	if destination == UnitNavigation.NO_POSITION: return
	var entry := {"kind": "blink", "actor": weakref(caster), "position": destination, "time": TELEGRAPH_BLINK}
	pending.append(entry)
	_begin_skill_pose(entry, destination - caster.get_battle_center())
	CombatSounds.warning(caster, "control")
	events.append({"kind": "blink_warning", "destination": destination})

func _complete_blink(entry: Dictionary) -> void:
	var caster := _actor(entry)
	if not active or not _can_cast(caster):
		_end_skill_pose(entry, true)
		return
	var before := caster.get_battle_center()
	_release_skill_pose(entry)
	if UnitNavigation.teleport_unit(caster, entry.position, false):
		finish_warnings([_skill_fx_mark("blink", "gate", before, entry.position, 25.0, 1.0)])
		CombatSounds.skill(caster, "wind")
		caster.unit_ai.enabled = false
		caster.unit_ai.enabled = true
		activate(caster, "blink")
		events.append({"kind": "blink", "before": before, "after": caster.get_battle_center()})
	else:
		_end_skill_pose(entry, true)

func _clear_point(actor: BattleUnit, center: Vector2, radius := 0.0) -> Vector2:
	if radius <= 0.0 and UnitNavigation.can_occupy_position(actor, center): return center
	for ring in [radius, radius + 22.0, radius + 44.0, radius + 66.0]:
		for sample in 16:
			var candidate: Vector2 = center + Vector2.from_angle(PI * 0.5 + TAU * sample / 16.0) * float(ring)
			if UnitNavigation.can_occupy_position(actor, candidate): return candidate
	return UnitNavigation.NO_POSITION

func _on_unit_died(dead: BattleUnit) -> void:
	_end_actor_skill_pose(dead, true)
	if is_instance_valid(boss_combat): boss_combat.on_unit_died(dead)
	if not active or not handler.game_state.is_battling() or dead.get_meta("enemy_counter_spirit", false) or dead.stats.is_boss: return
	var death_rules := RULES.for_stats(dead.stats)
	if death_rules.has("death_burst") and not dead.get_meta("enemy_burst_queued", false):
		dead.set_meta("enemy_burst_queued", true)
		var source := dead.combat_source()
		source.damage_kind = "magic"
		source.counter_kind = "death_burst"
		pending.append({"kind": "death_burst", "actor": weakref(dead), "unit_id": dead.stats.get_unit_id(), "position": dead.get_battle_center(), "time": ACTION_WARNING, "amount": skill_damage(dead, float(death_rules.death_burst)), "source": source})
		CombatSounds.warning(dead, "ground", true)

	if claimed_corpses.has(dead.get_instance_id()): return
	var kind := "revive" if dead.stats.team == UnitStats.Team.ENEMY else "reanimate"
	for state: Dictionary in states:
		var caster := _actor(state)
		if elapsed < float(state.soul_ready_at) or not state.rules.has(kind) or not _can_cast(caster): continue
		# Reserve before spawning, so two casters cannot claim the same corpse.
		state.soul_ready_at = elapsed + float(state.rules.get("soul_cooldown", 12.0))
		claimed_corpses[dead.get_instance_id()] = true
		# A projectile can kill during Area2D query flushing. Reserve the corpse
		# now, then create the new physics bodies after that callback finishes.
		if Engine.is_in_physics_frame():
			_spawn_claimed_spirit.call_deferred(weakref(dead), weakref(caster), float(state.rules[kind]), kind)
		else:
			_spawn_claimed_spirit(weakref(dead), weakref(caster), float(state.rules[kind]), kind)
		return

func _spawn_claimed_spirit(dead_reference: WeakRef, caster_reference: WeakRef, ratio: float, kind: String) -> void:
	if not active or not is_instance_valid(handler) or not handler.game_state.is_battling(): return
	var dead := dead_reference.get_ref() as BattleUnit
	var caster := caster_reference.get_ref() as BattleUnit
	if not is_instance_valid(dead) or not _can_cast(caster): return
	var direction := dead.get_battle_center() - caster.get_battle_center()
	var spirit := handler.spawn_enemy_spirit(dead, ratio)
	if not spirit: return
	_react_skill_pose(caster, kind, direction)
	spirit.set_meta("enemy_damage_multiplier", caster.combat_source().get("outgoing_damage_multiplier", 1.0))
	CombatSounds.skill(caster, "arcane")
	observe_actor(spirit)
	spirits.append({"actor": weakref(spirit), "kind": kind, "time": SPIRIT_LIFETIME})
	events.append({"kind": kind, "caster": caster.get_instance_id(), "original": dead.get_instance_id(), "spirit": spirit.get_instance_id()})
	activate(caster, kind)

func on_damage_taken(target: BattleUnit, source: Dictionary, effective: int) -> void:
	if not active or effective <= 0: return
	var attacker_ref := source.get("actor") as WeakRef
	var attacker := attacker_ref.get_ref() as BattleUnit if attacker_ref else null
	if _live(attacker) and attacker.stats.team == UnitStats.Team.PLAYER and target.stats.team == UnitStats.Team.ENEMY:
		cumulative_damage[attacker.get_instance_id()] = int(cumulative_damage.get(attacker.get_instance_id(), 0)) + effective
	if is_instance_valid(boss_combat): boss_combat.on_damage_taken(target, source, effective)
	if source.get("reflection", false) or source.get("transfer", false) or source.get("team", target.stats.team) == target.stats.team: return
	var rules := RULES.for_stats(target.stats)
	if not rules.has("reflect") or target.get_meta("enemy_counter_spirit", false): return
	if not _live(attacker): return
	var amount := mini(int(rules.reflect_cap), maxi(1, roundi(effective * float(rules.reflect))))
	if not attacker.stats.is_melee(): amount = maxi(1, roundi(amount * float(rules.get("ranged_reflect_multiplier", 1.0))))
	var reflected := target.combat_source()
	reflected["damage_kind"] = "true"
	reflected["reflection"] = true
	reflected["counter_kind"] = "reflect"
	var origin := target.get_battle_center()
	var recipient := attacker.get_battle_center()
	attacker._on_hurt(amount, reflected)
	_react_skill_pose(target, "reflect", recipient - origin)
	events.append({"kind": "reflect", "source": target.get_instance_id(), "target": attacker.get_instance_id(), "amount": amount})
	activate(target, "reflect")

func _caption(actor: BattleUnit, text: String, color: Color, duration: float) -> void:
	if not is_instance_valid(actor): return
	for entry: Dictionary in captions.duplicate():
		if _actor(entry) == actor:
			entry.label.hide()
			entry.label.queue_free()
			captions.erase(entry)
	var label := Label.new()
	label.name = "EnemySkillCaption"
	label.text = GameLocale.text(text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preload("res://scenes/arena/battle_text.gd").apply(label, 12)
	label.add_theme_color_override("font_color", color.lightened(0.12))
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	label.add_theme_constant_override("outline_size", 0)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(Color("282c29").lerp(color, .10), 1.0)
	plate.border_color = color.darkened(.28)
	plate.set_border_width_all(1)
	plate.border_width_bottom = 2
	plate.set_content_margin(SIDE_LEFT, 6.0)
	plate.set_content_margin(SIDE_RIGHT, 6.0)
	plate.set_content_margin(SIDE_TOP, 2.0)
	plate.set_content_margin(SIDE_BOTTOM, 3.0)
	plate.anti_aliasing = false
	label.add_theme_stylebox_override("normal", plate)
	add_child(label)
	label.size = label.get_combined_minimum_size().ceil()
	_position_caption(label, actor)
	captions.append({"actor": weakref(actor), "label": label, "time": duration})

func _position_caption(label: Label, actor: BattleUnit) -> void:
	var center := actor.get_battle_center()
	var bottom := center.y - actor.stats.get_body_extent()
	if is_instance_valid(actor.health_bar): bottom = actor.health_bar.global_position.y - 6.0
	if is_instance_valid(actor.tier_icon) and actor.tier_icon.visible:
		bottom = minf(bottom, actor.tier_icon.global_position.y - 3.0)
	var at := Vector2(center.x - label.size.x * 0.5, bottom - label.size.y)
	if is_instance_valid(handler) and is_instance_valid(handler.game_area) and handler.game_area.tile_set != null:
		var area = handler.game_area
		var tiles: Vector2i = handler.battle_unit_grid.size if is_instance_valid(handler.battle_unit_grid) else area.bounds.size
		var board := Rect2(area.global_position, Vector2(tiles * area.tile_set.tile_size)).grow(-5.0)
		if board.has_area():
			at = _clear_caption_position(label, actor, board, at, center)
	label.global_position = at.round()


func _clear_caption_position(label: Label, actor: BattleUnit, board: Rect2, above: Vector2, center: Vector2) -> Vector2:
	var gap := maxf(actor.stats.get_shield_radius(), actor.health_bar.size.x * .5) + 6
	var side_y := maxf(board.position.y, actor.health_bar.global_position.y)
	var left := center.x - gap - label.size.x
	var right := center.x + gap
	var middle := center.y - label.size.y * .5
	var below := actor.skin.global_position.y + actor.skin.rest_body_rect.end.y + 4
	var options := [above, Vector2(right,side_y), Vector2(left,side_y), Vector2(above.x,below), Vector2(right,middle), Vector2(left,middle)]
	# Retain a clear side through movement. A new enemy approaching the actor
	# may occupy that side, in which case score the alternatives again.
	var previous := int(label.get_meta("caption_side", 0))
	var blockers: Array[Rect2] = []
	for ref: WeakRef in observed:
		var unit := ref.get_ref() as BattleUnit
		if not _live(unit) or unit == actor: continue
		var body := unit.skin.rest_body_rect
		body.position += unit.skin.global_position
		blockers.append(body.merge(unit.health_bar.get_global_rect()).grow(2))
	for entry: Dictionary in captions:
		if entry.label != label and is_instance_valid(entry.label):
			blockers.append(entry.label.get_global_rect().grow(2))
	var best := above.clamp(board.position, (board.end-label.size).max(board.position))
	var score := INF
	var chosen := 0
	for order in options.size():
		var index := previous if order == 0 else (0 if order == previous else order)
		var candidate := Rect2(options[index], label.size)
		if index == 0 or index == 3:
			candidate.position.x = clampf(candidate.position.x, board.position.x, board.end.x-label.size.x)
		if not board.encloses(candidate): continue
		var blocked := 0.0
		for obstacle in blockers:
			blocked += candidate.intersection(obstacle).get_area()
		if blocked < score:
			score = blocked
			chosen = index
			best = candidate.position
		if score == 0.0: break
	if chosen != previous: label.set_meta("caption_side", chosen)
	return best


func skill_fx_marks() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if not active: return marks
	for entry: Dictionary in pending:
		_append_action_marks(marks, entry)
	if is_instance_valid(boss_combat): marks.append_array(boss_combat.skill_fx_marks())
	return marks


func _append_action_marks(marks: Array[Dictionary], entry: Dictionary) -> void:
	var kind := str(entry.kind)
	if kind == "order_strike": return
	var rules: Dictionary = entry.get("rules", {})
	var warning := float(rules.get("warning", ACTION_WARNING))
	if kind == "seal": warning = TELEGRAPH_SEAL
	elif kind == "blink": warning = TELEGRAPH_BLINK
	var progress := _mark_progress(float(entry.time), warning)
	if kind in ["volley", "death_burst"]:
		var radius := 72.0 if kind == "death_burst" else float(rules.get("radius", 64.0))
		marks.append(_skill_fx_mark(kind, "zone", entry.position, entry.position, radius, progress))
		return
	var actor := _actor(entry)
	if not _live(actor): return
	var origin := actor.get_battle_center()
	match kind:
		"pull":
			var endpoint: Vector2 = origin + entry.direction * float(rules.get("range", 320.0))
			marks.append(_skill_fx_mark(kind, "lane", origin, endpoint, float(rules.get("radius", 18.0)), progress))
		"blink":
			marks.append(_skill_fx_mark(kind, "gate", origin, entry.position, 25.0, progress))
		"summon":
			marks.append(_skill_fx_mark(kind, "summon", origin, _summon_origin(actor), 24.0, progress))
		_:
			for reference: WeakRef in entry.get("targets", [entry.get("target")]):
				var target := reference.get_ref() as BattleUnit if reference else null
				if not _live(target): continue
				var mark := _skill_fx_mark(kind, "target", origin, target.get_battle_center(), target.stats.get_shield_radius() + 4.0, progress)
				if kind == "seal" and actor.stats.get_unit_id() == "fungal_zombie":
					mark.fungal = true
				marks.append(mark)


func _summon_origin(caster: BattleUnit) -> Vector2:
	return caster.get_battle_center() + Vector2(0, 100)


# Only successful releases leave a brief flourish. Interrupts, invalid targets
# and cancelled casts drop straight out of the active warning list.
func finish_warnings(rows: Array) -> void:
	if not active: return
	for row: Dictionary in rows:
		if row.shape == "meter": continue
		if _warning_tails.size() >= WARNING_MARKS.LIMIT: _warning_tails.pop_front()
		var last := row.duplicate()
		last.progress = 1.0
		last.release_age = 0.0
		_warning_tails.append(last)


func skill_fx_tails() -> Array[Dictionary]:
	return _warning_tails


func _finish_action_warning(entry: Dictionary) -> void:
	if not active: return
	var rows: Array[Dictionary] = []
	_append_action_marks(rows, entry)
	finish_warnings(rows)


func _release_action(entry: Dictionary, sustained := false) -> void:
	_finish_action_warning(entry)
	_release_skill_pose(entry, sustained)


func _skill_fx_mark(kind: String, shape: String, origin: Vector2, target: Vector2, radius: float, progress: float) -> Dictionary:
	return {"kind": kind, "shape": shape, "a": origin, "b": target, "radius": radius, "angle": 0.0, "progress": progress}

func _mark_progress(remaining: float, duration: float) -> float:
	return clampf(1.0 - remaining / maxf(duration, 0.001), 0.0, 1.0)

func stop() -> void:
	active = false
	if is_instance_valid(boss_combat):
		boss_combat.stop()
		boss_combat.queue_free()
		boss_combat = null
	for entry: Dictionary in channels.duplicate(): _end_channel(entry, true)
	channels.clear()
	for pose: Dictionary in skill_poses.values(): _end_skill_pose(pose, true)
	skill_poses.clear()
	for entry: Dictionary in summons:
		var summon := _actor(entry)
		if is_instance_valid(summon): summon.queue_free()
	summons.clear()
	for entry: Dictionary in sealed:
		var actor := _actor(entry)
		if is_instance_valid(actor): actor.effects.debuffs.erase("enemy_seal")
	for reference: WeakRef in observed:
		var actor := reference.get_ref() as BattleUnit
		if is_instance_valid(actor) and actor.died.is_connected(_on_unit_died): actor.died.disconnect(_on_unit_died)
	pending.clear()
	_warning_tails.clear()
	sealed.clear()
	spirits.clear()
	states.clear()
	observed.clear()
	claimed_corpses.clear()
	tempo_actor = null
	tempo_kind = ""
	for entry: Dictionary in captions:
		if is_instance_valid(entry.label): entry.label.queue_free()
	captions.clear()

func _exit_tree() -> void:
	stop()

func _actor(entry: Dictionary) -> BattleUnit:
	return (entry.actor as WeakRef).get_ref() as BattleUnit

func _live(actor: BattleUnit) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.combat_finished and not actor.is_queued_for_deletion() and not actor.is_dying and actor.stats.health > 0

func _can_cast(actor: BattleUnit) -> bool:
	if not _live(actor): return false
	for key in ["silenced", "stunned", "enemy_seal", "sealed"]:
		if actor.effects and actor.effects.strongest(key) > 0.0: return false
	return true

func _busy(actor: BattleUnit) -> bool:
	for entry: Dictionary in pending:
		if entry.kind != "order_strike" and _actor(entry) == actor: return true
	for entry: Dictionary in channels:
		if _actor(entry) == actor: return true
	return false

func _begin_skill_pose(entry: Dictionary, direction: Vector2, reactive := false) -> void:
	var actor := _actor(entry)
	if not active or not _live(actor) or not is_instance_valid(actor.skin): return
	var token := actor.skin.begin_enemy_skill_pose(str(entry.kind), direction, float(entry.time), reactive)
	if token <= 0: return
	entry["pose_token"] = token
	# Released poses can still be recovering after their scheduled entry has
	# completed. Keep the current visual token available for death and stop.
	skill_poses[actor.get_instance_id()] = {"actor": entry.actor, "pose_token": token}

func _release_skill_pose(entry: Dictionary, sustained := false) -> void:
	var token := int(entry.get("pose_token", 0))
	if token <= 0: return
	var actor := _actor(entry)
	if is_instance_valid(actor) and is_instance_valid(actor.skin):
		actor.skin.release_enemy_skill_pose(token, sustained)

func _end_skill_pose(entry: Dictionary, interrupted := false) -> void:
	var token := int(entry.get("pose_token", 0))
	if token <= 0: return
	var actor := _actor(entry)
	if not is_instance_valid(actor): return
	if is_instance_valid(actor.skin): actor.skin.end_enemy_skill_pose(token, interrupted)
	var id := actor.get_instance_id()
	if interrupted and skill_poses.has(id) and int(skill_poses[id].pose_token) == token:
		skill_poses.erase(id)

func _end_actor_skill_pose(actor: BattleUnit, interrupted := false) -> void:
	if is_instance_valid(actor):
		_end_skill_pose(skill_poses.get(actor.get_instance_id(), {}), interrupted)

func _react_skill_pose(actor: BattleUnit, kind: String, direction := Vector2.ZERO) -> void:
	if not _live(actor): return
	var pose := {"actor": weakref(actor), "kind": kind, "time": 0.0}
	_begin_skill_pose(pose, direction, true)
	_release_skill_pose(pose)

func _pause(actor: BattleUnit) -> void:
	if not _live(actor): return
	actor.effects.add_buff("enemy_channel", {"enemy_channeling":1.0}, 60.0)
	actor.unit_ai.enabled = false
	UnitNavigation.stop_unit(actor)
	actor.skin.play_action(&"cast")

func _resume(actor: BattleUnit) -> void:
	if not _live(actor): return
	actor.effects.buffs.erase("enemy_channel")
	if actor.effects.strongest("enemy_seal") <= 0.0 and actor.effects.strongest("sealed") <= 0.0: actor.unit_ai.enabled = true

func activate(actor: BattleUnit, kind: String) -> void:
	if not is_instance_valid(actor): return
	var labels: Array = actor.get_meta("enemy_activated_mechanisms", [])
	var label := str(ACTION_LABELS.get(kind, kind))
	if not labels.has(label): labels.append(label)
	actor.set_meta("enemy_activated_mechanisms", labels)

func get_triggered_mechanisms(actor: BattleUnit) -> Array[String]:
	var result: Array[String] = []
	if is_instance_valid(actor): result.assign(actor.get_meta("enemy_activated_mechanisms", []))
	return result

func try_interrupt(actor: BattleUnit, _caster: BattleUnit = null) -> bool:
	if not active or not _live(actor): return false
	if is_instance_valid(boss_combat) and boss_combat.try_interrupt(actor): return true
	var changed := false
	var interrupted_kinds: Array[String] = []
	for entry: Dictionary in pending.duplicate():
		if _actor(entry) == actor and entry.kind not in ["death_burst", "order_strike"]:
			if not interrupted_kinds.has(str(entry.kind)): interrupted_kinds.append(str(entry.kind))
			_end_skill_pose(entry, true)
			pending.erase(entry)
			changed = true
	for entry: Dictionary in channels.duplicate():
		if _actor(entry) == actor:
			if not interrupted_kinds.has(str(entry.kind)): interrupted_kinds.append(str(entry.kind))
			_end_channel(entry, true)
			changed = true
	if changed:
		_resume(actor)
		_caption(actor, "施法打断", Color("a9dcff"), 1.0)
		for state: Dictionary in states:
			if _actor(state) != actor: continue
			for schedule: Dictionary in state.schedules:
				if interrupted_kinds.has(str(schedule.action.kind)): schedule.timer = maxf(float(schedule.timer), float(schedule.action.get("interval",12.0)) * _tempo_multiplier(actor,str(schedule.action.kind)))
			if interrupted_kinds.has("summon"): state.summon_timer = float(state.rules.summon.get("interval",18.0)) * _tempo_multiplier(actor,"summon")
	return changed

func skill_damage(actor: BattleUnit, power: float) -> float:
	return actor.get_attack_power() * power * (1.0 + float(actor.get_meta("enemy_damage_boost", 0.0)))

func _ordinary_control_duration(target: BattleUnit, duration: float) -> float:
	var service := target.get_animal_passives()
	return duration * float(service.ordinary_control_duration_multiplier(target)) if service and service.has_method("ordinary_control_duration_multiplier") else duration

func before_damage(target: BattleUnit, source: Dictionary, amount: float) -> float:
	return boss_combat.before_damage(target,source,amount) if active and is_instance_valid(boss_combat) else amount

func transfer_life_damage(target: BattleUnit, source: Dictionary, amount: float) -> float:
	if not active or source.get("transfer",false) or source.get("reflection",false): return amount
	for entry: Dictionary in channels:
		if entry.kind != "soul_link" or entry.target.get_ref() != target: continue
		var cantor := _actor(entry)
		if not _can_cast(cantor): continue
		var share := mini(maxi(0,cantor.stats.health),roundi(amount*float(entry.power)))
		if share <= 0: return amount
		var packet := cantor.combat_source()
		packet["transfer"] = true
		packet["damage_kind"] = "true"
		packet["counter_kind"] = "soul_link"
		cantor._on_hurt(share,packet)
		return maxf(0.,amount-share)
	return amount

func forced_target(actor: BattleUnit) -> BattleUnit:
	return boss_combat.forced_target(actor) if active and is_instance_valid(boss_combat) else null

func danger_zones() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in pending:
		if entry.kind in ["volley","death_burst"]: result.append({"center":entry.position,"radius":float(entry.get("rules",{}).get("radius",72.0)),"time":entry.time})
	if is_instance_valid(boss_combat): result.append_array(boss_combat.danger_zones())
	return result

func _begin_channel(cast: Dictionary, target: BattleUnit, duration: float) -> void:
	if not _live(target):
		_end_skill_pose(cast, true)
		return
	var caster := _actor(cast)
	var kind := str(cast.kind)
	var power := float(cast.power)
	for entry: Dictionary in channels:
		if entry.kind == kind and entry.target.get_ref() == target:
			_end_skill_pose(cast, true)
			return
	_pause(caster)
	_release_action(cast, true)
	channels.append({"actor":weakref(caster),"target":weakref(target),"kind":kind,"power":power,"time":duration,"duration":duration,"pose_token":int(cast.get("pose_token", 0))})
	if kind == "damage_boost": target.set_meta("enemy_damage_boost",power)
	activate(caster,kind)
	_caption(caster,str(ACTION_LABELS[kind])+"引导",Color("e6ab57"),duration)

func _tick_channels(delta: float) -> void:
	for entry: Dictionary in channels.duplicate():
		entry.time -= delta
		if entry.time <= 0.0:
			_end_channel(entry)
		elif not _can_cast(_actor(entry)) or not _live(entry.target.get_ref() as BattleUnit):
			_end_channel(entry, true)

func _end_channel(entry: Dictionary, interrupted := false) -> void:
	var target := entry.target.get_ref() as BattleUnit
	if is_instance_valid(target) and entry.kind == "damage_boost": target.set_meta("enemy_damage_boost",0.0)
	_end_skill_pose(entry, interrupted)
	_resume(_actor(entry))
	channels.erase(entry)

func _issued_attack(actor: BattleUnit, power: float) -> void:
	if not _live(actor) or not actor.can_auto_attack(): return
	actor.target_finder.find_target()
	var target := actor.target_finder.target as BattleUnit
	if not _live(target) or not actor.detect_range.is_unit_in_range(target,actor.global_position): return
	var source := actor.combat_source()
	source["normal_attack"] = true
	source["enemy_boost_applied"] = true
	source["counter_kind"] = "rally"
	source["extra_attack"] = true
	source["no_mana"] = true
	var amount := skill_damage(actor,power)
	actor.skin.play_action(&"attack", target.get_battle_center()-actor.get_battle_center(), .2)
	if actor.stats.is_melee(): target._on_hurt(amount,source)
	else:
		var projectile := actor.ranged_attack.attack(target.global_position) as Projectile
		if projectile:
			projectile.target = target.global_position
			projectile.hitbox.collision_layer = actor.stats.get_team_collision_layer()
			projectile.hitbox.collision_mask = actor.stats.get_team_collision_mask()
			projectile.hitbox.damage = amount
			projectile.hitbox.source = source

func _complete_pull(entry: Dictionary) -> void:
	var caster := _actor(entry)
	var start := caster.get_battle_center()
	var direction: Vector2 = entry.direction
	var reach := float(entry.rules.get("range", 320.0))
	var radius := float(entry.rules.get("radius", 18.0))
	var hits: Array[BattleUnit] = []
	for target: BattleUnit in handler._living_units(&"player_units"):
		var offset := target.get_battle_center()-start
		var along := offset.dot(direction)
		if along > 0.0 and along <= reach and absf(offset.cross(direction)) <= target.stats.get_body_radius() + radius: hits.append(target)
	hits.sort_custom(func(a: BattleUnit,b: BattleUnit): return start.distance_squared_to(a.get_battle_center()) < start.distance_squared_to(b.get_battle_center()))
	if hits.is_empty(): return
	var target := hits[0]
	var source := caster.combat_source()
	source["counter_kind"] = "pull"
	target._on_hurt(skill_damage(caster,float(entry.power)),source)
	if not _live(target): return
	var destination := _clear_point(target,start,caster.stats.get_body_radius()+target.stats.get_body_radius()+10.0)
	var passives := target.get_animal_passives()
	if destination != UnitNavigation.NO_POSITION:
		var multiplier := float(passives.pull_distance_multiplier(target)) if passives and passives.has_method("pull_distance_multiplier") else 1.0
		var from := target.get_battle_center()
		destination = from.lerp(destination,clampf(multiplier,0.,1.))
		if from.distance_to(destination) > .1 and UnitNavigation.teleport_unit(target, destination, false):
			if passives and passives.has_method("on_pulled"): passives.on_pulled(target)
			_resume(target)
	activate(caster,"pull")
	events.append({"kind":"pull", "caster":caster.get_instance_id(), "target":target.get_instance_id()})

func _owned_summons(caster: BattleUnit) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for entry: Dictionary in summons:
		if entry.owner.get_ref() == caster and _live(_actor(entry)): result.append(_actor(entry))
	return result

func _complete_summon(entry: Dictionary) -> void:
	var caster := _actor(entry)
	var rules: Dictionary = entry.rules
	var spawned := 0
	_release_skill_pose(entry)
	for id: String in rules.ids:
		if _owned_summons(caster).size() >= int(rules.get("active_cap",2)): break
		var stats := product_stats(id,int(rules.health),int(rules.attack),str(load("res://data/enemies/%s.tres"%id).name)+"（召唤）")
		var actor := spawn_product(stats,_summon_origin(caster),"summon",false,{},caster)
		if not actor: continue
		BATTLE_FX.play(actor, "summon", BATTLE_FX.at_feet(actor), 40.0)
		summons.append({"actor":weakref(actor),"owner":weakref(caster)})
		spawned += 1
	if spawned > 0:
		_finish_action_warning(entry)
		entry.state.summon_casts += 1
		entry.state.summon_timer = float(rules.get("interval",18.0)) * _tempo_multiplier(caster,"summon")
		activate(caster,"summon")
		events.append({"kind":"summon", "caster":caster.get_instance_id(),"count":spawned})
	else:
		_end_skill_pose(entry, true)

func _tick_summons(_delta: float) -> void:
	for entry: Dictionary in summons.duplicate():
		var actor := _actor(entry)
		if not _live(actor): summons.erase(entry)
		elif not _live(entry.owner.get_ref() as BattleUnit):
			actor.queue_free()
			summons.erase(entry)

func product_stats(id: String, health: int, attack: int, display_name: String) -> UnitStats:
	var stats := load("res://data/enemies/%s.tres" % id).duplicate(true) as UnitStats
	stats.unit_id = id
	stats.team = UnitStats.Team.ENEMY
	stats.name = display_name
	stats.tier = 1
	stats.max_health = [health,health,health]
	stats.attack_damage = [attack,attack,attack]
	stats.permanent_health = 0
	stats.permanent_attack = 0
	stats.permanent_healing = 0
	stats.personal_training = {}
	stats.ability = null
	stats.max_mana = 0
	stats.starting_mana = 0
	stats.counter_skills_enabled = false
	stats.drop_items = []
	return stats

func spawn_product(stats: UnitStats, center: Vector2, kind: String, stationary := false, options: Dictionary = {}, damage_owner: BattleUnit = null) -> BattleUnit:
	if not is_instance_valid(handler) or not handler.has_method("spawn_encounter_actor"): return null
	var settings := {"temporary":true,"counter":false,"stationary":stationary}
	settings.merge(options,true)
	var metadata: Dictionary = settings.get("metadata",{})
	metadata["enemy_product_kind"] = kind
	settings["metadata"] = metadata
	var actor := handler.spawn_encounter_actor(stats,center,settings) as BattleUnit
	if actor:
		if is_instance_valid(damage_owner):
			# Inherit once, replacing the product template's own discount.
			actor.set_meta("enemy_damage_multiplier", damage_owner.combat_source().get("outgoing_damage_multiplier", 1.0))
		actor.set_meta("enemy_product_kind",kind)
		observe_actor(actor)
	return actor
