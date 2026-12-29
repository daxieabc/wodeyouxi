extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real ranged attack and native fourth-hit acorn bounce, never a playable test mode.
var actor: Node
var service: Node
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_squirrel_qa"), "isolated QA data")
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
			await verify_bounce(tier,direction)
			if baseline: break
		if baseline: break
	for tier in [1,2,3]:
		await verify_bounce_limits(tier)
	check(coverage.size()==(2 if baseline else 48), "full real attack and passive coverage")
	var report := {"animal":"squirrel","passed":failures.is_empty(),"body_verified":not baseline and failures.is_empty(),"baseline_only":baseline,"failures":failures,"coverage":coverage,"user_data_dir":OS.get_user_data_dir()}
	var suffix := "baseline" if baseline else "validation"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/squirrel_combat_event_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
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
		var receipt := {"kind":node.kind,"family":node.effect_key,"source":node.source_id,"target":node.target_id,"frame":actor.skin.frame,"clip":str(actor.skin.animation),"action":str(actor.skin.current_action),"facing":str(node.facing)}
		receipts.append(receipt)
		if node.kind=="skill_link": _capture_link_path.call_deferred(node,receipt)

func _capture_link_path(effect: Node, receipt: Dictionary) -> void:
	# emit_named adds the node before _configure_skill_path fills the snapshot.
	check(is_instance_valid(effect),"accepted bounce snapshot exists until its first frame")
	if is_instance_valid(effect):
		receipt["path"] = Array(effect.path_points).map(func(p):return str(p))

func setup(tier: int, direction_index: int) -> Array:
	actor = make_unit("squirrel",Vector2(400,450))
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
	service.prepare_team([actor],[enemy],"squirrel_native_qa")
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(not actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.max_mana==0,"physical ranged with passive-only fourth-hit bounce")
	check(actor.stats.get_attack_damage()==[6,10,17][tier-1] and actor.stats.get_max_health()==[29,52,91][tier-1],"real tier attack and health retained")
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
	check(hits.size()==1 and hits[0].family=="wood_hit" and hits[0].target==enemy.get_instance_id(),"accepted physical contact owned by actual victim")
	check(receipts.any(func(r):return r.kind=="projectile" and r.family=="acorn" and r.source==actor.get_instance_id()),"native flight uses separate acorn art")
	check(before-enemy.stats.health==[6,10,17][tier-1] and impacts==1,"one actual impact signal and native tier damage")
	check(not events.any(func(e):return e.event=="reflect") and legacy_count==0,"ordinary attack does not invent reflection or duplicate effects")
	coverage.append({"tier":tier,"direction":f[2],"action":"attack","damage":before-enemy.stats.health,"receipts":receipts.duplicate(true)})
	await cleanup(enemy)

func verify_bounce(tier: int,direction_index: int) -> void:
	var f := setup(tier,direction_index)
	var enemy: Node=f[0]
	var recipient = make_unit("goat",enemy.position+Vector2(f[1]).rotated(PI/2.0)*64.0,true)
	service.prepare_team([actor],[enemy,recipient],"squirrel_four_real_hits")
	enemy.hurt_box.collision_layer=2; enemy.hurt_box.collision_mask=1
	await process_frame
	node_added.connect(observe)
	var recipient_before: int=recipient.stats.health
	var primary_before: int=enemy.stats.health
	var sequence: Array[Dictionary]=[]
	for n in 4:
		receipts.clear();events.clear();emitted.clear();impacts=0
		var state=load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor,enemy)
		state.enter();actor.attack_timer.stop()
		actor.skin.play_action(&"attack",f[1],.28)
		await create_timer(.7).timeout
		state.exit()
		check(int(service._state(actor).hits)==n+1,"only accepted normal contacts advance fourth-hit counter")
		check(primary_before-enemy.stats.health==(n+1)*[6,10,17][tier-1],"primary takes exact ordinary tier damage once per attack")
		var releases:=receipts.filter(func(r):return r.kind=="release")
		check(impacts==1 and releases.size()==1 and releases[0].family=="throw_release","one body contact and one release per real attack")
		if not baseline and releases.size()==1:check(releases[0].frame==4 and releases[0].clip=="attack_"+f[2],"reviewed contact4 releases ordinary acorn")
		var links:=events.filter(func(e):return e.event=="skill_link")
		var hits:=events.filter(func(e):return e.event=="passive_hit")
		if n<3:
			check(recipient.stats.health==recipient_before and links.is_empty() and hits.is_empty(),"first three ordinary attacks do not bounce")
		else:
			check(recipient_before-recipient.stats.health==[4,8,16][tier-1],"fourth contact deals native65/80/95percent AD to secondary recipient")
			check(links.size()==1 and hits.size()==1 and links[0].target==recipient.get_instance_id() and hits[0].target==recipient.get_instance_id(),"exactly one accepted secondary hit and one visual link")
			if links.size()==1:check(links[0].from==str(enemy.get_battle_center()) and links[0].to==str(recipient.get_battle_center()),"bounce starts at first victim, not attacker")
			var paths := receipts.filter(func(r):return r.kind=="skill_link")
			check(paths.size()==1 and paths[0].family=="acorn" and paths[0].source==actor.get_instance_id() and paths[0].target==actor.get_instance_id(),"separate acorn snapshot retains caster lifetime ownership")
			if paths.size()==1:check(paths[0].get("path",[])==[str(enemy.get_battle_center()),str(recipient.get_battle_center())],"rendered bounce snapshot connects the two actual recipients")
			check(receipts.any(func(r):return r.kind=="passive_hit" and r.family=="wood_hit" and r.target==recipient.get_instance_id()),"secondary contact owns wood impact")
		sequence.append({"number":n+1,"primary_damage":primary_before-enemy.stats.health,"secondary_damage":recipient_before-recipient.stats.health,"events":events.duplicate(true),"receipts":receipts.duplicate(true)})
	check(not service.can_start_skill(actor) and not events.any(func(e):return e.event in ["cast_start","cast_resolve"]),"passive bounce invents no active cast")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count==0,"visual bounce creates no additional gameplay projectile or duplicate legacy FX")
	coverage.append({"tier":tier,"direction":f[2],"action":"native_fourth_hit_bounce","hits":sequence})
	recipient.queue_free()
	await cleanup(enemy)

func verify_bounce_limits(tier: int) -> void:
	var f:=setup(tier,0)
	var enemy: Node=f[0]
	var near=make_unit("goat",enemy.position+Vector2(0,60),true)
	var temporary=make_unit("goat",enemy.position+Vector2(0,-100),true)
	var outside=make_unit("goat",enemy.position+Vector2(0,210),true)
	temporary.set_meta("temporary_unit",true)
	service.prepare_team([actor],[enemy,near,temporary,outside],"squirrel_native_limits")
	await process_frame
	node_added.connect(observe)
	var packet: Dictionary=actor.combat_source()
	packet.merge({"normal_attack":true,"damage_kind":"physical","no_mana":true},true)
	var bonus: int=[4,8,16][tier-1]
	for n in 4:
		packet["attack_token"]="squirrel_limits_%d_%d"%[tier,n]
		enemy._on_hurt(float(actor.stats.get_attack_damage()),packet)
	check(temporary.stats.health==1000-bonus and near.stats.health==1000 and outside.stats.health==1000,"default one bounce prefers eligible temporary unit and respects128radius")
	var before_events:=events.size()
	service.on_hit(enemy,packet,1)
	check(int(service._state(actor).hits)==4 and events.size()==before_events,"same attack token cannot duplicate bounce")
	packet["normal_attack"]=false;packet["attack_token"]="non_normal"
	enemy._on_hurt(1.0,packet)
	check(int(service._state(actor).hits)==4 and events.size()==before_events,"non-normal damage cannot count toward fourth hit")
	service._state(actor).used.branch=true
	packet["normal_attack"]=true
	for n in 4:
		packet["attack_token"]="squirrel_branch_%d_%d"%[tier,n]
		enemy._on_hurt(float(actor.stats.get_attack_damage()),packet)
	check(temporary.stats.health==1000-2*bonus and near.stats.health==1000-bonus and outside.stats.health==1000,"native one-use branch adds exactly one eligible secondary recipient")
	check(not service._state(actor).used.branch,"branch flag consumed once")
	near.position+=Vector2(0,400);temporary.position+=Vector2(0,-400)
	before_events=events.size()
	for n in 4:
		packet["attack_token"]="squirrel_no_recipient_%d_%d"%[tier,n]
		enemy._on_hurt(float(actor.stats.get_attack_damage()),packet)
	check(events.size()==before_events and outside.stats.health==1000,"no eligible recipient produces no fake bounce or damage")
	near.queue_free();temporary.queue_free();outside.queue_free()
	await cleanup(enemy)
