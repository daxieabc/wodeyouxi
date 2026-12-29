extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual BattleUnit, AutoAttackState and three-shot ability; no playable mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_volley(tier,direction)
		for cancel_reason in ["movement","target_lost","out_of_range"]:
			await verify_volley(tier,0,cancel_reason)
	var report := {"animal":"giraffe","passed":failures.is_empty(),"failures":failures,"coverage":coverage,"body":"Reviewed attack reused for skill; no separate cast atlas.","user_data_dir":OS.get_user_data_dir()}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/giraffe_combat_event_validation.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing),"at":Time.get_ticks_msec()})

func capture_event(owner: Node,event: String,context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	events.append({"event":event,"target":target.get_instance_id() if is_instance_valid(target) else 0,"from":str(context.get("from")),"to":str(context.get("to")),"at":Time.get_ticks_msec()})

func setup(tier: int, direction_index: int) -> Array:
	actor = make_unit("giraffe",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*160.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.allow_progression = false
	service.prepare_team([actor],[enemy],"giraffe_body_qa:%d:%d"%[tier,direction_index])
	service.visual_event_emitted.connect(capture_event)
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	return [enemy,aim,actor.skin.DIRECTIONS[direction_index]]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop()
	service.queue_free()
	actor.queue_free()
	enemy.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var setup_data := setup(tier,direction_index)
	var enemy: Node = setup_data[0]
	var aim: Vector2 = setup_data[1]
	var direction: String = setup_data[2]
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"fixture target inside actual ranged reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",aim,.28)
	for attempt in 45:
		if int(emitted.get("release",0))>0: break
		await create_timer(.01).timeout
	check(int(emitted.get("release",0))==1 and get_nodes_in_group("battle_projectiles").size()==1,"one ordinary shot with actual gameplay projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no ranged damage before physical contact")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var impacts := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="throw_release" and releases[0].frame==4 and releases[0].clip=="attack_"+direction and releases[0].facing==direction,"directional reviewed body frame4 owns ordinary release")
	check(impacts.size()==1 and impacts[0].family=="wood_hit" and impacts[0].target==enemy.get_instance_id(),"one wood contact on actual target")
	check(receipts.any(func(r):return r.family=="seed_pod"),"seed pod flight art used")
	check(before-enemy.stats.health==13,"one physical damage packet with actual capped30percent distance passive")
	check(legacy_count==0,"no duplicate legacy effects")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_volley(tier: int,direction_index: int,cancel_reason := "") -> void:
	var setup_data := setup(tier,direction_index)
	var enemy: Node = setup_data[0]
	var direction: String = setup_data[2]
	var original_origin := str(actor.get_battle_center())
	var original_target := str(enemy.get_battle_center())
	await process_frame
	node_added.connect(observe)
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("attack_"+direction),"real ability uses reviewed facing attack fallback")
	await create_timer(.12).timeout
	check(enemy.stats.health==1000 and not receipts.any(func(r):return r.kind=="skill_link"),"no future skill paths or early damage")
	for attempt in 65:
		if receipts.any(func(r):return r.kind=="skill_link"): break
		await create_timer(.01).timeout
	check(receipts.filter(func(r):return r.kind=="skill_link").size()==1,"first actual accepted shot")
	var after_first: int = enemy.stats.health
	if cancel_reason=="movement": actor.position.x += 9.0
	elif cancel_reason=="target_lost": enemy.is_dying = true
	elif cancel_reason=="out_of_range": enemy.position.x += 600.0
	await create_timer(.85).timeout
	var links := receipts.filter(func(r):return r.kind=="skill_link")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	var expected_count := 3 if cancel_reason.is_empty() else 1
	var expected_packet := roundi(10.0*(1.0+.15*(tier-1))*1.3)
	check(links.size()==expected_count and hits.size()==expected_count,"accepted volley count matches gameplay, including cancellation")
	# Accepted skill paths are immutable snapshots owned by the caster. The
	# gameplay event and separate hit preserve the real recipient identity.
	check(links.all(func(r):return r.family=="seed_pod" and r.source==actor.get_instance_id() and r.target==actor.get_instance_id() and r.clip=="attack_"+direction and r.action=="cast" and r.frame in [3,4,5]),"every skill seed path aligns with reviewed directional contact pose")
	var link_events := events.filter(func(e):return e.event=="skill_link")
	check(link_events.size()==expected_count and link_events.all(func(e):return e.target==enemy.get_instance_id() and e.from==original_origin and e.to==original_target),"accepted paths bind actual recipient and launch/contact anchors")
	check(hits.all(func(r):return r.family=="wood_hit" and r.target==enemy.get_instance_id()),"volley contact belongs to actual victim")
	check(1000-enemy.stats.health==expected_packet*expected_count,"tier scaling and distance passive preserved")
	if cancel_reason.is_empty() and links.size()==3:
		check(links[1].at-links[0].at>=250 and links[2].at-links[1].at>=250,"three shots retain gameplay spacing")
	else:
		check(enemy.stats.health==after_first and events.filter(func(e):return e.event=="cancel").size()==1,"interruption cancels remaining damage and visual paths")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"skill does not duplicate ordinary damage or projectiles")
	coverage.append({"tier":tier,"direction":direction,"action":"skill" if cancel_reason.is_empty() else "skill_cancel_"+cancel_reason,"damage":1000-enemy.stats.health,"expected_packet":expected_packet,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)
