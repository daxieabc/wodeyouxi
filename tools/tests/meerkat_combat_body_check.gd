extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real magic projectile attack and native single-target sand skill, never a playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_meerkat_qa"), "isolated QA data")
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
			await verify_skill(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48), "full real ordinary attack and native skill coverage")
	var report := {"animal":"meerkat","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/meerkat_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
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
	actor = make_unit("meerkat",Vector2(400,450))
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
		if owner==actor: events.append({"event":event,"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"from":str(context.get("from")),"to":str(context.get("to")),"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"meerkat_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(not actor.stats.is_melee() and actor.stats.uses_magic_attack() and actor.stats.max_mana==70,"magic range2 and native70mana skill")
	check(actor.stats.get_attack_damage()==0 and actor.stats.get_ability_power()==100 and actor.stats.get_max_health()==[33,59,103][tier-1],"real tier attack and health retained")
	if not baseline:
		var clip := StringName("attack_"+direction)
		check(actor.skin.sprite_frames.get_frame_count(clip)==8,"eight reviewed attack poses")
		check(actor.skin.sprite_frames.get_frame_texture(clip,4).atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"),"current reviewed attack atlas")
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
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"actual target inside range2")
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
	check(releases.size()==1 and releases[0].family=="magic_release" and releases[0].facing==f[2] and releases[0].source==actor.get_instance_id(),"one directional short sending release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+f[2],"actual reviewed contact4 owns release")
	check(hits.size()==1 and hits[0].family=="sand_hit" and hits[0].target==enemy.get_instance_id(),"accepted magic contact owned by actual victim")
	check(receipts.any(func(r):return r.kind=="projectile" and r.family=="sand_orb" and r.source==actor.get_instance_id()),"native flight uses separate sand orb art")
	check(before-enemy.stats.health==[4,7,12][tier-1] and impacts==1,"one actual impact signal and native tier damage")
	check(not events.any(func(e):return e.event=="reflect") and legacy_count==0,"ordinary attack does not invent reflection or duplicate effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_skill(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	node_added.connect(observe)
	actor.stats.mana = actor.stats.max_mana
	check(service.can_start_skill(actor),"native target selection allows in-range sand skill")
	var before: int = enemy.stats.health
	actor.unit_ai.enabled = true
	actor.unit_ai.fsm.change_state(null)
	actor.unit_ai.set_process(false)
	var state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	await process_frame
	await process_frame
	check(actor.stats.mana==0 and actor.skin.current_action==&"cast","actual CastState consumes native70mana")
	if not baseline: check(str(actor.skin.animation)=="attack_"+str(f[2]),"native cast reuses reviewed directional short-send body")
	await create_timer(.07).timeout
	check(enemy.stats.health==before and not emitted.has("skill_hit"),"no early damage or contact during windup")
	await create_timer(.58).timeout
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="cast_resolve")
	var hits := receipts.filter(func(r):return r.kind=="skill_hit")
	var links := receipts.filter(func(r):return r.kind=="skill_link")
	check(releases.size()==1 and releases[0].family=="magic_release" and releases[0].facing==f[2],"one native directional magic release")
	check(hits.size()==1 and hits[0].family=="sand_hit" and hits[0].source==actor.get_instance_id() and hits[0].target==enemy.get_instance_id(),"one accepted sand skill hit owned by its real recipient")
	if not baseline and hits.size()==1: check(hits[0].frame==4 and hits[0].action=="cast" and hits[0].clip=="attack_"+str(f[2]),"native skill release at reviewed contact4")
	check(links.size()==1 and links[0].family=="sand_orb" and links[0].source==actor.get_instance_id(),"one cosmetic sand path from native skill receipt")
	var link_events := events.filter(func(e):return e.event=="skill_link")
	check(link_events.size()==1 and link_events[0].target==enemy.get_instance_id() and link_events[0].from==str(actor.get_battle_center()) and link_events[0].to==str(enemy.get_battle_center()),"skill path snapshots real caster and actual target")
	check(before-enemy.stats.health==[8,16,31][tier-1] and impacts==0,"native tier magic skill damage once, no ordinary impact signal")
	check(not emitted.has("release") and not emitted.has("impact") and not emitted.has("area_burst") and not emitted.has("status"),"single target skill invents no ordinary attack, area or debuff")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"cosmetic skill path causes no extra damage projectile or duplicate legacy FX")
	check(not service.can_start_skill(actor),"native interval prevents immediate recast")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_sand_skill","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true),"events":events.duplicate(true)})
	await cleanup(enemy)
