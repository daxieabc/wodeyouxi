extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual melee impact and native chase-distance charge. No playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_zebra_qa"), "isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	root.get_node("PlayerStats").hero_id = "warrior"
	root.get_node("UnitNavigation").walkable_bounds = Rect2(0,0,1200,1000)
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_charge(tier,direction)
			if baseline: break
		if baseline: break
	for tier in [1,2,3]:
		await verify_charge_guards(tier)
	check(coverage.size()==(2 if baseline else 48), "full native attack and passive coverage")
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/zebra_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify({"animal":"zebra","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()},"\t"))
	finish()

func make_unit(id: String, at: Vector2, enemy := false):
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate(true)
	unit.stats.team = 1 if enemy else 0
	if enemy:
		unit.stats.max_health.assign([1000,1000,1000])
		unit.stats.armor = 0
		unit.stats.magic_resist = 0
	root.add_child(unit)
	unit.stats.health = unit.stats.get_max_health()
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
	if node.get_script()==FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int, direction_index: int) -> Array:
	actor = make_unit("zebra",Vector2(400,450))
	actor.stats.tier = tier
	actor.stats.health = actor.stats.get_max_health()
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts+=1)
	var enemy = make_unit("zebra",Vector2.ZERO,true)
	var contact: float = actor.stats.get_attack_radius()+enemy.stats.get_body_radius()-2.0
	enemy.position = actor.get_battle_center()+aim*contact-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"key":context.get("key",""),"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"zebra_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"native physical melee, passive-only")
	check(actor.stats.get_attack_damage()==[7,11,19][tier-1] and actor.stats.get_max_health()==[40,72,126][tier-1],"native tier attack and health retained")
	if not baseline:
		var clip := StringName("attack_"+direction)
		check(actor.skin.sprite_frames.get_frame_count(clip)==8,"eight reviewed attack poses")
		check(actor.skin.sprite_frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"current reviewed attack atlas")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop(); service.queue_free(); actor.queue_free(); enemy.queue_free()
	await process_frame
	await process_frame

func strike(enemy: Node, aim: Vector2, direction: String, expected: int) -> Dictionary:
	receipts.clear(); events.clear(); emitted.clear(); impacts=0
	var before: int=enemy.stats.health
	var state=load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var seen := {}
	var on_frame := func():
		if not baseline and actor.skin.current_action==&"attack" and actor.skin.frame<4:
			seen[actor.skin.frame]=true
			check(enemy.stats.health==before and not emitted.has("impact"),"no damage or FX before reviewed contact")
	actor.skin.frame_changed.connect(on_frame)
	actor.skin.play_action(&"attack",aim,.28); on_frame.call()
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(on_frame); state.exit()
	if not baseline:check(seen.size()==4,"all four windup frames observed")
	var releases:=receipts.filter(func(r):return r.kind=="release")
	var hits:=receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="short_thrust" and releases[0].facing==direction,"one short directional forehoof thrust")
	check(hits.size()==1 and hits[0].family=="blunt_hit" and hits[0].target==enemy.get_instance_id(),"one ordinary recipient-owned blunt hit")
	if not baseline:check(releases.all(func(r):return r.frame==4 and r.clip=="attack_"+direction),"current body contact4 owns release")
	check(before-enemy.stats.health==expected and impacts==1,"one body impact with exact native damage packets")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no projectile or duplicate legacy attack")
	return {"damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true),"events":events.duplicate(true)}

func verify_attack(tier: int, direction_index: int) -> void:
	var f:=setup(tier,direction_index);var enemy:Node=f[0]
	await process_frame;node_added.connect(observe)
	var pos:Vector2=enemy.position
	var result:=await strike(enemy,f[1],f[2],roundi(actor.get_basic_attack_damage()))
	check(enemy.position.is_equal_approx(pos),"ordinary forehoof hit does not invent displacement")
	check(not events.any(func(e):return e.event in ["passive_hit","movement","stack"]),"uncharged hit emits no empowered effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_charge(tier: int, direction_index: int) -> void:
	var f:=setup(tier,direction_index);var enemy:Node=f[0];var aim:Vector2=f[1]
	await process_frame;node_added.connect(observe)
	# Controlled position samples isolate the native distance gate. The separate
	# formal-flow check exercises real navigation-driven chase through a room.
	enemy.position+=aim*80.0
	actor.unit_ai.fsm.change_state(load("res://scenes/battle_unit/ai/chase_state.gd").new(actor))
	for i in 5:
		actor.position+=aim*16.0
		actor.skin.play_action(&"walk",aim)
		service.tick(.13)
		if i<4:check(not service._state(actor).used.get("run_ready",false),"below80px cannot reserve charge")
	check(service._state(actor).used.get("run_ready",false),"80px chase travel reserves exactly one empowered attack")
	var trails:=receipts.filter(func(r):return r.kind=="movement")
	var ready:=receipts.filter(func(r):return r.kind=="stack")
	check(trails.size()==5 and trails.all(func(r):return r.family=="charge_sign" and r.target==actor.get_instance_id()),"each real chase segment owns separate finite charge trail")
	check(ready.size()==1 and ready[0].family=="charge_sign" and ready[0].target==actor.get_instance_id(),"one ready marker bound to zebra")
	var charge_events:=events.duplicate(true)
	actor.unit_ai.fsm.change_state(null)
	var origin:Vector2=enemy.position;var actor_origin:Vector2=actor.position
	var extra:=roundi(actor.stats.get_attack_damage()*(1.0+.2*(tier-1)))
	var total:=roundi(actor.get_basic_attack_damage())+extra
	var result:=await strike(enemy,aim,f[2],total)
	check(enemy.position.is_equal_approx(origin) and actor.position.is_equal_approx(actor_origin),"native empowered hoof does not teleport either actor")
	var procs:=receipts.filter(func(r):return r.kind=="passive_hit")
	check(procs.size()==1 and procs[0].family=="landing_dust" and procs[0].target==enemy.get_instance_id(),"accepted extra physical packet owns one recipient dust effect")
	if not baseline:check(procs[0].frame==4 and procs[0].clip=="attack_"+f[2],"empowered effect uses actual current body contact4")
	check(not service._state(actor).used.get("run_ready",true) and is_zero_approx(service._state(actor).distance),"accepted hit consumes charge and resets distance")
	service.tick(.01);await process_frame
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.kind=="stack" and e.source_id==actor.get_instance_id() and not e.is_queued_for_deletion()).is_empty(),"consumption clears bound ready marker")
	check(events.any(func(e):return e.event=="status_end"),"native ready expiry event observed")
	await strike(enemy,aim,f[2],roundi(actor.get_basic_attack_damage()))
	check(not events.any(func(e):return e.event=="passive_hit"),"charge cannot be spent a second time")
	check(not service.can_start_skill(actor),"passive zebra adds no invented active spell")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_charge","bonus_damage":extra,"required_distance":80,"charge_events":charge_events,"first_hit":result})
	await cleanup(enemy)

func verify_charge_guards(tier: int) -> void:
	var f:=setup(tier,0);var enemy:Node=f[0]
	await process_frame;node_added.connect(observe)
	actor.unit_ai.fsm.change_state(load("res://scenes/battle_unit/ai/chase_state.gd").new(actor))
	for i in 5:service.tick(.13)
	check(is_zero_approx(service._state(actor).distance) and not events.any(func(e):return e.event in ["movement","stack"]),"stationary chase cannot invent travel or charge")
	actor.unit_ai.fsm.change_state(null)
	for i in 5:
		actor.position.x+=16.0;service.tick(.13)
	check(is_zero_approx(service._state(actor).distance),"non-chase relocation cannot charge")
	actor.unit_ai.fsm.change_state(load("res://scenes/battle_unit/ai/chase_state.gd").new(actor));actor.position.x+=64.0;service.tick(.13)
	check(is_zero_approx(service._state(actor).distance) and not service._state(actor).used.get("run_ready",false),"large teleport sample cannot charge")
	for i in 10:
		actor.position.x+=16.0;service.tick(.13)
	check(is_equal_approx(service._state(actor).distance,96.0) and service._state(actor).used.get("run_ready",false),"native distance capped at96 with one reserved charge")
	check(receipts.filter(func(r):return r.kind=="stack").size()==1,"longer travel does not duplicate ready marker")
	actor.unit_ai.fsm.change_state(null)
	await cleanup(enemy)
