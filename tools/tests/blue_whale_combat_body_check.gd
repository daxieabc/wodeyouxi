extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production magic projectile and native locked-point five-target area skill.
var actor: Node
var service: Node
var others: Array[Node] = []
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
	check(coverage.size()==(2 if baseline else 48),"complete expected attack and skill coverage; no interrupted fixture")
	var report := {"animal":"blue_whale","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/blue_whale_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing),"position":str(node.global_position)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("blue_whale",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	actor.effects.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts += 1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*160.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	enemy.effects.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"position":context.get("position",Vector2.ZERO),"radius":context.get("radius",0.0)}))
	others.clear()
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(not actor.stats.is_melee() and actor.stats.uses_magic_attack(),"blue whale remains ranged magic")
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.get_frame_count(clip)==8,"eight approved attack frames")
		var texture = frames.get_frame_texture(clip,4)
		check(texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"actual reviewed atlas")
		var idle = frames.get_frame_texture(StringName("idle_"+direction),0)
		check(idle.atlas.resource_path.ends_with("standing_walkonly_8dir_v1.png"),"same approved standing identity")
		check(texture.get_meta("v13_anchor")==Vector2(.5,.875),"canonical128px anchor")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop()
	service.queue_free()
	actor.queue_free()
	enemy.queue_free()
	for other in others: other.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	service.prepare_team([actor],[enemy],"blue_whale_attack_qa")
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
	check(int(emitted.get("release",0))==1 and get_nodes_in_group("battle_projectiles").size()==1,"one actual sound projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no damage before physical projectile contact")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="voice_release" and releases[0].facing==direction,"directional sound release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"sound release at authored contact4")
	check(hits.size()==1 and hits[0].family=="voice_hit" and hits[0].target==enemy.get_instance_id(),"one accepted sound hit on actual target")
	check(receipts.any(func(r):return r.family=="sonic_drop"),"sound drop flight art attached to projectile")
	check(before-enemy.stats.health==expected and impacts==1,"one unchanged tier magic damage packet and impact signal")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no remaining projectile or duplicate legacy FX")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func native_cast() -> Node:
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	return ability

func extra_enemy(center: Vector2, temporary := false) -> Node:
	var enemy = make_unit("mouse",Vector2.ZERO,true)
	enemy.position = center-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	var caps: Array[int] = [3000,3000,3000]
	enemy.stats.max_health = caps
	enemy.stats.health = 3000
	enemy.unit_ai.set_physics_process(false)
	enemy.effects.set_physics_process(false)
	if temporary: enemy.set_meta("temporary_unit",true)
	others.append(enemy)
	return enemy

func verify_skill(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var aim: Vector2 = fixture[1]
	var direction: String = fixture[2]
	var point: Vector2 = enemy.get_battle_center()
	var victims: Array[Node] = []
	# Unique dense center locks the intended point in every direction.
	for i in 6: victims.append(extra_enemy(point+aim.rotated(i*TAU/6.0)*105.0,i==5))
	var outside := extra_enemy(point+aim.orthogonal()*155.0)
	var pool: Array = [enemy]
	pool.append_array(others)
	service.prepare_team([actor],pool,"blue_whale_skill_qa")
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	check(not ability.context.is_empty() and service._ref(ability.context.get("target"))==enemy,"native area skill chooses the dense central target")
	check(ability.context.get("point",Vector2.ZERO).is_equal_approx(point),"native skill locks original cast point")
	if not baseline: check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("attack_"+direction),"native skill uses approved directional body fallback")
	# Move the selected enemy after windup begins: the area must not follow it.
	enemy.position += aim*300.0
	await create_timer(.2).timeout
	check(victims.all(func(v):return v.stats.health==3000) and not emitted.has("skill_hit"),"area windup never deals damage early")
	await create_timer(1.05).timeout
	var expected := roundi([.4,.759,1.482][tier-1]*actor.stats.get_ability_power())
	var bonus := roundi([.4,.759,1.482][tier-1]*actor.stats.get_ability_power()*1.25)
	var damaged := victims.filter(func(v):return v.stats.health<3000)
	check(damaged.size()==5,"native area cap is five of the six remaining in-radius enemies")
	check(victims[5].stats.health==3000-bonus,"temporary enemy is prioritized and receives25percent bonus")
	for victim in damaged:
		if victim!=victims[5]: check(3000-victim.stats.health==expected,"normal area recipient receives unchanged tier AP packet")
	check(enemy.stats.health==1000 and outside.stats.health==3000,"moved target and enemy beyond136px are unaffected")
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(releases.size()==1 and releases[0].family=="voice_release" and releases[0].facing==direction,"native sound release keeps locked cast direction")
	if not baseline and releases.size()==1: check(releases[0].clip=="attack_"+direction and releases[0].frame in [3,4,5],"native sound release holds approved contact pose")
	check(hits.size()==5 and hits.all(func(r):return r.family=="tide_burst"),"five actual area-hit visuals, no cosmetic-only accepted hit")
	for victim in damaged: check(hits.filter(func(r):return r.target==victim.get_instance_id()).size()==1,"one tide hit per actual damaged victim")
	var bursts := events.filter(func(r):return r.event=="area_burst")
	check(bursts.size()==1 and bursts[0].position.is_equal_approx(point) and is_equal_approx(bursts[0].radius,136.0),"native zone keeps locked point and136px radius")
	check(receipts.filter(func(r):return r.kind=="area_burst" and r.family=="tide_burst").size()==1,"one native area-zone effect")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"skill makes no ordinary projectile or duplicate legacy effect")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","normal_damage":expected,"temporary_damage":bonus,"damaged_count":damaged.size(),"locked_point":str(point),"radius":136,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)
