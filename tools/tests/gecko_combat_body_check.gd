extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual production attack state and low-health escape; no playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[String] = []
var coverage: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"),"isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_escape(tier,direction)
	var report := {"animal":"gecko","passed":failures.is_empty(),"body_verified":failures.is_empty(),"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir(),"skill_body":"Actual passive escape snapshots the current reviewed pose; no invented active cast, tail cut or teleport."}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/gecko_combat_event_validation.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"facing":str(node.facing),"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("gecko",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	actor.effects.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*40.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.prepare_team([actor],[enemy],"gecko_body_qa:%d:%d"%[tier,direction_index])
	service.visual_event_emitted.connect(func(owner: Node,event: String,_context: Dictionary):
		if owner==actor: events.append(event))
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	var clip := StringName("attack_"+direction)
	check(actor.skin.sprite_frames.get_frame_count(clip)==8,"eight reviewed body frames")
	var texture = actor.skin.sprite_frames.get_frame_texture(clip,4)
	check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"actual reviewed atlas consumed")
	check(actor.skin.sprite_frames.has_meta("impact_frames"),"explicit authored impact metadata loaded")
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop()
	service.queue_free()
	actor.queue_free()
	enemy.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"actual enemy inside melee reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var expected := roundi(actor.get_basic_attack_damage())
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",fixture[1],.28)
	await create_timer(.40).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var impacts := receipts.filter(func(r):return r.kind=="impact")
	check(before-enemy.stats.health==expected,"one real unchanged melee damage packet")
	check(releases.size()==1 and releases[0].family=="claw_swipe" and releases[0].frame==4 and releases[0].clip=="attack_"+direction and releases[0].facing==direction,"one directional claw swipe at reviewed frame4")
	check(impacts.size()==1 and impacts[0].family=="hit_spark" and impacts[0].frame==4 and impacts[0].target==enemy.get_instance_id(),"actual victim hit spark at contact")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no extra projectiles or duplicate legacy effects")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_escape(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	await process_frame
	node_added.connect(observe)
	actor.stats.health = 400
	service.tick(.01)
	check(events.is_empty() and actor.effects.shield_total()==0,"40percent does not trigger below40percent passive")
	actor.stats.health = 390
	actor.skin.play_action(&"attack",fixture[1],.28)
	actor.skin.pause()
	actor.skin.frame = 4
	var current_texture = actor.skin.sprite_frames.get_frame_texture(actor.skin.animation,actor.skin.frame)
	var origin: Vector2 = actor.global_position
	var skin_scale: Vector2 = actor.skin.scale
	var skin_offset: Vector2 = actor.skin.offset
	service.tick(.01)
	var expected := 250+50*(tier-1)
	check(actor.effects.shield_total()==expected and is_equal_approx(actor.effects.shields.get("animal_gecko_escape",{}).get("time",0.0),3.0),"tier-correct shield and duration")
	check(is_equal_approx(actor.effects.strongest("move_speed_bonus"),.20) and is_equal_approx(actor.effects.buffs.get("animal_gecko_escape",{}).get("time",0.0),3.0),"actual20percent haste for3seconds")
	check(events.count("escape")==1,"one real low-health escape event")
	check(receipts.any(func(r):return r.kind=="shield" and r.family=="leaf_shield" and r.target==actor.get_instance_id()),"own actual shield has leaf shield art")
	check(receipts.any(func(r):return r.kind=="status" and r.family=="speed_lines" and r.target==actor.get_instance_id()),"actual haste connects speed lines")
	var echoes := get_nodes_in_group("pixelfx_trial").filter(func(fx):return fx.kind=="escape" and fx.source_id==actor.get_instance_id())
	check(echoes.size()==1,"one real escape visual")
	var echo: Node = echoes[0] if echoes.size()==1 else null
	if echo:
		var pose := echo.get_node_or_null("PoseAfterimage") as Sprite2D
		check(pose!=null and pose.texture==current_texture,"escape snapshots exact reviewed directional contact pose")
		if pose:
			check(pose.material==null and pose.offset==skin_offset and pose.global_scale.is_equal_approx(actor.skin.global_scale),"faithful current pose geometry without redraw")
			check(pose.global_position.distance_to(actor.skin.global_position)>=2.0 and pose.global_position.distance_to(actor.skin.global_position)<=4.0,"small cosmetic rear offset")
	check(actor.global_position==origin and actor.skin.scale==skin_scale and actor.skin.offset==skin_offset and actor.skin.animation==StringName("attack_"+direction),"escape does not teleport, rescale or replace body action")
	service.tick(.1)
	check(events.count("escape")==1,"low-health passive does not repeat")
	await create_timer(.32).timeout
	check(not is_instance_valid(echo),"afterimage has short finite lifetime")
	actor.effects.tick(3.01)
	service.tick(3.01)
	await process_frame
	check(actor.effects.shield_total()==0 and not actor.effects.buffs.has("animal_gecko_escape"),"actual shield and haste expire")
	check(events.count("escape")==1 and enemy.stats.health==1000 and actor.stats.max_mana==0,"passive remains once per battle with no invented cast or damage")
	check(not receipts.any(func(r):return r.kind in ["release","impact","cast_start","cast_resolve"]),"passive does not fabricate attack/cast effects")
	check(get_nodes_in_group("pixelfx_trial").filter(func(fx):return fx.source_id==actor.get_instance_id() and not fx.is_queued_for_deletion()).is_empty(),"status expiry removes all owned passive effects")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","shield":expected,"haste":.20,"seconds":3.0,"snapshot_clip":"attack_"+direction,"snapshot_frame":4,"events":events.duplicate(),"receipts":receipts.duplicate(true)})
	await cleanup(enemy)
