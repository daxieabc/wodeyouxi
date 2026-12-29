extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real ranged attack and native stacking armor break, never a playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_mouse_qa"), "isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	root.get_node("PlayerStats").hero_id = "warrior"
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_armor_break(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48), "full real attack and passive coverage")
	var report := {"animal":"mouse","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/mouse_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	finish()

func make_unit(id: String, at: Vector2, enemy := false):
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate(true)
	unit.stats.team = 1 if enemy else 0
	if enemy:
		unit.stats.max_health.assign([1000,1000,1000])
		unit.stats.armor = 0
		unit.stats.magic_resist = 0
	root.add_child(unit)
	unit.stats.health = unit.stats.get_max_health()
	unit.position = at
	unit.add_to_group("enemy_units" if enemy else "player_units")
	unit.collision_layer = 0
	unit.hurt_box.collision_layer = 0
	unit.hurt_box.collision_mask = 0
	unit.unit_ai.set_physics_process(false)
	unit.effects.set_physics_process(false)
	return unit

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script()==FX:
		receipts.append({"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)})

func setup(tier: int, direction_index: int) -> Array:
	actor = make_unit("mouse",Vector2(400,450))
	actor.stats.tier = tier
	actor.stats.health = actor.stats.get_max_health()
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts+=1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = actor.get_battle_center()+aim*96.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"stacks":int(context.get("stacks",0)),"key":str(context.get("key","")),"from":str(context.get("from")),"to":str(context.get("to")),"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"mouse_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(not actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"physical ranged with passive-only armor break")
	check(actor.stats.get_attack_damage()==[5,8,14][tier-1] and actor.stats.get_max_health()==[27,49,85][tier-1],"real tier attack and health retained")
	if not baseline:
		var clip := StringName("attack_"+direction)
		check(actor.skin.sprite_frames.get_frame_count(clip)==8,"eight reviewed attack poses")
		check(actor.skin.sprite_frames.get_frame_texture(clip,4).atlas.resource_path == "res://assets/animals/mouse/attack_8f_contour.png", "current mouse combat attack atlas")
	return [enemy,aim,direction]

func cleanup(enemy: Node) -> void:
	node_added.disconnect(observe)
	service.stop(); service.queue_free(); actor.queue_free(); enemy.queue_free()
	await process_frame
	await process_frame

func verify_attack(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"actual target inside range3")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	actor.skin.play_action(&"attack",f[1],.28)
	for attempt in 45:
		if emitted.has("release"): break
		await create_timer(.01).timeout
	check(int(emitted.get("release",0))==1 and get_nodes_in_group("battle_projectiles").size()==1,"one real ordinary projectile")
	check(enemy.stats.health==before and not emitted.has("impact"),"no damage before projectile reaches recipient")
	await create_timer(.8).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="throw_release" and releases[0].facing==f[2] and releases[0].source==actor.get_instance_id(),"one directional short sending release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+f[2],"actual reviewed contact4 owns release")
	check(hits.size()==1 and hits[0].family=="hit_spark" and hits[0].target==enemy.get_instance_id(),"accepted physical contact owned by actual victim")
	check(receipts.any(func(r):return r.kind=="projectile" and r.family=="pebble" and r.source==actor.get_instance_id()),"native flight uses separate pebble art")
	check(before-enemy.stats.health==[5,8,14][tier-1] and impacts==1,"one actual impact signal and native tier damage")
	check(not events.any(func(e):return e.event=="reflect") and legacy_count==0,"ordinary attack does not invent reflection or duplicate effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_armor_break(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	enemy.stats.armor=100
	await process_frame
	node_added.connect(observe)
	var packet: Dictionary=actor.combat_source()
	packet.merge({"normal_attack":true,"damage_kind":"physical","no_mana":true},true)
	var fractions: Array[float]=[]
	for n in 4:
		packet["attack_token"]="mouse_passive_%d_%d_%d" % [tier,direction_index,n]
		enemy._on_hurt(float(actor.stats.get_attack_damage()),packet)
		var count := mini(n+1,3)
		var fraction := count*(.05+.015*(tier-1))
		fractions.append(enemy.effects.strongest("armor_reduction"))
		check(int(enemy.get_meta("animal_mouse_stacks",0))==count,"real hit stacks cap at3")
		check(is_equal_approx(fractions[-1],fraction) and is_equal_approx(enemy.get_resistance(false),100.0*(1.0-fraction)),"tier reduction changes actual recipient armor")
		check(is_equal_approx(enemy.effects.debuffs.get("animal_mouse",{}).get("time",0.0),4.0),"each new hit refreshes native four-second duration")
		var stack_events := events.filter(func(e):return e.event=="status" and e.key=="armor_break")
		check(stack_events.size()==n+1 and stack_events[-1].stacks==count and stack_events[-1].target==enemy.get_instance_id(),"status stack count follows accepted recipient and cap")
		check(_body_shader_mask(enemy.skin) == 1 and _body_shader_mask(actor.skin) == 0, "every stack updates only the victim's shader")
		if n<3: enemy.effects.tick(.7)
	var before_events := events.size()
	service.on_hit(enemy,packet,1)
	check(events.size()==before_events,"same native attack token cannot add another stack visual")
	packet["normal_attack"]=false
	packet["attack_token"]="spell"
	enemy._on_hurt(5.0,packet)
	check(events.size()==before_events,"non-normal damage cannot refresh mouse passive")
	var marks := get_nodes_in_group("animal_combat_fx").filter(func(e):return e.kind=="status" and e.effect_key=="armor_break_sign" and not e.is_queued_for_deletion())
	check(marks.is_empty(), "a stacked armor break has no separate badge")
	enemy.effects.tick(4.01)
	service._tick_visuals()
	await process_frame
	check(not enemy.effects.debuffs.has("animal_mouse") and is_equal_approx(enemy.get_resistance(false),100.0),"four-second expiration restores real armor")
	check(events.any(func(e):return e.event=="status_end"),"expiration closes the tracked armor status")
	check(_body_shader_mask(enemy.skin) == 0, "expired stacks leave no shader mark")
	packet["normal_attack"]=true
	packet["attack_token"]="after_expiration"
	enemy._on_hurt(5.0,packet)
	check(int(enemy.get_meta("animal_mouse_stacks",0))==1 and is_equal_approx(enemy.effects.strongest("armor_reduction"),.05+.015*(tier-1)),"new hit after expiration starts at one stack")
	packet["attack_token"]="second_before_cleanse"
	enemy._on_hurt(5.0,packet)
	check(int(enemy.get_meta("animal_mouse_stacks",0))==2,"new chain can stack normally")
	check(enemy.effects.cleanse(),"production cleanse removes current armor break")
	check(_body_shader_mask(enemy.skin) == 0, "the same cleanse clears the body shader")
	service._tick_visuals()
	packet["attack_token"]="after_cleanse"
	enemy._on_hurt(5.0,packet)
	check(int(enemy.get_meta("animal_mouse_stacks",0))==1 and is_equal_approx(enemy.effects.strongest("armor_reduction"),.05+.015*(tier-1)),"new hit after cleanse also starts at one stack")
	check(actor.skin.current_action==&"idle" and not service.can_start_skill(actor) and get_nodes_in_group("battle_projectiles").is_empty(),"passive makes no invented active cast or extra projectile")
	check(legacy_count==0,"no duplicate legacy effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_armor_break","fractions":fractions,"seconds":4.0,"cap":3,"events":events.duplicate(true),"receipts":receipts.duplicate(true)})
	await cleanup(enemy)
