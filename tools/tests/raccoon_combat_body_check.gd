extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real single-paw attack, reserved native cast and one-shot weakness; no invented extra skill.
## Real BattleUnit/AutoAttackState/native skill; never a playable alternative scene.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"),"isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_reserve(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48),"full attack and native reserved skill coverage")
	var report := {"animal":"raccoon","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/raccoon_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func make_unit(id: String, at: Vector2, enemy := false):
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate(true)
	unit.stats.team = 1 if enemy else 0
	var caps: Array[int] = [1000,1000,1000]
	unit.stats.max_health = caps
	# Recipient health and resistance are controlled; animal AD/tier values are real.
	if enemy:
		unit.stats.armor = 0
		unit.stats.magic_resist = 0
	root.add_child(unit)
	unit.stats.health = 1000
	unit.position = at
	unit.add_to_group("enemy_units" if enemy else "player_units")
	unit.collision_layer = 0
	unit.hurt_box.collision_layer = 0
	unit.hurt_box.collision_mask = 0
	unit.unit_ai.set_physics_process(false)
	unit.effects.set_physics_process(false)
	return unit

func observe(node: Node) -> void:
	super.observe(node)
	# Accepted normal contact flashes are recipient-owned, whereas release/passive FX are caster-owned.
	if node.get_script()==FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("raccoon",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts+=1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*48.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"raccoon_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==70,"physical melee with native70mana reserved skill")
	check(actor.stats.get_attack_damage()==[8,14,23][tier-1],"real tier attack values retained")
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.get_frame_count(clip)==8,"all eight reviewed attack poses")
		check(frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"current reviewed attack atlas")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop(); service.queue_free(); actor.queue_free(); enemy.queue_free()
	await process_frame
	await process_frame

func strike(enemy: Node,aim: Vector2,direction: String,expected: int) -> Dictionary:
	receipts.clear(); emitted.clear(); impacts=0
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var before_contact := func():
		if actor.skin.current_action == &"attack" and actor.skin.frame < 4:
			check(enemy.stats.health == before, "no damage in any pre-contact body frame")
	actor.skin.frame_changed.connect(before_contact)
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(before_contact)
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="claw_swipe" and releases[0].facing==direction and releases[0].source==actor.get_instance_id(),"one directional short claw release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"claw release at current reviewed contact4")
	check(hits.size()==1 and hits[0].family=="hit_spark" and hits[0].target==enemy.get_instance_id(),"one accepted normal hit on actual victim")
	check(before-enemy.stats.health==expected and impacts==1,"one real attack signal and unchanged damage packet total")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no invented projectile or duplicate legacy effect")
	return {"damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)}

func verify_attack(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"real melee range")
	node_added.connect(observe)
	var result := await strike(enemy,f[1],f[2],[8,14,23][tier-1])
	check(not receipts.any(func(r):return r.kind=="passive_hit" or r.kind=="evade"),"ordinary attack never invents passive trigger")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_reserve(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node = f[0]
	await process_frame
	node_added.connect(observe)
	actor.stats.mana = actor.stats.max_mana
	check(not service.can_start_skill(actor),"full mana alone cannot fabricate a reserved hit target")
	var ordinary := await strike(enemy,f[1],f[2],[8,14,23][tier-1])
	check(service._ref(service._state(actor).get("reserve_target"))==enemy and service.can_start_skill(actor),"actual accepted full-mana hit reserves its actual recipient")
	await process_frame
	var marks := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.effect_key=="charge_sign" and not e.is_queued_for_deletion())
	check(marks.size()==1,"one native reserve charge mark")
	receipts.clear(); emitted.clear(); impacts=0
	var before: int = enemy.stats.health
	# CastState's deferred ability intentionally refuses disabled AI. Enable
	# the real actor, then remove its autonomous chase state for this component
	# fixture; the formal-flow test separately exercises AI-driven transitions.
	actor.unit_ai.enabled = true
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.set_process(false)
	var state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	await process_frame
	await process_frame
	check(actor.stats.mana==0 and actor.skin.current_action==&"cast","actual CastState consumes mana and starts native skill")
	check(str(actor.skin.animation)=="attack_"+str(f[2]),"native cast reuses current reviewed directional body")
	check(not service._state(actor).has("reserve_target"),"starting cast consumes reserved recipient once")
	await create_timer(.07).timeout
	check(enemy.stats.health==before and not emitted.has("skill_hit"),"native windup has no early damage or contact flash")
	await create_timer(.58).timeout
	state.exit()
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(hits.size()==1 and hits[0].family=="claw_swipe" and hits[0].source==actor.get_instance_id() and hits[0].target==enemy.get_instance_id(),"one owned claw skill contact on reserved victim")
	if hits.size()==1: check(hits[0].frame==4 and hits[0].action=="cast" and hits[0].clip=="attack_"+str(f[2]),"native skill timer connects to reviewed contact4")
	check(before-enemy.stats.health==[8,14,23][tier-1] and impacts==0,"100percent native AD bonus with no duplicate ordinary impact")
	check(is_equal_approx(enemy.effects.strongest("one_attack_weakness"),.28),"accepted skill applies native28percent one-attack weakness")
	var weak := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.target_id==enemy.get_instance_id() and e.effect_key=="weakness_sign" and not e.is_queued_for_deletion())
	check(weak.size()==1,"one weakness sign attached to the actual debuffed target")
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.effect_key=="charge_sign" and not e.is_queued_for_deletion()).is_empty(),"consumed reservation removes charge sign")
	check(not service.can_start_skill(actor),"native interval and consumed reservation prevent a second cast")
	var skill_receipts := receipts.duplicate(true)
	# Route actual accepted incoming packets through production damage/effect code.
	# Keep real raccoon armor; compute expected rounding after its resistance.
	var packet: Dictionary = enemy.combat_source()
	packet.merge({"damage_kind":"physical","normal_attack":false,"no_mana":true},true)
	actor._on_hurt(10.0,packet)
	check(is_equal_approx(enemy.effects.strongest("one_attack_weakness"),.28),"non-normal incoming damage cannot consume weakness")
	var factor := 100.0/(100.0+maxf(0.0,actor.get_resistance(false))) if root.get_node("PlayerStats").design_version=="expedition_v0.3" else 1.0
	packet["normal_attack"]=true
	var hp: int=actor.stats.health
	actor._on_hurt(100.0,packet)
	var weakened: int=hp-actor.stats.health
	check(weakened==roundi(72.0*factor) and not enemy.effects.debuffs.has("animal_one_attack"),"next normal packet is weakened exactly once")
	service._tick_visuals()
	await process_frame
	check(weak.all(func(e):return not is_instance_valid(e) or e.is_queued_for_deletion()),"consumed gameplay token removes weakness art")
	hp=actor.stats.health
	actor._on_hurt(100.0,packet)
	var following: int=hp-actor.stats.health
	check(following==roundi(100.0*factor),"following normal packet returns to unchanged damage")
	check(legacy_count==0 and get_nodes_in_group("battle_projectiles").is_empty(),"skill creates no legacy duplicate or projectile")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_reserve_skill","ordinary":ordinary,"skill_damage":before-enemy.stats.health,"receipts":skill_receipts,"weakness_first_damage":weakened,"following_damage":following,"events":events.duplicate(true)})
	await cleanup(enemy)
