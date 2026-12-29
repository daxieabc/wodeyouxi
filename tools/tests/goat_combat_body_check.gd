extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Actual melee impact and native6s horn charge. No playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_goat_qa"), "isolated QA data")
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	root.get_node("PlayerStats").hero_id = "warrior"
	root.get_node("UnitNavigation").walkable_bounds = Rect2(0,0,1200,1000)
	Engine.max_fps = 120
	for tier in [1,2,3]:
		for direction in 8:
			await verify_attack(tier,direction)
			await verify_charge(tier,direction)
			if baseline: break
		if baseline: break
	for tier in [1,2,3]:
		await verify_charge_limits(tier)
	check(coverage.size()==(2 if baseline else 48), "full native attack and passive coverage")
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/goat_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify({"animal":"goat","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()},"\t"))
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
	actor = make_unit("goat",Vector2(400,450))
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
	service.prepare_team([actor],[enemy],"goat_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"native physical melee, passive-only")
	check(actor.stats.get_attack_damage()==[6,10,17][tier-1] and actor.stats.get_max_health()==[46,83,145][tier-1],"native tier attack and health retained")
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

func strike(enemy: Node, aim: Vector2, direction: String, expected: int) -> Dictionary:
	receipts.clear(); events.clear(); emitted.clear(); impacts=0
	var before: int=enemy.stats.health
	var state=load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
	state.enter(); actor.attack_timer.stop()
	var seen := {}
	var on_frame := func():
		if not baseline and actor.skin.current_action==&"attack" and actor.skin.frame<4:
			seen[actor.skin.frame]=true
			check(enemy.stats.health==before and not emitted.has("impact"),"no damage or FX before reviewed contact")
	actor.skin.frame_changed.connect(on_frame)
	actor.skin.play_action(&"attack",aim,.28); on_frame.call()
	await create_timer(.46).timeout
	actor.skin.frame_changed.disconnect(on_frame); state.exit()
	if not baseline:check(seen.size()==4,"all four windup frames observed")
	var releases:=receipts.filter(func(r):return r.kind=="release")
	var hits:=receipts.filter(func(r):return r.kind=="impact")
	check(releases.size()==1 and releases[0].family=="short_thrust" and releases[0].facing==direction,"one short directional horn thrust")
	check(hits.size()==1 and hits[0].family=="blunt_hit" and hits[0].target==enemy.get_instance_id(),"one ordinary recipient-owned blunt hit")
	if not baseline:check(releases.all(func(r):return r.frame==4 and r.clip=="attack_"+direction),"current body contact4 owns release")
	check(before-enemy.stats.health==expected and impacts==1,"one body impact with exact native damage packets")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"no projectile or duplicate legacy attack")
	return {"damage":before-enemy.stats.health,"expected":expected,"receipts":receipts.duplicate(true),"events":events.duplicate(true)}

func verify_attack(tier: int, direction_index: int) -> void:
	var f:=setup(tier,direction_index);var enemy:Node=f[0]
	# Established cooldown isolates ordinary melee; charge is exercised separately.
	service._state(actor).ready["charge"]=6.0
	await process_frame; node_added.connect(observe)
	var pos:Vector2=enemy.position
	var result:=await strike(enemy,f[1],f[2],roundi(actor.get_basic_attack_damage()))
	check(enemy.position.is_equal_approx(pos) and not actor.effects.timed_modifiers.has("animal_goat"),"cooldown attack does not push or grant armor")
	check(not events.any(func(e):return e.event in ["passive_hit","movement","status"]),"ordinary attack has no false strengthened effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","result":result})
	await cleanup(enemy)

func verify_charge(tier: int, direction_index: int) -> void:
	var f:=setup(tier,direction_index);var enemy:Node=f[0]
	await process_frame;node_added.connect(observe)
	var origin:Vector2=enemy.get_battle_center();var original_position:Vector2=enemy.position
	var armor:float=actor.get_resistance(false)
	var extra:=roundi(actor.stats.get_attack_damage()*(.9+.15*(tier-1)))
	var total:=roundi(actor.get_basic_attack_damage())+extra
	var result:=await strike(enemy,f[1],f[2],total)
	check(enemy.get_battle_center().is_equal_approx(origin+f[1]*30.0),"production navigation moves ordinary enemy30px along hit direction")
	check(is_equal_approx(actor.get_resistance(false),armor+5.0+3.0*tier),"native8/11/14 armor bonus")
	check(is_equal_approx(actor.effects.timed_modifiers["animal_goat"].time,4.0),"native armor4seconds")
	var procs:=receipts.filter(func(r):return r.kind=="passive_hit")
	var moves:=receipts.filter(func(r):return r.kind=="movement")
	var marks:=receipts.filter(func(r):return r.kind=="status" and r.family=="armor_sign")
	check(procs.size()==1 and procs[0].family=="landing_dust" and procs[0].target==enemy.get_instance_id(),"accepted horn bonus owns one separate contact dust")
	check(moves.size()==1 and moves[0].family=="speed_lines" and moves[0].target==enemy.get_instance_id(),"successful knockback owns one separate speed line")
	check(marks.size()==1 and marks[0].target==actor.get_instance_id(),"armor marker belongs to goat")
	if not baseline:check((procs+moves+marks).all(func(r):return r.frame==4 and r.clip=="attack_"+f[2]),"native charge events all tied to actual contact4")
	actor.effects.tick(4.01);service.tick(4.01);await process_frame
	check(is_equal_approx(actor.get_resistance(false),armor) and not actor.effects.timed_modifiers.has("animal_goat"),"armor expires via native effects clock")
	check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.effect_key=="armor_sign" and not e.is_queued_for_deletion()).is_empty(),"expiry removes bound armor sign")
	enemy.position=original_position
	await strike(enemy,f[1],f[2],roundi(actor.get_basic_attack_damage()))
	check(not events.any(func(e):return e.event=="passive_hit"),"four seconds is still within6s cooldown")
	service.tick(2.0)
	await strike(enemy,f[1],f[2],total)
	check(events.any(func(e):return e.event=="passive_hit") and is_equal_approx(service._state(actor).ready.charge,12.01),"native6s recharge enables next strengthened hit")
	check(not service.can_start_skill(actor),"passive goat adds no invented active spell")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_charge","bonus_damage":extra,"armor_bonus":5+3*tier,"seconds":4,"cooldown":6,"push":30,"first_hit":result})
	await cleanup(enemy)

func verify_charge_limits(tier: int) -> void:
	for mode in ["boss","blocked"]:
		var f:=setup(tier,0);var enemy:Node=f[0]
		if mode=="boss":enemy.stats.is_boss=true
		else:root.get_node("UnitNavigation").walkable_bounds=Rect2(actor.position-Vector2(80,80),Vector2(120,160))
		await process_frame;node_added.connect(observe)
		var origin:Vector2=enemy.position
		var total:=roundi(actor.get_basic_attack_damage())+roundi(actor.stats.get_attack_damage()*(.9+.15*(tier-1)))
		await strike(enemy,f[1],f[2],total)
		check(enemy.position.is_equal_approx(origin),mode+" cannot be pushed")
		check(not events.any(func(e):return e.event=="movement") and not receipts.any(func(r):return r.kind=="movement"),mode+" has no fake displacement FX")
		check(actor.effects.timed_modifiers.has("animal_goat"),"failed displacement preserves native damage and armor")
		await cleanup(enemy)
		root.get_node("UnitNavigation").walkable_bounds=Rect2(0,0,1200,1000)
