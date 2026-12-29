extends "res://tools/tests/koala_combat_body_check.gd"
## Actual pounce navigation, accepted landing and first-hit armor break.
## Direct production component regression; no playable test mode.
var navigation_grid
var navigation_area
var pose_guards: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_snow_leopard_qa"),"isolated QA data")
	FX=load("res://components/pixel_combat_fx.gd")
	PROFILES=load("res://data/attack_profiles.gd")
	UNIT=load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"]=false
	root.get_node("PlayerStats").design_version="expedition_v0.3"
	navigation_grid=load("res://custom_nodes/unit_grid.gd").new()
	navigation_grid.size=Vector2i(18,16)
	navigation_area=load("res://custom_nodes/play_area.gd").new()
	navigation_area.unit_grid=navigation_grid
	navigation_area.tile_set=TileSet.new()
	navigation_area.tile_set.tile_size=Vector2i(64,64)
	root.add_child(navigation_grid);root.add_child(navigation_area)
	root.get_node("UnitNavigation").initialize(navigation_grid,navigation_area)
	Engine.max_fps=120
	var probe := "--probe" in OS.get_cmdline_user_args()
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_pounce(tier,direction)
			if probe:break
		if probe:break
	check(coverage.size()==(2 if probe else 48),"native attack and pounce coverage")
	for mode in ["near","target_lost","travel_exhausted"]:
		await verify_pose_exit(mode)
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/snow_leopard_combat_event_"+("probe" if probe else "validation")+".json",FileAccess.WRITE).store_string(JSON.stringify({"animal":"snow_leopard","passed":failures.is_empty(),"body_verified":not probe and failures.is_empty(),"failures":failures,"coverage":coverage,"pose_guards":pose_guards,"user_data_dir":OS.get_user_data_dir()},"\t"))
	root.get_node("UnitNavigation")._clear_navigation()
	navigation_area.queue_free();navigation_grid.queue_free()
	await process_frame
	finish()

func setup(tier: int,direction_index: int) -> Array:
	actor=make_unit("snow_leopard",Vector2(450,450))
	actor.stats.tier=tier
	actor.stats.health=actor.stats.get_max_health()
	actor.skin.configure(actor.stats)
	var aim:=Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts=0
	actor.skin.impact.connect(func():impacts+=1)
	var enemy=make_unit("goat",Vector2.ZERO,true)
	enemy.position=actor.get_battle_center()+aim*48.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service=load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression=false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner != actor: return
		var target = context.get("target")
		events.append({"event":event,"key":str(context.get("key","")),"target":target.get_instance_id() if is_instance_valid(target) else 0,"frame":actor.skin.frame,
			"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"actor_position":str(actor.get_battle_center()),
			"body_status":_body_shader_mask(target.skin) if is_instance_valid(target) else 0}))
	receipts.clear();events.clear();emitted.clear();legacy_count=0
	service.prepare_team([actor],[enemy],"snow_leopard_native_qa")
	var direction: String=actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==80,"native physical melee and80mana skill")
	check(actor.stats.get_attack_damage()==[18,30,51][tier-1],"native tier damage unchanged")
	var frames: SpriteFrames=actor.skin.sprite_frames
	for action in ["attack","cast"]:
		var clip:=StringName(action+"_"+direction)
		check(frames.has_animation(clip) and frames.get_frame_count(clip)==8,"eight directional "+action+" poses")
		if action=="cast":check(frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("cast_combat_8dir_20261102.png"),"reviewed cast atlas")
	return [enemy,aim,direction]

func strike(enemy: Node,aim: Vector2,direction: String,expected: int) -> Dictionary:
	receipts.clear();emitted.clear();impacts=0
	var before: int=enemy.stats.health
	var state=load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter();actor.attack_timer.stop()
	var prior:=func():
		if actor.skin.current_action==&"attack" and actor.skin.frame<4:check(enemy.stats.health==before,"no early normal damage")
	actor.skin.frame_changed.connect(prior)
	actor.skin.play_action(&"attack",aim,.28)
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(prior)
	state.exit()
	var releases:=receipts.filter(func(r):return r.kind=="release")
	var hits:=receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="claw_swipe" and releases[0].frame==4 and releases[0].clip=="attack_"+direction and releases[0].facing==direction,"one correctly directed existing attack contact4")
	check(hits.size()==1 and hits[0].family=="hit_spark" and hits[0].target==enemy.get_instance_id(),"accepted normal hit belongs to victim")
	check(before-enemy.stats.health==expected and impacts==1,"one unchanged normal damage packet")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no projectile or duplicate legacy art")
	return {"damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true)}

func verify_attack(tier: int,direction_index: int) -> void:
	var f:=setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	node_added.connect(observe)
	var result:=await strike(enemy,f[1],f[2],[18,30,51][tier-1])
	check(not enemy.effects.debuffs.has("animal_snow"),"ordinary hit before pounce has no armor break")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_pose_exit(mode: String) -> void:
	var f:=setup(1,0)
	var enemy: Node=f[0]
	enemy.position=actor.get_battle_center()+Vector2.RIGHT*(80.0 if mode=="near" else 180.0)
	await process_frame
	node_added.connect(observe)
	var before: int=enemy.stats.health
	var context: Dictionary=service.start_skill(actor)
	actor.skin.play_cast(Vector2.RIGHT,.28)
	actor.skin.sync_cast_release()
	check(service.resolve_skill(actor,context),"pose guard native resolution")
	if mode!="near":
		check(actor.skin._cast_pose_held and actor.skin.frame==4,"travel locks authored pose")
		if mode=="target_lost":enemy.stats.health=0
		else:service._state(actor).move_job.remaining=0.0
		service._tick_movement(actor,service._state(actor),.016)
		check(not receipts.any(func(r):return r.kind=="skill_hit"),"cancelled pounce has no invented landing")
	else:
		check(before-enemy.stats.health==32 and receipts.any(func(r):return r.kind=="skill_hit" and r.frame==4),"near target accepts one immediate contact")
	check(not actor.skin._cast_pose_held and not service._state(actor).has("move_job"),"near/failed travel releases held body")
	await create_timer(.35).timeout
	check(actor.skin.current_action==&"idle","pose returns to idle after recovery or cancel")
	pose_guards.append({"mode":mode,"receipts":receipts.duplicate(true),"events":events.duplicate(true),"held":actor.skin._cast_pose_held,"final_action":str(actor.skin.current_action)})
	await cleanup(enemy)

func verify_pounce(tier: int,direction_index: int) -> void:
	var f:=setup(tier,direction_index)
	var enemy: Node=f[0]
	enemy.position=actor.get_battle_center()+Vector2(f[1])*180.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	await process_frame
	node_added.connect(observe)
	var origin: Vector2=actor.get_battle_center()
	var before: int=enemy.stats.health
	actor.stats.mana=actor.stats.max_mana
	check(service.can_start_skill(actor),"native target is legal")
	actor.unit_ai.enabled=true
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.set_process(false)
	var state=load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	await process_frame
	await process_frame
	check(actor.stats.mana==0 and actor.skin.current_action==&"cast" and str(actor.skin.animation)=="cast_"+str(f[2]),"real cast consumes mana and starts current direction")
	await create_timer(.1).timeout
	check(enemy.stats.health==before and actor.get_battle_center().is_equal_approx(origin),"no early movement or damage in windup")
	service.set_physics_process(true)
	await create_timer(1.15).timeout
	service.set_physics_process(false)
	state.exit()
	var travel: float=actor.get_battle_center().distance_to(origin)
	var landing_damage: int=before-enemy.stats.health
	var expected: int=roundi([18,30,51][tier-1]*(1.8+.3*(tier-1)))
	check(travel>=79.0 and travel<=83.0,"real navigation moves until100px landing reach")
	check(landing_damage==expected,"native180/210/240percentAD landing damage")
	check(service._ref(service._state(actor).get("snow_target",null))==enemy,"landing records real first-hit recipient")
	check(not service._state(actor).has("move_job") and not actor.effects.buffs.has("animal_skill_moving"),"movement job and lock end on arrival")
	var release:=receipts.filter(func(r):return r.kind=="cast_resolve")
	var landing:=receipts.filter(func(r):return r.kind=="skill_hit")
	check(release.size()==1 and release[0].family=="speed_lines" and release[0].frame==4 and release[0].clip=="cast_"+str(f[2]),"cast release tied to reviewed contact4")
	check(landing.size()==1 and landing[0].family=="landing_dust" and landing[0].target==enemy.get_instance_id(),"one actual accepted landing dust")
	if landing.size()==1:check(landing[0].frame==4 and landing[0].clip=="cast_"+str(f[2]),"pounce body contact remains through real landing")
	check(receipts.any(func(r):return r.kind=="movement" and r.family=="speed_lines"),"native movement owns speed trail")
	check(impacts==0 and not receipts.any(func(r):return r.kind in ["release","impact","projectile"]),"cast produces no ordinary attack or invented projectile")
	var cast_receipts:=receipts.duplicate(true)
	var cast_events:=events.duplicate(true)
	# Move a target into genuine melee range for the post-pounce ordinary hit.
	# The production first-hit rule, not this fixture, owns the debuff.
	enemy.position=actor.get_battle_center()+Vector2(f[1])*48.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	await process_frame
	var first:=await strike(enemy,f[1],f[2],[18,30,51][tier-1])
	check(enemy.effects.debuffs.has("animal_snow") and is_equal_approx(enemy.effects.strongest("armor_reduction"),.22),"first accepted attack adds22percent armor break")
	check(not service._state(actor).has("snow_target"),"one-use landing mark consumed")
	check(events.any(func(r):return r.event=="status" and r.key=="armor_break" and r.target==enemy.get_instance_id() and r.frame==4 and r.body_status==1),
		"armor break shader appears at the first real normal contact frame")
	check(not receipts.any(func(r):return r.kind=="status" and r.family=="armor_break_sign"), "first contact does not duplicate the shader with a badge")
	enemy.effects._physics_process(4.1);service.tick(4.1)
	await process_frame
	check(not enemy.effects.debuffs.has("animal_snow") and _body_shader_mask(enemy.skin) == 0, "native four-second armor break and shader expire together")
	var second:=await strike(enemy,f[1],f[2],[18,30,51][tier-1])
	check(not enemy.effects.debuffs.has("animal_snow") and not receipts.any(func(r):return r.kind=="status"),"ordinary second hit cannot recreate break without another pounce")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_pounce","travel":travel,"damage":landing_damage,"expected":expected,"cast_receipts":cast_receipts,"cast_events":cast_events,"first_hit":first,"second_hit":second})
	await cleanup(enemy)
