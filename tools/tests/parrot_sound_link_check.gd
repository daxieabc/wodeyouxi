extends "res://tools/tests/fixtures/parrot_cast_body_candidate.gd"
## Test the optional skill link painter directly. Production no longer attaches it.
const SOUND_OUT := "res://artifacts/animal_combat_animation_20261102/final_delivery_20261109/parrot_sound_link"

func _run() -> void:
	check(OS.get_user_data_dir().contains("parrot_sound_link"), "isolated data")
	STATS = load("res://data/units/unit_stats.gd")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").hero_id = ""
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	Engine.max_fps = 120
	for tier in [1,2,3]: await verify_sound_cast(tier, (tier-1)*3)
	for variant in ["two_recipients", "immune_primary", "immune_refresh", "boss_interrupt", "boss_protected", "boss_warning", "immune_interrupt", "target_dead", "reduced_motion"]:
		await verify_sound_recipient(variant)
	var report := {"passed":failures.is_empty(), "scope":"3 native CastState tier cases plus 9 accepted-recipient/path cases; existing 8-direction artwork unchanged", "coverage":coverage, "boundaries":edge_coverage, "failures":failures, "user_data_dir":OS.get_user_data_dir()}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SOUND_OUT))
	var suffix := "red" if "--red" in OS.get_cmdline_user_args() else "green"
	var output := FileAccess.open(SOUND_OUT+"/component_"+suffix+".json", FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t")); output.close()
	finish()

func setup(tier: int, direction_index: int) -> Dictionary:
	foes.clear(); extras.clear(); receipts.clear(); events.clear(); statuses.clear(); hit_packets.clear(); emitted.clear(); visited.clear()
	legacy_count=0; impacts=0; native_state=null; counter=null
	actor=create_unit("parrot"); actor.stats.tier=tier; actor.skin.configure(actor.stats)
	place(actor,Vector2(400,450))
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	actor.skin.impact.connect(func():impacts+=1)
	actor.skin.frame_changed.connect(func():
		if actor.skin.current_action==&"cast":visited[actor.skin.frame]=true)
	actor.skin.animation_changed.connect(func():
		if str(actor.skin.animation).begins_with("cast_"):visited[actor.skin.frame]=true)
	var enemy := enemy_at(actor.get_battle_center()+aim*150.0)
	service=load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service); service.set_physics_process(false); service.allow_progression=false
	service.visual_event_emitted.connect(_observe_service)
	service.visual_event_emitted.connect(FX.visual_event)
	return {"enemy":enemy,"direction":str(actor.skin.DIRECTIONS[direction_index]),"aim":aim}

func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	super._observe_service(owner,event,context)
	if owner==actor and event=="skill_link":
		events[-1]["from"]=context.get("from")
		events[-1]["to"]=context.get("to")

func _record_ready_effect(id: int) -> void:
	super._record_ready_effect(id)
	var effect=instance_from_id(id)
	if not is_instance_valid(effect) or effect.get_script()!=FX or effect.kind!="skill_link":return
	for receipt in receipts:
		if receipt.node_id==id:
			receipt["path"]=Array(effect.path_points)
			receipt["mark_count"]=effect.layers.size()
			receipt["first"]=effect.layers[0].global_position
			receipt["last"]=effect.layers[-1].global_position

func verify_sound_cast(tier: int, direction: int) -> void:
	case_label="native_sound:%d:%d" % [tier,direction]
	var fixture:=setup(tier,direction)
	prepare(); await process_frame; node_added.connect(observe)
	var before: int=fixture.enemy.stats.health
	enter_native_cast(); await process_frame; await process_frame
	visited[actor.skin.frame]=true
	await create_timer(.07).timeout
	check(not events.any(func(e):return e.event=="skill_link"),"no pre-release sound path")
	await create_timer(.60).timeout
	service.set_physics_process(false); actor.unit_ai.fsm.change_state(null)
	var links:=events.filter(func(e):return e.event=="skill_link")
	check(links.size()==1,"one accepted recipient produces one sound path")
	if links.size()==1:
		check(links[0].target==fixture.enemy.get_instance_id() and links[0].frame==4 and links[0].clip=="cast_"+fixture.direction,"sound owns real target at cast frame4")
		check(links[0].from==actor.get_battle_center() and links[0].to==fixture.enemy.get_battle_center(),"accepted source/recipient snapshots")
	var marks:=receipts.filter(func(r):return r.kind=="skill_link")
	check(marks.size()==1,"actual pixel sound path instantiated")
	if marks.size()==1:
		check(marks[0].family=="sonic_drop" and marks[0].nearest and marks[0].mark_count>=2 and marks[0].mark_count<=8,"bounded crisp directional sound marks")
	check(statuses.size()==1 and statuses[0].initial_duration==1.5+.5*(tier-1),"unchanged accepted tier silence duration")
	check(fixture.enemy.stats.health==before and hit_packets.is_empty() and impacts==0,"sound causes no damage or ordinary hit")
	check(visited.size()==8 and actor.skin.current_action==&"idle","native eight-frame recovery retained")
	check(get_nodes_in_group("battle_projectiles").is_empty() and not live_fx().any(func(f):return f.kind=="skill_link"),"instantaneous sound is cosmetic and expires")
	coverage.append({"tier":tier,"direction":fixture.direction,"events":events.duplicate(true),"receipts":receipts.duplicate(true),"frames":visited.keys()})
	await cleanup()

func verify_sound_recipient(variant: String) -> void:
	case_label="sound_recipient:"+variant
	var fixture:=setup(3,0); var primary:Node=fixture.enemy
	var neighbor:=enemy_at(primary.get_battle_center()+Vector2(0,40))
	var expected:=2
	if variant=="immune_primary":primary.effects.add_buff("qa_immune",{"control_immune":1.0},4.0); expected=1
	if variant in ["boss_interrupt","boss_protected","boss_warning"]:
		primary.stats.is_boss=true
		install_counter(primary,"ordinary_warning" if variant=="boss_warning" else "疫冕汲取",variant=="boss_protected")
		if variant!="boss_interrupt":expected=1
	if variant=="immune_interrupt":
		install_counter(primary);primary.effects.add_buff("qa_immune",{"control_immune":1.0},4.0)
	prepare();await process_frame;node_added.connect(observe)
	if variant=="immune_refresh":
		service._disable_cast(actor,neighbor,2.0,false)
		neighbor.effects.add_buff("qa_immune",{"control_immune":1.0},4.0);expected=1
	var context:Dictionary=service.start_skill(actor)
	if variant=="target_dead":primary.stats.health=0;expected=0
	if variant=="reduced_motion":root.get_node("GameSettings").values["reduce_motion"]=true
	var hp_before: int=primary.stats.health
	var neighbor_hp: int=neighbor.stats.health
	service.resolve_skill(actor,context)
	await process_frame
	var links:=events.filter(func(e):return e.event=="skill_link")
	check(links.size()==expected,"only actual accepted silence or interrupt gets a sound path")
	if variant in ["immune_primary","boss_protected","boss_warning"]:check(not links.any(func(e):return e.target==primary.get_instance_id()),"rejected primary never gets a path")
	if variant=="immune_refresh":check(not links.any(func(e):return e.target==neighbor.get_instance_id()),"older silence cannot masquerade as accepted refresh")
	if variant in ["immune_interrupt","boss_interrupt"]:check(links.any(func(e):return e.target==primary.get_instance_id()) and not primary.effects.debuffs.has("animal_silence"),"accepted interrupt has sound without a fake silence")
	var paths:=live_fx().filter(func(f):return f.kind=="skill_link")
	check(paths.size()==(0 if variant=="reduced_motion" else expected),"reduce-motion preference and actual path count")
	for path in paths:
		check(path.effect_key=="sonic_drop" and path.path_points[0]==actor.get_battle_center(),"path starts from accepted caster")
		var old:PackedVector2Array=path.path_points.duplicate()
		place(neighbor,neighbor.get_battle_center()+Vector2(4,0))
		check(path.path_points==old,"later recipient movement never retargets path")
	check(primary.stats.health==hp_before and neighbor.stats.health==neighbor_hp and hit_packets.is_empty(),"no added damage")
	check(get_nodes_in_group("battle_projectiles").is_empty(),"no new gameplay projectile")
	edge_coverage.append({"case":variant,"expected_links":expected,"events":events.duplicate(true),"receipts":receipts.duplicate(true)})
	root.get_node("GameSettings").values["reduce_motion"]=false
	await cleanup()
