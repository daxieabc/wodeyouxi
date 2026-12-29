extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Catches a charge recovering to idle before arrival, or retaining its pose
## after cancellation. Uses the shipped ability, navigation and battle actors.
var actor_under_test: Node
var events: Array[Dictionary] = []
var receipts: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var ordinary_impacts := 0
var blink_count := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	# Empty bounded arena for a controlled straight-line contact; navigation's
	# real occupancy and teleport functions still own every displacement.
	root.get_node("UnitNavigation").walkable_bounds = Rect2(0,0,1200,1000)
	for tier in [1,2,3]:
		for direction in 8:
			await verify_charge(tier,direction,"arrival")
		for ending in ["target_death","stun","wall","battle_stop","actor_death","freeze"]:
			await verify_charge(tier,0,ending)
	await verify_teleport_feedback()
	var report := {"animal":"rhino", "passed":failures.is_empty(), "failures":failures, "coverage":coverage, "user_data_dir":OS.get_user_data_dir()}
	var file := FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/rhino_cast_event_validation.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	var script: Script = node.get_script()
	if script and script.resource_path.get_file() == "combat_transition.gd" and node.kind.begins_with("blink"):
		blink_count += 1
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"frame":actor_under_test.skin.frame,"clip":str(actor_under_test.skin.animation),"target":node.target_id})

func capture_event(_actor: Node, event: String, context: Dictionary) -> void:
	var victim = context.get("target")
	events.append({"event":event,"key":str(context.get("key","")),"frame":actor_under_test.skin.frame,"clip":str(actor_under_test.skin.animation),"target":victim.get_instance_id() if is_instance_valid(victim) else 0})

func verify_charge(tier: int, direction_index: int, ending: String) -> void:
	var animal = make_unit("rhino",Vector2(500,400))
	animal.stats.tier = tier
	animal.skin.configure(animal.stats)
	actor_under_test = animal
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	var direction: String = animal.skin.DIRECTIONS[direction_index]
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = animal.get_battle_center()+aim*180.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	var service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.prepare_team([animal],[enemy],"rhino_body_qa:%d:%s" % [tier,ending])
	service.visual_event_emitted.connect(capture_event)
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	root.add_child(ability)
	ability.caster = animal
	events.clear(); receipts.clear(); emitted.clear(); ordinary_impacts = 0; blink_count = 0
	legacy_count = 0
	animal.skin.impact.connect(func(): ordinary_impacts += 1)
	node_added.connect(observe)
	var origin: Vector2 = animal.get_battle_center()
	var label := "tier%d %s %s" % [tier,direction,ending]
	ability.use()
	await create_timer(.34).timeout
	check(animal.skin.animation == StringName("cast_"+direction),label+": uses approved native skill direction")
	check(animal.skin.current_action == &"cast" and animal.skin.frame == 4 and not animal.skin.is_playing(),label+": ready pose held at real charge release")
	check(enemy.stats.health == 1000 and animal.get_battle_center().is_equal_approx(origin),label+": windup cannot invent travel or contact")
	if ending == "arrival":
		animal.skin.play_action(&"idle")
		animal.skin.play_action(&"walk",aim)
		animal.skin.face_direction(-aim)
		await create_timer(.55).timeout
		check(animal.skin.current_action == &"cast" and animal.skin.frame == 4 and animal.skin.facing == direction,label+": navigation cannot overwrite held pose or heading")
		for step in 8:
			service.tick(.1)
			await process_frame
		check(animal.get_battle_center().distance_to(origin)>100.0 and animal.get_battle_center().distance_to(origin)<=140.0,label+": existing service owns bounded displacement")
		check(enemy.stats.health == 984,label+": existing 10AD charge deals one rounded15.5 damage packet")
		var hits := events.filter(func(e):return e.event == "skill_hit")
		check(hits.size()==1 and hits[0].frame==4 and hits[0].target==enemy.get_instance_id(),label+": actual contact owns skill hit while braced")
		check(events.any(func(e):return e.event=="movement") and events.any(func(e):return e.event=="skill_end"),label+": actual travel and completion emit effects")
		check(receipts.any(func(e):return e.family=="speed_lines") and receipts.any(func(e):return e.family=="landing_dust"),label+": charge and contact use catalog art")
		await create_timer(.35).timeout
		check(animal.skin.current_action == &"idle" and animal.skin.facing == direction,label+": arrival releases recovery to same-direction idle")
	else:
		match ending:
			"target_death": enemy.is_dying = true; service.tick(.1)
			"stun": animal.effects.add_debuff("qa_stun",{"stunned":1.0},1.0); service.tick(.1)
			"wall":
				root.get_node("UnitNavigation").walkable_bounds = Rect2(0,0,1,1)
				service.tick(.1)
				root.get_node("UnitNavigation").walkable_bounds = Rect2(0,0,1200,1000)
			"battle_stop": service.stop()
			"actor_death": animal.is_dying = true; animal.skin.play_action(&"death"); service.stop()
			"freeze": animal.combat_finished = true; animal.skin.freeze(true); service.stop()
		await process_frame
		check(enemy.stats.health==1000 and animal.get_battle_center().is_equal_approx(origin),label+": cancellation cannot move or damage")
		check(animal.skin.current_action != &"cast",label+": ending clears retained pose")
		if ending == "actor_death": check(animal.skin.death_locked,label+": cleanup cannot revive death pose")
		if ending == "freeze": check(animal.skin.frozen and animal.skin.current_action==&"idle",label+": battle freeze keeps living idle")
		if ending not in ["actor_death","freeze"]: check(events.any(func(e):return e.event=="cancel"),label+": failed charge emits cancellation")
	check(ordinary_impacts==0 and int(emitted.get("release",0))==0,label+": skill cannot emit an ordinary attack event")
	check(legacy_count==0 and get_nodes_in_group("battle_projectiles").is_empty(),label+": no duplicate old effect or projectile")
	check(blink_count==0,label+": continuous charge emits no teleport flashes")
	coverage.append({"tier":tier,"direction":direction,"ending":ending,"health":enemy.stats.health,"distance":animal.get_battle_center().distance_to(origin),"events":events.duplicate(true),"effects":receipts.duplicate(true),"teleport_flashes":blink_count})
	node_added.disconnect(observe)
	service.stop()
	ability.queue_free(); service.queue_free(); animal.queue_free(); enemy.queue_free()
	await process_frame
	await process_frame

func verify_teleport_feedback() -> void:
	var animal = make_unit("rhino",Vector2(500,400))
	actor_under_test = animal
	blink_count = 0
	node_added.connect(observe)
	var navigation = root.get_node("UnitNavigation")
	check(navigation.teleport_unit(animal,animal.get_battle_center()+Vector2(64,0)), "real teleport still succeeds")
	check(blink_count==2, "actual teleport keeps one departure and arrival flash")
	check(not navigation.teleport_unit(animal,Vector2(-100,-100)), "out-of-bounds teleport stays rejected")
	check(blink_count==2, "rejected teleport cannot create flashes")
	node_added.disconnect(observe)
	animal.queue_free()
	await process_frame
