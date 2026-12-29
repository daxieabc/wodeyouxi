extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production projectile and ally-support paths; not a separate playable scene.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var events: Array[Dictionary] = []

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
			await verify_support(tier,direction)
	var report := {"animal":"golden_monkey","passed":failures.is_empty(),"failures":failures,"coverage":coverage,"body":"Reviewed attack reused for support cast; no separate cast atlas.","user_data_dir":OS.get_user_data_dir()}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/golden_monkey_combat_event_validation.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func capture_event(owner: Node,event: String,context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	events.append({"event":event,"target":target.get_instance_id() if is_instance_valid(target) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("golden_monkey",Vector2(400,450))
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
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	return [enemy,aim,actor.skin.DIRECTIONS[direction_index]]

func cleanup(units: Array) -> void:
	node_added.disconnect(observe)
	service.stop()
	service.queue_free()
	actor.queue_free()
	for unit in units: unit.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var data := setup(tier,direction_index)
	var enemy: Node = data[0]
	var aim: Vector2 = data[1]
	var direction: String = data[2]
	service.prepare_team([actor],[enemy],"golden_monkey_attack_qa")
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"target in real ranged reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",aim,.28)
	for attempt in 45:
		if int(emitted.get("release",0))>0: break
		await create_timer(.01).timeout
	check(int(emitted.get("release",0))==1 and get_nodes_in_group("battle_projectiles").size()==1,"one real leaf projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no damage before physical projectile contact")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var impacts := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="leaf_release" and releases[0].frame==4 and releases[0].clip=="attack_"+direction and releases[0].facing==direction,"reviewed body contact frame owns leaf release")
	check(impacts.size()==1 and impacts[0].family=="leaf_hit" and impacts[0].target==enemy.get_instance_id(),"leaf contact belongs to actual victim")
	check(receipts.any(func(r):return r.family=="gold_leaf"),"gold leaf flight art connected")
	check(before-enemy.stats.health==roundi(actor.stats.get_basic_attack_damage()),"one unchanged tier-scaled magic attack packet")
	check(legacy_count==0,"no duplicate legacy effects")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup([enemy])

func verify_support(tier: int,direction_index: int) -> void:
	var data := setup(tier,direction_index)
	var enemy: Node = data[0]
	var aim: Vector2 = data[1]
	var direction: String = data[2]
	var friend = make_unit("mouse",actor.position+aim*80.0)
	var second = make_unit("squirrel",actor.position+aim*100.0)
	var melee = make_unit("goat",actor.position-aim*60.0)
	for unit in [friend,second,melee]: unit.unit_ai.set_physics_process(false)
	friend.stats.health = 900
	second.stats.health = 900
	service.prepare_team([actor,friend,second,melee],[enemy],"golden_monkey_support_qa")
	service.visual_event_emitted.connect(capture_event)
	await process_frame
	node_added.connect(observe)
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("attack_"+direction),"support uses reviewed directional attack fallback")
	await create_timer(.08).timeout
	check(not friend.has_meta("animal_cofire") and enemy.stats.health==1000 and friend.stats.health==900,"windup cannot grant future buff, hit or heal")
	await create_timer(.7).timeout
	check(friend.has_meta("animal_cofire") and second.has_meta("animal_cofire") and not melee.has_meta("animal_cofire"),"only two ranged allies receive support")
	var buffs := receipts.filter(func(r):return r.family=="leaf_assist")
	check(buffs.size()==2 and buffs.all(func(r):return r.source==actor.get_instance_id() and r.target in [friend.get_instance_id(),second.get_instance_id()]),"leaf assist marks attach to actual supported allies")
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	check(releases.size()==1 and releases[0].family=="leaf_release" and releases[0].clip=="attack_"+direction and releases[0].frame in [3,4,5],"support release aligns to reviewed contact pose")
	check(enemy.stats.health==1000 and friend.stats.health==900,"granting support alone deals no damage or healing")
	# Resolve an accepted original partner hit through the production hurt path.
	var source: Dictionary = friend.combat_source()
	source["normal_attack"] = true
	enemy._on_hurt(10.0,source)
	await process_frame
	check(enemy.stats.health<990 and friend.stats.health>900,"accepted partner hit deals cofire damage then heals that partner")
	check(not friend.has_meta("animal_cofire") and second.has_meta("animal_cofire"),"one partner consumes only its own support charge")
	check(events.filter(func(e):return e.event=="passive_hit" and e.target==enemy.get_instance_id()).size()==1,"one extra hit on actual victim")
	check(events.filter(func(e):return e.event=="heal" and e.target==friend.get_instance_id()).size()==1,"one heal on actual hitting partner")
	check(receipts.any(func(r):return r.family=="leaf_hit" and r.target==enemy.get_instance_id()),"cofire has matching leaf impact")
	check(receipts.any(func(r):return r.family=="heal_ring" and r.target==friend.get_instance_id()),"real effective healing owns its ring")
	var after_first: int = enemy.stats.health
	var healed: int = friend.stats.health
	enemy._on_hurt(10.0,source)
	await process_frame
	check(enemy.stats.health==after_first-10 and friend.stats.health==healed,"consumed support does not proc again")
	service.tick(5.01)
	await process_frame
	check(not get_nodes_in_group("pixelfx_trial").any(func(f):return is_instance_valid(f) and not f.is_queued_for_deletion() and f.effect_key=="leaf_assist"),"expired support leaves no persistent ally mark")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"support cast does not duplicate ordinary attacks")
	coverage.append({"tier":tier,"direction":direction,"action":"skill_support","cofire_damage":1000-after_first-10,"healing":healed-900,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup([enemy,friend,second,melee])
