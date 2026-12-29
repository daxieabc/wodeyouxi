extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real BattleUnit/AutoAttackState and stacking passive; isolated component QA.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var coverage: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	var combo_only := "--combo-only" in OS.get_cmdline_user_args()
	for tier in [1,2,3]:
		if not combo_only:
			for direction in 8:
				await verify_direction(tier,direction)
		await verify_combo(tier)
	var report := {"animal":"macaque", "passed":failures.is_empty(), "failures":failures, "coverage":coverage, "combo_only":combo_only, "body":"Directional attack only; skill is a real persistent stack passive.", "user_data_dir":OS.get_user_data_dir()}
	var suffix := "_combo_only" if combo_only else ""
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/macaque_combat_event_validation"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("macaque",Vector2(400,450))
	actor.stats.tier = tier
	actor.stats.attack_damage.assign([100,100,100])
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*40.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.allow_progression = false
	service.prepare_team([actor],[enemy],"macaque_body_qa:%d:%d"%[tier,direction_index])
	node_added.connect(observe)
	return [enemy,aim,actor.skin.DIRECTIONS[direction_index]]

func strike(enemy: Node,aim: Vector2) -> int:
	receipts.clear()
	emitted.clear()
	legacy_count = 0
	var before: int = enemy.stats.health
	var attack_state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	attack_state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.4).timeout
	attack_state.exit()
	return before-enemy.stats.health

func cleanup(enemies: Array) -> void:
	node_added.disconnect(observe)
	service.stop()
	service.queue_free()
	actor.queue_free()
	for enemy in enemies: enemy.queue_free()
	await process_frame
	await process_frame

func stack_effect():
	for effect in get_nodes_in_group("pixelfx_trial"):
		if is_instance_valid(effect) and not effect.is_queued_for_deletion() and effect.kind=="stack" and effect.source_id==actor.get_instance_id():
			return effect
	return null

func verify_direction(tier: int,direction_index: int) -> void:
	var data := setup(tier,direction_index)
	var enemy: Node = data[0]
	var aim: Vector2 = data[1]
	var direction: String = data[2]
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"target in real melee reach")
	var damage: int = await strike(enemy,aim)
	var releases := receipts.filter(func(r):return r.kind=="release")
	var impacts := receipts.filter(func(r):return r.kind=="impact")
	check(damage==100,"first real hit has base damage")
	check(releases.size()==1 and releases[0].family=="short_thrust" and releases[0].frame==4 and releases[0].clip=="attack_"+direction and releases[0].facing==direction,"new directional contact frame4 emits one short thrust")
	check(impacts.size()==1 and impacts[0].family=="blunt_hit" and impacts[0].frame==4 and impacts[0].target==enemy.get_instance_id(),"one blunt hit on actual recipient")
	var mark = stack_effect()
	check(is_instance_valid(mark) and mark.effect_key=="grapple_mark" and mark.stack_count==1,"accepted hit starts actual one-layer passive")
	check(legacy_count==0 and get_nodes_in_group("battle_projectiles").is_empty(),"no duplicate or spurious projectile")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":damage,"receipts":receipts.duplicate(true)})
	await cleanup([enemy])

func verify_combo(tier: int) -> void:
	var data := setup(tier,0)
	var enemy: Node = data[0]
	var aim: Vector2 = data[1]
	var damage_history: Array[int] = []
	await process_frame
	var identity := 0
	for index in 6:
		var damage: int = await strike(enemy,aim)
		damage_history.append(damage)
		var expected := roundi(100.0*(1.0+mini(5,index)*(.05+.01*(tier-1))))
		check(damage==expected,"consecutive accepted hits use actual tier scaling")
		var mark = stack_effect()
		check(is_instance_valid(mark) and mark.effect_key=="grapple_mark" and mark.stack_count==mini(5,index+1),"passive mark grows and caps at five")
		if is_instance_valid(mark):
			if identity==0: identity=mark.get_instance_id()
			check(mark.get_instance_id()==identity,"stack updates reuse one persistent effect")
	coverage.append({"tier":tier,"action":"stack_growth","damage":damage_history,"cap":5})
	var other = make_unit("goat",enemy.position,true)
	other.unit_ai.set_physics_process(false)
	service.observe_enemy(other)
	await process_frame
	var switched_damage: int = await strike(other,aim)
	check(switched_damage==100,"new recipient must not inherit previous target damage stacks")
	check(int(service.states[actor.get_instance_id()].same_hits)==1,"new accepted target restarts consecutive hits")
	var reset_mark = stack_effect()
	check(is_instance_valid(reset_mark) and reset_mark.stack_count==1,"new accepted target resets visible stack count")
	coverage.append({"tier":tier,"action":"stack_target_change","damage":switched_damage,"stacks":reset_mark.stack_count if is_instance_valid(reset_mark) else -1})
	service.tick(4.01)
	await process_frame
	check(int(service.states[actor.get_instance_id()].same_hits)==0 and not is_instance_valid(stack_effect()),"four seconds without contact clears gameplay and visible stacks")
	coverage.append({"tier":tier,"action":"stack_timeout","cleared":not is_instance_valid(stack_effect())})
	await cleanup([enemy,other])
