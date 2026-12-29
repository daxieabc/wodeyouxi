extends "res://tools/tests/koala_combat_body_check.gd"
## Native magic-melee kick and ally rescue through production components.
## No new playable scene; baseline explicitly does not verify new artwork.
var partner: Node

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_kangaroo_qa"),"isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	root.get_node("UnitNavigation").walkable_bounds = Rect2(0,0,1200,1000)
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_rescue(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48),"all three tiers/eight directions: ordinary attack and native rescue")
	var report := {"animal":"kangaroo","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/kangaroo_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func setup(tier: int,direction_index: int) -> Array:
	actor = make_unit("kangaroo",Vector2(450,400))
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
	service.prepare_team([actor],[enemy],"kangaroo_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and actor.stats.uses_magic_attack() and actor.stats.max_mana==80,"native magic melee and80mana rescue retained")
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		for action in ["attack","cast"]:
			var clip := StringName(action+"_"+direction)
			check(frames.has_animation(clip) and frames.get_frame_count(clip)==8,"all eight reviewed "+str(clip)+" poses")
			if frames.has_animation(clip) and frames.get_frame_count(clip)>4:
				check(frames.get_frame_texture(clip,4).atlas.resource_path.ends_with(action+"_combat_8dir_20261102.png"),"current reviewed "+action+" atlas")
	return [enemy,aim,direction]

func strike(enemy: Node,aim: Vector2,direction: String,expected: int) -> Dictionary:
	receipts.clear(); emitted.clear(); impacts=0
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var frames: SpriteFrames = actor.skin.sprite_frames
	var clip := StringName("attack_"+direction)
	var contact := clampi(int(frames.get_meta("impact_frames",{}).get(str(clip),2)),0,frames.get_frame_count(clip)-1) if baseline else 4
	var before_contact := func():
		if actor.skin.current_action==&"attack" and actor.skin.frame<contact:
			check(enemy.stats.health==before,"no premature magic contact")
	actor.skin.frame_changed.connect(before_contact)
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(before_contact)
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="short_thrust" and releases[0].source==actor.get_instance_id() and releases[0].facing==direction,"one correctly oriented toe-contact thrust")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+direction,"current selected impact4 owns attack FX")
	check(hits.size()==1 and hits[0].family=="leaf_hit" and hits[0].target==enemy.get_instance_id(),"actual recipient gets one magic leaf contact")
	check(before-enemy.stats.health==expected and impacts==1,"one unchanged native magic damage packet")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no invented projectile or duplicate legacy effect")
	return {"damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)}

func verify_attack(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node = f[0]
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"real melee range")
	node_added.connect(observe)
	var result := await strike(enemy,f[1],f[2],[13,21,37][tier-1])
	check(not receipts.any(func(r):return r.kind in ["heal","guard","cast_resolve"]),"ordinary kick cannot invent rescue effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_rescue(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node = f[0]
	enemy.position = actor.get_battle_center()-Vector2(f[1])*150.0
	partner = make_unit("goat",Vector2.ZERO)
	partner.stats.max_health.assign([1000,1000,1000])
	partner.stats.armor = 0
	partner.stats.magic_resist = 0
	partner.stats.health = 200
	partner.position = actor.get_battle_center()+Vector2(f[1])*48.0-Vector2(partner.stats.footprint-Vector2i.ONE)*32.0
	service.prepare_team([actor,partner],[enemy],"kangaroo_rescue_qa")
	await process_frame
	node_added.connect(observe)
	var origin: Vector2 = partner.get_battle_center()
	actor.stats.mana = actor.stats.max_mana
	check(service.can_start_skill(actor),"real injured ally allows native rescue")
	actor.unit_ai.enabled = true
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.set_process(false)
	var state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	await process_frame
	await process_frame
	check(actor.stats.mana==0 and actor.skin.current_action==&"cast","real CastState consumes mana and starts rescue body")
	if not baseline: check(str(actor.skin.animation)=="cast_"+str(f[2]),"correct current native rescue direction")
	await create_timer(.07).timeout
	check(partner.stats.health==200 and partner.get_battle_center().is_equal_approx(origin),"no early heal or teleport during preparation")
	await create_timer(.56).timeout
	state.exit()
	var expected: int = [25,38,52][tier-1]
	check(partner.stats.health==200+expected,"native rescue tier heal unchanged")
	check(partner.get_meta("animal_rescued",false) and is_equal_approx(partner.get_battle_center().distance_to(origin),96.0),"production navigation owns one96pixel retreat")
	check(is_equal_approx(partner.effects.strongest("one_attack_protection"),.25),"native rescue grants next-hit25percent guard")
	var resolves := receipts.filter(func(r):return r.kind=="cast_resolve")
	check(resolves.size()==1 and resolves[0].family=="guard_arc","native release owns one guard arc")
	if not baseline and resolves.size()==1: check(resolves[0].frame==4 and resolves[0].clip=="cast_"+str(f[2]) and resolves[0].facing==f[2],"rescue body release4 and direction match")
	var heals := receipts.filter(func(r):return r.kind=="heal")
	var guards := receipts.filter(func(r):return r.kind=="status" and r.family=="guard_arc")
	check(heals.size()==1 and heals[0].family=="heal_ring" and heals[0].target==partner.get_instance_id(),"effective heal ring belongs to rescued ally")
	check(guards.size()==1 and guards[0].family=="guard_arc" and guards[0].target==partner.get_instance_id(),"guard artwork belongs to actual protection recipient")
	check(receipts.any(func(r):return r.kind=="movement" and r.family=="speed_lines" and r.target==partner.get_instance_id()),"rescue landing trail uses actual ally movement event")
	check(impacts==0 and not receipts.any(func(r):return r.kind in ["release","impact","skill_hit","projectile"]),"rescue creates no attack hit, damage or projectile")
	var cast_receipts := receipts.duplicate(true)
	var source: Dictionary = enemy.combat_source()
	source.merge({"normal_attack":true,"damage_kind":"physical"},true)
	var before: int = partner.stats.health
	partner._on_hurt(40.0,source)
	check(before-partner.stats.health==30 and partner.effects.strongest("one_attack_protection")==0,"first actual normal hit consumes25percent protection")
	before=partner.stats.health
	partner._on_hurt(40.0,source)
	check(before-partner.stats.health==40,"second normal hit has no duplicate reduction")
	# A second native cast can still heal this ally, but cannot move it or
	# recreate one-hit guard after its once-per-battle rescue was consumed.
	partner.stats.health=200
	partner.position=actor.get_battle_center()+Vector2(f[1])*48.0-Vector2(partner.stats.footprint-Vector2i.ONE)*32.0
	var second_origin: Vector2 = partner.get_battle_center()
	actor.stats.mana=actor.stats.max_mana
	receipts.clear()
	var second = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	second.enter()
	await create_timer(.65).timeout
	second.exit()
	check(partner.stats.health==200+expected and partner.get_battle_center().is_equal_approx(second_origin),"second native heal cannot teleport ally twice")
	check(partner.effects.strongest("one_attack_protection")==0 and not receipts.any(func(r):return r.kind=="movement" or r.kind=="status" and r.family=="guard_arc"),"second rescue cannot recreate guard or movement FX")
	check(legacy_count==0 and get_nodes_in_group("battle_projectiles").is_empty(),"rescue has no duplicate legacy art")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_rescue","heal":expected,"cast_receipts":cast_receipts,"events":events.duplicate(true),"second_cast":receipts.duplicate(true)})
	partner.queue_free()
	await cleanup(enemy)
