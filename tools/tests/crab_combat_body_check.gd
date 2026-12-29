extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real single-pincer contact, native disarming clamp and first-hit armor; all three tiers/eight directions.
## Real BattleUnit/AutoAttackState/native skill; never a playable alternative scene.
var actor: Node
var service: Node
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
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_clamp(tier,direction,false)
			await verify_clamp(tier,direction,true)
			if baseline: break
		if baseline: break
	for tier in [1,2,3]:
		await verify_shell(tier)
	check(coverage.size()==(6 if baseline else 75),"full attack and native normal/boss control coverage")
	var report := {"animal":"crab","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/crab_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func make_unit(id: String, at: Vector2, enemy := false):
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate(true)
	unit.stats.team = 1 if enemy else 0
	var caps: Array[int] = [1000,1000,1000]
	if enemy: unit.stats.max_health = caps
	# Recipient health and resistance are controlled; animal AD/tier values are real.
	if enemy:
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
	# Accepted normal contact flashes are recipient-owned, whereas release/passive FX are caster-owned.
	if node.get_script()==FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("crab",Vector2(400,450))
	actor.stats.tier = tier
	actor.stats.health = actor.stats.get_max_health()
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts+=1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*48.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"crab_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==60,"physical melee with native60mana clamp skill")
	check(actor.stats.get_attack_damage()==[7,12,20][tier-1],"real tier attack values retained")
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.get_frame_count(clip)==8,"all eight reviewed attack poses")
		check(frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"current reviewed attack atlas")
		var cast_clip := StringName("cast_"+direction)
		check(frames.get_frame_count(cast_clip)==8,"all eight reviewed cast poses")
		check(frames.get_frame_texture(cast_clip,4).atlas.resource_path.ends_with("cast_combat_8dir_20261102.png"),"current reviewed cast atlas")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop(); service.queue_free(); actor.queue_free(); enemy.queue_free()
	await process_frame
	await process_frame

func strike(enemy: Node,aim: Vector2,direction: String,expected: int) -> Dictionary:
	receipts.clear(); emitted.clear(); impacts=0
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var frames: SpriteFrames = actor.skin.sprite_frames
	var clip := StringName("attack_"+direction)
	# Baseline observes the old two-frame placeholder (contact1). The new
	# delivery must independently satisfy the explicit reviewed contact4 checks.
	var contact := clampi(int(frames.get_meta("impact_frames",{}).get(str(clip),2)),0,frames.get_frame_count(clip)-1) if baseline else 4
	var before_contact := func():
		if actor.skin.current_action == &"attack" and actor.skin.frame < contact:
			check(enemy.stats.health == before, "no damage in any pre-contact body frame")
	actor.skin.frame_changed.connect(before_contact)
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(before_contact)
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="pincer" and releases[0].facing==direction and releases[0].source==actor.get_instance_id(),"one directional short claw release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"claw release at current reviewed contact4")
	check(hits.size()==1 and hits[0].family=="hit_spark" and hits[0].target==enemy.get_instance_id(),"one accepted normal hit on actual victim")
	check(before-enemy.stats.health==expected and impacts==1,"one real attack signal and unchanged damage packet total")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no invented projectile or duplicate legacy effect")
	return {"damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)}

func verify_attack(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"real melee range")
	node_added.connect(observe)
	var result := await strike(enemy,f[1],f[2],[7,12,20][tier-1])
	check(not receipts.any(func(r):return r.kind=="passive_hit" or r.kind=="evade"),"ordinary attack never invents passive trigger")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_clamp(tier: int,direction_index: int,boss: bool) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node = f[0]
	enemy.stats.is_boss = boss
	await process_frame
	node_added.connect(observe)
	actor.stats.mana = actor.stats.max_mana
	check(service.can_start_skill(actor),"native nearby clamp target selected")
	actor.unit_ai.enabled = true
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.set_process(false)
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	await process_frame
	await process_frame
	check(actor.stats.mana==0 and actor.skin.current_action==&"cast","native CastState spends mana and starts body")
	await create_timer(.07).timeout
	check(enemy.stats.health==before and not enemy.effects.debuffs.has("animal_crab"),"no clamp damage or disarm before contact")
	await create_timer(.56).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(releases.size()==1 and releases[0].family=="double_pincer" and releases[0].source==actor.get_instance_id(),"one actual double-pincer skill release")
	if not baseline and releases.size()==1:
		check(releases[0].frame==4 and releases[0].clip=="cast_"+str(f[2]) and releases[0].facing==f[2],"native clamp resolves at current body contact4")
	check(hits.size()==1 and hits[0].family=="hit_spark" and hits[0].target==enemy.get_instance_id(),"one actual victim-bound skill hit")
	var expected := roundi([7,12,20][tier-1]*[1.8,2.1,2.4][tier-1])
	check(before-enemy.stats.health==expected and impacts==0,"native tier-scaled skill damage, no duplicate ordinary impact")
	if boss:
		check(enemy.effects.strongest("disarmed")==0 and is_equal_approx(enemy.effects.strongest("attack_slow"),.15),"boss receives native15percent attack slow rather than disarm")
	else:
		check(enemy.effects.strongest("disarmed")==1 and enemy.effects.strongest("move_slow")==0,"ordinary target gets disarm with no invented movement slow")
	var family := "slow_sign" if boss else "disarm_sign"
	var signs := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.target_id==enemy.get_instance_id() and e.effect_key==family and not e.is_queued_for_deletion())
	check(signs.size()==1,"one actual target-following control sign")
	var seconds := 1.4+.2*(tier-1)
	check(is_equal_approx(enemy.effects.debuffs.get("animal_crab",{}).get("time",0),seconds),"native1.4/1.6/1.8second tier duration")
	enemy.effects.tick(seconds+.01)
	service._tick_visuals()
	await process_frame
	check(not enemy.effects.debuffs.has("animal_crab") and signs.all(func(e):return not is_instance_valid(e) or e.is_queued_for_deletion()),"expired gameplay control removes its visual")
	check(not actor.effects.timed_modifiers.has("animal_crab"),"outgoing cast cannot trigger incoming-hit shell passive")
	check(legacy_count==0 and get_nodes_in_group("battle_projectiles").is_empty(),"no invented projectile or duplicate legacy effect")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_clamp_boss" if boss else "native_clamp","damage":before-enemy.stats.health,"seconds":seconds,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_shell(tier: int) -> void:
	var f := setup(tier,1)
	var enemy: Node = f[0]
	await process_frame
	node_added.connect(observe)
	var armor_before: float = actor.get_resistance(false)
	var packet: Dictionary = enemy.combat_source()
	packet.merge({"normal_attack":false,"damage_kind":"physical","no_mana":true},true)
	actor._on_hurt(3.0,packet)
	check(not actor.effects.timed_modifiers.has("animal_crab"),"non-normal damage cannot trigger shell")
	actor.stats.health=actor.stats.get_max_health()
	packet["normal_attack"]=true
	actor._on_hurt(3.0,packet)
	var amount := 6.0+3.0*tier
	check(service._state(actor).used.get("shell",false) and is_equal_approx(actor.get_resistance(false),armor_before+amount),"first incoming normal hit grants native9/12/15armor")
	var guards := receipts.filter(func(r):return r.kind=="status" and r.family=="armor_sign")
	check(guards.size()==1 and guards[0].source==actor.get_instance_id() and guards[0].target==actor.get_instance_id(),"one armor overlay belongs to actual protected crab")
	actor.effects.tick(.8)
	actor._on_hurt(3.0,packet)
	check(is_equal_approx(actor.effects.timed_modifiers.get("animal_crab",{}).get("time",0),2.2),"second hit cannot refresh three-second shell")
	check(receipts.filter(func(r):return r.kind=="status" and r.family=="armor_sign").size()==1,"second hit does not duplicate armor artwork")
	actor.effects.tick(2.21)
	service._tick_visuals()
	await process_frame
	check(not actor.effects.timed_modifiers.has("animal_crab") and is_equal_approx(actor.get_resistance(false),armor_before),"native shell armor expires")
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.effect_key=="armor_sign" and not e.is_queued_for_deletion()).is_empty(),"expired armor sign removed")
	actor.stats.health=actor.stats.get_max_health()
	actor._on_hurt(3.0,packet)
	check(not actor.effects.timed_modifiers.has("animal_crab"),"consumed shell cannot retrigger in same battle")
	coverage.append({"tier":tier,"action":"native_once_only_shell","armor":amount,"seconds":3.0,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)
