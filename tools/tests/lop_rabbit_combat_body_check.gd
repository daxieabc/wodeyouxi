extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production magic melee and third-hit nursing. No active cast or playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0
var partners: Array[Node] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_lop_rabbit_qa"), "isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	root.get_node("PlayerStats").hero_id = "warrior"
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_nursing(tier,direction)
			if baseline: break
		if baseline: break
	for tier in [1,2,3]:
		await verify_range_and_cooldown(tier)
	check(coverage.size()==(2 if baseline else 48), "full native attack and passive coverage")
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/lop_rabbit_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify({"animal":"lop_rabbit","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()},"\t"))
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
	actor = make_unit("lop_rabbit",Vector2(400,450))
	actor.stats.tier = tier
	actor.stats.health = actor.stats.get_max_health()
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts+=1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	var contact: float = actor.stats.get_attack_radius()+enemy.stats.get_body_radius()-2.0
	enemy.position = actor.get_battle_center()+aim*contact-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"key":context.get("key",""),"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	partners.clear()
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"lop_rabbit_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"native magic melee, passive-only")
	check(actor.stats.get_attack_damage()==0 and actor.stats.get_max_health()==[38,68,119][tier-1],"native tier attack and health retained")
	if not baseline:
		var clip := StringName("attack_"+direction)
		check(actor.skin.sprite_frames.get_frame_count(clip)==8,"eight reviewed attack poses")
		check(actor.skin.sprite_frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"current reviewed attack atlas")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop(); service.queue_free(); actor.queue_free(); enemy.queue_free()
	for partner in partners: partner.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"actual melee range")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var before_contact := {}
	var on_frame := func():
		if not baseline and actor.skin.current_action==&"attack" and actor.skin.frame<4:
			before_contact[actor.skin.frame]=true
			check(enemy.stats.health==before and not emitted.has("impact"),"no damage on any pre-contact body frame")
	actor.skin.frame_changed.connect(on_frame)
	actor.skin.play_action(&"attack",f[1],.28)
	on_frame.call()
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(on_frame)
	if not baseline: check(before_contact.size()==4,"all four pre-contact poses observed independent of frame-poll stalls")
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="leaf_release" and releases[0].facing==f[2] and releases[0].source==actor.get_instance_id(),"one directional green leaf release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+f[2],"leaf connected to reviewed contact4")
	check(hits.size()==1 and hits[0].family=="leaf_hit" and hits[0].target==enemy.get_instance_id(),"one accepted recipient-owned leaf contact")
	check(before-enemy.stats.health==roundi(actor.get_basic_attack_damage()) and impacts==1,"one real impact and unchanged tier damage")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no invented projectile or duplicate effect")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func add_partner(id: String, offset: Vector2, health: int) -> Node:
	var friend = make_unit(id,Vector2.ZERO)
	friend.stats.max_health.assign([1000,1000,1000])
	friend.stats.health = health
	friend.position = actor.get_battle_center()+offset-Vector2(friend.stats.footprint-Vector2i.ONE)*32.0
	partners.append(friend)
	return friend

func three_actual_hits(enemy: Node, aim: Vector2, check_no_early_heal := true) -> void:
	for i in 3:
		var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
		state.enter(); actor.attack_timer.stop()
		actor.skin.play_action(&"attack",aim,.28)
		await create_timer(.46).timeout
		state.exit()
		if i<2 and check_no_early_heal:
			service.tick(0.0)
			check(not service._state(actor).used.get("nursing",false) and not events.any(func(e):return e.event=="heal"),"no nursing before third accepted hit")

func verify_nursing(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	var aim: Vector2=f[1]
	var first := add_partner("goat",aim*48.0,400)
	var second := add_partner("goat",-aim*48.0,600)
	var ranged := add_partner("mouse",aim*40.0,100)
	var far := add_partner("goat",aim*600.0,10)
	actor.stats.health=10
	service.prepare_team([actor,far,ranged,second,first],[enemy],"lop_nursing_qa")
	await process_frame
	node_added.connect(observe)
	await three_actual_hits(enemy,aim)
	check(service._state(actor).used.get("nursing",false),"third real melee hit banks nursing")
	check(first.stats.health==400 and actor.stats.health==10,"healing waits for native nursing tick")
	check(receipts.filter(func(r):return r.family=="grass_blessing" and r.kind=="stack").size()==1,"one ready marker belongs to nursing rabbit")
	service.tick(0.0)
	await process_frame
	var direct := roundi(7.0*(1.0+.55*(tier-1))*(.65+.35*actor.stats.gold_cost))
	var per_tick := roundi(3.0*(1.0+.55*(tier-1))*(.65+.35*actor.stats.gold_cost))
	check(first.stats.health==400+direct and not service._state(actor).used.get("nursing",true),"third-hit charge consumed by exact native direct heal")
	var jobs: Array=service._jobs.filter(func(j):return j.kind=="hot" and j.key=="nurse")
	check(jobs.size()==1 and jobs[0].target.get_ref()==first and jobs[0].ticks==3,"only lowest-health eligible nearby melee partner receives HOT")
	check(second.stats.health==600 and ranged.stats.health==100 and far.stats.health==10 and actor.stats.health==10,"other ally, ranged ally, distant ally and self untouched")
	var rings := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="grass_aura" and not e.is_queued_for_deletion())
	check(rings.size()==1 and rings[0].target_id==first.get_instance_id(),"ongoing nursing aura bound to real patient")
	for tick in 3:
		await create_timer(1.01).timeout
		service.tick(1.01)
		await process_frame
	check(first.stats.health==400+direct+3*per_tick,"exact direct heal plus three native one-second ticks")
	var heals := receipts.filter(func(r):return r.kind=="heal")
	check(heals.size()==4 and heals.all(func(r):return r.family=="heal_ring" and r.target==first.get_instance_id()),"four accepted heals each own recipient ring")
	check(service._jobs.filter(func(j):return j.kind=="hot" and j.key=="nurse").is_empty(),"three-tick nursing job completes")
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="grass_aura" and not e.is_queued_for_deletion()).is_empty(),"finished nursing leaves no orphaned aura")
	check(not service.can_start_skill(actor) and actor.skin.current_action==&"idle","passive nursing adds no invented active cast")
	var releases := receipts.filter(func(r):return r.kind=="release")
	check(releases.size()==3 and impacts==3,"three real attacks, three impact signals")
	if not baseline:check(releases.all(func(r):return r.frame==4 and r.clip=="attack_"+f[2]),"all third-hit events remain connected to reviewed contact4")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"magic melee and nursing create no projectile or duplicate legacy art")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_nursing","direct_heal":direct,"heal_per_tick":per_tick,"ticks":3,"recipients":1,"events":events.duplicate(true),"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_range_and_cooldown(tier: int) -> void:
	var f := setup(tier,0)
	var enemy: Node=f[0]
	var friend := add_partner("goat",Vector2(65,0),200)
	var ranged := add_partner("mouse",Vector2(32,0),100)
	service.prepare_team([actor,friend,ranged],[enemy],"lop_nursing_boundary_qa")
	await process_frame
	node_added.connect(observe)
	await three_actual_hits(enemy,Vector2.RIGHT)
	service.tick(.01)
	check(service._state(actor).used.get("nursing",false) and friend.stats.health==200,"65px axis offset is outside eight cells despite radial91; charge retained")
	friend.position=actor.get_battle_center()+Vector2(64,64)-Vector2(friend.stats.footprint-Vector2i.ONE)*32.0
	service.tick(.01)
	await process_frame
	var direct := roundi(7.0*(1.0+.55*(tier-1))*(.65+.35*actor.stats.gold_cost))
	check(friend.stats.health==200+direct and not service._state(actor).used.get("nursing",true),"diagonal64/64 is eligible and consumes banked charge")
	friend.position.x+=1.0
	service._tick_visuals()
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="grass_aura" and not e.is_queued_for_deletion()).is_empty(),"leaving eight-cell square immediately removes nursing aura")
	service.tick(1.01)
	check(friend.stats.health==200+direct and service._jobs.filter(func(j):return j.kind=="hot" and j.key=="nurse").is_empty(),"out-of-range nurse HOT stops before another heal")
	friend.position.x-=1.0
	await three_actual_hits(enemy,Vector2.RIGHT,false)
	service.tick(.01)
	check(service._state(actor).used.get("nursing",false) and friend.stats.health==200+direct,"second third-hit charge waits during native four-second cooldown")
	await create_timer(1.01).timeout
	service.tick(3.01)
	check(friend.stats.health==200+direct*2 and not service._state(actor).used.get("nursing",true),"banked charge used when four-second cooldown expires")
	friend.stats.health=friend.stats.get_max_health()
	service._tick_visuals()
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="grass_aura" and not e.is_queued_for_deletion()).is_empty(),"full patient ends nursing aura")
	check(ranged.stats.health==100,"ranged ally never receives close nursing")
	await cleanup(enemy)
