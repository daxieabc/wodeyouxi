extends Node
## All 65 rules share formal battle actors and simulation time. Secondary packets
## never advance original attack counts, mana, growth or companion events.
signal progression_changed
signal visual_event_emitted(actor: Node, event: String, context: Dictionary)
const RULES := preload("res://data/roster/animal_passive_rules.gd")
const PIXEL_FX := preload("res://components/pixel_combat_fx.gd")
const BATTLE_PIXELS := preload("res://components/pixelfx_battle.gd")
const WATER_IMPACTS := ["duck", "frog", "seal", "orca"]
var active := false
var elapsed := 0.0
var allies: Array = []
var enemies: Array = []
var states: Dictionary = {}
var room_key := ""
var defer_settlement_income := false
var settlement_income := 0
var allow_progression := true
var _settled := false
var _settlement_changed := false
var _jobs: Array[Dictionary] = []
var _seen_deaths: Dictionary = {}
var _seen_hits: Dictionary = {}
var _cast_sequence := 0
var _rng := RandomNumberGenerator.new()
var _utilities := preload("res://custom_nodes/animal_utility_runtime.gd").new()
## Presentation receipts never participate in target selection or combat math.
var _visual_effects: Dictionary = {}
var _visual_casts: Dictionary = {}
var _visual_sequence := 0

func prepare_team(new_allies: Array, new_enemies: Array, settlement_id: String) -> void:
	stop()
	allies = new_allies.duplicate()
	enemies = new_enemies.duplicate()
	allies.sort_custom(_stable_less)
	enemies.sort_custom(_stable_less)
	elapsed = 0.0
	_settled = false
	_settlement_changed = false
	settlement_income = 0
	var parts := settlement_id.split(":")
	room_key = ":".join(parts.slice(0,3)) if parts.size()>=3 else settlement_id
	active = true
	_rng.seed = settlement_id.hash()
	for actor in allies+enemies:
		if _live(actor): actor.set_meta("animal_passive_combat",weakref(self))
	for actor in allies:
		if not _live(actor): continue
		states[actor.get_instance_id()] = {"actor":weakref(actor),"species":actor.stats.get_unit_id(),"tier":actor.stats.tier,"source_unit":actor.get_meta("source_unit") if actor.has_meta("source_unit") else null,"party_id":str(actor.get_meta("party_id","")),"ledger":weakref(actor.combat_statistics) if is_instance_valid(actor.combat_statistics) else null,"combat_id":actor.combat_id,"hits":0,"same_hits":0,"last_target":0,"last_hit":-99.0,"next_cast":0.0,"ready":{},"used":{},"near":{},"position":actor.get_battle_center(),"start_position":actor.get_battle_center(),"distance":0.0,"effective_healing":0,"casts":0}
		_bind(actor)
	_utilities.prepare(self, states, room_key)
	for enemy in enemies: _observe_enemy(enemy)
	for actor in allies:
		if not _act(actor): continue
		match _id(actor):
			"shiba": _speed(actor,.18+.04*(actor.stats.tier-1),5.0,"shiba")
			"panda": _shield(actor,actor,.20+.04*(actor.stats.tier-1),6.0,"panda_open")
			"otter":
				var partner = _partner(_state(actor))
				if _live(partner):
					_shield(actor,partner,.12+.04*(actor.stats.tier-1),8.0,"otter_open")
					if partner.effects.shields.has("animal_otter_open"):
						actor.skin.play_support_visual()
						var aim := Vector2.from_angle(actor.skin.DIRECTIONS.find(actor.skin.facing)*PI/4.0)
						_visual(actor,"guard",{"target":actor,"key":"skill_release","aim":aim})
			"sheep":
				for partner in [actor,_nearest_ally(actor,false)]:
					if _live(partner):
						partner.effects.add_buff("animal_wool",{"magic_reduction":.22+.04*(actor.stats.tier-1)},7.0)
						partner.set_meta("animal_wool_charges",2)
						_effect_visual(actor,partner,"buffs","animal_wool","guard",2)

func _observe_enemy(enemy) -> void:
	if not _live(enemy): return
	enemy.set_meta("animal_passive_combat",weakref(self))
	if not enemy.has_meta("enemy_spawn_slot"): enemy.set_meta("enemy_spawn_slot","%d:%d:%s" % [roundi(enemy.global_position.x),roundi(enemy.global_position.y),enemy.stats.get_unit_id()])
	if not enemy.died.is_connected(_on_enemy_died): enemy.died.connect(_on_enemy_died)

func observe_enemy(enemy: Node) -> void:
	if not active or not _live(enemy) or enemy.stats.team!=UnitStats.Team.ENEMY: return
	if not enemies.has(enemy): enemies.append(enemy)
	_observe_enemy(enemy)

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not active: return
	elapsed += maxf(delta,0.0)
	for enemy in get_tree().get_nodes_in_group("enemy_units"):
		if _live(enemy) and not enemies.has(enemy): enemies.append(enemy); _observe_enemy(enemy)
	_tick_jobs()
	for s: Dictionary in states.values():
		var actor = _ref(s.actor)
		if not _live(actor): continue
		var id := _id(actor)
		var position: Vector2 = actor.get_battle_center()
		var traveled: float = position.distance_to(s.position)
		s.position = position
		_tick_movement(actor,s,delta)
		if traveled>0.01 and _act(actor) and (id=="zebra" and actor.unit_ai.fsm.state is ChaseState or id=="husky" and _live(_ref(s.get("tracked",null))) and elapsed<float(s.get("track_until",0.0)) or id=="black_cat" and actor.effects.buffs.has("animal_black_cat")):
			_movement_visual(actor,s,position,traveled)
		if id=="turtle" and float(s.get("shell_end",0.0))>0.0:
			if elapsed>=float(s.shell_end):
				s.shell_end = 0.0
				if s.get("shell_body",false): actor.skin.release_cast_pose()
				s.shell_body = false
				_notify(actor,"on_skill_complete",{"mode":"turtle","cast_id":0})
			elif s.get("shell_body",false) and float(s.get("shell_pose_at",0.0))>0.0 and elapsed>=float(s.shell_pose_at):
				actor.skin.hold_cast_pose()
				s.shell_pose_at = 0.0
		if _act(actor):
			if id in ["beaver"] and not actor.effects.cast_locked:
				var partner = _partner(s)
				var reach: float = RULES.get_entry(id).get("active_skill",{}).get("range",128.0)
				if _live(partner) and _distance(actor,partner)>reach: UnitNavigation.move_actor_towards_point(actor,partner.get_battle_center(),delta*64.0)
			if id=="zebra" and actor.unit_ai.fsm.state is ChaseState and traveled<20.0:
				s.distance = minf(96.0,float(s.distance)+traveled)
				if float(s.distance)>=80.0: s.used["run_ready"] = true
			if id in ["corgi"]: _watch_intruders(actor,s)
			if id=="sloth" and elapsed>=6.0 and _cooldown(s,"rest",6.0):
				_heal(actor,actor,actor.stats.get_max_health()*(.06+.02*(actor.stats.tier-1)),{},false,true,100.0)
			if id=="lop_rabbit" and s.used.get("nursing",false) and _cooldown(s,"nurse",4.0,false):
				var patients := _friends(actor,91.0,true).filter(func(x):return x!=actor and x.stats.is_melee() and _within_eight(actor,x))
				if not patients.is_empty():
					s.used.nursing = false
					_cooldown(s,"nurse",4.0)
					_heal(actor,patients[0],_flat(actor,7.0))
					_hot(actor,patients[0],_flat(actor,3.0),3,91.0,"nurse")
		if id in ["macaque","calico_cat"] and elapsed-float(s.last_hit)>4.0: s.same_hits = 0
		if id=="tiger" and elapsed>float(s.get("fang_until",0.0)): s.fangs = 0
		if id=="koala" and _live(_ref(s.get("held",null))) and _distance(actor,_ref(s.held))>100.0: _ref(s.held).effects.debuffs.erase("animal_koala")
		_check_health(actor,s)
		_sync_passive_visuals(actor,s)
	_tick_visuals()

func can_gain_mana(actor: Node) -> bool:
	if not _act(actor) or actor.effects.cast_locked: return false
	var skill: Dictionary = RULES.get_entry(_id(actor)).get("active_skill",{})
	return not skill.is_empty() and not (skill.get("reserve",false) and actor.stats.mana>=actor.stats.max_mana)

func can_start_skill(actor: Node) -> bool:
	if not _act(actor) or actor.effects.cast_locked or actor.effects.strongest("silenced")>0.0 or _state(actor).has("move_job"): return false
	var skill: Dictionary = RULES.get_entry(_id(actor)).get("active_skill",{})
	return not skill.is_empty() and states.has(actor.get_instance_id()) and elapsed>=float(_state(actor).next_cast) and not _select_skill(actor,skill).is_empty()

func start_skill(actor: Node) -> Dictionary:
	if not _live(actor) or not states.has(actor.get_instance_id()): return {}
	var skill: Dictionary = RULES.get_entry(_id(actor)).get("active_skill",{})
	var context := _select_skill(actor,skill)
	if context.is_empty(): return {}
	_cast_sequence += 1
	context.merge({"mode":_id(actor),"cast_id":_cast_sequence,"cast_time":float(skill.get("cast_time",.28)),"tier":actor.stats.tier,"started":elapsed,"origin":actor.get_battle_center(),"damage":_ad(actor),"power":_power(actor)},true)
	var s := _state(actor)
	s.casts += 1
	s.next_cast = elapsed+float(skill.get("min_interval",5.0))
	if _id(actor) in ["raccoon","ostrich"]: s.erase("reserve_target")
	if _id(actor)=="tiger": context["fangs"] = mini(3,int(s.get("fangs",0))) if int(s.last_target)==_ref(context.target).get_instance_id() else 0; s.fangs = 0
	context["support_bonus"] = actor.effects.strongest("animal_skill_boost")
	_notify(actor,"on_skill_start",context)
	_sync_passive_visuals(actor,s)
	return context

func resolve_skill(actor: Node, context: Dictionary) -> bool:
	if not _act(actor) or context.is_empty():
		cancel_skill_visual(actor,context)
		return false
	var id := str(context.mode)
	var s := _state(actor)
	var target = _ref(context.get("target",null))
	if not _live(target):
		cancel_skill_visual(actor,context)
		return false
	_visual_casts.erase(_cast_token(actor,context))
	if id!="owl": _release_visual(actor,target,context)
	CombatSounds.animal_skill(actor, int(context.get("cast_id", 0)))
	var tier: int = actor.stats.tier
	var ratio: float = 1.8+.3*(tier-1)
	var support := _flat(actor,9.0)
	var targets: Array = []
	match id:
		"crocodile":
			_damage(actor,target,_ad(actor)*ratio,"physical",context)
			_slow(target,.20,0.0,2.0,"crocodile",actor)
		"rabbit":
			if _live(target): _hot(actor,target,_flat(actor,3.0),4,0.0,"rabbit",.65)
		"duck":
			if _live(target):
				var previous_point: Vector2 = actor.get_battle_center()
				for victim in [target]+_around(target.get_battle_center(),100.0,enemies,1,target):
					var hit_point: Vector2 = victim.get_battle_center()
					if _damage(actor,victim,_ad(actor)*ratio,"magic",context,false,{},false,{"from":previous_point})>0: previous_point = hit_point
		"frog":
			if _live(target): _damage(actor,target,_ad(actor)*1.2,"magic",context); _slow(target,.22+.04*(tier-1),0.0,3.0,"frog",actor)
		"penguin":
			if _live(target):
				_damage(actor,target,_ad(actor)*ratio,"magic",context)
				_slow(target,0.0,.25,3.0,"penguin",actor)
				if context.get("ice_bounce",false):
					for victim in _around(target.get_battle_center(),96.0,enemies,1,target): _damage(actor,victim,_ad(actor)*.75,"magic",context,true,{},false,{"from":target.get_battle_center()})
		"deer":
			if _live(target): _zone(actor,target.get_battle_center(),96.0,support*.45,4,"heal",2)
		"gorilla":
			if _live(target):
				for victim in _cone(actor,target,112.0,3):
					_damage(actor,victim,_ad(actor)*1.5,"physical",context)
					if _temporary(victim): _disarm(victim,1.2,"gorilla",actor)
		"fennec":
			if _live(target): _damage(actor,target,_ad(actor)*ratio*(2.0 if _spirit_or_shadow(target) else 1.0),"magic",context)
		"crab":
			if _live(target): _damage(actor,target,_ad(actor)*ratio,"physical",context); _disarm(target,1.4+.2*(tier-1),"crab",actor)
		"rooster":
			if _live(target):
				targets = _around(target.get_battle_center(),112.0,_opponents(actor,256.0),999)
				for victim in targets.slice(0,3): _damage(actor,victim,_ad(actor)*1.35*(1.3 if _temporary(victim) else 1.0),"physical",context)
		"arctic_fox":
			if _live(target): _zone(actor,target.get_battle_center(),100.0,_ad(actor)*.5,4,"frost",3)
		"raccoon":
			if _live(target): _damage(actor,target,_ad(actor),"physical",context); _one_weak(target,.28,actor)
		"capybara":
			for victim in _friends(actor,144.0,true).slice(0,3): _hot(actor,victim,support*.45,4,144.0,"capybara")
		"owl":
			var weakened: bool = s.get("owl_disturbed",false)
			s.owl_disturbed = false
			if not _live(target) or _distance(actor,target)>256.0: target = _current(actor,256.0); weakened = true
			if _live(target):
				_release_visual(actor,target,context,.55 if weakened else 1.0)
				_damage(actor,target,_ad(actor)*ratio*(1.1 if weakened else 2.0),"magic",context)
		"parrot":
			if _live(target):
				for victim in [target]+_around(target.get_battle_center(),96.0,enemies,1,target):
					if _disable_cast(actor,victim,1.5+.5*(tier-1),false):
						_skill_link(actor,victim,actor.get_battle_center(),victim.get_battle_center(),context)
		"seal":
			if _live(target):
				targets = _line(actor,target,256.0,3)
				var origin: Vector2 = actor.get_battle_center()
				var direction: Vector2 = (target.get_battle_center()-origin).normalized()
				var furthest := -1.0
				var last_recipient: Node = null
				for index in targets.size():
					var hit_point: Vector2 = targets[index].get_battle_center()
					if _damage(actor,targets[index],_ad(actor)*ratio*(pow(.8,index) if id=="seal" else 1.0),"magic" if id=="seal" else "physical",context,false,{},false,{"suppress_link":true})>0:
						var projected := maxf(0.0,(hit_point-origin).dot(direction))
						if projected>furthest:
							furthest = projected
							last_recipient = targets[index]
				if furthest>=0.0:
					# _line admits bodies beside its axis. The narrow wave stays
					# straight; each recipient still owns its separate impact.
					var end: Vector2 = origin+direction*furthest
					_skill_link(actor,last_recipient,origin,end,context,[origin,end])
		"dolphin":
			if _live(target):
				var available := _friends(actor,256.0,false)
				var previous_point: Vector2 = actor.get_battle_center()
				for bounce in 3:
					if not _live(target): break
					var hit_point: Vector2 = target.get_battle_center()
					var cleansed := _cleanse(target,true,false,actor)
					var healed := _heal(actor,target,support*pow(.75,bounce),context)
					if cleansed or healed>0:
						_skill_link(actor,target,previous_point,hit_point,context)
						previous_point = hit_point
					available.erase(target)
					var near := _around(target.get_battle_center(),128.0,available,1)
					target = near[0] if not near.is_empty() else null
		"ragdoll":
			if _live(target): _heal(actor,target,support+actor.stats.permanent_healing,context,true)
		"meerkat":
			if _live(target): _damage(actor,target,_ad(actor)*ratio,"magic",context)
		"ostrich":
			if _live(target): _damage(actor,target,target.stats.get_max_health()*(.10+.05*(tier-1)),"physical",context)
		"beaver":
			if _live(target): _shield(actor,target,.25+.04*(tier-1),5.0,"dam"); target.set_meta("animal_dam",{"actor":weakref(actor),"used":false})
		"lion":
			if _live(target):
				s.command_target = weakref(target); s.used["lion_break"] = false
				for friend in _friends(actor,144.0,false).filter(func(x):return x!=actor and x.stats.is_melee()).slice(0,2):
					if extra_attack(friend,target,"lion"): _visual(actor,"status",{"target":friend,"key":"buff","duration":.32})
		"brown_bear":
			for friend in _self_and_friends(actor,128.0,2): _shield(actor,friend,.23+.04*(tier-1),4.5,"brown_bear")
		"rhino":
			if _live(target):
				_begin_approach(actor,target,140.0,context,"rhino",true)
				return true
		"koala":
			if _live(target):
				_interrupt(actor,target); _disarm(target,2.0,"koala",actor)
				if not target.stats.is_boss: target.effects.add_debuff("animal_koala",{"disarmed":1.0,"move_slow":.5},2.0)
				_effect_visual(actor,target,"debuffs","animal_koala","slow" if target.stats.is_boss else "disarm")
				s.held = weakref(target); s.used["koala_guard"] = false
		"hippo":
			for victim in _opponents(actor,112.0).slice(0,3): _damage(actor,victim,_ad(actor)*1.55,"physical",context); _slow(victim,.25,0.0,3.0,"hippo",actor)
		"golden_monkey":
			for friend in _friends(actor,224.0,false).filter(func(x):return x!=actor and not x.stats.is_melee()).slice(0,2):
				friend.set_meta("animal_cofire",{"actor":weakref(actor),"amount":_ad(actor)*1.3,"until":elapsed+5.0})
				_metadata_visual(actor,friend,"animal_cofire","buff",5.0)
		"kangaroo":
			if _live(target):
				_begin_approach(actor,target,128.0,context,"kangaroo")
				return true
		"snow_leopard":
			if _live(target):
				_begin_approach(actor,target,160.0,context,"snow_leopard")
				return true
		"manatee":
			for friend in _friends(actor,144.0,true).slice(0,2):
				var extra := 1.35 if friend.effects.strongest("animal_tide_mark")>0.0 else 1.0
				friend.effects.buffs.erase("animal_tide_mark"); _heal(actor,friend,support*extra,context)
		"cow":
			for friend in _self_and_friends(actor,144.0,2,true,true):
				var extra := 1.35 if friend==actor and s.used.get("milk",false) else 1.0
				_hot(actor,friend,support*.50*extra,4,144.0,"cow",1.0,context)
				if friend==actor: s.used.milk = false
		"tiger", "giraffe":
			if _live(target):
				for index in 3: _jobs.append({"kind":"strike","actor":weakref(actor),"target":weakref(target),"at":elapsed+index*.30,"amount":_ad(actor)*(1.0+.15*(tier-1))*(1.0+float(context.get("fangs",0))*.12 if index==2 else 1.0),"context":context,"last":index==2,"range":96.0 if id=="tiger" else 352.0+float(context.get("extra_range",0.0))})
			return true
		"polar_bear":
			_shield(actor,actor,.38+.04*(tier-1),5.0,"polar_bear")
			actor.effects.add_buff("animal_polar_guard",{"attack_reduction":.22},5.0); s.guard_end = elapsed+5.0
			_effect_visual(actor,actor,"buffs","animal_polar_guard","guard")
			_jobs.append({"kind":"guard_end","actor":weakref(actor),"at":elapsed+5.0,"context":context})
			return true
		"orca":
			if _live(target):
				_damage(actor,target,_ad(actor)*(2.8+.4*(tier-1)),"magic",context)
				target.effects.add_debuff("animal_orca",{"magic_resist_reduction":.18},4.0)
				_effect_visual(actor,target,"debuffs","animal_orca","magic_break")
		"elephant":
			if _live(target):
				targets = _cone(actor,target,128.0,3)
				for victim in targets:
					_damage(actor,victim,_ad(actor)*1.05,"physical",context); _slow(victim,.25,0.0,2.0,"elephant",actor)
					if not victim.stats.is_boss: _brief_stop(victim,.35,actor)
				if not targets.is_empty():
					for friend in _self_and_friends(actor,144.0,2): _shield(actor,friend,.22+.03*(tier-1),4.0,"elephant")
		"blue_whale":
			BATTLE_PIXELS.play(actor, "water", context.point, 52.0)
			_visual(actor,"area_burst",{"key":"zone","position":context.point,"radius":136.0,"duration":.35,"follow":false,"loop":false,"cast_id":context.get("cast_id",0)})
			targets = _around(context.point,136.0,enemies,999); targets.sort_custom(func(a,b):return _temporary(a) and not _temporary(b))
			for victim in targets.slice(0,5): _damage(actor,victim,_ad(actor)*(2.0+.3*(tier-1))*(1.25 if _temporary(victim) else 1.0),"magic",context)
		"black_cat":
			if _live(target):
				_begin_approach(actor,target,140.0,context,"black_cat")
				return true
		"red_crowned_crane":
			targets = _friends(actor,256.0,true)
			var emergency: bool = not targets.is_empty() and targets[0].stats.get_health_percentage()<.35
			for friend in targets.slice(0,3 if emergency else 1):
				if _heal(actor,friend,support*(1.55 if emergency else 1.0)*(1.0+float(context.get("calm_heal",0.0))),context)>0: _hot(actor,friend,support*.2,3,256.0,"crane")
	_notify(actor,"on_skill_complete",context)
	_on_skill_complete(actor,context)
	return true

func _select_skill(actor: Node, skill: Dictionary) -> Dictionary:
	if skill.is_empty(): return {}
	var id := _id(actor)
	var s := _state(actor)
	var radius := float(skill.get("range",256.0))
	var synergy = actor.get_synergy()
	if synergy and synergy.has_method("skill_range_bonus"): radius += synergy.skill_range_bonus(actor)
	var target = null
	var candidates: Array = []
	match id:
		"rabbit": candidates = _friends(actor,radius,true).filter(func(x):return x.stats.get_health_percentage()<.65)
		"dolphin":
			candidates = _friends(actor,radius,false).filter(func(x):return x.stats.health<x.stats.get_max_health() or _has_cleanse(x,true))
		"deer": candidates = _friends(actor,radius,true).filter(func(x):return x.stats.is_melee())
		"capybara", "ragdoll", "manatee", "red_crowned_crane": candidates = _friends(actor,radius,true)
		"cow": candidates = _friends(actor,radius,true).filter(func(x):return x==actor or x.stats.is_melee())
		"beaver":
			target = _partner(s)
			if not _live(target): _bind(actor); target = _partner(s)
			if not _live(target) or _distance(actor,target)>radius: return {}
		"brown_bear", "polar_bear":
			if id=="polar_bear" and float(s.get("guard_end",0.0))>elapsed: return {}
			target = actor
		"golden_monkey": candidates = _friends(actor,radius,false).filter(func(x):return x!=actor and not x.stats.is_melee() and not x.has_meta("animal_cofire"))
		"kangaroo": candidates = _friends(actor,radius,true).filter(func(x):return x!=actor and x.stats.get_health_percentage()<.35 and _can_rescue(x))
		"raccoon", "ostrich":
			target = _ref(s.get("reserve_target",null))
			if not _live(target) or _distance(actor,target)>radius: return {}
		"frog":
			candidates = _opponents(actor,radius); candidates.sort_custom(func(a,b):return _temporary(a) if _temporary(a)!=_temporary(b) else a.stats.attack_speed>b.stats.attack_speed)
		"tiger":
			target = _prey(actor,enemies)
			if not _live(target) or _distance(actor,target)>radius: return {}
		"owl", "orca":
			candidates = _opponents(actor,radius); candidates.sort_custom(func(a,b):return a.stats.get_max_health()>b.stats.get_max_health())
		"rhino":
			candidates = _opponents(actor,radius).filter(func(x):return _straight_charge_reachable(actor,x,140.0,70.0)); candidates.sort_custom(func(a,b):return _interrupt_priority(a)>_interrupt_priority(b))
		"giraffe", "snow_leopard", "koala":
			candidates = _opponents(actor,radius); candidates.sort_custom(func(a,b):return _is_support(a) and not _is_support(b))
		"black_cat":
			candidates = _opponents(actor,radius); candidates.sort_custom(func(a,b):return a.stats.get_health_percentage()<b.stats.get_health_percentage())
		"blue_whale", "rooster", "gorilla":
			candidates = _opponents(actor,radius); candidates.sort_custom(func(a,b):return _around(a.get_battle_center(),112.0,enemies,999).size()>_around(b.get_battle_center(),112.0,enemies,999).size())
		_: target = _current(actor,radius)
	if not candidates.is_empty(): target = candidates[0]
	return {"target":weakref(target),"point":target.get_battle_center()} if _live(target) else {}

func on_attack(actor: Node, target: Node) -> void:
	if not _act(actor) or not _live(target): return
	var s := _state(actor)
	if s.is_empty(): return
	if (_id(actor)=="orange_cat" and not s.used.has("opening")) or (_id(actor)=="goat" and _cooldown(s,"charge",6.0)):
		s.used.opening = true
		_damage(actor,target,_ad(actor)*(.9+.15*(actor.stats.tier-1)),"physical")
		if _id(actor)=="orange_cat": _speed(actor,.30+.06*(actor.stats.tier-1),4.0,"orange")
		else:
			_push(actor,target,30.0)
			actor.effects.add_modifier(Modifier.Type.UNIT_ARMOR,5.0+3.0*actor.stats.tier,false,"animal_goat",4.0)
			_effect_visual(actor,actor,"timed_modifiers","animal_goat","armor")

func on_hit(target: Node, source: Dictionary, effective: int) -> void:
	if not active: return
	_on_hurt(target,source,effective)
	var actor = _ref(source.get("actor",null))
	if not _act(actor) or not states.has(actor.get_instance_id()) or not _original(source): return
	var s := _state(actor)
	var token := str(source.get("attack_token",""))
	if not token.is_empty():
		var key := "%d:%s:%d" % [actor.get_instance_id(),token,target.get_instance_id()]
		if _seen_hits.has(key): return
		_seen_hits[key] = true
	s.hits += 1
	var same: bool = int(s.last_target)==target.get_instance_id() and elapsed-float(s.last_hit)<4.0
	s.same_hits = int(s.same_hits)+1 if same else 1
	if not same:
		s.flower_hits = 0; s.fangs = 0
	s.last_target = target.get_instance_id(); s.last_hit = elapsed
	if actor.stats.mana>=actor.stats.max_mana and actor.stats.max_mana>0 and _id(actor) in ["raccoon","ostrich"]: s.reserve_target = weakref(target)
	if not _live(target): return
	var tier: int = actor.stats.tier
	match _id(actor):
		"mouse":
			# Expiration or cleansing removes the effect; stale metadata must not
			# restore its old stacks on the next accepted hit.
			var prior_stacks := int(target.get_meta("animal_mouse_stacks",0)) if target.effects.debuffs.has("animal_mouse") else 0
			var stacks := mini(3,prior_stacks+1+int(s.used.get("deep_seam",false)))
			s.used.deep_seam = false; target.set_meta("animal_mouse_stacks",stacks)
			target.effects.add_debuff("animal_mouse",{"armor_reduction":stacks*(.05+.015*(tier-1))},4.0)
			_effect_visual(actor,target,"debuffs","animal_mouse","armor_break",stacks)
		"squirrel":
			if int(s.hits)%4==0:
				var others := _around(target.get_battle_center(),128.0,enemies,999,target)
				others.sort_custom(func(a,b):return _temporary(a) and not _temporary(b))
				var extra := 1 if s.used.get("branch",false) else 0
				s.used.branch = false
				var hit_count := 1
				for victim in others.slice(0,1+extra): _damage(actor,victim,_ad(actor)*(.65+.15*(tier-1)),"physical",{},false,{},false,{"from":target.get_battle_center()}); hit_count += 1
				_notify(actor,"on_passive_event",{"mode":"squirrel","event":"bounce","targets":hit_count})
		"beagle":
			if s.used.get("break_ready",false):
				if target.effects.shield_total()>0:
					var shield_before: int = target.effects.shield_total()
					target.effects.absorb(roundi(_ad(actor)*(1.0+.2*(tier-1))))
					if target.effects.shield_total()<shield_before: _visual(actor,"passive_hit",{"target":target,"key":"skill_impact","shield_damage":shield_before-target.effects.shield_total()})
					s.used.break_ready = false; s.used.break_hits = 0
			else:
				s.used.break_hits = int(s.used.get("break_hits",0))+1
				if int(s.used.break_hits)>=3: s.used.break_ready = true
		"calico_cat":
			var first_key := "first_"+str(target.get_instance_id())
			if not s.used.has(first_key):
				s.used[first_key] = true
				if target.stats.get_health_percentage()>=.7:
					_damage(actor,target,_ad(actor)*.85,"physical")
					s.flower_target = weakref(target); s.flower_hits = 2; s.flower_until = elapsed+4.0
			elif _ref(s.get("flower_target",null))==target and int(s.get("flower_hits",0))>0 and elapsed<float(s.get("flower_until",0.0)):
				s.flower_hits -= 1; _damage(actor,target,_ad(actor)*.45,"physical")
			if int(s.same_hits)%4==0: _damage(actor,target,_ad(actor)*.7,"physical")
		"zebra":
			if s.used.get("run_ready",false):
				s.used.run_ready = false; s.distance = 0.0
				_damage(actor,target,_ad(actor)*(1.0+.2*(tier-1)),"physical")
				_notify(actor,"on_passive_event",{"mode":"zebra","event":"charge"})
		"lop_rabbit":
			if int(s.hits)%3==0: s.used.nursing = true
		"crow":
			target.effects.add_debuff("animal_crow",{"healing_reduction":.30+.20*(tier-1)},4.0)
			_effect_visual(actor,target,"debuffs","animal_crow","healing_reduction")
		"red_panda":
			if s.used.get("riposte",false):
				s.used.riposte = false
				_damage(actor,target,_ad(actor)*(.60+.20*(tier-1)),"physical")
		"wolf":
			if target.stats.get_health_percentage()<.4: _damage(actor,target,_ad(actor)*(.35+.1*(tier-1)),"physical")
		"husky":
			if _ref(s.get("tracked",null))==target and elapsed<float(s.get("track_until",0.0)): _damage(actor,target,_ad(actor)*.9,"physical"); s.erase("tracked")
		"lion":
			if _ref(s.get("command_target",null))==target and not s.used.get("lion_break",false):
				s.used.lion_break = true
				target.effects.add_debuff("animal_lion",{"armor_reduction":.20},4.0)
				_effect_visual(actor,target,"debuffs","animal_lion","armor_break")
		"koala":
			if _ref(s.get("held",null))==target and not s.used.get("koala_guard",false): s.used.koala_guard = true; _shield(actor,actor,.13,3.0,"koala")
		"snow_leopard":
			if _ref(s.get("snow_target",null))==target:
				target.effects.add_debuff("animal_snow",{"armor_reduction":.22},4.0)
				s.erase("snow_target")
				_effect_visual(actor,target,"debuffs","animal_snow","armor_break")
		"tiger":
			if _ref(s.get("prey",null))==target: s.fangs = mini(3,int(s.get("fangs",0))+1); s.fang_until = elapsed+4.0
	if target.has_meta("animal_pollen"):
		var pollen: Dictionary = target.get_meta("animal_pollen")
		var bee = _ref(pollen.actor)
		if elapsed>float(pollen.until): target.remove_meta("animal_pollen")
		elif bee!=actor and _act(bee): target.remove_meta("animal_pollen"); _damage(bee,target,float(pollen.amount),"magic")
	if actor.has_meta("animal_cofire"):
		var cofire: Dictionary = actor.get_meta("animal_cofire")
		actor.remove_meta("animal_cofire")
		var monkey = _ref(cofire.actor)
		if _act(monkey) and elapsed<=float(cofire.until):
			_damage(monkey,target,float(cofire.amount),"magic")
			if _live(actor) and _distance(monkey,actor)<=224.0: _heal(monkey,actor,_flat(monkey,5.0))
	_notify(actor,"on_original_hit",{"target":weakref(target),"source":source})
	_sync_passive_visuals(actor,s)
	_tick_visuals()

func incoming_multiplier(target: Node, source: Dictionary) -> float:
	if not active or not _live(target): return 1.0
	var actor = _ref(source.get("actor",null))
	var result := 1.0
	if _live(actor) and _normal(source):
		result *= 1.0-minf(.5,actor.effects.strongest("attack_weakness"))
		if actor.effects.strongest("one_attack_weakness")>0.0:
			result *= 1.0-actor.effects.strongest("one_attack_weakness")
			actor.effects.debuffs.erase("animal_one_attack")
		if _id(actor)=="macaque" and _original(source) and states.has(actor.get_instance_id()):
			var combo := _state(actor)
			# Damage is calculated before on_hit resets the chain for a new target.
			if int(combo.last_target)==target.get_instance_id() and elapsed-float(combo.last_hit)<4.0:
				result *= 1.0+mini(5,int(combo.same_hits))*(.05+.01*(actor.stats.tier-1))
		if _id(actor)=="giraffe": result *= 1.0+clampf((_distance(actor,target)-64.0)/288.0,0.0,.3)
	if source.get("animal_skill",false) and _live(actor) and _id(actor)=="giraffe": result *= 1.0+clampf((_distance(actor,target)-64.0)/288.0,0.0,.3)
	if _normal(source):
		result *= 1.0-minf(.5,target.effects.strongest("attack_reduction"))
		if _id(target)=="black_bear" and int(_state(target).get("brace_charges",0))>0:
			_state(target).brace_charges -= 1
			if int(_state(target).brace_charges)<=0: target.effects.buffs.erase("animal_black_bear")
			else: _effect_visual(target,target,"buffs","animal_black_bear","guard",int(_state(target).brace_charges))
		if target.effects.strongest("one_attack_protection")>0.0:
			result *= 1.0-target.effects.strongest("one_attack_protection")
			target.effects.buffs.erase("animal_one_protection")
		if target.has_meta("animal_bear_attacker") and _live(actor) and int(target.get_meta("animal_bear_attacker"))==actor.get_instance_id(): result *= 1.0-target.effects.strongest("bear_attack_reduction")
	if source.get("damage_kind","physical")=="magic" and target.effects.strongest("magic_reduction")>0.0:
		result *= 1.0-target.effects.strongest("magic_reduction")
		var charges := int(target.get_meta("animal_wool_charges",0))-1
		target.set_meta("animal_wool_charges",charges)
		if charges<=0: target.effects.buffs.erase("animal_wool")
		else: _refresh_visual_stacks(target,"buffs","animal_wool",charges)
	if _id(target) == "crab" and _normal(source):
		# The Archivist's hostile shadows share the animal ID, not its passive.
		var crab := _state(target)
		if not crab.is_empty() and not crab.used.get("shell", false):
			crab.used.shell = true
			target.effects.add_modifier(Modifier.Type.UNIT_ARMOR,6.0+3.0*target.stats.tier,false,"animal_crab",3.0)
			_effect_visual(target,target,"timed_modifiers","animal_crab","armor")
	return result

func attack_evasion_chance(target: Node, source: Dictionary) -> float:
	if not active or not _act(target) or _id(target)!="red_panda" or not _normal(source) or _state(target).is_empty(): return 0.0
	return .15+.05*(target.stats.tier-1)

func avoids_attack(target: Node, source: Dictionary) -> bool:
	var chance := attack_evasion_chance(target, source)
	if chance <= 0.0 or _rng.randf() >= chance: return false
	_state(target).used.riposte = true
	_visual(target,"evade",{"target":target,"key":"evade"})
	_sync_passive_visuals(target,_state(target))
	return true

func _within_eight(actor: Node, target: Node) -> bool:
	var offset: Vector2 = (actor.get_battle_center()-target.get_battle_center()).abs()
	return maxf(offset.x,offset.y)<=64.01



func _disable_cast(actor: Node, target: Node, duration: float, stun: bool) -> bool:
	if not _live(target): return false
	var counters = target.get_enemy_counters()
	var interrupted := false
	if counters and counters.has_method("try_interrupt"): interrupted = bool(counters.try_interrupt(target,actor))
	if target.stats.is_boss: return interrupted
	target.effects.add_debuff("animal_stun" if stun else "animal_silence",{"stunned":1.0} if stun else {"silenced":1.0},duration)
	_effect_visual(actor,target,"debuffs","animal_stun" if stun else "animal_silence","disarm" if stun else "silence")
	if stun: UnitNavigation.stop_unit(target)
	# A rejected refresh can leave an older debuff entry. Only a new accepted
	# control or an actual interrupted channel owns the cosmetic sound path.
	return interrupted or (target.effects.strongest("control_immune")<=0.0 and target.effects.debuffs.has("animal_stun" if stun else "animal_silence"))

func _on_hurt(target: Node, source: Dictionary, effective: int) -> void:
	if not _live(target): return
	var attacker = _ref(source.get("actor",null))
	var normal := _normal(source)
	var s := _state(target)
	if not s.is_empty():
		match _id(target):
			"turtle":
				if normal and _cooldown(s,"shell",6.0):
					target.effects.add_modifier(Modifier.Type.UNIT_ARMOR,8.0+3.0*target.stats.tier,false,"animal_turtle",2.5)
					target.effects.add_buff("animal_turtle_still",{"movement_locked":1.0,"disarmed":1.0},2.5); s.shell_end = elapsed+2.5
					_effect_visual(target,target,"timed_modifiers","animal_turtle","armor")
					_effect_visual(target,target,"buffs","animal_turtle_still","guard")
					# Reactive shell owns this pose for the existing protection duration.
					# Never hold an attack fallback before native shell art is installed.
					var shell_clip := StringName("cast_"+str(target.skin.facing))
					if target.skin.sprite_frames and target.skin.sprite_frames.has_animation(shell_clip) and target.skin.sprite_frames.get_frame_count(shell_clip)>1 and not target.skin.sprite_frames.get_animation_loop(shell_clip):
						target.skin.play_cast(Vector2.ZERO,.18)
						s.shell_body = true
						s.shell_pose_at = elapsed+.18
			"black_bear":
				if normal:
					s.used["recent_hits"] = int(s.used.get("recent_hits",0))+1 if elapsed-float(s.get("last_hurt",-99.0))<2.0 else 1
					s.last_hurt = elapsed
					if int(s.used.recent_hits)>=3 and _cooldown(s,"brace",6.0):
						target.effects.add_buff("animal_black_bear",{"attack_reduction":.25+.04*(target.stats.tier-1)},2.0)
						s.used.recent_hits = 0; s.brace_charges = 3
						_effect_visual(target,target,"buffs","animal_black_bear","guard",3)
			"hedgehog", "alpaca":
				if effective>0 and normal and _act(target) and _live(attacker) and attacker.stats.is_melee()==(_id(target)=="hedgehog") and (_id(target)=="hedgehog" or _cooldown(s,"retaliate",2.5)):
					_damage(target,attacker,_ad(target)*.65,"physical" if _id(target)=="hedgehog" else "magic",{},false,{"reflection":true})
					if _id(target)=="alpaca": _disarm(attacker,1.3,"alpaca",target)
			"chinchilla":
				if effective>0 and source.get("damage_kind","")=="magic" and not s.used.get("sand",false):
					s.used.sand = true; target.effects.add_modifier(Modifier.Type.UNIT_MAGICRESIST,8.0+3.0*target.stats.tier,false,"animal_chinchilla",4.0)
					_effect_visual(target,target,"timed_modifiers","animal_chinchilla","resist")
			"brown_bear", "hippo":
				if normal and _live(attacker) and _distance(target,attacker)<=112.0 and _cooldown(s,"guard",3.0):
					target.set_meta("animal_bear_attacker",attacker.get_instance_id()); target.effects.add_buff("animal_bear",{"bear_attack_reduction":.22},2.5)
					_effect_visual(target,target,"buffs","animal_bear","guard")
			"owl":
				if normal and _live(attacker) and attacker.stats.is_melee():
					s.owl_disturbed = true
					_dim_cast_visual(target)
			"cow":
				if normal and _live(attacker) and _distance(target,attacker)<=112.0: s.used.milk = true
	if effective>0:
		for friend_state: Dictionary in states.values():
			var friend = _ref(friend_state.actor)
			if not _act(friend): continue
			if _id(friend)=="manatee" and not normal and _direct(source) and _distance(friend,target)<=144.0:
				target.effects.add_buff("animal_tide_mark",{"animal_tide_mark":1.0},5.0)
				_effect_visual(friend,target,"buffs","animal_tide_mark","mark")

func _watch_intruders(actor: Node, s: Dictionary) -> void:
	var partner = _partner(s)
	var center: Vector2 = partner.get_battle_center() if _live(partner) else actor.get_battle_center()
	var near := _around(center,85.0,enemies,999)
	for enemy in near:
		var key := str(enemy.get_instance_id())
		if _id(actor)!="corgi" and s.near.has(key): continue
		s.near[key] = true
		if _id(actor)!="corgi" and _distance(actor,enemy)>actor.stats.get_attack_radius()+enemy.stats.get_body_radius(): continue
		match _id(actor):
			"corgi":
				if s.has("move_job") or not _live(partner) or enemy.stats.is_boss or not enemy.stats.is_melee() or _distance(actor,enemy)>180.0 or not _cooldown(s,"intercept",3.0): continue
				_begin_approach(actor,enemy,120.0,{},"corgi")
func _check_health(actor: Node, s: Dictionary) -> void:
	if _id(actor)=="gecko" and actor.stats.get_health_percentage()<.40 and not s.used.get("tail_escape",false):
		s.used.tail_escape = true
		_shield(actor,actor,.25+.05*(actor.stats.tier-1),3.0,"gecko_escape")
		actor.effects.add_buff("animal_gecko_escape",{"move_speed_bonus":.20},3.0)
		_effect_visual(actor,actor,"buffs","animal_gecko_escape","haste")
		_visual(actor,"escape",{"target":actor,"key":"evade","duration":.24})
	if _id(actor)=="panda" and actor.stats.get_health_percentage()<.35 and not s.used.get("emergency",false): s.used.emergency = true; _shield(actor,actor,.13+.02*(actor.stats.tier-1),4.0,"panda_low")



func _tick_jobs() -> void:
	for job: Dictionary in _jobs.duplicate():
		if elapsed+0.00001<float(job.at): continue
		_jobs.erase(job)
		var actor = _ref(job.actor)
		var target = _ref(job.get("target",null))
		match str(job.kind):
			"hot":
				var in_range: bool = float(job.radius)<=0.0 or _live(actor) and (_within_eight(actor,target) if job.key=="nurse" and _live(target) else _live(target) and _distance(actor,target)<=float(job.radius))
				if _live(target) and in_range and target.stats.get_health_percentage()<float(job.threshold):
					_heal(actor,target,float(job.amount),job.get("context",{}),false,false,float(job.power))
					job.ticks -= 1
					if int(job.ticks)>0: job.at = elapsed+1.0; _jobs.append(job)
				if not _jobs.has(job): _end_job_visual(job)
			"dot":
				if _live(target):
					_damage(actor,target,float(job.amount),"magic",{},false,{"dot":true},true); job.ticks -= 1
					if int(job.ticks)>0: job.at = elapsed+1.0; _jobs.append(job)
			"zone":
				var pool: Array = allies if job.effect=="heal" else enemies
				var victims := _around(job.point,float(job.radius),pool,999)
				victims.sort_custom(func(a,b):return a.stats.get_health_percentage()<b.stats.get_health_percentage())
				for victim in victims.slice(0,int(job.targets)):
					if job.effect=="heal": _heal(actor,victim,float(job.amount),{},false,false)
					else: _damage(actor,victim,float(job.amount),"magic",{},false,{"dot":true,"animal_skill":true},true); _slow(victim,.22,0.0,1.2,"frost",actor)
				job.ticks -= 1
				if int(job.ticks)>0: job.at = elapsed+1.0; _jobs.append(job)
				else: _end_job_visual(job)
			"strike":
				if _act(actor) and _live(target) and _distance(actor,target)<=float(job.range) and (_id(actor)!="giraffe" or actor.get_battle_center().distance_to(job.context.origin)<8.0):
					_damage(actor,target,float(job.amount),"physical",job.context)
					if job.last: _notify(actor,"on_skill_complete",job.context); _on_skill_complete(actor,job.context)
					elif _act(actor) and _live(target): actor.skin.play_cast(target.get_battle_center()-actor.get_battle_center(),.30)
				else:
					for remainder in _jobs.duplicate():
						if remainder.get("context",{}).get("cast_id",-1)==job.context.cast_id: _jobs.erase(remainder)
					cancel_skill_visual(actor,job.context)
			"guard_end":
				if _live(actor): _heal(actor,actor,actor.stats.get_max_health()*.12); _notify(actor,"on_skill_complete",job.context); _on_skill_complete(actor,job.context)
			"resume":
				if _live(actor) and actor.effects.strongest("enemy_seal")<=0.0: actor.unit_ai.enabled = true

func _on_skill_complete(actor: Node, _context: Dictionary) -> void:
	if _id(actor)=="tiger" and states.has(actor.get_instance_id()): _state(actor).erase("prey")

func extra_attack(actor: Node, preferred: Node = null, provenance := "animal_command") -> bool:
	if not _act(actor) or not actor.can_auto_attack(): return false
	var target = preferred if _live(preferred) and actor.detect_range.is_unit_in_range(preferred,actor.global_position) else _current(actor,actor.stats.get_attack_radius()+actor.stats.get_body_radius())
	if not _live(target) or not actor.detect_range.is_unit_in_range(target,actor.global_position): return false
	var source: Dictionary = actor.combat_source()
	source.merge({"normal_attack":true,"damage_kind":actor.stats.get_attack_damage_kind(),"extra_attack":true,"animal_command":provenance,"no_mana":true},true)
	actor.skin.play_attack_visual(target.get_battle_center()-actor.get_battle_center(),.15)
	target._on_hurt(actor.get_basic_attack_damage(),source)
	return true

func on_target_left_range(actor: Node, target: Node) -> void:
	if _id(actor)!="husky" or not _act(actor): return
	var s := _state(actor)
	if _cooldown(s,"track",5.0):
		s.tracked = weakref(target); s.track_until = elapsed+3.0
		actor.effects.add_buff("animal_husky",{"move_speed_bonus":.35},3.0)
		_effect_visual(actor,actor,"buffs","animal_husky","haste")
		_sync_passive_visuals(actor,s)

func select_attack_target(actor: Node, candidates: Array, commit := false) -> Node:
	if candidates.is_empty(): return null
	var s := _state(actor)
	var taunt: Dictionary = actor.get_meta("animal_taunt",{})
	var target = _ref(taunt.get("actor",null))
	if actor.effects.strongest("control_immune")<=0.0 and not taunt.is_empty() and elapsed<=float(taunt.until) and _live(target) and candidates.has(target):
		if commit and taunt.get("one",false): actor.remove_meta("animal_taunt")
		return target
	if _id(actor)=="shiba":
		var in_range := candidates.filter(func(x):return actor.detect_range.is_unit_in_range(x,actor.global_position))
		in_range.sort_custom(func(a,b):return a.stats.health<b.stats.health)
		if not in_range.is_empty(): return in_range[0]
	if _id(actor)=="husky" and _live(_ref(s.get("tracked",null))) and elapsed<float(s.get("track_until",0.0)): return _ref(s.tracked)
	return null

func chase_target(actor: Node, candidates: Array) -> Node:
	if not _act(actor): return null
	if _id(actor)=="tiger": return _prey(actor,candidates)
	var taunt: Dictionary = actor.get_meta("animal_taunt",{})
	var target = _ref(taunt.get("actor",null))
	if actor.effects.strongest("control_immune")<=0.0 and not taunt.is_empty() and elapsed<=float(taunt.until) and _live(target) and candidates.has(target): return target
	var s := _state(actor)
	target = _ref(s.get("tracked",null))
	return target if _id(actor)=="husky" and _live(target) and candidates.has(target) and elapsed<float(s.get("track_until",0.0)) else null

func pull_distance_multiplier(unit: Node) -> float:
	if not _live(unit): return 1.0
	if _id(unit)=="rhino" and _cooldown(_state(unit),"pull",5.0):
		_visual(unit,"guard",{"target":unit,"key":"guard","duration":.28})
		return .65
	var dam: Dictionary = unit.get_meta("animal_dam",{})
	if not dam.is_empty() and not dam.used and int(unit.effects.shields.get("animal_dam",{}).get("amount",0))>=5:
		dam.used = true; unit.effects.shields.animal_dam.amount -= 5
		if int(unit.effects.shields.animal_dam.amount)<=0: unit.effects.shields.erase("animal_dam")
		_visual(_ref(dam.get("actor",null)),"guard",{"target":unit,"key":"guard","duration":.28})
		return .65
	return 1.0

func on_pulled(_unit: Node) -> void:
	pass

func ordinary_control_duration_multiplier(unit: Node) -> float:
	return 1.0-minf(.35,unit.effects.strongest("animal_tenacity")) if _live(unit) else 1.0

func transfer_life_damage(_target: Node, _source: Dictionary, life_damage: float) -> float:
	return life_damage

func _on_enemy_died(enemy: Node) -> void:
	if not active or _settled or not is_instance_valid(enemy) or _seen_deaths.has(enemy.get_instance_id()): return
	_seen_deaths[enemy.get_instance_id()] = true
	var source: Dictionary = enemy.get_meta("lethal_source",{})
	var actor = _ref(source.get("actor",null))
	var s: Dictionary = _state(actor) if is_instance_valid(actor) else {}
	if s.is_empty():
		for candidate: Dictionary in states.values():
			if not str(source.get("party_id","")).is_empty() and str(candidate.party_id)==str(source.party_id): s = candidate; break
	# Leader skills and other unowned damage also consume a real enemy's receipt.
	# Only animal-owned kills can add bounty, but no retry may claim it again.
	if allow_progression and not _temporary(enemy):
		if s.is_empty():
			var kill_key := "kill:%s:%s" % [room_key,str(enemy.get_meta("enemy_spawn_slot",""))]
			if not PlayerStats.room_passive_claims.has(kill_key): PlayerStats.room_passive_claims[kill_key] = ""
		if _utilities.record_kill(s, enemy): progression_changed.emit()
	if s.is_empty(): return
	if _act(actor) and _id(actor)=="black_cat" and not s.used.get("transfer_hunt",false):
		s.used.transfer_hunt = true; actor.effects.add_buff("animal_black_cat",{"move_speed_bonus":.35},3.0)
		_effect_visual(actor,actor,"buffs","animal_black_cat","haste")
		if not _temporary(enemy): actor.effects.receive_mana(20); _notify(actor,"on_passive_event",{"mode":"black_cat","event":"kill_transfer"})
	if not allow_progression or _temporary(enemy) or str(s.party_id).is_empty(): return
	var key := "kill:%s:%s" % [room_key,str(enemy.get_meta("enemy_spawn_slot",""))]
	if PlayerStats.room_passive_claims.has(key): return
	PlayerStats.room_passive_claims[key] = str(s.party_id)
	if str(s.species)=="shiba":
		_grow(s,"permanent_attack",1)
	progression_changed.emit()

func settle(won: bool) -> void:
	if not active or _settled: return
	_settled = true
	if not allow_progression: return
	var utility_result := _utilities.settle(won)
	var changed := bool(utility_result.changed)
	settlement_income = int(utility_result.gold)
	if settlement_income > 0 and not defer_settlement_income: PlayerStats.gold += settlement_income
	for s: Dictionary in states.values():
		if str(s.party_id).is_empty(): continue
		var property := ""
		var amount := 0
		match str(s.species):
			"panda":
				if won and _survived(_ref(s.actor)): property = "permanent_health"; amount = [3,5,8][int(s.tier)-1]
			"ragdoll": property = "permanent_healing"; amount = floori(float(_room_progress(s,"healing",0))/12.0)
			"meerkat": property = "permanent_power"; amount = [2,3,5][int(s.tier)-1]
			"chinchilla":
				var voucher_key := "refresh:%s" % room_key
				if won and not PlayerStats.room_passive_claims.has(voucher_key):
					PlayerStats.room_passive_claims[voucher_key] = true
					load("res://custom_nodes/recruit_service.gd").grant_animal_refresh()
					changed = true
		if property.is_empty(): continue
		var key := "growth:%s:%s:%s" % [room_key,s.party_id,property]
		var previous := int(PlayerStats.room_passive_claims.get(key,0))
		var grant := maxi(0,amount-previous)
		if grant>0 and _grow(s,property,grant):
			PlayerStats.room_passive_claims[key] = amount
			changed = true
	_settlement_changed = changed
	if not defer_settlement_income: flush_settlement_rewards()

func flush_settlement_rewards() -> void:
	# Deferred settlement is checkpointable only after BattleHandler pays gold.
	# Clear the signal receipt before loot collection to tolerate reentrant flushes.
	var changed := _settlement_changed
	_settlement_changed = false
	_utilities.flush_rewards()
	if changed: progression_changed.emit()

func _record_progress(s: Dictionary, kind: String, value: Variant) -> void:
	if not allow_progression or str(s.party_id).is_empty(): return
	var key := "progress:%s:%s:%s" % [room_key,s.party_id,kind]
	if kind=="healing": PlayerStats.room_passive_claims[key] = int(PlayerStats.room_passive_claims.get(key,0))+int(value)
	else:
		var records: Dictionary = PlayerStats.room_passive_claims.get(key,{})
		records[str(value)] = true; PlayerStats.room_passive_claims[key] = records

func _room_progress(s: Dictionary, kind: String, fallback: Variant) -> Variant:
	return PlayerStats.room_passive_claims.get("progress:%s:%s:%s" % [room_key,s.party_id,kind],fallback)

func _grow(s: Dictionary, property: String, amount: int) -> bool:
	var original = _ref(s.get("source_unit",null))
	if not is_instance_valid(original) or not original.stats: return false
	original.stats.set(property,int(original.stats.get(property))+amount); original.stats.emit_changed()
	var actor = _ref(s.actor)
	if is_instance_valid(actor) and actor.stats!=original.stats:
		actor.stats.set(property,int(actor.stats.get(property))+amount)
		if property=="permanent_health" and _live(actor): actor.stats.health += amount
		actor.stats.emit_changed()
	var ledger = _ref(s.get("ledger",null))
	if is_instance_valid(ledger): ledger.record_growth(int(s.combat_id),property,amount)
	return true

func _bind(actor: Node) -> void:
	var s := _state(actor)
	var id := _id(actor)
	if id=="tiger": _prey(actor,enemies); return
	var candidates := _around(actor.get_battle_center(),9999.0,allies,999,actor)
	match id:
		"corgi": candidates = candidates.filter(func(x):return not x.stats.is_melee())
		"beaver": candidates.append(actor); candidates.sort_custom(func(a,b):return a.stats.get_max_health()>b.stats.get_max_health())
	if not candidates.is_empty(): s.partner = weakref(candidates[0])

func _damage(actor, target: Node, amount: float, kind := "physical", context: Dictionary = {}, linked := false, tags: Dictionary = {}, persistent := false, visual_options: Dictionary = {}) -> int:
	if not _live(target) or not active or (not persistent and not _act(actor)): return 0
	var source: Dictionary = actor.combat_source() if is_instance_valid(actor) else {"team":UnitStats.Team.PLAYER}
	source.merge({"normal_attack":false,"animal_proc":true,"damage_kind":kind,"skill_fx_owned":true},true)
	if not context.is_empty(): source.merge({"animal_skill":true,"cast_id":int(context.get("cast_id",0)),"skill_mode":str(context.get("mode",""))},true)
	if linked: source["companion_link"] = true
	source.merge(tags,true)
	if kind=="magic": amount *= float(context.get("power",_power(actor) if is_instance_valid(actor) else 100.0))/100.0
	if not context.is_empty() and not context.get("boost_consumed",false) and not linked: amount *= 1.0+float(context.get("support_bonus",0.0)); context["boost_consumed"] = true
	if is_instance_valid(actor): CombatSounds.skill(actor,"arcane" if kind=="magic" else "wind")
	var before_health: int = target.stats.health
	var before_shields: int = target.effects.shield_total()
	var hit_point: Vector2 = target.get_battle_center()
	var launch_point: Vector2 = visual_options.get("from",actor.get_battle_center() if is_instance_valid(actor) else hit_point)
	var accepted := 0
	target._on_hurt(amount,source)
	if is_instance_valid(actor) and is_instance_valid(target):
		var health_lost := maxi(0,before_health-int(target.stats.health))
		var shield_lost := maxi(0,before_shields-int(target.effects.shield_total()))
		accepted = health_lost+shield_lost
		if accepted>0:
			if health_lost > 0 and shield_lost == 0 and not tags.get("dot", false):
				_play_elemental_impact(actor, target, str(context.get("mode", "")), launch_point)
			_visual(actor,"reflect" if tags.get("reflection",false) else "passive_hit" if context.is_empty() else "skill_hit",{"target":target,"key":"reflect" if tags.get("reflection",false) else "skill_impact","aim":target.get_battle_center()-actor.get_battle_center(),"effective":health_lost,"shield_damage":shield_lost,"cast_id":context.get("cast_id",0),"damage_kind":kind,"linked":linked,"dot":tags.get("dot",false)})
			if not visual_options.get("suppress_link",false): _skill_link(actor,target,launch_point,hit_point,context)
	if is_instance_valid(actor) and not context.is_empty() and not linked: _notify(actor,"on_skill_hit",{"context":context,"target":weakref(target)})
	return accepted

func _play_elemental_impact(actor: Node, target: Node, mode: String, origin: Vector2) -> void:
	var effect := ""
	if mode == "penguin": effect = "frost"
	elif mode in WATER_IMPACTS: effect = "water"
	else: return
	var extent: float = target.stats.get_body_extent()
	var direction: Vector2 = origin.direction_to(target.get_battle_center())
	var point := BATTLE_PIXELS.at_feet(target) - Vector2(direction.x, direction.y * 0.40) * clampf(extent * 0.20, 6.0, 14.0)
	BATTLE_PIXELS.play(actor, effect, point, clampf(extent * 0.81, 27.0, 37.0))

func _heal(actor, target: Node, amount: float, context: Dictionary = {}, growth := false, direct := true, power_override := -1.0) -> int:
	if not active or not _live(target): return 0
	var source: Dictionary = actor.combat_source() if is_instance_valid(actor) else {"team":UnitStats.Team.PLAYER}
	source.merge({"animal_heal":true,"skill_mode":_id(actor) if is_instance_valid(actor) else ""},true)
	if not context.is_empty(): source["cast_id"] = context.cast_id
	var power: float = power_override if power_override>=0.0 else _power(actor) if is_instance_valid(actor) else 100.0
	var accepted: int = target.heal(amount*power/100.0,source)
	if accepted>0:
		if is_instance_valid(actor): _visual(actor,"heal",{"target":target,"key":"heal","effective":accepted,"cast_id":context.get("cast_id",0)})
		if is_instance_valid(actor): CombatSounds.skill(actor,"heal")
		if growth and is_instance_valid(actor) and target!=actor and not _temporary(target) and states.has(actor.get_instance_id()): _state(actor).effective_healing += accepted; _record_progress(_state(actor),"healing",accepted)
		if is_instance_valid(actor): _notify(actor,"on_base_heal",{"target":weakref(target),"effective":accepted,"context":context,"direct":direct})
	return accepted

func _hot(actor: Node, target: Node, amount: float, ticks: int, radius: float, key: String, threshold := 1.0, context: Dictionary = {}) -> void:
	for old in _jobs.duplicate():
		if old.get("kind","")=="hot" and old.get("key","")==key and _ref(old.get("target",null))==target:
			_end_job_visual(old)
			_jobs.erase(old)
	var job := {"kind":"hot","key":key,"actor":weakref(actor),"target":weakref(target),"amount":amount,"power":_power(actor),"ticks":ticks,"radius":radius,"threshold":threshold,"at":elapsed+1.0,"context":context}
	_jobs.append(job)
	_job_visual(actor,target,job,"status","aura",float(ticks))

func _dot(actor: Node, target: Node, amount: float, ticks: int, key: String) -> void:
	for old in _jobs.duplicate():
		if old.get("kind","")=="dot" and old.get("key","")==key and _ref(old.get("target",null))==target: _jobs.erase(old)
	_jobs.append({"kind":"dot","key":key,"actor":weakref(actor),"target":weakref(target),"amount":amount,"ticks":ticks,"at":elapsed+1.0})

func _zone(actor: Node, point: Vector2, radius: float, amount: float, ticks: int, effect: String, targets: int) -> void:
	for old in _jobs.duplicate():
		if old.get("kind","")=="zone" and _ref(old.actor)==actor:
			_end_job_visual(old)
			_jobs.erase(old)
	var job := {"kind":"zone","actor":weakref(actor),"point":point,"radius":radius,"amount":amount,"ticks":ticks,"effect":effect,"targets":targets,"at":elapsed+1.0}
	_jobs.append(job)
	if effect == "frost": BATTLE_PIXELS.play(actor, "frost", point, 46.0)
	_job_visual(actor,actor,job,"zone","zone",float(ticks),{"position":point,"radius":radius,"follow":false,"effect":effect})

func _shield(actor: Node, target: Node, ratio: float, duration: float, key: String) -> void:
	if _live(target) and target.effects.add_shield("animal_"+key,roundi(target.stats.get_max_health()*ratio),duration,actor):
		_effect_visual(actor,target,"shields","animal_"+key,"shield")

func _slow(target: Node, attack: float, move: float, duration: float, key: String, source: Node = null) -> void:
	if _live(target):
		target.effects.add_debuff("animal_"+key,{"attack_slow":minf(.15,attack) if target.stats.is_boss else attack,"move_slow":minf(.15,move) if target.stats.is_boss else move},duration)
		_effect_visual(source,target,"debuffs","animal_"+key,"slow")

func _disarm(target: Node, duration: float, key: String, source: Node = null) -> void:
	if not _live(target): return
	if target.stats.is_boss: _slow(target,.15,0.0,duration,key,source)
	else:
		target.effects.add_debuff("animal_"+key,{"disarmed":1.0},duration)
		_effect_visual(source,target,"debuffs","animal_"+key,"disarm")

func _one_weak(target: Node, amount: float, source: Node = null) -> void:
	if _live(target):
		target.effects.add_debuff("animal_one_attack",{"one_attack_weakness":amount},4.0)
		_effect_visual(source,target,"debuffs","animal_one_attack","weakness")

func _one_protection(target: Node, amount: float, source: Node = null) -> void:
	if _live(target):
		target.effects.add_buff("animal_one_protection",{"one_attack_protection":amount},4.0)
		_effect_visual(source,target,"buffs","animal_one_protection","guard",1)

func _speed(actor: Node, amount: float, duration: float, key: String) -> void:
	actor.effects.add_strongest_modifier(Modifier.Type.UNIT_ATKSPEED,amount,"animal_"+key,duration)
	_effect_visual(actor,actor,"timed_modifiers","animal_"+key,"haste")

func _interrupt(actor: Node, target: Node) -> void:
	var counters = target.get_enemy_counters()
	if counters and counters.has_method("try_interrupt") and counters.try_interrupt(target,actor):
		if not target.stats.is_boss: _brief_stop(target,.35,actor)
	else: _one_weak(target,.15,actor)

func _brief_stop(target: Node, duration: float, source: Node = null) -> void:
	if not _live(target) or target.stats.is_boss: return
	target.unit_ai.enabled = false; _jobs.append({"kind":"resume","actor":weakref(target),"at":elapsed+duration})
	_visual(source,"status",{"target":target,"key":"disarm","duration":duration})

func _push(actor: Node, target: Node, distance: float) -> void:
	if not _live(target) or target.stats.is_boss: return
	var point: Vector2 = target.get_battle_center()+(target.get_battle_center()-actor.get_battle_center()).normalized()*distance
	if UnitNavigation.can_occupy_position(target,point) and UnitNavigation.teleport_unit(target,point):
		_visual(actor,"movement",{"target":target,"key":"charge","position":point,"aim":point-actor.get_battle_center(),"follow":false,"duration":.22})

func _begin_approach(actor: Node, target: Node, limit: float, context: Dictionary, effect: String, straight := false) -> void:
	var s := _state(actor)
	s.move_job = {"effect":effect,"target":weakref(target),"point":target.get_battle_center(),"remaining":limit,"until":elapsed+1.25,"context":context,"straight":straight,"seen":{}}
	actor.effects.add_buff("animal_skill_moving",{"movement_locked":1.0},1.4)
	# Authored travel poses follow actual navigation, not a fixed sprite timer.
	if effect in ["rhino","snow_leopard","black_cat"]: actor.skin.hold_cast_pose()
	_tick_movement(actor,s,0.0)

func _tick_movement(actor: Node, s: Dictionary, delta: float) -> void:
	if not s.has("move_job"): return
	var job: Dictionary = s.move_job
	var target = _ref(job.get("target",null))
	var effect: String = str(job.effect)
	if not _act(actor) or effect!="evade" and not _live(target):
		cancel_skill_visual(actor,job.context)
		s.erase("move_job"); actor.effects.buffs.erase("animal_skill_moving"); return
	var reach := 64.0 if effect in ["corgi","kangaroo"] else 70.0 if effect=="rhino" else 100.0
	var point: Vector2 = job.point if effect=="evade" or job.straight else target.get_battle_center()
	var arrived: bool = actor.get_battle_center().distance_to(point)<8.0 if effect=="evade" else _distance(actor,target)<=reach
	var moved := 0.0
	if not arrived and delta>0.0:
		var budget := minf(float(job.remaining),delta*150.0*actor.get_movement_slow_multiplier())
		if job.straight:
			var start: Vector2 = actor.get_battle_center()
			var direction := (point-start).normalized()
			while budget>0.01:
				var step := minf(3.0,budget)
				var next: Vector2 = actor.get_battle_center()+direction*step
				if not UnitNavigation.can_occupy_position(actor,next) or not UnitNavigation.teleport_unit(actor,next,false): break
				budget -= step
			moved = start.distance_to(actor.get_battle_center())
		else: moved = UnitNavigation.move_actor_towards_point(actor,point,budget)
		job.remaining = maxf(0.0,float(job.remaining)-moved)
		arrived = actor.get_battle_center().distance_to(point)<8.0 if effect=="evade" else _distance(actor,target)<=reach
		if moved>0.01: _movement_visual(actor,s,actor.get_battle_center(),moved,point-actor.get_battle_center())
	if effect=="rhino":
		for victim in _opponents(actor,70.0):
			if job.seen.size()>=3 or job.seen.has(victim.get_instance_id()): continue
			if (Vector2(job.point)-Vector2(job.context.origin)).normalized().dot((victim.get_battle_center()-actor.get_battle_center()).normalized())<.0: continue
			job.seen[victim.get_instance_id()] = true
			_damage(actor,victim,float(job.context.damage)*1.55,"physical",job.context)
			var counters = victim.get_enemy_counters()
			if counters and counters.has_method("try_interrupt"): counters.try_interrupt(victim,actor)
			if victim.stats.is_boss: _slow(victim,0.0,.12,1.5,"rhino",actor)
			else: _brief_stop(victim,.35,actor)
	if not arrived and elapsed<float(job.until) and float(job.remaining)>0.01 and (delta<=0.0 or moved>0.01): return
	s.erase("move_job"); actor.effects.buffs.erase("animal_skill_moving")
	if effect=="rhino":
		if not job.seen.is_empty():
			actor.skin.release_cast_pose()
			_notify(actor,"on_skill_complete",job.context)
			_on_skill_complete(actor,job.context)
		else: cancel_skill_visual(actor,job.context)
		return
	if effect=="evade" or not arrived:
		cancel_skill_visual(actor,job.context)
		return
	var context: Dictionary = job.context
	match effect:
		"corgi":
			s.used.watch = int(s.used.get("watch",0))+1
			if target.effects.strongest("control_immune")<=0.0:
				target.set_meta("animal_taunt",{"actor":weakref(actor),"until":elapsed+2.0,"one":true})
				_metadata_visual(actor,target,"animal_taunt","taunt",2.0)
			return
		"kangaroo":
			if not _can_rescue(target):
				cancel_skill_visual(actor,context)
				return
			_heal(actor,target,_flat(actor,12.0),context)
			if not target.get_meta("animal_rescued",false):
				var retreat := _retreat_point(target,96.0)
				if retreat!=Vector2.INF and UnitNavigation.teleport_unit(target,retreat):
					target.set_meta("animal_rescued",true); _one_protection(target,.25,actor)
					_visual(actor,"movement",{"target":target,"key":"charge","position":retreat,"follow":false,"duration":.24})
		"snow_leopard":
			_damage(actor,target,float(context.damage)*(1.8+.3*(actor.stats.tier-1)),"physical",context)
			s.snow_target = weakref(target)
			actor.skin.release_cast_pose()
		"black_cat":
			s.used.transfer_hunt = false
			_damage(actor,target,float(context.damage)*(1.8+.3*(actor.stats.tier-1))*(1.35 if target.stats.get_health_percentage()<.4 else 1.0)*(1.0+float(context.get("pounce_bonus",0.0))),"physical",context)
			actor.skin.release_cast_pose()
	_notify(actor,"on_skill_complete",context)
	_on_skill_complete(actor,context)

func _retreat_point(actor: Node, distance: float) -> Vector2:
	for sample in 12:
		var point: Vector2 = actor.get_battle_center()+Vector2.DOWN.rotated((sample-6)*PI/18.0)*distance
		if UnitNavigation.can_occupy_position(actor,point): return point
	return Vector2.INF

func _straight_charge_reachable(actor: Node, target: Node, limit: float, reach: float) -> bool:
	var delta: Vector2 = target.get_battle_center()-actor.get_battle_center()
	var travel := maxf(0.0,delta.length()-reach)
	if travel>limit: return false
	if travel<0.01: return true
	var steps := maxi(1,ceili(travel/6.0))
	for index in steps:
		var point: Vector2 = actor.get_battle_center()+delta.normalized()*travel*(index+1)/steps
		if not UnitNavigation.can_occupy_position(actor,point): return false
	return true

func _cleanse(target: Node, seal: bool, one: bool, source: Node = null) -> bool:
	var keys: Array = []
	for key in target.effects.debuffs:
		if key in ["enemy_slow","enemy_sunder","enemy_blight"] or seal and key=="enemy_seal": keys.append(key)
	keys.sort_custom(func(a,b):return target.effects.debuffs[a].time>target.effects.debuffs[b].time)
	for key in keys.slice(0,1 if one else keys.size()): target.effects.remove_debuff(key)
	if not keys.is_empty(): _visual(source,"cleanse",{"target":target,"key":"cleanse"})
	if seal and _act(target): target.unit_ai.enabled = true
	return not keys.is_empty()

func _has_cleanse(target: Node, seal: bool) -> bool:
	return _cleanse_priority(target,seal)>0

func _cleanse_priority(target: Node, seal: bool) -> int:
	if seal and target.effects.strongest("enemy_seal")>0.0: return 2
	return 1 if target.effects.debuffs.has("enemy_slow") or target.effects.debuffs.has("enemy_sunder") or target.effects.debuffs.has("enemy_blight") else 0




func _is_support(target: Node) -> bool:
	var rules: Dictionary = preload("res://data/enemies/enemy_counter_rules.gd").for_stats(target.stats)
	return rules.has("heal") or rules.has("shield") or rules.has("ward") or rules.has("rally") or rules.has("summon") or (rules.get("actions",[]) as Array).any(func(x):return str(x.get("kind","")) in ["mend","ward","rally","summon","soul_link","damage_boost"])

func _prey(actor: Node, candidates: Array) -> Node:
	var s := _state(actor)
	if s.is_empty(): return null
	var target = _ref(s.get("prey",null))
	if _live(target) and candidates.has(target) and _prey_reachable(actor,target): return target
	s.erase("prey")
	var legal := candidates.filter(func(x):return _live(x) and x.stats.team!=actor.stats.team and _distance(actor,x)<=320.0)
	legal.sort_custom(func(a,b):
		if a.stats.get_max_health()!=b.stats.get_max_health(): return a.stats.get_max_health()>b.stats.get_max_health()
		if a.stats.is_boss!=b.stats.is_boss: return a.stats.is_boss
		return _distance(actor,a)<_distance(actor,b))
	for candidate in legal:
		if _prey_reachable(actor,candidate): s.prey = weakref(candidate); return candidate
	return null

func _prey_reachable(actor: Node, target: Node) -> bool:
	if actor.detect_range.is_unit_in_range(target,actor.global_position): return true
	if not UnitNavigation.is_ready(): return false
	var candidate: Array[BattleUnit] = [target]
	return UnitNavigation.find_reachable_target(actor,candidate)==target

func _interrupt_priority(target: Node) -> int:
	if target.effects.strongest("enemy_channeling")>0.0: return 3 if target.stats.is_boss else 2
	var counters = target.get_enemy_counters()
	if counters and not target.stats.is_boss:
		for entry: Dictionary in counters.pending:
			if _ref(entry.get("actor",null))==target and str(entry.kind) in ["volley","pull","rally"]: return 1
	return 0

func _can_rescue(target: Node) -> bool:
	return _live(target) and target.effects.strongest("enemy_buried")<=0.0 and not target.get_meta("enemy_boss_coffin",false) and not target.get_meta("boss_bound",false) and not target.get_meta("boss_no_rescue",false)

func _current(actor: Node, radius: float) -> Node:
	var current = actor.target_finder.target
	if _live(current) and current.stats.team!=actor.stats.team and _distance(actor,current)<=radius: return current
	var candidates := _opponents(actor,radius)
	return candidates[0] if not candidates.is_empty() else null

func _opponents(actor: Node, radius: float) -> Array:
	return _around(actor.get_battle_center(),radius,enemies if actor.stats.team==UnitStats.Team.PLAYER else allies,999)

func _friends(actor: Node, radius: float, injured: bool) -> Array:
	var candidates := _around(actor.get_battle_center(),radius,allies,999).filter(func(x):return not injured or x.stats.health<x.stats.get_max_health())
	candidates.sort_custom(func(a,b):return _stable_less(a,b) if is_equal_approx(a.stats.get_health_percentage(),b.stats.get_health_percentage()) else a.stats.get_health_percentage()<b.stats.get_health_percentage())
	return candidates

func _self_and_friends(actor: Node, radius: float, count: int, injured := false, melee := false) -> Array:
	var candidates := _friends(actor,radius,injured).filter(func(x):return x!=actor and (not melee or x.stats.is_melee())).slice(0,count)
	if not injured or actor.stats.health<actor.stats.get_max_health(): candidates.push_front(actor)
	return candidates

func _nearest_ally(actor: Node, ranged: bool) -> Node:
	var candidates := _around(actor.get_battle_center(),9999.0,allies,999,actor).filter(func(x):return not ranged or not x.stats.is_melee())
	return candidates[0] if not candidates.is_empty() else null

func _around(point: Vector2, radius: float, pool: Array, count: int, excluded: Node = null) -> Array:
	var candidates := pool.filter(func(x):return x!=excluded and _live(x) and x.get_battle_center().distance_to(point)<=radius)
	candidates.sort_custom(func(a,b):return _stable_less(a,b) if is_equal_approx(a.get_battle_center().distance_squared_to(point),b.get_battle_center().distance_squared_to(point)) else a.get_battle_center().distance_squared_to(point)<b.get_battle_center().distance_squared_to(point))
	return candidates.slice(0,count)

func _cone(actor: Node, target: Node, radius: float, count: int) -> Array:
	var direction: Vector2 = (target.get_battle_center()-actor.get_battle_center()).normalized()
	return _opponents(actor,radius).filter(func(x):return direction.dot((x.get_battle_center()-actor.get_battle_center()).normalized())>=.35).slice(0,count)

func _line(actor: Node, target: Node, length: float, count: int) -> Array:
	var origin: Vector2 = actor.get_battle_center()
	var direction: Vector2 = (target.get_battle_center()-origin).normalized()
	return _opponents(actor,length).filter(func(x):
		var delta: Vector2 = x.get_battle_center()-origin
		return delta.dot(direction)>=0.0 and absf(delta.cross(direction))<=30.0+x.stats.get_body_radius()).slice(0,count)

func _visual(actor: Node, event: String, context: Dictionary) -> void:
	if not is_instance_valid(actor): return
	visual_event_emitted.emit(actor,event,context)

func _skill_link(actor: Node, target: Node, from: Vector2, to: Vector2, context: Dictionary = {}, points: Array = []) -> void:
	if not is_instance_valid(actor) or not is_instance_valid(target): return
	if str(PIXEL_FX.catalog_for(actor).get("skill_projectile","")).is_empty(): return
	# These are accepted-packet snapshots. They never schedule another hit,
	# choose a target, create a gameplay projectile, or change flight timing.
	var packet := {"target":target,"key":"skill_projectile","from":from,"to":to,"duration":.16,"follow":false,"cast_id":context.get("cast_id",0)}
	if not points.is_empty(): packet["points"] = points.duplicate()
	_visual(actor,"skill_link",packet)

func _release_visual(actor: Node, target: Node, context: Dictionary, opacity := 1.0) -> void:
	var point: Vector2 = context.get("point",target.get_battle_center()) if _id(actor)=="blue_whale" else target.get_battle_center()
	_visual(actor,"cast_resolve",{"target":target,"key":"skill_release","token":_cast_token(actor,context),"cast_id":context.get("cast_id",0),"aim":point-actor.get_battle_center(),"opacity":opacity})

func _dim_cast_visual(actor: Node) -> void:
	for token: String in _visual_casts:
		var cast: Dictionary = _visual_casts[token]
		if _ref(cast.actor)!=actor: continue
		var context: Dictionary = cast.context
		var remaining := float(context.started)+float(context.cast_time)-elapsed
		if remaining<=0.0: continue
		var target = _ref(context.get("target",null))
		_visual(actor,"cast_start",{"target":actor,"key":"cast_windup","token":token,"duration":remaining,"opacity":.55,"aim":target.get_battle_center()-actor.get_battle_center() if _live(target) else Vector2.RIGHT})

func _cast_token(actor: Node, context: Dictionary) -> String:
	return "cast:%d:%d" % [actor.get_instance_id() if is_instance_valid(actor) else 0,int(context.get("cast_id",0))]

func cancel_skill_visual(actor: Node, context: Dictionary) -> void:
	if context.is_empty() or context.get("visual_cancelled",false): return
	context["visual_cancelled"] = true
	var token := _cast_token(actor,context)
	_visual_casts.erase(token)
	_visual(actor,"cancel",{"token":token,"cast_id":context.get("cast_id",0)})
	if is_instance_valid(actor) and is_instance_valid(actor.skin): actor.skin.cancel_cast()

func _effect_token(target: Node, bucket: String, key: String) -> String:
	return "animal_status:%d:%s:%s" % [target.get_instance_id(),bucket,key]

func _effect_visual(actor: Node, target: Node, bucket: String, key: String, visual: String, stacks := 0) -> void:
	if not _live(actor) or not _live(target): return
	var collection: Dictionary = target.effects.get(bucket)
	if not collection.has(key): return
	# Immunity can reject control while preserving an older dictionary entry.
	if visual in ["slow","disarm","silence","taunt"] and target.effects.strongest("control_immune")>0.0: return
	var remaining := float(collection[key].get("time",0.0))
	if remaining<=0.0: return
	var token := _effect_token(target,bucket,key)
	var packet := {"target":target,"key":visual,"token":token,"duration":remaining,"stacks":stacks,"follow":true,"loop":true,"essential":true}
	_track_visual(actor,target,token,{"bucket":bucket,"effect_key":key,"context":packet,"event":"shield" if bucket=="shields" else "status"})
	_visual(actor,"shield" if bucket=="shields" else "status",packet)

func _refresh_visual_stacks(target: Node, bucket: String, key: String, stacks: int) -> void:
	var token := _effect_token(target,bucket,key)
	var entry: Dictionary = _visual_effects.get(token,{})
	if not entry.is_empty(): _effect_visual(_ref(entry.actor),target,bucket,key,str(entry.context.key),stacks)

func _metadata_visual(actor: Node, target: Node, key: String, visual: String, duration: float) -> void:
	if not _live(actor) or not _live(target) or not target.has_meta(key): return
	var token := _effect_token(target,"meta",key)
	var packet := {"target":target,"key":visual,"token":token,"duration":duration,"follow":true,"loop":true,"essential":true}
	_track_visual(actor,target,token,{"bucket":"meta","effect_key":key,"context":packet,"event":"status"})
	_visual(actor,"status",packet)

func _track_visual(actor: Node, target: Node, token: String, entry: Dictionary) -> void:
	if _visual_effects.has(token) and (_ref(_visual_effects[token].actor)!=actor or _ref(_visual_effects[token].target)!=target): _end_visual(token)
	entry["actor"] = weakref(actor)
	entry["target"] = weakref(target)
	_visual_effects[token] = entry

func _job_visual(actor: Node, target: Node, job: Dictionary, event: String, key: String, duration: float, options: Dictionary = {}) -> void:
	if not _live(actor) or not _live(target): return
	_visual_sequence += 1
	var token := "animal_job:%d:%d" % [actor.get_instance_id(),_visual_sequence]
	job["visual_token"] = token
	var packet := {"target":target,"key":key,"token":token,"duration":duration,"follow":true,"loop":true,"essential":true}
	packet.merge(options,true)
	_track_visual(actor,target,token,{"bucket":"job","job":job,"context":packet,"event":event})
	_visual(actor,event,packet)

func _end_job_visual(job: Dictionary) -> void:
	_end_visual(str(job.get("visual_token","")))

func _end_visual(token: String) -> void:
	var entry: Dictionary = _visual_effects.get(token,{})
	if entry.is_empty(): return
	_visual_effects.erase(token)
	_visual(_ref(entry.actor),"zone_end" if entry.event=="zone" else "status_end",{"token":token})

func _tick_visuals() -> void:
	for token: String in _visual_casts.keys():
		var cast: Dictionary = _visual_casts[token]
		if not _act(_ref(cast.actor)):
			cancel_skill_visual(_ref(cast.actor),cast.context)
			_visual_casts.erase(token)
	for token: String in _visual_effects.keys():
		var entry: Dictionary = _visual_effects[token]
		var actor = _ref(entry.actor)
		var target = _ref(entry.target)
		if not _live(actor) or not _live(target):
			_end_visual(token)
			continue
		var present := true
		match str(entry.bucket):
			"meta":
				var meta: Dictionary = target.get_meta(str(entry.effect_key),{})
				present = not meta.is_empty() and elapsed<float(meta.get("until",0.0))
			"job":
				var job: Dictionary = entry.job
				present = _jobs.has(job)
				if job.kind=="hot":
					present = present and target.stats.get_health_percentage()<float(job.threshold) and (float(job.radius)<=0.0 or (_within_eight(actor,target) if job.key=="nurse" else _distance(actor,target)<=float(job.radius)))
			"state": present = float(entry.expires)>elapsed
			_:
				var collection: Dictionary = target.effects.get(str(entry.bucket))
				present = collection.has(entry.effect_key) and float(collection.get(entry.effect_key,{}).get("time",0.0))>0.0
		if not present: _end_visual(token)

func _mark_visual(actor: Node, target: Node, key: String, present: bool, until := -1.0, stacks := 1, visual := "mark") -> void:
	var token := _effect_token(actor,"state",key)
	if not present or not _live(target) or (until>=0.0 and until<=elapsed):
		_end_visual(token)
		return
	var old: Dictionary = _visual_effects.get(token,{})
	var expires := until if until>=0.0 else elapsed+120.0
	if not old.is_empty() and _ref(old.target)==target and int(old.context.get("stacks",0))==stacks:
		if (until<0.0 and float(old.expires)>elapsed+1.0) or is_equal_approx(float(old.expires),expires): return
	var packet := {"target":target,"key":visual,"token":token,"duration":maxf(.01,expires-elapsed),"follow":true,"loop":true,"essential":true,"stacks":stacks}
	_track_visual(actor,target,token,{"bucket":"state","expires":expires,"context":packet,"event":"stack"})
	_visual(actor,"stack",packet)

func _sync_passive_visuals(actor: Node, s: Dictionary) -> void:
	if not _live(actor) or s.is_empty(): return
	match _id(actor):
		"beagle": _mark_visual(actor,actor,"break_ready",s.used.get("break_ready",false))
		"red_panda": _mark_visual(actor,actor,"riposte",s.used.get("riposte",false))
		"zebra": _mark_visual(actor,actor,"run_ready",s.used.get("run_ready",false))
		"lop_rabbit": _mark_visual(actor,actor,"nursing",s.used.get("nursing",false))
		"cow": _mark_visual(actor,actor,"milk",s.used.get("milk",false))
		"macaque": _mark_visual(actor,actor,"combo",int(s.same_hits)>0,float(s.last_hit)+4.0,mini(5,int(s.same_hits)),"stack")
		"calico_cat":
			_mark_visual(actor,actor,"combo",int(s.same_hits)%4>0,float(s.last_hit)+4.0,int(s.same_hits)%4,"stack")
			_mark_visual(actor,_ref(s.get("flower_target",null)),"flower",int(s.get("flower_hits",0))>0,float(s.get("flower_until",0.0)),int(s.get("flower_hits",0)))
		"tiger":
			_mark_visual(actor,_ref(s.get("prey",null)),"prey",true)
			_mark_visual(actor,_ref(s.get("prey",null)),"fangs",int(s.get("fangs",0))>0,float(s.get("fang_until",0.0)),int(s.get("fangs",0)),"stack")
		"husky": _mark_visual(actor,_ref(s.get("tracked",null)),"tracked",true,float(s.get("track_until",0.0)))
		"lion": _mark_visual(actor,_ref(s.get("command_target",null)),"command",not s.used.get("lion_break",false))
		"snow_leopard": _mark_visual(actor,_ref(s.get("snow_target",null)),"landing",true)
		"raccoon", "ostrich": _mark_visual(actor,actor,"reserve",_live(_ref(s.get("reserve_target",null))) and actor.stats.mana>=actor.stats.max_mana,-1.0,1,"charge")

func _movement_visual(actor: Node, s: Dictionary, point: Vector2, moved: float, aim := Vector2.ZERO) -> void:
	if moved<=0.01 or elapsed<float(s.get("visual_next_trail",0.0)): return
	s["visual_next_trail"] = elapsed+.12
	_visual(actor,"movement",{"target":actor,"key":"charge","position":point,"aim":aim if not aim.is_zero_approx() else point-Vector2(s.get("visual_last_point",point-Vector2.RIGHT)),"follow":false,"duration":.24})
	s["visual_last_point"] = point

func _notify(actor: Node, method: String, packet: Dictionary) -> void:
	if method=="on_skill_start":
		var token := _cast_token(actor,packet)
		_visual_casts[token] = {"actor":weakref(actor),"context":packet}
		var target = _ref(packet.get("target",null))
		_visual(actor,"cast_start",{"target":actor,"key":"cast_windup","duration":float(packet.get("cast_time",.28)),"token":token,"cast_id":packet.get("cast_id",0),"aim":target.get_battle_center()-actor.get_battle_center() if _live(target) else Vector2.RIGHT})
	elif method=="on_skill_complete":
		_visual_casts.erase(_cast_token(actor,packet))
		_visual(actor,"skill_end",{"token":_cast_token(actor,packet),"cast_id":packet.get("cast_id",0)})
	var synergy = actor.get_synergy()
	if synergy and synergy.has_method(method): synergy.call(method,actor,packet)

func _cooldown(s: Dictionary, key: String, cooldown: float, commit := true) -> bool:
	if s.is_empty() or elapsed<float(s.ready.get(key,0.0)): return false
	if commit: s.ready[key] = elapsed+cooldown
	return true

func _state(actor) -> Dictionary:
	return states.get(actor.get_instance_id(),{}) if is_instance_valid(actor) else {}

func _partner(s: Dictionary) -> Node:
	return _ref(s.get("partner",null))

func _ref(value) -> Node:
	return value.get_ref() if value is WeakRef else value if is_instance_valid(value) and value is Node else null

func _id(actor: Node) -> String:
	return actor.stats.get_unit_id() if is_instance_valid(actor) else ""

func _ad(actor: Node) -> float:
	if not is_instance_valid(actor): return 0.0
	# Magic skills scale once with AP in _damage; AD bonuses never enter this base.
	if actor.stats.uses_magic_attack(): return actor.stats.get_magic_skill_base()
	return actor.get_attack_power()

func _power(actor: Node) -> float:
	return maxf(0.0,actor.modifier_handler.get_modified_value(actor.stats.get_ability_power(),Modifier.Type.UNIT_AP))

func _flat(actor: Node, base: float) -> float:
	return base*(1.0+.55*(actor.stats.tier-1))*(.65+.35*actor.stats.gold_cost)

func _distance(left: Node, right: Node) -> float:
	return left.get_battle_center().distance_to(right.get_battle_center())

func _temporary(actor: Node) -> bool:
	return actor.get_meta("enemy_counter_spirit",false) or actor.get_meta("temporary_unit",false) or actor.get_meta("enemy_repeated_product",false)

func _spirit_or_shadow(actor: Node) -> bool:
	return actor.get_meta("enemy_counter_spirit",false) or actor.has_meta("enemy_shadow_skill") or str(actor.get_meta("enemy_product_kind",""))=="prison_shadow"

func _normal(source: Dictionary) -> bool:
	return source.get("normal_attack",false) and not source.has("companion_link") and not source.get("animal_proc",false) and not source.get("reflection",false)

func _original(source: Dictionary) -> bool:
	return _normal(source) and not source.get("extra_attack",false)

func _direct(source: Dictionary) -> bool:
	return not source.get("reflection",false) and not source.get("transfer",false) and not source.get("dot",false) and not source.has("companion_link") and source.get("team",-1)==UnitStats.Team.ENEMY

func _act(actor) -> bool:
	return _live(actor) and actor.can_act()

func _survived(actor) -> bool:
	return is_instance_valid(actor) and not actor.is_dying and actor.stats.health>0

func _live(actor) -> bool:
	return _survived(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and not actor.combat_finished

func _stable_less(a: Node, b: Node) -> bool:
	if is_equal_approx(a.global_position.y,b.global_position.y): return a.get_instance_id()<b.get_instance_id() if is_equal_approx(a.global_position.x,b.global_position.x) else a.global_position.x<b.global_position.x
	return a.global_position.y<b.global_position.y

func stop() -> void:
	active = false
	for token: String in _visual_effects.keys(): _end_visual(token)
	for cast: Dictionary in _visual_casts.values(): cancel_skill_visual(_ref(cast.actor),cast.context)
	# A released movement skill is no longer a pending windup. Its body hold
	# still needs cancellation when the battle/service ends before arrival.
	for state: Dictionary in states.values():
		if state.has("move_job"): cancel_skill_visual(_ref(state.actor),state.move_job.context)
		if state.get("shell_body",false):
			var shell_actor = _ref(state.actor)
			if is_instance_valid(shell_actor): shell_actor.skin.cancel_cast()
	_visual_effects.clear(); _visual_casts.clear()
	for actor in allies+enemies:
		if is_instance_valid(actor): _visual(actor,"battle_end",{})
	_utilities.stop()
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.died.is_connected(_on_enemy_died): enemy.died.disconnect(_on_enemy_died)
	for actor in allies+enemies:
		if is_instance_valid(actor) and actor.has_meta("animal_passive_combat") and _ref(actor.get_meta("animal_passive_combat"))==self: actor.remove_meta("animal_passive_combat")
	states.clear(); _jobs.clear(); _seen_deaths.clear(); _seen_hits.clear(); allies.clear(); enemies.clear()

func _exit_tree() -> void:
	stop()

func get_copyable_skill(id: String) -> Dictionary:
	if id in ["raccoon","ragdoll","meerkat","lion","golden_monkey"]: return {}
	var skill: Dictionary = RULES.get_entry(id).get("active_skill",{}).duplicate(true)
	if skill.is_empty(): return {}
	var category := "damage"
	if id in ["rabbit","deer","capybara","dolphin","manatee","cow","red_crowned_crane","kangaroo"]: category = "heal"
	elif id in ["beaver","brown_bear","polar_bear"]: category = "shield"
	elif id in ["parrot","crab","koala","rhino"]: category = "control"
	skill["copy_category"] = category
	return skill

func cast_shadow_skill(shadow: Node, skill: Dictionary, power: float) -> bool:
	if not _live(shadow) or skill.is_empty(): return false
	var radius := float(skill.get("range",192.0))
	var targets := _around(shadow.get_battle_center(),radius,allies,1)
	var source: Dictionary = shadow.combat_source()
	source.merge({"normal_attack":false,"enemy_shadow_skill":true,"no_mana":true},true)
	match str(skill.get("copy_category","damage")):
		"heal": shadow.heal(shadow.stats.get_max_health()*.18*power,source)
		"shield": shadow.effects.add_shield("enemy_shadow_guard",roundi(shadow.stats.get_max_health()*.25*power),3.0,shadow)
		"control":
			if not targets.is_empty(): targets[0].effects.add_debuff("enemy_shadow_slow",{"attack_slow":.20*power},2.0)
		_:
			if not targets.is_empty(): source["damage_kind"] = "magic"; targets[0]._on_hurt(_ad(shadow)*1.8*power,source)
	return true
