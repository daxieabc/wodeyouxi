extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual ordinary water projectile and opening ally shield. No playable mode.
var actor: Node
var service: Node
var partners: Array[Node] = []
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
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_skill(tier,direction)
			if baseline: break
		if baseline: break
	await verify_no_partner()
	if not baseline: await verify_support_interrupt()
	var report := {"animal":"otter","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/otter_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("otter",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	actor.effects.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts += 1)
	var enemy = make_unit("goat",actor.position+aim*96.0,true)
	enemy.unit_ai.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0}))
	partners.clear()
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.get_frame_count(clip)==8,"eight approved attack frames")
		var texture = frames.get_frame_texture(clip,4)
		check(texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"actual reviewed atlas")
		var idle = frames.get_frame_texture(StringName("idle_"+direction),0)
		check(idle.atlas.resource_path.ends_with("standing_walkonly_8dir_v1.png"),"same approved standing identity on every direction")
		check(texture.get_meta("v13_anchor")==Vector2(.5,.875),"canonical128px grounding instead of old crop anchor")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop()
	service.queue_free()
	actor.queue_free()
	enemy.queue_free()
	for partner in partners: partner.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	service.prepare_team([actor],[enemy],"otter_attack_qa")
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"target in actual ranged reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var expected := roundi(actor.get_basic_attack_damage())
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",fixture[1],.28)
	for attempt in 50:
		if int(emitted.get("release",0))>0: break
		await create_timer(.01).timeout
	check(int(emitted.get("release",0))==1 and get_nodes_in_group("battle_projectiles").size()==1,"one actual water projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no damage before physical contact")
	await create_timer(.7).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="water_release" and releases[0].facing==direction,"correct water release direction")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"release at authored contact frame4")
	check(hits.size()==1 and hits[0].family=="water_hit" and hits[0].target==enemy.get_instance_id(),"one accepted water hit on actual target")
	check(before-enemy.stats.health==expected and impacts==1,"one physical damage packet and one body impact signal")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no remaining projectile/duplicate legacy FX")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_skill(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	for distance in [48.0,200.0]:
		var partner = make_unit("goat",actor.position+Vector2.DOWN*distance)
		partner.unit_ai.set_physics_process(false)
		partner.effects.set_physics_process(false)
		partners.append(partner)
	await process_frame
	node_added.connect(observe)
	service.prepare_team([actor,partners[1],partners[0]],[enemy],"otter_open_qa")
	var expected := 120+40*(tier-1)
	check(partners[0].effects.shield_total()==expected and partners[1].effects.shield_total()==0 and actor.effects.shield_total()==0,"unchanged nearest-ally shield amount")
	check(is_equal_approx(partners[0].effects.shields.get("animal_otter_open",{}).get("time",0.0),8.0),"shield is immediate and lasts8seconds")
	check(actor.skin.current_action==&"attack_visual","opening uses non-damaging forepaw gesture")
	if not baseline: check(actor.skin.animation==StringName("attack_"+direction) and actor.skin.frame==4,"opening gesture starts reviewed release pose without turning")
	actor.skin.play_action(&"walk",fixture[1])
	check(actor.skin.current_action==&"attack_visual","navigation requests preserve short cosmetic recovery")
	check(receipts.any(func(r):return r.kind=="guard" and r.family=="guard_arc" and r.target==actor.get_instance_id()),"opening guard arc belongs to caster")
	check(receipts.any(func(r):return r.kind=="shield" and r.family=="wood_shield" and r.target==partners[0].get_instance_id()),"wood shield belongs to nearest partner")
	var shields := get_nodes_in_group("pixelfx_trial").filter(func(fx):return fx.kind=="shield" and fx.source_id==actor.get_instance_id())
	check(shields.size()==1,"one live owned shield")
	if shields.size()==1:
		var origin: Vector2 = shields[0].global_position
		partners[0].position.x += 12
		check(is_equal_approx(shields[0].global_position.x,origin.x+12),"shield follows its actual partner")
	await create_timer(.3).timeout
	check(actor.skin.current_action==&"idle" and actor.skin.facing==StringName(direction),"support recovery finishes in original facing")
	service.tick(.1)
	check(receipts.filter(func(r):return r.kind=="guard").size()==1,"opening gesture is not retriggered by normal ticks")
	check(impacts==0 and enemy.stats.health==1000 and actor.stats.max_mana==0,"no invented ordinary hit, damage or mana cast")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty(),"support produces no gameplay projectile")
	partners[0].effects.tick(8.01)
	service.tick(8.01)
	await process_frame
	check(partners[0].effects.shield_total()==0 and (shields.is_empty() or not is_instance_valid(shields[0])),"real shield expiry clears owned effect")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","shield":expected,"seconds":8.0,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)

func verify_no_partner() -> void:
	var fixture := setup(1,0)
	node_added.connect(observe)
	service.prepare_team([actor],[fixture[0]],"otter_no_partner")
	await process_frame
	check(actor.skin.current_action==&"idle" and receipts.is_empty() and impacts==0,"no partner means no fabricated shield/gesture")
	await cleanup(fixture[0])

func verify_support_interrupt() -> void:
	var fixture := setup(1,0)
	var enemy: Node = fixture[0]
	var partner = make_unit("goat",actor.position+Vector2.DOWN*48)
	partner.unit_ai.set_physics_process(false)
	partners.append(partner)
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	node_added.connect(observe)
	service.prepare_team([actor,partner],[enemy],"otter_support_interrupt")
	check(actor.skin.current_action==&"attack_visual","actual opening support started")
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",fixture[1],.28)
	check(actor.skin.current_action==&"attack","real attack interrupts cosmetic recovery")
	await create_timer(.7).timeout
	state.exit()
	check(impacts==1 and enemy.stats.health==990,"interrupt preserves exactly one real hit, no delayed support hit")
	actor.skin.play_support_visual()
	actor.skin.freeze(true)
	check(actor.skin.frozen and actor.skin.current_action==&"idle","battle freeze clears support recovery")
	await cleanup(enemy)
