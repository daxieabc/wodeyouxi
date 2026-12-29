extends Node2D
## Nine approved bosses. Cooldowns are adjustable; rescue, growth, casts and
## exposed windows are fixed simulation-time intervals at every difficulty.
const RULES := preload("res://data/enemies/enemy_counter_rules.gd")
const BATTLE_FX := preload("res://components/pixelfx_battle.gd")
const JUDGMENT_DISTANCE := 700.0
const KING_RETREAT_DURATION := 4.0
var counter: Node
var active := false
var states: Array[Dictionary] = []
var pending: Array[Dictionary] = []
var interrupt_protected_until := 0.0

func prepare(service: Node, enemies: Array) -> void:
	counter = service
	active = true
	interrupt_protected_until = 0.0
	for boss: BattleUnit in enemies:
		if not boss.stats.is_boss: continue
		var id := boss.stats.get_unit_id()
		var params := RULES.boss_params(id)
		if params.is_empty(): continue
		var guards: Array[WeakRef] = []
		for ally: BattleUnit in enemies:
			if ally != boss: guards.append(weakref(ally))
		# Boss phases keep their windups and recovery windows, but no initial
		# cooldown. Retreat still requires an animal to approach the king.
		var state := {"actor":weakref(boss),"id":id,"p":params,"timer":0.0,"phase":"idle","guards":guards,"products":[],"alone":false,"crown_time":0.,"wanted":null,"wanted_time":0.,"retreats":0,"retreat_timer":0.0,"retreat_time":0.,"retreat_rest":0.,"sun":true,"royalty_started":false,"infections":[],"infected":{},"infection_age":0.,"recover_started":false,"recover_done":false,"recent_rescued":[],"burials":[],"rebirth_pending":[],"reborn":{},"imbalance":0.,"echoes":0,"echo_timer":0.,"shadow_casts":{},"batch_started":false}
		states.append(state)
		if id == "briar_matriarch":
			_spawn_buds(state)
			state.phase = "products"
		elif id == "scarab_pharaoh": _apply_royalty(state)
		elif id == "skull_boss": counter._caption(boss,"白骨王权 · 两层护驾",Color("e7cd97"),3.)

func _repeat_multiplier() -> float:
	return preload("res://custom_nodes/difficulty_rules.gd").boss_cooldown_multiplier(PlayerStats.difficulty_level)

func _cooldown(state: Dictionary, override := -1.0) -> float:
	return (override if override >= 0. else float(state.p.interval)) * _repeat_multiplier()

func _live(actor: BattleUnit) -> bool:
	return counter._live(actor)

func _castable(actor: BattleUnit) -> bool:
	return counter._can_cast(actor)

func _actor(state: Dictionary) -> BattleUnit:
	return state.actor.get_ref() as BattleUnit

func _players() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	result.assign(counter.handler._living_units(&"player_units"))
	return result

func _enemies() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	result.assign(counter.handler._living_units(&"enemy_units"))
	return result

func _guards(state: Dictionary) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for ref: WeakRef in state.guards:
		var guard := ref.get_ref() as BattleUnit
		if _live(guard): result.append(guard)
	return result

func _products(state: Dictionary, kind := "") -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for entry: Dictionary in state.products:
		var actor := _actor(entry)
		if _live(actor) and (kind.is_empty() or str(entry.kind) == kind): result.append(actor)
	return result

func tick(delta: float) -> void:
	if not active or not counter.active: return
	for entry: Dictionary in pending.duplicate():
		var boss := _actor(entry)
		if not _castable(boss):
			_cancel(entry)
			continue
		entry.time -= delta
		if entry.time <= 0.:
			pending.erase(entry)
			_complete(entry)
	for state: Dictionary in states:
		var boss := _actor(state)
		if not _live(boss):
			_clear_owned(state)
			continue
		match str(state.id):
			"skull_boss": _tick_skull(state,delta)
			"briar_matriarch": _tick_buds(state,delta)
			"goblin_king": _tick_king(state,delta)
			"sand_priest": _tick_coffins(state,delta)
			"dune_devourer": _tick_devourer(state,delta)
			"plague_king": _tick_plague(state,delta)
			"bell_abomination": _tick_echoes(state,delta)
			"pale_archivist": _tick_shadows(state,delta)
		if str(state.phase) != "idle":
			if state.id == "goblin_king" and state.phase in ["retreat","rest"]:
				state.timer = maxf(0.,float(state.timer)-delta)
			continue
		state.timer -= delta
		if state.timer > 0. or not _castable(boss) or counter._busy(boss): continue
		_begin(state)

func _begin(state: Dictionary) -> void:
	var boss := _actor(state)
	var players := _players()
	if players.is_empty(): return
	players.sort_custom(func(a: BattleUnit,b: BattleUnit): return boss.get_battle_center().distance_squared_to(a.get_battle_center()) < boss.get_battle_center().distance_squared_to(b.get_battle_center()))
	match str(state.id):
		"skull_boss":
			_queue(state,"王杖重击",float(state.p.warning),{"position":players[0].get_battle_center()},true)
		"briar_matriarch":
			_spawn_buds(state)
			if not _products(state).is_empty():
				state.phase = "products"
				counter.activate(boss,"荆棘花圃")
			else: state.timer = 1.
		"goblin_king":
			var scouts: Array[BattleUnit] = []
			for guard: BattleUnit in _guards(state):
				if guard.stats.get_unit_id() == "goblin_raider": scouts.append(guard)
			if scouts.is_empty(): state.timer = 99.; return
			players.sort_custom(func(a: BattleUnit,b: BattleUnit):
				var da := int(counter.cumulative_damage.get(a.get_instance_id(),0))
				var db := int(counter.cumulative_damage.get(b.get_instance_id(),0))
				return a.get_instance_id() < b.get_instance_id() if da == db else da > db)
			_queue(state,"通缉令",float(state.p.warning),{"target":weakref(players[0])},false)
		"sand_priest":
			if players.size() <= 1: state.timer = 1.; return
			var ratio := boss.stats.get_health_percentage()
			var count := 1 if ratio >= float(state.p.high_health) else 3 if ratio <= float(state.p.low_health) else 2
			var candidates: Array[BattleUnit] = players.filter(func(a: BattleUnit): return not state.recent_rescued.has(a.get_instance_id()))
			var selected: Array[WeakRef] = []
			count = mini(count, mini(3,players.size()-1))
			while not candidates.is_empty() and selected.size() < count:
				var index: int = counter.rng.randi_range(0,candidates.size()-1)
				selected.append(weakref(candidates[index]))
				candidates.remove_at(index)
			if selected.is_empty(): state.recent_rescued.clear(); state.timer = 1.; return
			state.recent_rescued.clear()
			_queue(state,"沙棺封葬",float(state.p.warning),{"targets":selected},true)
		"dune_devourer":
			var target := boss.target_finder.target as BattleUnit
			if not _live(target): target = players[0]
			state.imbalance = 0.
			state.phase = "charge"
			counter.activate(boss,"吞沙引潮")
			_queue(state,"吞沙引潮",float(state.p.charge),{"direction":(target.get_battle_center()-boss.get_battle_center()).normalized()},true)
		"scarab_pharaoh":
			# The opening judgment uses the visible sun phase; later casts switch.
			if state.royalty_started: state.sun = not bool(state.sun)
			state.royalty_started = true
			_apply_royalty(state)
			var farthest := players[players.size()-1]
			_queue(state,"王陵裁决",float(state.p.warning),{"direction":(farthest.get_battle_center()-boss.get_battle_center()).normalized(),"sun":state.sun},true)
		"plague_king":
			state.infected.clear()
			state.infections.clear()
			state.infection_age = 0.
			state.recover_started = false
			state.recover_done = false
			_queue(state,"疫种播撒",float(state.p.warning),{"target":weakref(players[counter.rng.randi_range(0,players.size()-1)])},false)
		"bell_abomination": _queue(state,"镇魂钟鸣",float(state.p.warning),{},true)
		"pale_archivist":
			if not _products(state,"prison_shadow").is_empty(): return
			var selected: Array[WeakRef] = []
			while not players.is_empty() and selected.size() < int(state.p.shadows):
				var index: int = counter.rng.randi_range(0,players.size()-1)
				selected.append(weakref(players[index]))
				players.remove_at(index)
			_queue(state,"禁狱复写",float(state.p.warning),{"targets":selected},true)

func _queue(state: Dictionary, kind: String, warning: float, payload: Dictionary, pause: bool) -> void:
	var boss := _actor(state)
	var entry := {"actor":state.actor,"state":state,"kind":kind,"time":warning,"warning_duration":warning,"paused":pause}
	entry.merge(payload)
	pending.append(entry)
	if str(state.phase) != "charge": state.phase = "warning"
	if pause: counter._pause(boss)
	counter._begin_skill_pose(entry, _skill_facing(boss, payload))
	CombatSounds.warning(boss,"boss")
	counter.events.append({"kind":kind+"_warning","caster":boss.get_instance_id()})

func _skill_facing(boss: BattleUnit, payload: Dictionary) -> Vector2:
	if payload.has("direction"): return payload.direction
	var origin := boss.get_battle_center()
	if payload.has("position"): return payload.position - origin
	var reference := payload.get("target") as WeakRef
	if reference:
		var target := reference.get_ref() as BattleUnit
		if _live(target): return target.get_battle_center() - origin
	for ref: WeakRef in payload.get("targets", []):
		var target := ref.get_ref() as BattleUnit
		if _live(target): return target.get_battle_center() - origin
	var corpses: Array = payload.get("corpses", [])
	if not corpses.is_empty(): return corpses[0].position - origin
	return Vector2.ZERO

func _complete(entry: Dictionary) -> void:
	var state: Dictionary = entry.state
	var boss := _actor(state)
	var kind := str(entry.kind)
	var p: Dictionary = state.p
	var source := boss.combat_source()
	source["boss_mechanism"] = kind
	source["counter_kind"] = kind
	source["enemy_boost_applied"] = true
	if entry.has("target") and not _live(entry.target.get_ref() as BattleUnit):
		counter._end_skill_pose(entry, true)
	elif entry.has("targets") and not entry.targets.any(func(ref: WeakRef) -> bool: return _live(ref.get_ref() as BattleUnit)):
		counter._end_skill_pose(entry, true)
	else:
		var released: Array[Dictionary] = []
		_append_warning_marks(released, entry, boss)
		counter.finish_warnings(released)
		counter._release_skill_pose(entry)
	match kind:
		"王杖重击":
			source.damage_kind = "physical"
			for target: BattleUnit in _players():
				var distance := target.get_battle_center().distance_to(entry.position)
				if distance <= float(p.radius): _damage(target,boss,float(p.inner_power) if distance <= float(p.inner_radius) else float(p.outer_power),source)
			state.timer = _cooldown(state,float(p.alone_interval) if state.alone else float(p.interval))
			state.phase = "idle"
		"通缉令":
			var target := entry.target.get_ref() as BattleUnit
			if _live(target):
				state.wanted = weakref(target)
				state.wanted_time = float(p.wanted_duration)
				if target.combat_statistics: target.combat_statistics.record_wanted(target)
				counter._caption(target,"通缉 · 斥候追击",Color("ff9f7c"),state.wanted_time)
				_retarget_scouts(state)
			state.phase = "idle"
			state.timer = _cooldown(state) + float(p.wanted_duration)
		"沙棺封葬":
			state.phase = "coffins"
			for ref: WeakRef in entry.targets:
				var target := ref.get_ref() as BattleUnit
				if not _live(target) or _free_players(state).size() <= 1: continue
				var stats: UnitStats = counter.product_stats("urn_zombie",int(p.coffin_health),0,"符文沙棺")
				var coffin: BattleUnit = counter.spawn_product(stats,target.get_battle_center(),"coffin",true,{"metadata":{"coffin_host":weakref(target)}},boss)
				if not coffin: continue
				coffin.set_meta("rescue_target",weakref(target))
				coffin.effects.add_buff("coffin_inert",{"enemy_channeling":1.},60.)
				coffin.unit_ai.enabled = false
				target.effects.add_debuff("sand_burial",{"sealed":1.,"disarmed":1.,"silenced":1.,"enemy_buried":1.},float(p.coffin_duration))
				target.unit_ai.enabled = false
				UnitNavigation.stop_unit(target)
				state.burials.append({"actor":weakref(target),"coffin":weakref(coffin),"time":float(p.coffin_duration),"tick":1.})
				state.products.append({"actor":weakref(coffin),"kind":"coffin"})
				counter._caption(target,"沙棺封葬 · 队友自动营救",Color("efc57c"),float(p.coffin_duration))
			if state.burials.is_empty(): state.phase = "idle"; state.timer = _cooldown(state)
			_retarget_players()
		"黄沙归葬":
			for snapshot: Dictionary in entry.corpses:
				var stats: UnitStats = snapshot.stats
				var sand: BattleUnit = counter.spawn_product(stats,snapshot.position,"sand_body",false,{},boss)
				if sand:
					state.products.append({"actor":weakref(sand),"kind":"sand_body"})
			state.phase = "idle"
			state.timer = maxf(3.,float(state.timer))
		"吞沙引潮":
			source.damage_kind = "physical"
			for target: BattleUnit in _players():
				if _in_cone(boss,target,entry.direction,float(p.radius),float(p.angle)):
					_damage(target,boss,float(p.spit_power),source)
					if _live(target): _push(target,boss.get_battle_center(),float(p.push))
			_expose(state,false)
		"王陵裁决":
			source.damage_kind = "physical" if entry.sun else "magic"
			for target: BattleUnit in _players():
				var offset := target.get_battle_center()-boss.get_battle_center()
				if offset.dot(entry.direction) > 0. and absf(offset.cross(entry.direction)) <= float(p.width)*.5+target.stats.get_body_radius(): _damage(target,boss,float(p.power),source)
			state.phase = "idle"
			state.timer = _cooldown(state)
		"疫种播撒":
			var target := entry.target.get_ref() as BattleUnit
			if _live(target): _infect(state,target,true)
			state.phase = "infection"
		"疫冕汲取":
			var count := 0
			for infection: Dictionary in state.infections:
				var infected := _actor(infection)
				if not _live(infected): continue
				count += 1
			_clear_infections(state)
			boss.heal(boss.stats.get_max_health()*minf(float(p.recover_cap),count*float(p.recover_ratio)),source)
			state.recover_done = true
			state.phase = "idle"
			state.timer = _cooldown(state)
		"镇魂钟鸣":
			source.damage_kind = "magic"
			var targets := _players()
			for target: BattleUnit in targets:
				_damage(target,boss,float(p.bell_power),source)
				if _live(target): target.effects.add_debuff("bell_silence",{"silenced":1.},float(p.silence))
			state.echoes = 2
			state.echo_timer = float(p.silence)+float(p.echo_interval)
			state.phase = "echoes"
		"禁狱复写":
			for ref: WeakRef in entry.targets:
				if _products(state,"prison_shadow").size() >= 2: break
				var original := ref.get_ref() as BattleUnit
				if not _live(original): continue
				_spawn_shadow(state,original)
			var shadows := _products(state, "prison_shadow")
			if not shadows.is_empty():
				counter._caption(boss, "囚影 ×%d" % shadows.size(), Color("e4d2ff"), 3.0)
			state.phase = "shadows" if not shadows.is_empty() else "idle"
			state.timer = _cooldown(state)
	if entry.paused and kind != "吞沙引潮": counter._resume(boss)
	counter.activate(boss,kind)
	counter.events.append({"kind":kind,"caster":boss.get_instance_id()})
	CombatSounds.skill(boss,"eruption" if kind in ["王杖重击","吞沙引潮"] else "arcane")

func _damage(target: BattleUnit, boss: BattleUnit, power: float, source: Dictionary) -> void:
	if not active or not counter.active or not counter.handler.game_state.is_battling() or not _live(target): return
	target._on_hurt(counter.skill_damage(boss,power),source)

func _tick_skull(state: Dictionary, delta: float) -> void:
	if not state.alone and _guards(state).is_empty():
		state.alone = true
		state.crown_time = float(state.p.crown_break)
		state.phase = "crown"
		for entry: Dictionary in pending.duplicate():
			if entry.state == state:
				counter._end_skill_pose(entry, true)
				pending.erase(entry)
		var boss := _actor(state)
		counter._pause(boss)
		counter._caption(boss,"王冠破碎 · 孤王",Color("ffac7c"),state.crown_time)
		counter.activate(boss,"白骨王权")
	if state.crown_time > 0.:
		state.crown_time -= delta
		if state.crown_time <= 0.:
			counter._resume(_actor(state))
			state.phase = "idle"
			state.timer = _cooldown(state,float(state.p.alone_interval))

func _spawn_buds(state: Dictionary) -> void:
	var boss := _actor(state)
	var origin := boss.get_battle_center()
	var points: Array[Vector2] = [origin+Vector2(-100,125),origin+Vector2(100,125)]
	var spawned := false
	for index in int(state.p.buds):
		var stats: UnitStats = counter.product_stats("sporeling",int(state.p.bud_health),0,"未成熟花苞")
		var bud: BattleUnit = counter.spawn_product(stats,points[index%points.size()],"bud",true,{},boss)
		if not bud: continue
		bud.unit_ai.enabled = false
		bud.effects.add_buff("bud_inert",{"enemy_channeling":1.},60.)
		state.products.append({"actor":weakref(bud),"kind":"bud","time":float(state.p.mature)})
		spawned = true
	if spawned:
		counter._react_skill_pose(boss, "荆棘花圃", Vector2.DOWN)

func _tick_buds(state: Dictionary, delta: float) -> void:
	for entry: Dictionary in state.products.duplicate():
		if entry.kind != "bud": continue
		var bud := _actor(entry)
		if not _live(bud): state.products.erase(entry); continue
		entry.time -= delta
		if entry.time > 0.: continue
		var boss := _actor(state)
		var source := boss.combat_source()
		source.damage_kind = "magic"
		source.counter_kind = "孢子盛放"
		_finish_warning(_bud_mark(bud, 1.0))
		source.enemy_boost_applied = true
		for target: BattleUnit in _players(): _damage(target,boss,float(state.p.spore_power),source)
		counter.activate(boss,"孢子盛放")
		bud.queue_free()
		state.products.erase(entry)
	if str(state.phase) == "products" and _products(state,"bud").is_empty():
		state.phase = "idle"
		state.timer = _cooldown(state)
		state.batch_started = true

func _tick_king(state: Dictionary, delta: float) -> void:
	var boss := _actor(state)
	state.retreat_timer = maxf(0.,float(state.retreat_timer)-delta)
	if state.wanted:
		state.wanted_time -= delta
		if state.wanted_time <= 0. or not _live(state.wanted.get_ref() as BattleUnit):
			state.wanted = null
			_retarget_scouts(state)
	if state.phase == "retreat":
		state.retreat_time -= delta
		if not _castable(boss):
			_end_king_retreat(state)
			return
		var distance: float = UnitNavigation.move_actor_towards_point(boss,state.retreat_point,UnitNavigation.get_move_speed(boss)*delta)
		if distance > 0. and boss.skin.current_action != &"attack": boss.skin.play_action(&"walk",state.retreat_point-boss.get_battle_center())
		if state.retreat_time <= 0. or boss.get_battle_center().distance_to(state.retreat_point) < 8.:
			_end_king_retreat(state)
		return
	if state.phase == "rest":
		state.retreat_rest -= delta
		if state.retreat_rest <= 0.: state.phase = "idle"; counter._resume(boss)
		return
	if state.phase != "idle" or state.retreat_timer > 0. or not _castable(boss): return
	var close: BattleUnit
	for target: BattleUnit in _players():
		if boss.get_battle_center().distance_to(target.get_battle_center()) <= boss.stats.get_body_radius()+target.stats.get_body_radius()+22.: close = target; break
	if not close: return
	var bounds: Rect2 = UnitNavigation.walkable_bounds
	var point := UnitNavigation.NO_POSITION
	var best := boss.get_battle_center().distance_squared_to(close.get_battle_center())
	for y in 3:
		for x in 7:
			var candidate := bounds.position + Vector2(64+x*64,64+y*40)
			if not UnitNavigation.can_occupy_position(boss,candidate): continue
			var distance := candidate.distance_squared_to(close.get_battle_center())
			if distance > best:
				var path := NavigationServer2D.map_get_path(UnitNavigation.navigation_map,boss.get_battle_center(),candidate,true)
				if path.size() >= 2: point = candidate; best = distance
	if point == UnitNavigation.NO_POSITION: return
	state.retreat_point = point
	state.retreats += 1
	state.retreat_timer = float(state.p.retreat_interval)
	state.retreat_time = KING_RETREAT_DURATION
	state.phase = "retreat"
	boss.effects.add_buff("goblin_retreat",{"control_immune":1.},4.1)
	boss.unit_ai.movement_overridden = true
	counter._resume(boss)
	counter.activate(boss,"胆小的大王")
	counter._caption(boss,"后撤射击 · 免控",Color("ffdd9f"),4.)

func _end_king_retreat(state: Dictionary) -> void:
	var boss := _actor(state)
	boss.effects.buffs.erase("goblin_retreat")
	boss.unit_ai.movement_overridden = false
	state.phase = "rest"
	state.retreat_rest = float(state.p.retreat_rest)
	counter._pause(boss)
	counter._caption(boss,"喘息",Color("dccbad"),state.retreat_rest)

func _retarget_scouts(state: Dictionary) -> void:
	for guard: BattleUnit in _guards(state):
		if guard.stats.get_unit_id() == "goblin_raider":
			guard.unit_ai.enabled = false
			guard.unit_ai.enabled = true

func healing_targets(caster: BattleUnit, original: Array) -> Array:
	if caster.stats.get_unit_id() != "goblin_herbalist": return original
	for state: Dictionary in states:
		if state.id == "goblin_king" and state.guards.any(func(ref: WeakRef): return ref.get_ref() == caster):
			var boss := _actor(state)
			return [boss] if _live(boss) else []
	return original

func healing_power(caster: BattleUnit, original: float) -> float:
	if caster.stats.get_unit_id() != "goblin_herbalist": return original
	for state: Dictionary in states:
		if state.id == "goblin_king" and state.guards.any(func(ref: WeakRef): return ref.get_ref() == caster): return float(state.p.heal)
	return original

func _free_players(state: Dictionary) -> Array[BattleUnit]:
	return _players().filter(func(actor: BattleUnit): return not state.burials.any(func(entry: Dictionary): return _actor(entry) == actor))

func _tick_coffins(state: Dictionary, delta: float) -> void:
	if not state.burials.is_empty() and _free_players(state).is_empty():
		for burial: Dictionary in state.burials.duplicate(): _release(state,burial)
	for burial: Dictionary in state.burials.duplicate():
		burial.time -= delta
		burial.tick -= delta
		var target := _actor(burial)
		var coffin := burial.coffin.get_ref() as BattleUnit
		if not _live(target) or not _live(coffin) or burial.time <= 0.:
			_release(state,burial)
			continue
		if burial.tick <= 0.:
			burial.tick += 1.
			var source := _actor(state).combat_source()
			source.damage_kind = "magic"
			source.counter_kind = "沙棺封葬"
			source.burial_damage = true
			target._on_hurt(target.stats.get_max_health()*float(state.p.coffin_tick),source)
	if state.phase == "coffins" and state.burials.is_empty(): state.phase = "idle"; state.timer = _cooldown(state)
	# Rebirth waits for the rescue phase to finish. It consumes each corpse's
	# one charge when announced, and an interrupted ritual does not immediately retry.
	if state.phase == "idle" and not state.rebirth_pending.is_empty() and not counter._busy(_actor(state)) and _castable(_actor(state)):
		var corpses: Array = state.rebirth_pending.duplicate(true)
		state.rebirth_pending.clear()
		_queue(state,"黄沙归葬",float(state.p.rebirth_warning),{"corpses":corpses},true)

func _release(state: Dictionary, burial: Dictionary) -> void:
	var target := _actor(burial)
	var coffin := burial.coffin.get_ref() as BattleUnit
	if _live(target):
		target.effects.debuffs.erase("sand_burial")
		counter._resume(target)
		state.recent_rescued.append(target.get_instance_id())
		counter._caption(target,"封葬解除",Color("9feaab"),1.)
	if is_instance_valid(coffin): coffin.queue_free()
	state.burials.erase(burial)
	_retarget_players()

func _retarget_players() -> void:
	for actor: BattleUnit in _players():
		if actor.effects.strongest("enemy_buried") > 0.: continue
		actor.unit_ai.enabled = false
		actor.unit_ai.enabled = true

func _tick_devourer(state: Dictionary, delta: float) -> void:
	if state.phase == "exposed":
		state.exposed_time -= delta
		if state.exposed_time <= 0.:
			state.phase = "idle"
			counter._resume(_actor(state))
			state.timer = _cooldown(state)
	elif state.phase == "charge":
		for entry: Dictionary in pending:
			if entry.state != state or entry.kind != "吞沙引潮": continue
			var boss := _actor(state)
			for target: BattleUnit in _players():
				if _in_cone(boss,target,entry.direction,float(state.p.radius),float(state.p.angle)):
					UnitNavigation.move_actor_towards_point(target,boss.get_battle_center(),float(state.p.pull_speed)*delta)

func _in_cone(boss: BattleUnit, target: BattleUnit, direction: Vector2, radius: float, angle: float) -> bool:
	var offset := target.get_battle_center()-boss.get_battle_center()
	return offset.length() <= radius+target.stats.get_body_radius() and absf(direction.angle_to(offset)) <= angle*.5

func _push(target: BattleUnit, origin: Vector2, amount: float) -> void:
	var destination := target.get_battle_center()+(target.get_battle_center()-origin).normalized()*amount
	UnitNavigation.move_actor_towards_point(target,destination,amount)

func _expose(state: Dictionary, interrupted: bool) -> void:
	state.phase = "exposed"
	state.exposed_time = float(state.p.interrupted_exposed if interrupted else state.p.exposed)
	state.exposed_duration = state.exposed_time
	counter._pause(_actor(state))
	counter._caption(_actor(state),"呛沙 · 腹部暴露" if interrupted else "喘息 · 腹部暴露",Color("ffac7c"),float(state.exposed_time))
	if not interrupted: counter.activate(_actor(state),"喷沙怒潮")

func _apply_royalty(state: Dictionary) -> void:
	var boss := _actor(state)
	for actor: BattleUnit in [boss]+_guards(state):
		actor.set_meta("pharaoh_protection",{"kind":"physical" if state.sun else "magic","ratio":float(state.p.protection),"owner":weakref(boss)})
	counter._caption(boss,"日之王权" if state.sun else "月之王权",Color("ffd477") if state.sun else Color("a9dcff"),2.)
	counter.activate(boss,"日月圣甲")

func _infect(state: Dictionary, target: BattleUnit, initial: bool) -> void:
	if not _live(target) or state.infected.has(target.get_instance_id()): return
	state.infected[target.get_instance_id()] = true
	state.infections.append({"actor":weakref(target),"time":float(state.p.infection_duration),"spread":float(state.p.spread_delay),"spread_done":false,"tick":1.,"initial":initial})
	target.set_meta("enemy_plague",true)
	BATTLE_FX.play(target, "toxin", BATTLE_FX.at_feet(target), 32.0)
	target.health_bar.boss_mark = &"seed" if initial else &"plague"
	if initial:
		counter._caption(_actor(state), "疫种播撒", Color("baea8b"), 1.6)

func _tick_plague(state: Dictionary, delta: float) -> void:
	if state.phase not in ["infection","recover"]: return
	state.infection_age += delta
	for infection: Dictionary in state.infections.duplicate():
		var target := _actor(infection)
		infection.time -= delta
		if not _live(target) or infection.time <= 0.:
			if is_instance_valid(target):
				target.set_meta("enemy_plague",false)
				target.health_bar.boss_mark = &""
			state.infections.erase(infection)
			continue
		infection.tick -= delta
		if infection.tick <= 0.:
			infection.tick += 1.
			var source := _actor(state).combat_source()
			source.damage_kind = "magic"
			source.counter_kind = "疫种播撒"
			source.dot = true
			source.enemy_boost_applied = true
			_damage(target,_actor(state),float(state.p.tick_power),source)
		if not _live(target): continue
		infection.spread -= delta
		if infection.spread <= 0. and not infection.spread_done:
			infection.spread_done = true
			_finish_warning(_infection_mark(state, infection, target))
			for nearby: BattleUnit in _players():
				if target.get_battle_center().distance_to(nearby.get_battle_center()) <= float(state.p.spread_radius): _infect(state,nearby,false)
	if not state.recover_started and state.infection_age >= float(state.p.recover_at) and not state.infections.is_empty() and _castable(_actor(state)):
		state.recover_started = true
		_queue(state,"疫冕汲取",float(state.p.recover_warning),{},true)
		state.phase = "recover"
	if state.infections.is_empty() and state.phase == "infection":
		state.phase = "idle"
		state.timer = _cooldown(state)

func _clear_infections(state: Dictionary) -> void:
	for infection: Dictionary in state.infections:
		var target := _actor(infection)
		if is_instance_valid(target):
			target.set_meta("enemy_plague",false)
			target.health_bar.boss_mark = &""
	state.infections.clear()

func _tick_echoes(state: Dictionary, delta: float) -> void:
	if state.phase == "rest":
		state.rest_time -= delta
		if state.rest_time <= 0.: state.phase = "idle"; state.timer = _cooldown(state)
		return
	if state.phase != "echoes": return
	state.echo_timer -= delta
	if state.echo_timer > 0.: return
	var boss := _actor(state)
	var source := boss.combat_source()
	source.damage_kind = "magic"
	source.counter_kind = "余音回荡"
	source.enemy_boost_applied = true
	var center := boss.get_battle_center()
	_finish_warning(_mark("余音回荡", "target", center, center, boss.stats.get_shield_radius(), 1.0))
	counter._react_skill_pose(boss, "余音回荡")
	var targets := _players()
	for target: BattleUnit in targets: _damage(target,boss,float(state.p.echo_power),source)
	state.echoes -= 1
	counter.activate(boss,"余音回荡")
	counter._caption(boss,"余音 · 剩余%d"%state.echoes,Color("c2bcf0"),1.)
	if state.echoes > 0: state.echo_timer = float(state.p.echo_interval)
	else: state.phase = "rest"; state.rest_time = float(state.p.rest)

func _spawn_shadow(state: Dictionary, original: BattleUnit) -> void:
	var source_path := "res://data/units/%s.tres"%original.stats.get_unit_id()
	# Formal animal copies use their canonical template; in-memory actors such as
	# the reference simulator's neutral target have no on-disk animal resource.
	var base := load(source_path) as UnitStats if ResourceLoader.exists(source_path) else original.stats
	if not base: return
	var stats := base.duplicate(true) as UnitStats
	stats.unit_id = original.stats.get_unit_id()
	stats.team = UnitStats.Team.ENEMY
	stats.name = "囚影·"+base.name
	stats.tier = 1
	stats.max_health = [int(state.p.shadow_health),int(state.p.shadow_health),int(state.p.shadow_health)]
	stats.attack_damage = [int(state.p.shadow_attack),int(state.p.shadow_attack),int(state.p.shadow_attack)]
	# Enemy copies attack independently even when the original animal cannot.
	if stats.attack_speed <= 0.0: stats.attack_speed = 0.7 if stats.get_unit_id() == "pig" else 1.0
	stats.permanent_health = 0
	stats.permanent_attack = 0
	stats.permanent_healing = 0
	stats.personal_training = {}
	stats.ability = null
	stats.max_mana = 0
	stats.starting_mana = 0
	stats.counter_skills_enabled = false
	stats.drop_items = []
	var shadow: BattleUnit = counter.spawn_product(stats,_actor(state).get_battle_center()+Vector2(-70 if _products(state,"prison_shadow").is_empty() else 70,150),"prison_shadow",false,{},_actor(state))
	if not shadow: return
	var skill := _copyable_skill(stats.unit_id)
	shadow.set_meta("enemy_shadow_skill",skill)
	state.products.append({"actor":weakref(shadow),"kind":"prison_shadow","skill":skill,"skill_time":0.0,"skill_casts":0,"backlash":false})
	shadow.health_bar.boss_mark = &"shadow"

func _copyable_skill(id: String) -> Dictionary:
	var passives: Node = counter.handler.animal_passives
	if passives and passives.has_method("get_copyable_skill"): return passives.get_copyable_skill(id)
	return {}

func _tick_shadows(state: Dictionary, delta: float) -> void:
	for product: Dictionary in state.products:
		if product.kind != "prison_shadow" or product.skill.is_empty(): continue
		var shadow := _actor(product)
		if not _live(shadow): continue
		product.skill_time -= delta
		if product.skill_time > 0. or not _castable(shadow): continue
		var passives: Node = counter.handler.animal_passives
		if passives and passives.has_method("cast_shadow_skill"):
			if passives.cast_shadow_skill(shadow,product.skill,float(state.p.shadow_skill_power)):
				product.skill_casts += 1
				product.skill_time = float(state.p.shadow_skill_cooldown)
	if state.phase == "shadows" and _products(state,"prison_shadow").is_empty(): state.phase = "idle"; state.timer = _cooldown(state)

func on_unit_died(dead: BattleUnit) -> void:
	if not active: return
	for state: Dictionary in states:
		var boss := _actor(state)
		if dead == boss: _clear_owned(state); continue
		if state.id == "sand_priest" and _live(boss) and not dead.get_meta("enemy_counter_spirit",false) and state.guards.any(func(ref: WeakRef): return ref.get_ref() == dead) and not state.reborn.has(dead.get_instance_id()):
			state.reborn[dead.get_instance_id()] = true
			var stats: UnitStats = counter.product_stats(dead.stats.get_unit_id(),maxi(1,roundi(dead.stats.get_max_health()*float(state.p.sand_health))),maxi(1,roundi(dead.stats.get_attack_damage()*float(state.p.sand_attack))),dead.stats.name+"（沙躯）")
			state.rebirth_pending.append({"stats":stats,"position":dead.get_battle_center()})
			counter._caption(dead,"符文沙堆 · 待归葬",Color("e8c995"),3.)
		for product: Dictionary in state.products:
			if product.kind != "prison_shadow" or _actor(product) != dead or product.backlash or not _live(boss): continue
			product.backlash = true
			var source := dead.combat_source()
			source.damage_kind = "true"
			source.counter_kind = "破卷反噬"
			source.transfer = true
			boss._on_hurt(boss.stats.get_max_health()*float(state.p.backlash),source)
			counter.activate(boss,"破卷反噬")
			counter._caption(boss,"破卷反噬",Color("d0c7ff"),1.)

func on_damage_taken(target: BattleUnit, _source: Dictionary, effective: int) -> void:
	for state: Dictionary in states:
		if state.id != "dune_devourer" or _actor(state) != target or state.phase != "charge": continue
		state.imbalance += effective
		if state.imbalance < target.stats.get_max_health()*float(state.p.imbalance_ratio): return
		for entry: Dictionary in pending.duplicate():
			if entry.state == state and entry.kind == "吞沙引潮":
				counter._end_skill_pose(entry, true)
				pending.erase(entry)
		_expose(state,true)

func before_damage(target: BattleUnit, source: Dictionary, amount: float) -> float:
	if not active: return amount
	if target.effects and target.effects.strongest("enemy_buried") > 0. and not source.get("burial_damage",false): return 0.
	if source.get("damage_kind","physical") == "true" or source.get("transfer",false): return amount
	if target.has_meta("pharaoh_protection"):
		var protection: Dictionary = target.get_meta("pharaoh_protection")
		if _live(protection.owner.get_ref() as BattleUnit) and str(protection.kind) == str(source.get("damage_kind","physical")): amount *= 1.-float(protection.ratio)
	for state: Dictionary in states:
		if _actor(state) != target: continue
		if state.id == "skull_boss": amount *= 1.-float(state.p.guard_reduction)*_guards(state).size()
		elif state.id == "dune_devourer" and state.phase == "exposed": amount *= 1.+float(state.p.vulnerability)
	return amount

func forced_target(actor: BattleUnit) -> BattleUnit:
	if not active: return null
	for state: Dictionary in states:
		if state.id == "goblin_king" and _live(_actor(state)) and state.wanted:
			if actor.stats.get_unit_id() == "goblin_raider" and state.guards.any(func(ref: WeakRef): return ref.get_ref() == actor):
				var target := state.wanted.get_ref() as BattleUnit
				if _live(target): return target
		if state.id == "sand_priest" and actor.stats.team == UnitStats.Team.PLAYER and actor.effects.strongest("enemy_buried") <= 0.:
			var coffins := _products(state,"coffin")
			coffins.sort_custom(func(a: BattleUnit,b: BattleUnit): return actor.get_battle_center().distance_squared_to(a.get_battle_center()) < actor.get_battle_center().distance_squared_to(b.get_battle_center()))
			if not coffins.is_empty(): return coffins[0]
	return null

func try_interrupt(actor: BattleUnit) -> bool:
	# Dedicated disruption cannot bypass damage-driven imbalance or interrupt
	# ordinary boss warnings. Protection belongs to the whole opposing team.
	if counter.elapsed < interrupt_protected_until: return false
	for entry: Dictionary in pending.duplicate():
		if _actor(entry) != actor or entry.kind not in ["黄沙归葬","疫冕汲取"]: continue
		_cancel(entry)
		interrupt_protected_until = counter.elapsed+2.5
		counter._caption(actor,"施法打断",Color("a9dcff"),1.)
		return true
	return false

func _cancel(entry: Dictionary) -> void:
	counter._end_skill_pose(entry, true)
	pending.erase(entry)
	var state: Dictionary = entry.state
	var boss := _actor(state)
	if entry.kind == "吞沙引潮": _expose(state,true)
	elif entry.kind == "疫冕汲取":
		state.phase = "infection"
		state.recover_done = true
		counter._resume(boss)
	else:
		state.phase = "idle"
		state.timer = _cooldown(state)
		counter._resume(boss)

func _clear_owned(state: Dictionary) -> void:
	var boss := _actor(state)
	counter._end_actor_skill_pose(boss, true)
	if state.id == "goblin_king" and is_instance_valid(boss):
		boss.effects.buffs.erase("goblin_retreat")
		boss.unit_ai.movement_overridden = false
	for entry: Dictionary in pending.duplicate():
		if entry.state == state:
			counter._end_skill_pose(entry, true)
			pending.erase(entry)
	for burial: Dictionary in state.burials.duplicate(): _release(state,burial)
	_clear_infections(state)
	for product: Dictionary in state.products:
		var actor := _actor(product)
		if is_instance_valid(actor): actor.queue_free()
	state.products.clear()
	state.echoes = 0
	state.wanted = null
	for guard: BattleUnit in _guards(state):
		guard.remove_meta("pharaoh_protection")
	_retarget_scouts(state)

func stop() -> void:
	active = false
	for state: Dictionary in states: _clear_owned(state)
	states.clear()
	pending.clear()

func danger_zones() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in pending:
		var boss := _actor(entry)
		if not _live(boss): continue
		if entry.kind == "王杖重击": result.append({"center":entry.position,"radius":float(entry.state.p.radius),"time":entry.time})
		elif entry.kind in ["吞沙引潮","王陵裁决"]: result.append({"center":boss.get_battle_center()+entry.direction*100.,"radius":120.,"time":entry.time,"direction":entry.direction,"shape":"cone" if entry.kind == "吞沙引潮" else "line"})
	return result

func skill_fx_marks() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if not active or not is_instance_valid(counter):
		return marks
	for entry: Dictionary in pending:
		var boss := _actor(entry)
		if _live(boss):
			_append_warning_marks(marks, entry, boss)
	for state: Dictionary in states:
		var boss := _actor(state)
		if _live(boss):
			_append_scheduled_marks(marks, state, boss)
	return marks

func _append_warning_marks(marks: Array[Dictionary], entry: Dictionary, boss: BattleUnit) -> void:
	var kind := str(entry.kind)
	var origin := boss.get_battle_center()
	var p: Dictionary = entry.state.p
	var progress := _mark_progress(float(entry.time), float(entry.warning_duration))
	match kind:
		"王杖重击":
			marks.append(_mark(kind, "zone", origin, entry.position, float(p.radius), progress, 0.0, float(p.inner_radius)))
		"王陵裁决":
			marks.append(_mark(kind, "lane", origin, origin + entry.direction * JUDGMENT_DISTANCE, float(p.width) * 0.5, progress, 0.0 if entry.sun else 1.0))
		"吞沙引潮":
			var radius := float(p.radius)
			marks.append(_mark(kind, "cone", origin, origin + entry.direction * radius, radius, progress, float(p.angle)))
			var fraction := clampf(float(entry.state.imbalance) / maxf(1.0, boss.stats.get_max_health() * float(p.imbalance_ratio)), 0.0, 1.0)
			# The interrupt meter measures damage, independently of cast progress.
			var bar := boss.health_bar
			var meter := bar.global_position + Vector2(bar.size.x * .5, -12.0)
			if boss.position.y + bar.position.y < 18:
				# Leave the upper rim clear. Offset by half the meter plus a small gap.
				var board := preload("res://scenes/arena/battlefield_layout.gd")
				var room := board.COLUMNS * board.CELL_SIZE.x - boss.position.x - bar.position.x - bar.size.x
				meter = bar.global_position + Vector2(bar.size.x + 31 if room >= 60 else -31, bar.size.y * .5)
			marks.append(_mark(kind, "meter", meter, meter, 35.0, fraction))
		"黄沙归葬":
			for corpse: Dictionary in entry.corpses:
				marks.append(_mark(kind, "target", origin, corpse.position, corpse.stats.get_shield_radius(), progress))
		"镇魂钟鸣", "疫冕汲取":
			marks.append(_mark(kind, "target", origin, origin, boss.stats.get_shield_radius(), progress))
		_:
			for reference: WeakRef in entry.get("targets", [entry.get("target")]):
				var target := reference.get_ref() as BattleUnit if reference else null
				if _live(target):
					marks.append(_mark(kind, "target", origin, target.get_battle_center(), target.stats.get_shield_radius() + 5.0, progress))

func _append_scheduled_marks(marks: Array[Dictionary], state: Dictionary, boss: BattleUnit) -> void:
	var p: Dictionary = state.p
	if state.id == "briar_matriarch":
		for product: Dictionary in state.products:
			if product.kind != "bud": continue
			var bud := _actor(product)
			if _live(bud):
				marks.append(_bud_mark(bud, _mark_progress(float(product.time), float(p.mature))))
	for infection: Dictionary in state.infections:
		var target := _actor(infection)
		if not _live(target) or infection.spread_done: continue
		marks.append(_infection_mark(state, infection, target))
	if state.id == "bell_abomination" and state.phase == "echoes":
		var interval := float(p.echo_interval)
		if int(state.echoes) == 2: interval += float(p.silence)
		var origin := boss.get_battle_center()
		marks.append(_mark("余音回荡", "target", origin, origin, boss.stats.get_shield_radius(), _mark_progress(float(state.echo_timer), interval)))

func _finish_warning(mark: Dictionary) -> void:
	# The counter is a Node, so a dynamic call cannot infer the typed array.
	var released: Array[Dictionary] = [mark]
	counter.finish_warnings(released)

func _bud_mark(bud: BattleUnit, progress: float) -> Dictionary:
	var point := bud.get_battle_center()
	return _mark("孢子盛放", "target", point, point, bud.stats.get_shield_radius(), progress)

func _infection_mark(state: Dictionary, infection: Dictionary, target: BattleUnit) -> Dictionary:
	var point := target.get_battle_center()
	var progress := _mark_progress(float(infection.spread), float(state.p.spread_delay))
	return _mark("疫种播撒" if infection.initial else "疫种蔓延", "zone", point, point, float(state.p.spread_radius), progress)

func _mark_progress(remaining: float, duration: float) -> float:
	return clampf(1.0 - remaining / maxf(0.001, duration), 0.0, 1.0)

func _mark(kind: String, shape: String, start: Vector2, end: Vector2, radius: float, progress := 0.0, angle := 0.0, inner := 0.0) -> Dictionary:
	return {"kind": kind, "shape": shape, "a": start, "b": end, "radius": radius, "angle": angle, "progress": progress, "inner": inner}
