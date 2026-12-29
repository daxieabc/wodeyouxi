extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual BattleUnit + UnitAbility + skill runtime; no alternate playable scene.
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
	var report := {"animal":"hippo", "passed":failures.is_empty(), "failures":failures, "coverage":coverage, "user_data_dir":OS.get_user_data_dir()}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/hippo_cast_event_validation.json", FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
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
	actor = make_unit("hippo",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.effects.set_physics_process(false)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	var aim := Vector2.RIGHT.rotated(direction_index * PI / 4.0)
	var enemies: Array = []
	for distance in [60.0,75.0,90.0,105.0,160.0]:
		var enemy = make_unit("goat",Vector2.ZERO,true)
		enemy.position = actor.get_battle_center()+aim*distance-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
		enemy.effects.set_physics_process(false)
		enemies.append(enemy)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.prepare_team([actor],enemies,"hippo:%d:%d"%[tier,direction_index])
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
	check(enemies.all(func(e):return e.stats.health==1000),"no early damage before foot contact")
	check(not receipts.any(func(r):return r.kind=="cast_resolve" or r.kind=="skill_hit"),"no early wave or hit effect")
	await create_timer(.5).timeout
	var losses: Array = enemies.map(func(e):return 1000-e.stats.health)
	check(losses==[16,16,16,0,0],"tier%d %s: actual area limited to three nearest, outside range untouched"%[tier,direction])
	for i in 5:
		check(enemies[i].effects.debuffs.has("animal_hippo")== (i<3),"slow only on real skill recipients")
		if i<3:
			check(is_equal_approx(enemies[i].effects.strongest("attack_slow"),.25) and is_zero_approx(enemies[i].effects.strongest("move_slow")),"actual attack-speed slow, no invented movement slow")
	var waves := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(waves.size()==1 and waves[0].family=="ground_wave" and waves[0].clip=="cast_"+direction and waves[0].frame in [3,4,5],"wave connects to actual contact phase of new cast")
	check(hits.size()==3 and hits.all(func(r):return r.family=="blunt_hit" and r.frame in [3,4,5]),"three accepted packets own exactly three blunt-hit effects")
	check(not emitted.has("release") and not emitted.has("impact") and legacy_count==0,"cast has no duplicate ordinary attack effects")
	var cast_receipts := receipts.duplicate(true)
	# The guard is a genuine response to an incoming nearby normal hit.
	var source: Dictionary = enemies[0].combat_source()
	source.merge({"normal_attack":true,"damage_kind":"physical","no_mana":true},true)
	var before: int = actor.stats.health
	actor._on_hurt(100.0,source)
	check(before-actor.stats.health==100,"first incoming hit precedes passive reduction")
	check(is_equal_approx(actor.effects.strongest("bear_attack_reduction"),.22),"guard creates actual22percent reduction")
	check(receipts.any(func(r):return r.family=="guard_arc" and r.target==actor.get_instance_id()),"guard visual belongs to the protected actor")
	before = actor.stats.health
	actor._on_hurt(100.0,source)
	check(before-actor.stats.health==78,"same attacker reduced while guard active")
	var other: Dictionary = enemies[1].combat_source()
	other.merge({"normal_attack":true,"damage_kind":"physical","no_mana":true},true)
	before = actor.stats.health
	actor._on_hurt(100.0,other)
	check(before-actor.stats.health==100,"guard does not reduce a different attacker's packet")
	actor.effects.tick(2.6)
	service.tick(2.6)
	check(is_zero_approx(actor.effects.strongest("bear_attack_reduction")),"guard expires on gameplay time")
	for enemy in enemies: enemy.effects.tick(3.1)
	service.tick(.6)
	check(enemies.all(func(e):return not e.effects.debuffs.has("animal_hippo")),"slow expires and clears runtime state")
	node_added.disconnect(observe)
	coverage.append({"tier":tier,"direction":direction,"damage":losses,"receipts":cast_receipts,"events":events.duplicate(true),"guard_same_attacker":78,"guard_other_attacker":100})
	service.stop()
	service.queue_free()
	actor.queue_free()
	for enemy in enemies: enemy.queue_free()
	await process_frame
	await process_frame
