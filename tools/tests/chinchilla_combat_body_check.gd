extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production attack and once-per-battle magic resistance. No playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_chinchilla_qa"), "isolated QA data")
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
			await verify_resist(tier,direction)
			if baseline: break
		if baseline: break
	check(coverage.size()==(2 if baseline else 48), "full native attack and passive coverage")
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/chinchilla_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify({"animal":"chinchilla","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()},"\t"))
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
	actor = make_unit("chinchilla",Vector2(400,450))
	actor.stats.tier = tier
	actor.stats.health = actor.stats.get_max_health()
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle",aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts+=1)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	var contact: float = actor.stats.get_attack_radius()+enemy.stats.get_body_radius()-2.0
	enemy.position = actor.get_battle_center()+aim*contact-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(func(owner: Node,event: String,context: Dictionary):
		if owner==actor: events.append({"event":event,"key":context.get("key",""),"target":context.get("target").get_instance_id() if is_instance_valid(context.get("target")) else 0,"frame":actor.skin.frame,"clip":str(actor.skin.animation)}))
	receipts.clear(); events.clear(); emitted.clear(); legacy_count=0
	service.prepare_team([actor],[enemy],"chinchilla_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"native physical melee, passive-only")
	check(actor.stats.get_attack_damage()==[7,12,20][tier-1] and actor.stats.get_max_health()==[40,72,126][tier-1],"native tier attack and health retained")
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
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy,actor.global_position),"actual melee range")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var before_contact := {}
	var on_frame := func():
		if not baseline and actor.skin.current_action==&"attack" and actor.skin.frame<4:
			before_contact[actor.skin.frame]=true
			check(enemy.stats.health==before and not emitted.has("impact"),"no damage on any pre-contact body frame")
	actor.skin.frame_changed.connect(on_frame)
	actor.skin.play_action(&"attack",f[1],.28)
	on_frame.call()
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(on_frame)
	if not baseline: check(before_contact.size()==4,"all four pre-contact poses observed independent of frame-poll stalls")
	state.exit()
	var releases := receipts.filter(func(r):return r.kind=="release")
	var hits := receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="small_bite" and releases[0].facing==f[2] and releases[0].source==actor.get_instance_id(),"one small directional tooth release")
	if not baseline and releases.size()==1: check(releases[0].frame==4 and releases[0].clip=="attack_"+f[2],"bite connected to reviewed contact4")
	check(hits.size()==1 and hits[0].family=="blunt_hit" and hits[0].target==enemy.get_instance_id(),"one accepted recipient-owned blunt contact")
	check(before-enemy.stats.health==[7,12,20][tier-1] and impacts==1,"one real impact and unchanged tier damage")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no invented projectile or duplicate effect")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_resist(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	await process_frame
	node_added.connect(observe)
	var packet: Dictionary = enemy.combat_source()
	packet.merge({"normal_attack":false,"damage_kind":"physical","no_mana":true},true)
	actor._on_hurt(10.0,packet)
	check(not service._state(actor).used.get("sand",false) and not actor.effects.timed_modifiers.has("animal_chinchilla"),"physical damage cannot trigger magic resistance")
	actor.stats.health=actor.stats.get_max_health()
	packet["damage_kind"]="magic"
	actor.effects.add_shield("qa_absorb",9,1.0,actor)
	actor._on_hurt(10.0,packet)
	check(actor.stats.health==actor.stats.get_max_health() and actor.effects.shield_total()==0,"incoming magic fully absorbed")
	check(not service._state(actor).used.get("sand",false),"absorbed magic cannot consume passive")
	var resist_before: float = actor.get_resistance(true)
	var health_before: int = actor.stats.health
	actor._on_hurt(10.0,packet)
	var amount := 8.0+3.0*tier
	check(health_before-actor.stats.health==9,"first magic packet uses pre-trigger resistance")
	check(service._state(actor).used.get("sand",false) and is_equal_approx(actor.get_resistance(true),resist_before+amount),"real once-per-battle11/14/17 resistance")
	var guards := receipts.filter(func(r):return r.kind=="status" and r.family=="sand_guard")
	# The catalog declares sand_guard nondirectional: its circular outline is
	# shared for every facing. Direction belongs to the body and bite, not ring.
	check(guards.size()==1 and guards[0].source==actor.get_instance_id() and guards[0].target==actor.get_instance_id(),"one nondirectional sand outline bound to actual recipient")
	check(is_equal_approx(actor.effects.timed_modifiers.get("animal_chinchilla",{}).get("time",0.0),4.0),"native four-second duration")
	check(actor.skin.current_action==&"idle" and not service.can_start_skill(actor),"passive adds no invented cast body")
	actor.effects.tick(.8)
	health_before=actor.stats.health
	actor._on_hurt(10.0,packet)
	check(health_before-actor.stats.health==roundi(1000.0/(100.0+resist_before+amount)),"subsequent magic benefits from real resistance")
	check(is_equal_approx(actor.effects.timed_modifiers["animal_chinchilla"].time,3.2),"repeat magic neither refreshes nor stacks guard")
	check(receipts.filter(func(r):return r.kind=="status" and r.family=="sand_guard").size()==1,"repeat damage cannot duplicate sand effect")
	actor.effects.tick(3.21)
	service._tick_visuals()
	await process_frame
	check(not actor.effects.timed_modifiers.has("animal_chinchilla") and is_equal_approx(actor.get_resistance(true),resist_before),"resistance expires through production simulation tick")
	check(events.any(func(e):return e.event=="status_end"),"status expiration closes bound visual")
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="sand_guard" and not e.is_queued_for_deletion()).is_empty(),"expired guard has no lingering art")
	actor.stats.health=actor.stats.get_max_health()
	actor._on_hurt(10.0,packet)
	check(not actor.effects.timed_modifiers.has("animal_chinchilla"),"later magic cannot retrigger the consumed per-battle passive")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"defensive passive makes no damage projectile or duplicate effect")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_magic_resist","bonus":amount,"seconds":4.0,"events":events.duplicate(true),"receipts":receipts.duplicate(true)})
	await cleanup(enemy)
