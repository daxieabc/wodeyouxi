extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Catches stale attack sprites, premature hits, cosmetic-only evasion and repeatable riposte charges.
## Real BattleUnit/AutoAttackState/native passive; never a playable alternative scene.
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
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_riposte(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48),"full attack and native passive coverage")
	var report := {"animal":"red_panda","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/red_panda_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func make_unit(id: String, at: Vector2, enemy := false):
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate(true)
	unit.stats.team = 1 if enemy else 0
	var caps: Array[int] = [1000,1000,1000]
	unit.stats.max_health = caps
	# Recipient health and resistance are controlled; animal AD/tier values are real.
	if enemy:
		unit.stats.armor = 0
		unit.stats.magic_resist = 0
	root.add_child(unit)
	unit.stats.health = 1000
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
	actor = make_unit("red_panda",Vector2(400,450))
	actor.stats.tier = tier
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
	service.prepare_team([actor],[enemy],"red_panda_native_qa")
	# Deterministic real probability sequence, never force a dodge/result or passive charge.
	service._rng.seed = 202611051
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"physical melee with native passive only")
	check(actor.stats.get_attack_damage()==[9,15,27][tier-1],"real tier attack values retained")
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
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.06).timeout
	if not baseline: check(enemy.stats.health==before and not emitted.has("impact"),"no ordinary or passive damage before body contact")
	await create_timer(.4).timeout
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
	var result := await strike(enemy,f[1],f[2],[9,15,27][tier-1])
	check(not receipts.any(func(r):return r.kind=="passive_hit" or r.kind=="evade"),"ordinary attack never invents passive trigger")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_riposte(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	node_added.connect(observe)
	var origin: Vector2=actor.global_position
	var texture = actor.skin.sprite_frames.get_frame_texture(actor.skin.animation,actor.skin.frame)
	var source: Dictionary=enemy.combat_source()
	source["normal_attack"]=false
	var health_before: int=actor.stats.health
	actor._on_hurt(1.0,source)
	check(actor.stats.health==health_before-1 and not events.any(func(e):return e.event=="evade"),"non-normal packet cannot trigger evasion")
	source["normal_attack"]=true
	var dodges:=0
	var attempts:=0
	while attempts<64 and dodges<2:
		attempts+=1
		source["attack_token"]="red_panda_incoming_"+str(attempts)
		health_before=actor.stats.health
		actor._on_hurt(1.0,source)
		if actor.stats.health==health_before: dodges+=1
	check(dodges==2 and events.filter(func(e):return e.event=="evade").size()==2,"two real avoided normal packets own exactly two dodge events")
	check(actor.global_position==origin and actor.skin.current_action==&"idle","evasion effect does not move gameplay body or invent cast")
	check(service._state(actor).used.get("riposte",false),"native avoidance reserves a real riposte")
	await process_frame
	var echoes:=get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.kind=="evade")
	check(not echoes.is_empty(),"actual native dodge owns its visible effect")
	for echo in echoes:
		var pose=echo.get_node_or_null("PoseAfterimage")
		check(pose!=null and pose.texture==texture and pose.material is ShaderMaterial,"dodge outline snapshots current directional pose")
	var marks:=get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.effect_key=="charge_sign" and not e.is_queued_for_deletion())
	check(marks.size()==1,"repeated dodges reserve at most one counter charge mark")
	await create_timer(.32).timeout
	check(echoes.all(func(e):return not is_instance_valid(e)),"defensive outline expires promptly")
	var enhanced:=await strike(enemy,f[1],f[2],[14,27,54][tier-1])
	var counters:=receipts.filter(func(r):return r.kind=="passive_hit")
	check(counters.size()==1 and counters[0].family=="claw_swipe" and counters[0].target==enemy.get_instance_id(),"actual bonus damage owns one counter claw edge on the victim")
	if not baseline and counters.size()==1: check(counters[0].frame==4 and counters[0].clip=="attack_"+str(f[2]),"counter damage and FX share current attack contact")
	check(not service._state(actor).used.get("riposte",false),"first successful counter consumes native charge")
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==actor.get_instance_id() and e.effect_key=="charge_sign" and not e.is_queued_for_deletion()).is_empty(),"consumed charge removes its mark")
	var ordinary:=await strike(enemy,f[1],f[2],[9,15,27][tier-1])
	check(not receipts.any(func(r):return r.kind=="passive_hit"),"second ordinary attack cannot spend charge twice")
	check(service.start_skill(actor).is_empty(),"no fabricated active skill for passive-only animal")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_dodge_riposte","attempts":attempts,"dodges":dodges,"enhanced":enhanced,"following_ordinary":ordinary,"events":events.duplicate(true)})
	await cleanup(enemy)
