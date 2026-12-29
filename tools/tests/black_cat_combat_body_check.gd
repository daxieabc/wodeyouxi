extends "res://tools/tests/snow_leopard_combat_body_check.gd"
## Actual native pursuit, low-health damage and kill transfer, with the new body.
var transfer_rows: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_black_cat_qa"),"isolated QA data")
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
			await verify_pursuit(tier,direction,false)
			if probe:break
			await verify_pursuit(tier,direction,true)
		if probe:break
		await verify_transfer(tier)
	check(coverage.size()==(2 if probe else 72),"native attack and high/low pursuit coverage")
	if not probe:
		for mode in ["near","target_lost","travel_exhausted"]:await verify_pose_exit(mode)
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/black_cat_combat_event_"+("probe" if probe else "validation")+".json",FileAccess.WRITE).store_string(JSON.stringify({"animal":"black_cat","passed":failures.is_empty(),"body_verified":not probe and failures.is_empty(),"failures":failures,"coverage":coverage,"pose_guards":pose_guards,"kill_transfers":transfer_rows,"user_data_dir":OS.get_user_data_dir()},"\t"))
	root.get_node("UnitNavigation")._clear_navigation()
	navigation_area.queue_free();navigation_grid.queue_free()
	await process_frame
	finish()

func setup(tier: int,direction_index: int) -> Array:
	actor=make_unit("black_cat",Vector2(450,450))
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
		if owner==actor:events.append({"event":event,"key":str(context.get("key","")),"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"actor_position":str(actor.get_battle_center())}))
	receipts.clear();events.clear();emitted.clear();legacy_count=0
	service.prepare_team([actor],[enemy],"black_cat_native_qa")
	var direction: String=actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==90,"native physical melee and90mana skill")
	check(actor.stats.get_attack_damage()==[11,19,32][tier-1],"native tier damage unchanged")
	var frames: SpriteFrames=actor.skin.sprite_frames
	for action in ["attack","cast"]:
		var clip:=StringName(action+"_"+direction)
		check(frames.has_animation(clip) and frames.get_frame_count(clip)==8,"eight directional "+action+" poses")
		if action=="cast":check(frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("cast_combat_8dir_20261102.png"),"reviewed cast atlas")
	return [enemy,aim,direction]

func verify_attack(tier: int,direction_index: int) -> void:
	var f:=setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	node_added.connect(observe)
	var result:=await strike(enemy,f[1],f[2],[11,19,32][tier-1])
	check(not actor.effects.buffs.has("animal_black_cat"),"nonlethal ordinary hit grants no kill transfer")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_pursuit(tier: int,direction_index: int,low: bool) -> void:
	var f:=setup(tier,direction_index)
	var enemy: Node=f[0]
	enemy.position=actor.get_battle_center()+Vector2(f[1])*180.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	if low:enemy.stats.health=390
	await process_frame
	node_added.connect(observe)
	var origin: Vector2=actor.get_battle_center()
	var before: int=enemy.stats.health
	actor.stats.mana=actor.stats.max_mana
	check(service.can_start_skill(actor),"native pursuit target is legal")
	actor.unit_ai.enabled=true
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.set_process(false)
	var state=load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	await process_frame
	await process_frame
	check(actor.stats.mana==0 and actor.skin.current_action==&"cast" and str(actor.skin.animation)=="cast_"+str(f[2]),"real90mana cast uses current direction")
	await create_timer(.1).timeout
	check(enemy.stats.health==before and actor.get_battle_center().is_equal_approx(origin),"no early movement or damage")
	service.set_physics_process(true)
	await create_timer(1.15).timeout
	service.set_physics_process(false)
	state.exit()
	var travel: float=actor.get_battle_center().distance_to(origin)
	var damage: int=before-enemy.stats.health
	var expected: int=roundi([11,19,32][tier-1]*(1.8+.3*(tier-1))*(1.35 if low else 1.0))
	check(travel>=79.0 and travel<=83.0,"actual navigation reaches100px contact")
	check(damage==expected,"native tier scaling and low40percentHP bonus")
	check(not service._state(actor).has("move_job") and not actor.effects.buffs.has("animal_skill_moving"),"travel lock ends on arrival")
	var release:=receipts.filter(func(r):return r.kind=="cast_resolve")
	var landing:=receipts.filter(func(r):return r.kind=="skill_hit")
	check(release.size()==1 and release[0].family=="speed_lines" and release[0].frame==4 and release[0].clip=="cast_"+str(f[2]),"cast release at reviewed contact4")
	check(landing.size()==1 and landing[0].family=="claw_swipe" and landing[0].target==enemy.get_instance_id(),"actual victim owns one skill claw")
	if landing.size()==1:check(landing[0].frame==4 and landing[0].clip=="cast_"+str(f[2]),"pursuit body remains on contact through actual landing")
	check(receipts.any(func(r):return r.kind=="movement" and r.family=="speed_lines"),"native pursuit speed trail")
	check(impacts==0 and not receipts.any(func(r):return r.kind in ["release","impact","projectile"]),"skill has no ordinary contact signal or invented projectile")
	check(not actor.effects.buffs.has("animal_black_cat"),"nonlethal pursuit adds no kill haste")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_pursuit_low" if low else "native_pursuit","travel":travel,"damage":damage,"expected":expected,"cast_receipts":receipts.duplicate(true),"cast_events":events.duplicate(true)})
	await cleanup(enemy)

func verify_pose_exit(mode: String) -> void:
	var f:=setup(1,0);var enemy: Node=f[0]
	enemy.position=actor.get_battle_center()+Vector2.RIGHT*(80.0 if mode=="near" else 180.0)
	await process_frame
	node_added.connect(observe)
	var before: int=enemy.stats.health
	var context: Dictionary=service.start_skill(actor)
	actor.skin.play_cast(Vector2.RIGHT,.28);actor.skin.sync_cast_release()
	check(service.resolve_skill(actor,context),"pose guard native resolution")
	if mode!="near":
		check(actor.skin._cast_pose_held and actor.skin.frame==4,"travel holds authored pose")
		if mode=="target_lost":enemy.stats.health=0
		else:service._state(actor).move_job.remaining=0.0
		service._tick_movement(actor,service._state(actor),.016)
		check(not receipts.any(func(r):return r.kind=="skill_hit"),"cancelled pursuit has no false landing")
	else:check(before-enemy.stats.health==20 and receipts.any(func(r):return r.kind=="skill_hit" and r.frame==4),"near target receives one immediate contact")
	check(not actor.skin._cast_pose_held and not service._state(actor).has("move_job"),"near/failed travel releases held body")
	await create_timer(.35).timeout
	check(actor.skin.current_action==&"idle","recovery returns to idle")
	pose_guards.append({"mode":mode,"receipts":receipts.duplicate(true),"held":actor.skin._cast_pose_held,"final_action":str(actor.skin.current_action)})
	await cleanup(enemy)

func verify_transfer(tier: int) -> void:
	var f:=setup(tier,0);var enemy: Node=f[0]
	await process_frame
	node_added.connect(observe)
	# A real lethal contact goes through BattleUnit damage; passive hook is observed.
	enemy.stats.health=1
	actor.stats.mana=0
	var result:=await strike(enemy,f[1],f[2],1)
	check(actor.effects.buffs.has("animal_black_cat") and is_equal_approx(actor.effects.strongest("move_speed_bonus"),.35),"own kill grants35percent native haste")
	check(actor.stats.mana>=20,"real enemy kill refunds20mana")
	check(receipts.any(func(r):return r.kind=="status" and r.family=="speed_lines" and r.target==actor.get_instance_id()),"native kill haste has self-owned speed art")
	transfer_rows.append({"tier":tier,"kill":result,"mana":actor.stats.mana,"native_haste":actor.effects.strongest("move_speed_bonus"),"receipts":receipts.duplicate(true)})
	actor.effects._physics_process(3.1);service.tick(3.1)
	await process_frame
	check(not actor.effects.buffs.has("animal_black_cat"),"three-second native haste expires")
	await cleanup(enemy)
