extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual BattleUnit/UnitAbility/runtime; run only after all reviewed cast views are installed.
var actor: Node
var service: Node
var events: Array[Dictionary] = []
var receipts: Array[Dictionary] = []
var coverage: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		for direction in 8:
			await verify_skill(tier, direction)
	var report := {"animal":"gorilla", "passed":failures.is_empty(), "failures":failures, "coverage":coverage, "user_data_dir":OS.get_user_data_dir()}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/gorilla_cast_event_validation.json", FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"facing":str(node.facing)})

func capture(owner: Node, event: String, context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	events.append({"event":event,"key":context.get("key",""),"target":target.get_instance_id() if is_instance_valid(target) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"effective":context.get("effective",0)})

func verify_skill(tier: int, direction_index: int) -> void:
	actor = make_unit("gorilla",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.effects.set_physics_process(false)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	var aim := Vector2.RIGHT.rotated(direction_index * PI / 4.0)
	var enemies: Array = []
	# Three valid recipients, a fourth beyond the cap, one beyond radius, one behind.
	for distance in [60.0,75.0,90.0,105.0,160.0,-70.0]:
		var enemy = make_unit("goat",Vector2.ZERO,true)
		enemy.position = actor.get_battle_center()+aim*distance-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
		enemy.effects.set_physics_process(false)
		enemies.append(enemy)
	for index in [1,3,5]: enemies[index].set_meta("temporary_unit",true)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.prepare_team([actor],enemies,"gorilla:%d:%d"%[tier,direction_index])
	service.visual_event_emitted.connect(capture)
	await process_frame
	emitted.clear()
	events.clear()
	receipts.clear()
	legacy_count = 0
	node_added.connect(observe)
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	check(actor.skin.animation == StringName("cast_"+direction),"tier%d %s: actual ability selects native cast"%[tier,direction])
	await create_timer(.12).timeout
	check(enemies.all(func(e):return e.stats.health==1000),"no damage before swing contact")
	check(not receipts.any(func(r):return r.kind=="cast_resolve" or r.kind=="skill_hit"),"no early sweep or hit effects")
	await create_timer(.5).timeout
	var losses: Array = enemies.map(func(e):return 1000-e.stats.health)
	check(losses==[15,15,15,0,0,0],"tier%d %s: three forward recipients, cap/radius/rear exclusions honored"%[tier,direction])
	var sweeps := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(sweeps.size()==1 and sweeps[0].family=="palm_sweep" and sweeps[0].clip=="cast_"+direction and sweeps[0].frame in [3,4,5] and sweeps[0].facing==direction,"weaponless sweep connects to native cast contact and direction")
	check(hits.size()==3 and hits.all(func(r):return r.family=="blunt_hit" and r.frame in [3,4,5]),"each accepted skill packet owns a blunt impact")
	for index in 6:
		var enemy: Node = enemies[index]
		check(hits.filter(func(r):return r.target==enemy.get_instance_id()).size()==(1 if index<3 else 0),"hit effect belongs only to an actual recipient")
		check(enemy.effects.debuffs.has("animal_gorilla")==(index==1),"only the hit temporary follower is disarmed")
	var disarms := receipts.filter(func(r):return r.family=="disarm_sign")
	check(disarms.size()==1 and disarms[0].target==enemies[1].get_instance_id(),"disarm sign belongs to the affected temporary follower")
	check(not enemies[1].can_auto_attack(),"actual disarm disables normal attack")
	check(not emitted.has("release") and not emitted.has("impact") and legacy_count==0,"skill has no duplicate ordinary attack/legacy effects")
	check(get_nodes_in_group("battle_projectiles").is_empty(),"sweep creates no gameplay projectile")
	var contact_receipts := receipts.duplicate(true)
	enemies[1].effects.tick(1.21)
	service.tick(1.21)
	check(not enemies[1].effects.debuffs.has("animal_gorilla") and enemies[1].can_auto_attack(),"disarm expires after its real duration")
	node_added.disconnect(observe)
	coverage.append({"tier":tier,"direction":direction,"damage":losses,"receipts":contact_receipts,"events":events.duplicate(true),"disarm_duration":1.2,"temporary_hit_index":1})
	service.stop()
	service.queue_free()
	actor.queue_free()
	for enemy in enemies: enemy.queue_free()
	await process_frame
	await process_frame
