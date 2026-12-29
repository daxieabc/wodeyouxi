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
	await verify_empty_and_self()
	var report := {"animal":"manatee","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/manatee_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("manatee",Vector2(400,450))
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
		check(idle.atlas.resource_path.ends_with("standing_walkonly_8dir_v1.png"),"same approved idle identity on all directions")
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
	service.prepare_team([actor],[enemy],"manatee_attack_qa")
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
	check(enemy.stats.health==before and not emitted.has("impact"),"no damage before physical projectile contact")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="water_release" and releases[0].facing==direction,"directional water release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"water release at authored contact4")
	check(hits.size()==1 and hits[0].family=="water_hit" and hits[0].target==enemy.get_instance_id(),"one accepted water hit on actual target")
	check(receipts.any(func(r):return r.family=="leaf_water_orb"),"water orb flight art attached to projectile")
	check(before-enemy.stats.health==expected and impacts==1,"one unchanged tier magic damage packet and impact signal")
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
	var enemy: Node = fixture[0]
	var aim: Vector2 = fixture[1]
	var direction: String = fixture[2]
	var first := add_partner("goat",aim,96.0,400)
	var second := add_partner("mouse",aim,120.0,600)
	var nearer := add_partner("squirrel",-aim,48.0,800)
	var far := add_partner("goat",-aim,400.0,100)
	service.prepare_team([actor,nearer,far,second,first],[enemy],"manatee_support_qa")
	await process_frame
	node_added.connect(observe)
	# Trigger the tide mark through actual direct enemy skill damage.
	var source: Dictionary = enemy.combat_source()
	source.merge({"normal_attack":false,"damage_kind":"magic","no_mana":true},true)
	first._on_hurt(20.0,source)
	await process_frame
	check(first.stats.health==380 and first.effects.strongest("animal_tide_mark")>0,"real enemy skill damage creates tide mark")
	check(receipts.any(func(r):return r.family=="tide_mark" and r.target==first.get_instance_id()),"mark art attaches to hurt ally")
	var ability := native_cast()
	check(not ability.context.is_empty(),"native support context legal")
	if not baseline: check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("attack_"+direction),"native support uses reviewed attack fallback toward recipient")
	await create_timer(.08).timeout
	check(first.stats.health==380 and second.stats.health==600 and first.effects.strongest("animal_tide_mark")>0,"windup cannot heal or consume mark early")
	await create_timer(.7).timeout
	var amount: float = 9.0*(1.0+.55*(tier-1))*(.65+.35*actor.stats.gold_cost)*actor.stats.ability_power/100.0
	check(first.stats.health==380+roundi(amount*1.35) and second.stats.health==600+roundi(amount),"two lowest-health eligible allies receive unchanged tier heal and35percent mark bonus")
	check(nearer.stats.health==800 and far.stats.health==100 and actor.stats.health==1000 and enemy.stats.health==1000,"nearer healthy, out-of-range, self and enemy are untouched")
	check(not first.effects.buffs.has("animal_tide_mark"),"real heal consumes its tide mark")
	var heals := receipts.filter(func(r):return r.kind=="heal")
	check(heals.size()==2 and heals.all(func(r):return r.family=="water_heal" and r.target in [first.get_instance_id(),second.get_instance_id()]),"exactly two water-heal effects attach to actual recipients")
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	check(releases.size()==1 and releases[0].family=="water_release","one native support release")
	if not baseline and releases.size()==1: check(releases[0].clip=="attack_"+direction and releases[0].frame in [3,4,5],"support release at reviewed contact pose")
	check(not emitted.has("release") and not emitted.has("impact") and get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"support creates no ordinary projectile or duplicate hit")
	# This fixture disables automatic service ticks; run the real cleanup lifecycle.
	service.tick(.01)
	await process_frame
	check(not get_nodes_in_group("pixelfx_trial").any(func(f):return is_instance_valid(f) and not f.is_queued_for_deletion() and f.effect_key=="tide_mark"),"consumed tide mark leaves no persistent art")
	coverage.append({"tier":tier,"direction":direction,"action":"skill","heal":roundi(amount),"marked_heal":roundi(amount*1.35),"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)

func verify_empty_and_self() -> void:
	var fixture := setup(1,0)
	var enemy: Node = fixture[0]
	service.prepare_team([actor],[enemy],"manatee_empty_qa")
	await process_frame
	node_added.connect(observe)
	var empty := native_cast()
	check(empty.context.is_empty() and receipts.is_empty(),"no injured ally means no invented cast or healing")
	actor.stats.health = 500
	var self_cast := native_cast()
	check(not self_cast.context.is_empty(),"self is an eligible injured ally")
	await create_timer(.8).timeout
	check(actor.stats.health==500+roundi(9.0*(.65+.35*actor.stats.gold_cost)),"native self-heal remains supported")
	check(receipts.filter(func(r):return r.kind=="heal" and r.target==actor.get_instance_id()).size()==1,"self-heal art belongs to self")
	await cleanup(enemy)
