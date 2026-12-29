extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production melee magic attack and native highest-health-target voice skill.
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
	var report := {"animal":"orca","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/orca_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("orca",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	actor.effects.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts += 1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*48.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	enemy.effects.set_physics_process(false)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner != actor: return
		var target = context.get("target")
		events.append({"event":event,"key":str(context.get("key","")),"target":target.get_instance_id() if is_instance_valid(target) else 0,
			"body_status":_body_shader_mask(target.skin) if is_instance_valid(target) else 0}))
	others.clear()
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and actor.stats.uses_magic_attack(),"orca remains magic melee, not a new projectile unit")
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
	service.prepare_team([actor],[enemy],"orca_attack_qa")
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"victim inside actual melee reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var expected := roundi(actor.get_basic_attack_damage())
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack",fixture[1],.28)
	await create_timer(.06).timeout
	if not baseline: check(enemy.stats.health==before and not emitted.has("impact"),"no early damage in ordinary windup")
	await create_timer(.4).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="voice_release" and releases[0].facing==direction,"one directional sound release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"voice release at authored contact4")
	check(hits.size()==1 and hits[0].family=="voice_hit" and hits[0].target==enemy.get_instance_id(),"one actual victim sound hit")
	check(before-enemy.stats.health==expected and impacts==1,"one unchanged tier magic damage packet and body contact signal")
	check(get_nodes_in_group("battle_projectiles").is_empty() and not receipts.any(func(r):return r.kind=="projectile") and legacy_count==0,"no invented projectile or duplicate legacy effects")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func extra_enemy(aim: Vector2,distance: float,health: int) -> Node:
	var enemy = make_unit("mouse",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*distance-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	# Duplicated fixture resources can share Arrays; each victim needs its own cap.
	var caps: Array[int] = [health,health,health]
	enemy.stats.max_health = caps
	enemy.stats.health = health
	enemy.unit_ai.set_physics_process(false)
	enemy.effects.set_physics_process(false)
	others.append(enemy)
	return enemy

func native_cast() -> Node:
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	return ability

func verify_skill(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node = fixture[0]
	var direction: String = fixture[2]
	var aim: Vector2 = fixture[1]
	enemy.position = actor.get_battle_center()+aim*80.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	var caps: Array[int] = [2000,2000,2000]
	enemy.stats.max_health = caps
	enemy.stats.health = 2000
	var nearer := extra_enemy(-aim,40.0,1000)
	var far := extra_enemy(-aim,240.0,3000)
	service.prepare_team([actor],[nearer,far,enemy],"orca_skill_qa")
	await process_frame
	if baseline:
		print("ORCA_SKILL_FIXTURE ",JSON.stringify([{"id":enemy.get_instance_id(),"max_health":enemy.stats.get_max_health(),"distance":service._distance(actor,enemy)},{"id":nearer.get_instance_id(),"max_health":nearer.stats.get_max_health(),"distance":service._distance(actor,nearer)},{"id":far.get_instance_id(),"max_health":far.stats.get_max_health(),"distance":service._distance(actor,far)}]))
	node_added.connect(observe)
	var ability := native_cast()
	check(not ability.context.is_empty() and service._ref(ability.context.get("target"))==enemy,"native skill selects highest max-health enemy inside96px")
	if not baseline: check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("attack_"+direction),"native skill uses approved directional body fallback")
	await create_timer(.08).timeout
	check(enemy.stats.health==2000 and not enemy.effects.debuffs.has("animal_orca"),"skill windup applies neither hit nor debuff early")
	await create_timer(.7).timeout
	var expected := roundi([.644,1.216,2.376][tier-1]*actor.stats.get_ability_power())
	check(2000-enemy.stats.health==expected and nearer.stats.health==1000 and far.stats.health==3000,"one unchanged tier AP skill packet to selected victim only")
	check(is_equal_approx(enemy.effects.strongest("magic_resist_reduction"),.18) and is_equal_approx(enemy.effects.debuffs.get("animal_orca",{}).get("time",0.0),4.0),"actual18percent MR reduction for4seconds")
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	check(releases.size()==1 and releases[0].family=="voice_release","one native voice resolve")
	if not baseline and releases.size()==1: check(releases[0].clip=="attack_"+direction and releases[0].frame in [3,4,5],"native voice release at approved contact pose")
	check(hits.size()==1 and hits[0].family=="voice_hit" and hits[0].target==enemy.get_instance_id(),"accepted skill hit belongs to selected victim")
	check(events.filter(func(r):return r.event=="status" and r.key=="magic_break" and r.target==enemy.get_instance_id() and r.body_status==2).size()==1,
		"magic resistance break appears once on the accepted victim's body")
	check(not receipts.any(func(r):return r.kind=="status" and r.family=="magic_break_sign"), "magic resistance break has no duplicate badge")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"skill does not invent ordinary hit or projectile")
	enemy.effects.tick(4.01)
	service.tick(.01)
	await process_frame
	check(not enemy.effects.debuffs.has("animal_orca") and is_zero_approx(enemy.effects.strongest("magic_resist_reduction")),"MR reduction expires")
	check(_body_shader_mask(enemy.skin) == 0, "expired magic resistance break leaves no shader mark")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","damage":2000-enemy.stats.health,"expected":expected,"debuff":.18,"seconds":4.0,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)
