extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production projectile, native support ability and real hurt/heal events.
var actor: Node
var service: Node
var partners: Array[Node] = []
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0
var original_geometry: Array = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"),"isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	original_geometry = JSON.parse_string(FileAccess.get_file_as_string("res://tools/tests/fixtures/beaver_geometry_before.json")).rows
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
	await verify_empty_and_self()
	var report := {"animal":"beaver","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/beaver_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("beaver",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	actor.effects.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts += 1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	# Two-cell range is 128; keep the projectile target inside it in every direction.
	enemy.position = actor.get_battle_center()+aim*120.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	enemy.unit_ai.set_physics_process(false)
	enemy.effects.set_physics_process(false)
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
		var original: Dictionary = original_geometry.filter(func(r): return int(r.tier)==tier and r.direction==direction)[0]
		check(idle.atlas.resource_path==original.texture and frames.get_frame_count(StringName("idle_"+direction))==int(original.frame_count),"original directional idle texture and frame count preserved")
		check(texture.get_meta("v13_anchor")==Vector2(.5,.875),"canonical128px anchor")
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
	service.prepare_team([actor],[enemy],"beaver_attack_qa")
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
	check(int(emitted.get("release",0))==1 and get_nodes_in_group("battle_projectiles").size()==1,"one actual wood projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no damage before physical projectile contact")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="throw_release" and releases[0].facing==direction,"directional wood release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"wood release at authored contact4")
	check(hits.size()==1 and hits[0].family=="wood_hit" and hits[0].target==enemy.get_instance_id(),"one accepted water hit on actual target")
	check(receipts.any(func(r):return r.family=="wood_chip"),"wood chip flight art attached to projectile")
	check(before-enemy.stats.health==expected and impacts==1,"one unchanged tier physical damage packet and impact signal")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no remaining projectile or duplicate legacy FX")
	coverage.append({"tier":tier,"direction":direction,"action":"attack","damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func add_partner(id: String,aim: Vector2,distance: float,health: int) -> Node:
	var friend = make_unit(id,Vector2.ZERO)
	friend.position = actor.get_battle_center()+aim*distance-Vector2(friend.stats.footprint-Vector2i.ONE)*32.0
	friend.unit_ai.set_physics_process(false)
	friend.effects.set_physics_process(false)
	friend.stats.health = health
	partners.append(friend)
	return friend

func native_cast() -> Node:
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	return ability

func verify_skill(tier: int,direction_index: int) -> void:
	var fixture := setup(tier,direction_index)
	var enemy: Node=fixture[0]
	var aim: Vector2=fixture[1]
	var direction: String=fixture[2]
	var strongest := add_partner("goat",aim,96.0,1000)
	strongest.stats.max_health.assign([2000,2000,2000])
	var smaller := add_partner("squirrel",-aim,48.0,1000)
	service.prepare_team([actor,smaller,strongest],[enemy],"beaver_shield_qa")
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	check(not ability.context.is_empty(),"native partner shield context legal")
	if not baseline: check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("cast_"+direction),"native shield uses dedicated reviewed cast in recipient direction")
	await create_timer(.08).timeout
	check(strongest.effects.shield_total()==0,"no shield before cast contact")
	await create_timer(.7).timeout
	var amount := roundi(2000.0*(.25+.04*(tier-1)))
	check(strongest.effects.shield_total()==amount and strongest.effects.shields.has("animal_dam"),"unchanged tier shield on highest-health partner")
	check(actor.effects.shield_total()==0 and smaller.effects.shield_total()==0 and enemy.effects.shield_total()==0,"no shield on unrelated recipients")
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	check(releases.size()==1 and releases[0].family=="guard_arc","one native guard release")
	if not baseline and releases.size()==1: check(releases[0].clip=="cast_"+direction and releases[0].frame==4,"guard resolves at dedicated cast contact4")
	var shields := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="wood_shield" and not e.is_queued_for_deletion())
	check(shields.size()==1 and shields[0].target_id==strongest.get_instance_id(),"wood shield follows actual protected partner")
	check(is_equal_approx(service.pull_distance_multiplier(strongest),.65),"first ordinary pull shortened by native dam passive")
	check(strongest.effects.shield_total()==amount-5,"first pull consumes exactly five shield")
	check(is_equal_approx(service.pull_distance_multiplier(strongest),1.0) and strongest.effects.shield_total()==amount-5,"second pull does not repeat the passive")
	var guards := receipts.filter(func(r):return r.kind=="guard")
	check(guards.size()==1 and guards[0].family=="anchor_sign" and guards[0].target==strongest.get_instance_id(),"one anchor sign on actual pulled partner")
	strongest.effects.tick(5.01)
	service._tick_visuals()
	await process_frame
	check(strongest.effects.shield_total()==0 and get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="wood_shield" and not e.is_queued_for_deletion()).is_empty(),"expired native shield removes owned wood visual")
	check(is_equal_approx(service.pull_distance_multiplier(strongest),1.0),"no guard without a live shield")
	check(events.any(func(e):return e.event=="status_end"),"shield lifetime closes")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"support never emits extra ordinary attack")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","shield":amount,"pull_cost":5,"recipients":1,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)

func verify_empty_and_self() -> void:
	var fixture := setup(1,0)
	var enemy: Node=fixture[0]
	service.prepare_team([actor],[enemy],"beaver_self_qa")
	await process_frame
	node_added.connect(observe)
	var self_cast := native_cast()
	check(not self_cast.context.is_empty(),"self is legal when no ally has greater max health")
	await create_timer(.8).timeout
	check(actor.effects.shield_total()==250,"native self shield unchanged")
	service.stop()
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="wood_shield" and not e.is_queued_for_deletion()).is_empty(),"battle end clears owned shield art")
	await cleanup(enemy)
	fixture=setup(1,0)
	enemy=fixture[0]
	var far := add_partner("goat",fixture[1],400.0,1000)
	far.stats.max_health.assign([2000,2000,2000])
	service.prepare_team([actor,far],[enemy],"beaver_range_qa")
	await process_frame
	node_added.connect(observe)
	var invalid := native_cast()
	check(invalid.context.is_empty() and receipts.is_empty(),"out-of-range bound partner does not receive remote shield or cosmetic cast")
	await cleanup(enemy)
