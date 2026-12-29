extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real ability, reviewed directional attack fallback and gameplay-owned FX.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var coverage: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8: await verify_skill(tier,direction)
	var report := {"animal":"elephant","passed":failures.is_empty(),"failures":failures,"coverage":coverage,"body":"Reviewed attack reused for cast; no separate cast atlas claimed.","user_data_dir":OS.get_user_data_dir()}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/elephant_skill_event_validation.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func place(unit: Node, offset: Vector2) -> void:
	unit.position = actor.get_battle_center()+offset-Vector2(unit.stats.footprint-Vector2i.ONE)*32.0
	unit.effects.set_physics_process(false)
	unit.unit_ai.set_physics_process(false)

func verify_skill(tier: int, direction_index: int) -> void:
	actor = make_unit("elephant",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.effects.set_physics_process(false)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	var enemies: Array = []
	for distance in [60.0,75.0,90.0,105.0,160.0]:
		var enemy = make_unit("goat",Vector2.ZERO,true)
		place(enemy,aim*distance)
		enemies.append(enemy)
	enemies[2].stats.is_boss = true
	for offset in [-aim*120.0,aim.orthogonal()*120.0]:
		var enemy = make_unit("goat",Vector2.ZERO,true)
		place(enemy,offset)
		enemies.append(enemy)
	var friends: Array = []
	for index in 4:
		var friend = make_unit("goat",Vector2.ZERO)
		place(friend,-aim*[50.0,80.0,100.0,180.0][index])
		friend.stats.health = 400+index*100
		friends.append(friend)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.prepare_team([actor]+friends,enemies,"elephant:%d:%d"%[tier,direction_index])
	await process_frame
	emitted.clear()
	receipts.clear()
	legacy_count = 0
	node_added.connect(observe)
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("attack_"+direction),"tier%d %s: real ability reuses reviewed directional stamp"%[tier,direction])
	await create_timer(.12).timeout
	check(enemies.all(func(e):return e.stats.health==1000),"no early damage before contact")
	check(actor.effects.shield_total()==0 and not receipts.any(func(r):return r.kind=="cast_resolve"),"no early shield or ground wave")
	await create_timer(.5).timeout
	var losses: Array = enemies.map(func(e):return 1000-e.stats.health)
	check(losses==[11,11,11,0,0,0,0],"three nearest cone victims only; rear, side, fourth and distant opponents untouched")
	for index in enemies.size():
		check(enemies[index].effects.debuffs.has("animal_elephant")== (index<3),"slow belongs to accepted victims only")
		if index<3:
			check(is_equal_approx(enemies[index].effects.strongest("attack_slow"),.15 if index==2 else .25),"boss slow cap and ordinary slow preserved")
	var waves := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(waves.size()==1 and waves[0].family=="ground_wave" and waves[0].clip=="attack_"+direction and waves[0].action=="cast" and waves[0].frame in [3,4,5],"ground wave aligns with actual reused foot-contact pose")
	check(hits.size()==3 and hits.all(func(r):return r.family=="blunt_hit" and r.frame in [3,4,5]),"three accepted hits create three contact effects")
	var disarms := receipts.filter(func(r):return r.family=="disarm_sign")
	check(disarms.size()==2 and not disarms.any(func(r):return r.target==enemies[2].get_instance_id()),"ordinary victims interrupted; boss has no interrupt visual")
	var expected_shield := 220+(tier-1)*30
	check(actor.effects.shield_total()==expected_shield and friends[0].effects.shield_total()==expected_shield and friends[1].effects.shield_total()==expected_shield,"tier-scaled shield on self and two eligible allies")
	check(friends[2].effects.shield_total()==0 and friends[3].effects.shield_total()==0,"no extra or out-of-range ally shield")
	var shield_fx := receipts.filter(func(r):return r.family=="earth_shield")
	check(shield_fx.size()==3,"three actual shield recipients own three earth-shield effects")
	check(not emitted.has("release") and not emitted.has("impact") and legacy_count==0,"cast emits no ordinary attack or legacy duplicate")
	var snapshot := receipts.duplicate(true)
	for enemy in enemies: enemy.effects.tick(2.1)
	service.tick(2.1)
	check(enemies.all(func(e):return not e.effects.debuffs.has("animal_elephant")),"slow expires on gameplay time")
	for friend in [actor]+friends: friend.effects.tick(4.1)
	service.tick(2.1)
	check(([actor]+friends).all(func(e):return e.effects.shield_total()==0),"shields expire after four seconds")
	node_added.disconnect(observe)
	coverage.append({"tier":tier,"direction":direction,"damage":losses,"shield_amount":expected_shield,"receipts":snapshot})
	service.stop()
	service.queue_free()
	for unit in [actor]+enemies+friends: unit.queue_free()
	await process_frame
	await process_frame
