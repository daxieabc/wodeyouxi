extends SceneTree
## Headless checks exercise the shipped battle actor and skill service only.
const OUT := "res://artifacts/animal_combat_animation_20261102/skills"
var failures: Array[String] = []
var events: Array[Dictionary] = []
var service: Node
var actors: Array[Node] = []
var coverage: Array[Dictionary] = []
var links_only := false

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	if not value:
		failures.append(label)
		push_error(label)

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_skill_fx_regression"), "isolated QA user directory")
	if not failures.is_empty(): finish(); return
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	check(service.has_signal("visual_event_emitted"), "skill service publishes actual visual events")
	if not failures.is_empty(): finish(); return
	service.connect("visual_event_emitted", _capture)
	links_only = "--links-only" in OS.get_cmdline_user_args()
	if links_only:
		await skill_link_cases()
		service.queue_free()
		await process_frame
		finish()
		return
	var frog := spawn("frog", Vector2(250, 250))
	var ally := spawn("goat", Vector2(280, 250))
	var enemy := spawn("goat", Vector2(310, 250), true)
	service.prepare_team([frog, ally], [enemy], "skill_fx:test:1")
	var ctx: Dictionary = service.start_skill(frog)
	check(not ctx.is_empty() and count("cast_start") == 1, "cast cue starts once")
	check(count("skill_hit") == 0, "cast cue does not invent a hit")
	var before: int = enemy.stats.health
	service.resolve_skill(frog, ctx)
	check(enemy.stats.health < before and count("skill_hit") == 1, "real skill packet produces one hit")
	check(last("skill_hit").get("target") == enemy, "skill impact belongs to actual victim")
	check(enemy.effects.debuffs.has("animal_frog") and has_key("slow"), "frog slow has a matching real debuff")
	var slow_token: String = last_key("slow").get("token", "")
	enemy.effects.debuffs.erase("animal_frog")
	service.tick(0.01)
	check(has_end(slow_token), "consumed or cleansed status is removed")
	events.clear()
	ally.stats.health -= 100
	var restored: int = service._heal(frog, ally, 10.0)
	check(restored > 0 and count("heal") == 1 and last("heal").get("target") == ally, "heal appears once on actual recipient")
	ally.stats.health = ally.stats.get_max_health()
	service._heal(frog, ally, 10.0)
	check(count("heal") == 1, "zero effective healing has no visual pulse")
	events.clear()
	service._shield(frog, ally, 0.1, 3.0, "qa")
	check(count("shield") == 1 and last("shield").get("target") == ally, "accepted shield follows recipient")
	var shield_token: String = last("shield").get("token", "")
	ally.effects.absorb(99999)
	service.tick(0.01)
	check(has_end(shield_token), "shield breaks clear its contour")
	events.clear()
	service._zone(frog, enemy.get_battle_center(), 96.0, 1.0, 2, "frost", 3)
	check(count("zone") == 1 and count("passive_hit") == 0, "zone starts without fabricated tick damage")
	service.tick(1.0)
	check(count("passive_hit") == 1, "zone pulse occurs on real scheduled tick")
	service.tick(1.0)
	check(count("zone_end") == 1, "zone ends with its final tick")
	events.clear()
	var interrupted: Dictionary = service.start_skill(frog)
	service.cancel_skill_visual(frog, interrupted)
	check(count("cancel") == 1, "interrupted windup explicitly clears cast cue")
	service.stop()
	check(service._visual_effects.is_empty(), "battle stop clears all tracked visuals")
	await clear_actors()
	await active_and_passive_matrix()
	await lifecycle_cases()
	await skill_link_cases()
	service.queue_free()
	await process_frame
	finish()

func spawn(id: String, at: Vector2, enemy := false) -> Node:
	var actor = load("res://scenes/battle_unit/battle_unit.tscn").instantiate()
	var stats = load("res://data/units/"+id+".tres").duplicate()
	stats.max_health.assign([5000, 5000, 5000])
	stats.team = 1 if enemy else 0
	actor.stats = stats
	actor.position = at
	root.add_child(actor)
	actor.stats.health = actor.stats.get_max_health()
	actor.set_physics_process(false)
	actor.effects.set_physics_process(false)
	actors.append(actor)
	return actor

func clear_actors() -> void:
	service.stop()
	events.clear()
	for actor in actors: actor.queue_free()
	actors.clear()
	await process_frame

func active_and_passive_matrix() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/animal_passives.json"))
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/animal_fx_catalog.json")).animals
	for row: Dictionary in rows:
		var id: String = row.id
		var actor := spawn(id, Vector2(250,250))
		var melee := spawn("goat", Vector2(270,250))
		var ranged := spawn("frog", Vector2(270,270))
		var enemy := spawn("goat", Vector2(310,250), true)
		var second := spawn("goat", Vector2(330,270), true)
		# The component fixture has no navigation board; tiger must have a truly
		# reachable contact target, just as the formal selector requires.
		if id=="tiger": enemy.position = Vector2(280,250)
		melee.stats.health = 1200
		ranged.stats.health = 1300
		actor.stats.health = 3000
		service.prepare_team([actor,melee,ranged],[enemy,second],"matrix:"+id+":1")
		if id=="pig":
			service.tick(1.0)
			check(events.filter(func(x):return x.get("owner_id")==actor.get_instance_id()).is_empty(), "pig has no combat attack or skill visuals")
			coverage.append({"id":id,"active":false,"events":[],"settlement_only":true})
			await clear_actors()
			continue
		if id=="beagle": enemy.effects.add_shield("qa_shield",2500,10.0)
		if id in ["raccoon","ostrich"]: actor.stats.mana = actor.stats.max_mana
		if id in ["gecko","panda"]: actor.stats.health = 1400
		if id=="wolf": enemy.stats.health = 1400
		if id=="husky": service.on_target_left_range(actor,enemy)
		if id=="zebra":
			actor.unit_ai.fsm.change_state(load("res://scenes/battle_unit/ai/chase_state.gd").new(actor))
			for step in 5:
				actor.position += Vector2(16,0)
				service.tick(.13)
			check(service._state(actor).used.get("run_ready",false),"zebra reserves charge only after real chase travel")
			actor.unit_ai.fsm.change_state(null)
		service.on_attack(actor,enemy)
		for hit in 4:
			var source: Dictionary = actor.combat_source()
			source.merge({"normal_attack":true,"damage_kind":actor.stats.get_attack_damage_kind(),"attack_token":"qa_%s_%d"%[id,hit]},true)
			enemy._on_hurt(10.0,source)
		if id=="alpaca": enemy.stats.attack_range = 3
		for hit in (48 if id=="red_panda" else 3):
			var source: Dictionary = enemy.combat_source()
			source.merge({"normal_attack":true,"damage_kind":"magic" if id=="chinchilla" else "physical","attack_token":"enemy_%d"%hit},true)
			actor._on_hurt(12.0,source)
		service.tick(.01)
		var cast: Dictionary = {}
		if row.has("active_skill"):
			cast = service.start_skill(actor)
			check(not cast.is_empty(), id+": legal actual active skill selected")
			if not cast.is_empty():
				check(is_equal_approx(float(cast.cast_time),float(row.active_skill.cast_time)),id+": authored timing preserves actual cast duration")
				check(service.resolve_skill(actor,cast),id+": actual active skill resolves")
		for second_tick in 6: service.tick(1.0)
		var own := events.filter(func(x): return x.get("owner_id")==actor.get_instance_id())
		var kinds: Array = []
		var slots: Array = []
		for event: Dictionary in own:
			if not kinds.has(event.event): kinds.append(event.event)
			if event.has("key") and not slots.has(event.key): slots.append(event.key)
			if event.has("key") and event.key!="cast_windup" and not (event.key=="skill_release" and id in ["ostrich","raccoon"]):
				check(not str(catalog[id].get(event.key,"")).is_empty(),id+": exported slot for actual "+str(event.key))
		check(not own.is_empty(),id+": real skill or passive has event coverage")
		coverage.append({"id":id,"active":row.has("active_skill"),"events":kinds,"keys":slots})
		await clear_actors()
	check(coverage.size()==65,"all 65 current animals covered")

func lifecycle_cases() -> void:
	var mouse := spawn("mouse",Vector2(250,250))
	var enemy := spawn("goat",Vector2(310,250),true)
	service.prepare_team([mouse],[enemy],"status:1:1")
	for hit in 4:
		var source: Dictionary = mouse.combat_source()
		source.merge({"normal_attack":true,"attack_token":str(hit)},true)
		enemy._on_hurt(10.0,source)
	check(last_key("armor_break").get("stacks",0)==3,"mouse armor reduction visual caps at real 3 stacks")
	check(service._visual_effects.size()==1,"repeated debuff refresh has one lifetime receipt")
	enemy.effects.tick(4.01)
	service.tick(.01)
	check(service._visual_effects.is_empty(),"expired armor stack is removed")
	await clear_actors()
	var macaque := spawn("macaque",Vector2(250,250))
	enemy = spawn("goat",Vector2(310,250),true)
	var other := spawn("goat",Vector2(315,260),true)
	service.prepare_team([macaque],[enemy,other],"combo:1:1")
	for hit in 3:
		var source: Dictionary = macaque.combat_source()
		source.merge({"normal_attack":true,"attack_token":str(hit)},true)
		enemy._on_hurt(10.0,source)
	check(last("stack").get("stacks",0)==3,"macaque combo matches accepted hits")
	var switched: Dictionary = macaque.combat_source()
	switched.merge({"normal_attack":true,"attack_token":"switch"},true)
	other._on_hurt(10.0,switched)
	check(last("stack").get("stacks",0)==1,"switching target resets real combo visual")
	service.tick(4.01)
	check(service._visual_effects.is_empty(),"combo timeout removes counter")
	await clear_actors()
	var calico := spawn("calico_cat",Vector2(250,250))
	enemy = spawn("goat",Vector2(310,250),true)
	other = spawn("goat",Vector2(315,260),true)
	service.prepare_team([calico],[enemy,other],"flower:1:1")
	var flower_source: Dictionary = calico.combat_source()
	flower_source.merge({"normal_attack":true,"attack_token":"flower_first"},true)
	enemy._on_hurt(10.0,flower_source)
	var flower_token: String = last_key("mark").get("token","")
	flower_source["attack_token"] = "flower_switch"
	other._on_hurt(10.0,flower_source)
	check(has_end(flower_token) and last_key("mark").get("target")==other,"retargeted flower mark clears previous victim before moving")
	await clear_actors()
	var crab := spawn("crab",Vector2(250,250))
	enemy = spawn("goat",Vector2(310,250),true)
	enemy.stats.is_boss = true
	service.prepare_team([crab],[enemy],"boss:1:1")
	var cast: Dictionary = service.start_skill(crab)
	service.resolve_skill(crab,cast)
	check(has_key("slow") and not has_key("disarm"),"boss fallback shows attack slow without fake disarm")
	events.clear()
	enemy.effects.add_buff("qa_immune",{"control_immune":1.0},3.0)
	service._disarm(enemy,2.0,"immune",crab)
	check(count("status")==0,"rejected crowd control produces no status sign")
	crab.is_dying = true
	service.tick(.01)
	check(service._visual_effects.is_empty(),"caster death clears persistent presentation")
	await clear_actors()
	var cat := spawn("black_cat",Vector2(250,250))
	enemy = spawn("goat",Vector2(310,250),true)
	service.prepare_team([cat],[enemy],"kill:1:1")
	service.tick(.1)
	check(count("movement")==0,"stationary black cat has no invented trail")
	enemy.stats.health = 1
	var lethal: Dictionary = cat.combat_source()
	lethal.merge({"normal_attack":true,"attack_token":"lethal"},true)
	enemy._on_hurt(100.0,lethal)
	check(cat.effects.buffs.has("animal_black_cat") and has_key("haste"),"actual owned kill grants a matching speed visual")
	service.tick(.1)
	check(count("movement")==0,"kill alone does not invent movement")
	cat.position += Vector2(10,0)
	service.tick(.13)
	check(count("movement")==1,"kill trail follows real changed actor position")
	await clear_actors()
	var monkey := spawn("golden_monkey",Vector2(250,250))
	var buddy := spawn("frog",Vector2(270,250))
	enemy = spawn("goat",Vector2(310,250),true)
	buddy.stats.health = 1000
	service.prepare_team([monkey,buddy],[enemy],"cofire:1:1")
	cast = service.start_skill(monkey)
	service.resolve_skill(monkey,cast)
	check(buddy.has_meta("animal_cofire") and count("heal")==0,"cofire arms actual ally without premature heal")
	var cofire: Dictionary = buddy.combat_source()
	cofire.merge({"normal_attack":true,"attack_token":"cofire"},true)
	enemy._on_hurt(10.0,cofire)
	check(not buddy.has_meta("animal_cofire") and count("passive_hit")==1,"cofire secondary packet fires once on real buddy hit")
	check(count("heal")==1 and last("heal").get("target")==buddy,"cofire heals the actual firing ally")
	service.tick(.01)
	check(service._visual_effects.is_empty(),"consumed cofire sign is removed")
	await clear_actors()
	for id in ["rabbit","capybara"]:
		var healer := spawn(id,Vector2(250,250))
		buddy = spawn("goat",Vector2(270,250))
		enemy = spawn("goat",Vector2(310,250),true)
		buddy.stats.health = 1000
		service.prepare_team([healer,buddy],[enemy],"hot:"+id+":1")
		cast = service.start_skill(healer)
		service.resolve_skill(healer,cast)
		check(count("heal")==0,"HoT application does not fabricate immediate healing: "+id)
		buddy.position += Vector2(500,0)
		service.tick(1.0)
		check(count("heal")== (1 if id=="rabbit" else 0),"HoT visual obeys actual range rule: "+id)
		await clear_actors()
	var owl := spawn("owl",Vector2(250,250))
	enemy = spawn("goat",Vector2(310,250),true)
	service.prepare_team([owl],[enemy],"owl:1:1")
	cast = service.start_skill(owl)
	service.tick(.2)
	var disturbance: Dictionary = enemy.combat_source()
	disturbance["normal_attack"] = true
	owl._on_hurt(10.0,disturbance)
	check(is_equal_approx(float(last("cast_start").get("opacity",1.0)),.55),"real melee hit dims owl charge")
	check(float(last("cast_start").get("duration",0.0))<float(cast.cast_time),"owl charge refresh preserves remaining windup")
	await clear_actors()

func _capture(actor: Node, event: String, context: Dictionary) -> void:
	var entry := context.duplicate()
	entry["event"] = event
	entry["owner_id"] = actor.get_instance_id()
	events.append(entry)

func skill_link_cases() -> void:
	var duck := spawn("duck",Vector2(250,250))
	var first := spawn("goat",Vector2(310,250),true)
	var second := spawn("goat",Vector2(335,265),true)
	service.prepare_team([duck],[first,second],"links:duck:1")
	var cast: Dictionary = service.start_skill(duck)
	service.resolve_skill(duck,cast)
	var links := events.filter(func(x):return x.event=="skill_link")
	check(links.size()==2 and count("skill_hit")==2,"duck links correspond to exactly two accepted damage packets")
	if links.size()==2:
		check(links[0].from==duck.get_battle_center() and links[0].to==first.get_battle_center(),"duck first path uses real caster and recipient")
		check(links[1].from==first.get_battle_center() and links[1].to==second.get_battle_center(),"duck bounce starts at previous accepted victim")
	var remaining: Array = [first.stats.health,second.stats.health]
	service._damage(duck,first,0.0,"magic",cast)
	check(count("skill_link")==2,"zero accepted damage produces no connector")
	await process_frame
	await process_frame
	check(remaining==[first.stats.health,second.stats.health],"cosmetic duck connectors never apply extra damage")
	await clear_actors()
	var dolphin := spawn("dolphin",Vector2(250,250))
	first = spawn("goat",Vector2(320,250))
	second = spawn("goat",Vector2(350,250))
	first.stats.health = 1000
	second.effects.add_debuff("enemy_slow",{"attack_slow":.2},3.0)
	service.prepare_team([dolphin,first,second],[],"links:dolphin:1")
	cast = service.start_skill(dolphin)
	service.resolve_skill(dolphin,cast)
	links = events.filter(func(x):return x.event=="skill_link")
	check(links.size()==2 and count("heal")==1 and count("cleanse")==1,"dolphin paths require effective healing or actual cleanse")
	if links.size()==2:
		check(links[0].to==first.get_battle_center() and links[1].from==first.get_battle_center() and links[1].to==second.get_battle_center(),"dolphin chain joins actual accepted friendly recipients")
	check(second.stats.health==second.stats.get_max_health() and not second.effects.debuffs.has("enemy_slow"),"cleanse-only bounce has no invented healing")
	await clear_actors()
	var seal := spawn("seal",Vector2(250,250))
	first = spawn("goat",Vector2(310,250),true)
	second = spawn("goat",Vector2(360,258),true)
	var third := spawn("goat",Vector2(400,242),true)
	var outside := spawn("goat",Vector2(330,340),true)
	service.prepare_team([seal],[first,second,third,outside],"links:seal:1")
	cast = service.start_skill(seal)
	service.resolve_skill(seal,cast)
	check(count("skill_link")==1 and count("skill_hit")==3,"seal draws one narrow path for its three real penetration packets")
	var points: Array = last("skill_link").get("points",[])
	check(points==[seal.get_battle_center(),Vector2(third.get_battle_center().x,seal.get_battle_center().y)],"seal path stays on the cast axis despite off-axis accepted recipients")
	var hits := events.filter(func(x):return x.event=="skill_hit")
	check(hits.size()==3 and hits[0].target==first and hits[1].target==second and hits[2].target==third,"seal keeps actual off-axis recipient impacts unchanged")
	check(outside.stats.health==outside.stats.get_max_health(),"seal connector adds no out-of-line target")
	await clear_actors()
	var giraffe := spawn("giraffe",Vector2(250,250))
	first = spawn("goat",Vector2(310,250),true)
	service.prepare_team([giraffe],[first],"links:giraffe:1")
	cast = service.start_skill(giraffe)
	service.resolve_skill(giraffe,cast)
	check(count("skill_link")==0,"giraffe cast does not pre-emit future shots")
	service.tick(0.0)
	check(count("skill_link")==1,"giraffe first accepted strike has one path")
	service.tick(.29)
	check(count("skill_link")==1,"giraffe waits for the next real strike")
	service.tick(.01)
	service.tick(.30)
	check(count("skill_link")==3 and count("skill_hit")==3,"giraffe paths follow all three actual strike events")
	await clear_actors()
	giraffe = spawn("giraffe",Vector2(250,250))
	first = spawn("goat",Vector2(310,250),true)
	service.prepare_team([giraffe],[first],"links:giraffe:cancel")
	cast = service.start_skill(giraffe)
	service.resolve_skill(giraffe,cast)
	service.tick(0.0)
	giraffe.position.x += 9.0
	service.tick(.30)
	service.tick(.30)
	check(count("skill_link")==1 and count("skill_hit")==1 and count("cancel")==1,"interrupted giraffe volley has no phantom paths or packets")
	await clear_actors()
	var gecko := spawn("gecko",Vector2(250,250))
	first = spawn("goat",Vector2(310,250),true)
	service.prepare_team([gecko],[first],"links:gecko:1")
	gecko.stats.health = 1400
	var original_position: Vector2 = gecko.position
	service.tick(.01)
	service.tick(.01)
	check(count("escape")==1 and gecko.position==original_position,"gecko escape snapshot uses its one actual passive trigger without invented displacement")
	await clear_actors()
	var whale := spawn("blue_whale",Vector2(250,250))
	first = spawn("goat",Vector2(310,250),true)
	service.prepare_team([whale],[first],"links:whale:1")
	cast = service.start_skill(whale)
	var locked: Vector2 = cast.point
	first.position = Vector2(500,500)
	service.resolve_skill(whale,cast)
	check(count("area_burst")==1 and last("area_burst").get("position")==locked and is_equal_approx(float(last("area_burst").get("radius",0.0)),136.0),"blue whale area burst follows actual locked point and radius")
	check(count("skill_hit")==0,"blue whale area visual creates no hit outside locked area")
	await clear_actors()

func count(event: String) -> int:
	return events.filter(func(x): return x.event == event).size()

func last(event: String) -> Dictionary:
	var found := events.filter(func(x): return x.event == event)
	return found.back() if not found.is_empty() else {}

func has_key(key: String) -> bool:
	return not last_key(key).is_empty()

func last_key(key: String) -> Dictionary:
	var found := events.filter(func(x): return x.get("key", "") == key)
	return found.back() if not found.is_empty() else {}

func has_end(token: String) -> bool:
	return not token.is_empty() and events.any(func(x): return x.event == "status_end" and x.get("token", "") == token)

func finish() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var result := {"passed":failures.is_empty(), "failures":failures, "formal_components":true, "coverage":coverage, "user_data":OS.get_user_data_dir()}
	result["skill_link_geometry_checked"] = true
	FileAccess.open(OUT+("/links_regression.json" if links_only else "/regression.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
