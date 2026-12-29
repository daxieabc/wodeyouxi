extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real single-paw attack and six-second native self-heal; no invented active cast.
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
	root.get_node("PlayerStats").hero_id = "warrior"
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_rest(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48),"full attack and native periodic rest coverage")
	var report := {"animal":"sloth","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/sloth_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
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
	actor = make_unit("sloth",Vector2(400,450))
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
	service.prepare_team([actor],[enemy],"sloth_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"physical melee with native passive-only rest")
	check(actor.stats.get_attack_damage()==[5,8,14][tier-1],"real tier attack values retained")
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.get_frame_count(clip)==8,"all eight reviewed attack poses")
		check(frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"current reviewed attack atlas")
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
	var before_contact := func():
		if actor.skin.current_action == &"attack" and actor.skin.frame < 4:
			check(enemy.stats.health == before, "no damage in any pre-contact body frame")
	actor.skin.frame_changed.connect(before_contact)
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(before_contact)
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="claw_swipe" and releases[0].facing==direction and releases[0].source==actor.get_instance_id(),"one directional short claw release")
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
	var result := await strike(enemy,f[1],f[2],[5,8,14][tier-1])
	check(not receipts.any(func(r):return r.kind=="passive_hit" or r.kind=="evade"),"ordinary attack never invents passive trigger")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)


func verify_rest(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node = f[0]
	await process_frame
	node_added.connect(observe)
	var cap: int = actor.stats.get_max_health()
	check(cap==[66,119,208][tier-1],"native tier health retained")
	actor.stats.health = roundi(cap*.3)
	var initial: int = actor.stats.health
	var amount := roundi(cap*(.06+.02*(tier-1)))
	service.tick(5.999)
	check(actor.stats.health==initial and events.is_empty(),"no periodic heal before six seconds")
	service.tick(.002)
	check(actor.stats.health-initial==amount,"native6/8/10percent self-heal")
	var heals := receipts.filter(func(r):return r.kind=="heal")
	check(heals.size()==1 and heals[0].family=="heal_ring" and heals[0].source==actor.get_instance_id() and heals[0].target==actor.get_instance_id(),"effective self-heal owns exactly one ground ring")
	check(events.size()==1 and events[0].event=="heal" and events[0].target==actor.get_instance_id(),"native rest event targets self")
	check(actor.skin.current_action==&"idle" and not service.can_start_skill(actor) and actor.stats.max_mana==0,"passive heal creates no fake cast body or mana skill")
	service.tick(0.0)
	check(actor.stats.health-initial==amount and events.size()==1,"same simulation time cannot retrigger rest")
	service.tick(5.999)
	check(actor.stats.health-initial==amount,"next heal respects full six-second cooldown")
	service.tick(.002)
	check(actor.stats.health-initial==amount*2 and events.size()==2,"second native period heals once")
	var rings := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.effect_key=="heal_ring" and not e.is_queued_for_deletion())
	check(rings.size()==1,"heals never accumulate duplicate attached rings")
	if rings.size()==1: check(rings[0].layers.size()==1 and rings[0].layers[0].z_index<actor.skin.z_index,"ring is below animal at ground anchor")
	actor.stats.health = cap
	service.tick(6.001)
	check(actor.stats.health==cap and events.size()==2,"full health creates no false healing event")
	actor.stats.health = initial
	actor.combat_finished = true
	service.tick(6.001)
	check(actor.stats.health==initial and events.size()==2,"finished combat prevents further heals")
	service.stop()
	var after_stop_count := events.size()
	check(events[-1].event=="battle_end", "stopping service emits its lifecycle event")
	service.tick(6.001)
	check(actor.stats.health==initial and events.size()==after_stop_count and events.filter(func(e):return e.event=="heal").size()==2,"stopped service cannot retrigger passive")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_six_second_rest","max_health":cap,"heal_each_period":amount,"events":events.duplicate(true),"receipts":receipts.duplicate(true)})
	await cleanup(enemy)
