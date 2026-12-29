extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production units, physical tongue projectile and real slow skill; no playable mode.
## --baseline checks existing event wiring only, never approves new body artwork.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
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
	var report := {"animal":"frog","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/frog_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing),"at":Time.get_ticks_msec()})

func capture_event(owner: Node,event: String,context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	events.append({"event":event,"target":target.get_instance_id() if is_instance_valid(target) else 0,"from":str(context.get("from")),"to":str(context.get("to")),"at":Time.get_ticks_msec()})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("frog",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	# Frog range is two cells; the giraffe fixture's160px exceeds actual reach.
	enemy.position = actor.get_battle_center()+aim*96.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.allow_progression = false
	service.prepare_team([actor],[enemy],"frog_body_qa:%d:%d"%[tier,direction_index])
	service.visual_event_emitted.connect(capture_event)
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	if not baseline:
		var clip := StringName("attack_"+direction)
		check(actor.skin.sprite_frames.has_animation(clip),"native directional attack exists")
		if actor.skin.sprite_frames.has_animation(clip):
			check(actor.skin.sprite_frames.get_frame_count(clip)==8,"eight reviewed body frames")
			var texture = actor.skin.sprite_frames.get_frame_texture(clip,4)
			check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"actual new reviewed atlas is consumed")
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
	var aim: Vector2 = fixture[1]
	var direction: String = fixture[2]
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"fixture in actual ranged reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var expected := roundi(actor.stats.get_basic_attack_damage())
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",aim,.28)
	for attempt in 50:
		if int(emitted.get("release",0))>0: break
		await create_timer(.01).timeout
	var projectiles := get_nodes_in_group("battle_projectiles")
	check(int(emitted.get("release",0))==1 and projectiles.size()==1,"one release and one actual tongue projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no ranged damage before physical contact")
	if projectiles.size()==1:
		var projectile: Node = projectiles[0]
		var line := projectile.get_node_or_null("TongueTether") as Line2D
		var art := projectile.get_node_or_null("AttackPresentation") as Node2D
		check(line!=null and art!=null,"real tongue has tether and pixel tip")
		if line and art:
			check(line.get_point_count()==2 and line.get_point_position(1).is_equal_approx(art.global_position),"tongue reaches current physical tip")
			check(not line.antialiased and is_equal_approx(line.width,2.0),"two-pixel crisp tether")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var impacts := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="tongue_release" and releases[0].facing==direction,"directional tongue release")
	if not baseline and releases.size()==1:
		check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"new reviewed contact frame4 owns release")
	check(impacts.size()==1 and impacts[0].family=="water_hit" and impacts[0].target==enemy.get_instance_id(),"one actual target water contact")
	check(before-enemy.stats.health==expected,"one original AP-scaled magic damage packet")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"contact cleans projectile without duplicate legacy FX")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_skill(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	var origin := str(actor.get_battle_center())
	var destination := str(enemy.get_battle_center())
	var expected := roundi(actor.stats.get_magic_skill_base()*1.2*actor.stats.get_ability_power()/100.0)
	await process_frame
	node_added.connect(observe)
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	check(actor.skin.current_action==&"cast","real skill starts UnitSprite cast")
	if not baseline:
		check(actor.skin.animation==StringName("attack_"+direction),"skill reuses reviewed attack facing")
	await create_timer(.12).timeout
	check(enemy.stats.health==1000 and not enemy.effects.debuffs.has("animal_frog"),"no skill damage or slow before release")
	await create_timer(.28).timeout
	var links := receipts.filter(func(r):return r.kind=="skill_link")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(links.size()==1 and links[0].family=="tongue_tip","accepted skill has one tongue path")
	check(hits.size()==1 and hits[0].family=="water_hit" and hits[0].target==enemy.get_instance_id(),"skill contact belongs to actual recipient")
	var path_events := events.filter(func(e):return e.event=="skill_link")
	check(path_events.size()==1 and path_events[0].from==origin and path_events[0].to==destination and path_events[0].target==enemy.get_instance_id(),"skill path binds actual caster and victim anchors")
	var live_paths := get_nodes_in_group("pixelfx_trial").filter(func(fx):return fx.kind=="skill_link" and fx.source_id==actor.get_instance_id())
	check(live_paths.size()==1,"actual skill path remains visible for anchor inspection")
	if live_paths.size()==1:
		var points: PackedVector2Array = live_paths[0].path_points
		check(points.size()==2 and points[1].is_equal_approx(enemy.get_battle_center()),"visual tongue retains actual victim endpoint")
		if points.size()==2:
			var facing: Vector2 = fixture[1]
			var displacement: Vector2 = points[0]-actor.get_battle_center()
			check(displacement.dot(facing)>8.0 and absf(displacement.cross(facing))<.01,"skill tongue begins forward at mouth rather than through body")
			check(points[0].distance_to(points[1])<actor.get_battle_center().distance_to(points[1]),"visual mouth offset shortens only the cosmetic path")
	check(1000-enemy.stats.health==expected,"original skill AP/tier scaling preserved")
	check(enemy.effects.debuffs.has("animal_frog"),"actual frog debuff exists")
	check(is_equal_approx(enemy.effects.strongest("attack_slow"),.22+.04*(tier-1)) and is_zero_approx(enemy.effects.strongest("move_slow")),"skill slows attacks only")
	check(receipts.any(func(r):return r.kind=="status" and r.family=="slow_sign" and r.target==enemy.get_instance_id()),"slow marker owned by real recipient")
	if not baseline:
		check(hits.all(func(r):return r.clip=="attack_"+direction and r.action=="cast" and r.frame in [3,4,5]),"skill contact aligns with reviewed release pose")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"skill neither duplicates normal attack nor invents physical projectile damage")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","damage":1000-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)
