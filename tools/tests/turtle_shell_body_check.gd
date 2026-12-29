extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Binding regression on real actors. Contract-only mode supplies local standing
## textures as an eight-frame native cast; it never approves or installs artwork.
var coverage: Array[Dictionary] = []
var contract_only := false

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	contract_only = "--contract-only" in OS.get_cmdline_user_args()
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in ([0] if contract_only else range(8)):
			await verify_shell(tier,direction)
	var report := {"animal":"turtle","passed":failures.is_empty(),"failures":failures,"coverage":coverage,"contract_only":contract_only,"artwork_approved":false,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "_contract_only" if contract_only else ""
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/turtle_shell_validation"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func verify_shell(tier: int, index: int) -> void:
	var actor = make_unit("turtle",Vector2(400,450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	actor.unit_ai.set_physics_process(false)
	actor.effects.set_physics_process(false)
	var aim := Vector2.RIGHT.rotated(index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	var direction: String = actor.skin.DIRECTIONS[index]
	if contract_only:
		var frames: SpriteFrames = actor.skin.sprite_frames.duplicate()
		var name := StringName("cast_"+direction)
		if frames.has_animation(name): frames.remove_animation(name)
		frames.add_animation(name)
		frames.set_animation_loop(name,false)
		frames.set_animation_speed(name,16)
		for i in 8: frames.add_frame(name,frames.get_frame_texture("idle_"+direction,0))
		var impacts: Dictionary = frames.get_meta("impact_frames",{}).duplicate()
		impacts[str(name)] = 4
		frames.set_meta("impact_frames",impacts)
		# Health changes re-resolve frames through the real UnitStats resource.
		# Keep the in-memory fixture in that same chain, never in saved resources.
		actor.stats.sprite_frames = frames
		actor.stats.tier2_frames = frames
		actor.stats.tier3_frames = frames
		actor.skin.sprite_frames = frames
	var enemy = make_unit("goat",actor.get_battle_center()+aim*40.0,true)
	enemy.unit_ai.set_physics_process(false)
	var service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.allow_progression = false
	service.prepare_team([actor],[enemy],"turtle_shell_qa")
	service.set_physics_process(false)
	var source: Dictionary = enemy.combat_source()
	source.merge({"normal_attack":true,"damage_kind":"physical"},true)
	await process_frame
	var origin: Vector2 = actor.position
	actor._on_hurt(10,source)
	check(actor.effects.strongest("disarmed")>0.0 and actor.effects.strongest("movement_locked")>0.0,"accepted normal hit activates existing movement/attack lock")
	check(actor.skin.current_action==&"cast" and actor.skin.animation==StringName("cast_"+direction),"shell activation starts native directional body")
	check(is_equal_approx(actor.modifier_handler.get_modified_value(0,Modifier.Type.UNIT_ARMOR),8.0+3.0*tier),"existing tier armor magnitude preserved")
	await create_timer(.22).timeout
	actor.effects.tick(.22)
	service.tick(.22)
	actor.skin.play_action(&"idle",-aim)
	await process_frame
	check(actor.skin.current_action==&"cast" and actor.skin.frame==4 and not actor.skin.is_playing() and actor.skin.facing==StringName(direction),"shell holds authored frame4 and facing despite idle requests")
	var guards := get_nodes_in_group("pixelfx_trial").filter(func(e):return is_instance_valid(e) and e.effect_key=="shell_guard" and e.target_id==actor.get_instance_id())
	check(guards.size()==1,"one real shell guard follows protected animal")
	var first_end: float = service._state(actor).shell_end
	actor._on_hurt(10,source)
	check(is_equal_approx(service._state(actor).shell_end,first_end),"normal hits during cooldown do not extend shell or restart body")
	var attack_state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	attack_state.enter()
	actor.attack_timer.stop()
	var before: int = enemy.stats.health
	attack_state._attack()
	attack_state._on_attack_impact()
	check(enemy.stats.health==before and not actor.can_auto_attack(),"shell cannot emit an ordinary damage packet")
	attack_state.exit()
	check(actor.position.is_equal_approx(origin),"shell body preserves actor anchor")
	actor.effects.tick(2.29)
	service.tick(2.29)
	await create_timer(.3).timeout
	check(actor.skin.current_action==&"idle" and actor.can_auto_attack(),"expiry plays recovery then restores standing and attacks")
	check(not get_nodes_in_group("pixelfx_trial").any(func(e):return is_instance_valid(e) and not e.is_queued_for_deletion() and e.effect_key=="shell_guard" and e.target_id==actor.get_instance_id()),"expired guard is removed with its gameplay token")
	service.tick(3.51)
	actor._on_hurt(10,source)
	await create_timer(.22).timeout
	service.tick(.22)
	check(actor.skin.current_action==&"cast" and actor.skin.frame==4,"cooldown allows another real shell")
	service.stop()
	await process_frame
	check(actor.skin.current_action==&"idle" and not actor.skin._cast_pose_held,"service shutdown cancels its own shell hold")
	coverage.append({"tier":tier,"direction":direction,"contract_only":contract_only,"shell_end":first_end,"anchor":str(origin)})
	service.queue_free()
	actor.queue_free()
	enemy.queue_free()
	await process_frame
	await process_frame
