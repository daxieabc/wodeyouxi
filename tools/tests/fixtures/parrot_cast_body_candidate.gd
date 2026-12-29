extends "res://tools/tests/crow_combat_body_check.gd"
## Shared setup for parrot_sound_link_check. Inherit the production battle fixture.
var visited := {}
var statuses: Array[Dictionary] = []
var native_state
var counter: Node

func create_unit(id: String, enemy := false) -> Node:
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate(true)
	unit.stats.team = STATS.Team.ENEMY if enemy else STATS.Team.PLAYER
	if enemy:
		var caps: Array[int] = [1000,1000,1000]
		unit.stats.max_health = caps
		unit.stats.armor = 0
		unit.stats.magic_resist = 0
	root.add_child(unit)
	unit.stats.health = unit.stats.get_max_health()
	unit.stats.mana = 0
	unit.add_to_group("enemy_units" if enemy else "player_units")
	unit.collision_layer = 0
	unit.hurt_box.collision_layer = 0
	unit.hurt_box.collision_mask = 0
	quiet(unit)
	return unit

func prepare() -> void:
	service.prepare_team([actor],foes,"parrot_native_qa:"+case_label)
	actor.target_finder.target = foes[0]

func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	if owner!=actor: return
	var target = context.get("target")
	var row := {"event":event,"simulation":service.elapsed,"cast_id":int(context.get("cast_id",0)),"target":target.get_instance_id() if is_instance_valid(target) else 0,"token":str(context.get("token","")),"duration":float(context.get("duration",0)),"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"key":str(context.get("key",""))}
	if event=="status" and is_instance_valid(target):
		row["initial_duration"] = float(target.effects.debuffs.get("animal_silence",{}).get("time",0))
		row["accepted_silenced"] = target.effects.strongest("silenced")
		row["position"] = target.get_battle_center()
		statuses.append(row.duplicate(true))
	events.append(row)

func status_fx() -> Array:
	return live_fx().filter(func(e):return e.source_id==actor.get_instance_id() and e.kind=="status" and e.effect_key=="silence_sign")

func cleanup() -> void:
	if is_instance_valid(actor):
		actor.unit_ai.enabled = false
		actor.unit_ai.fsm.change_state(null)
	if is_instance_valid(counter): counter.active=false; counter.queue_free()
	native_state = null
	await super.cleanup()

func enter_native_cast() -> void:
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.enabled = false
	# Quiet FSM processing preserves the controlled target; deferred _use_ability runs once.
	actor.unit_ai.set_process(false)
	actor.stats.mana = 70
	actor.unit_ai.enabled = true
	native_state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	actor.unit_ai.fsm.change_state(native_state)
	service.set_physics_process(true)

func install_counter(target: Node, boss_kind := "", protected := false) -> void:
	# Seed only the production queue state. No fake try_interrupt implementation.
	counter = load("res://custom_nodes/enemy_counter_combat.gd").new()
	root.add_child(counter)
	counter.set_physics_process(false)
	counter.active = true
	counter.elapsed = 10.0
	counter.observe_actor(target)
	if boss_kind.is_empty():
		# Match _begin_seal's complete queue entry; _draw also reads the target.
		counter.pending.append({"kind":"seal","actor":weakref(target),"target":weakref(actor),"time":counter.TELEGRAPH_SEAL,"duration":1.5})
	else:
		var boss = load("res://custom_nodes/enemy_boss_combat.gd").new()
		counter.add_child(boss)
		counter.boss_combat = boss
		boss.counter = counter
		boss.active = true
		boss.interrupt_protected_until = 12.5 if protected else 0.0
		boss.pending.append({"actor":weakref(target),"kind":boss_kind,"state":{"actor":weakref(target),"phase":"channel","recover_done":false}})
