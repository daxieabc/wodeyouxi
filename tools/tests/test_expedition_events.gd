extends SceneTree
## Non-playable catalog, transaction and persistence regression. No profile writes.
var ps
var rooms
var service
var gear
var checks := 0
var failures := 0
var outcomes := 0
var covered := {}
var animals := {}

func _initialize() -> void:
	run.call_deferred()

func verify(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("EVENT_FAIL " + label)

func setup(staggered := false) -> void:
	ps.hero_id = "warrior"
	ps.design_version = "expedition_v0.3"
	ps.candidate_ids = load("res://scenes/roster_selector/roster_rules.gd").default_ids()
	ps.free_rerolls = 0
	ps.event_progress = {}
	ps.recruit_state = {}
	ps.current_units_info.clear()
	ps.bench_items_info.clear()
	ps.hp = 3
	ps.gold = 26
	ps.restore_progression(6,2)
	for id in ["orange_cat","duck","crow","turtle","rabbit","orange_cat","black_bear"]:
		var index = ps.current_units_info.size()
		var pos = Vector2(384+64*index,320) if index < 5 else Vector2(320+64*(index-5),640)
		if staggered and index < 5:
			pos.y += 64 * (index % 3)
		var unit = animals[id].duplicate()
		if id == "turtle": unit.tier = 2
		ps.current_units_info.append({"state":unit,"party_id":"piece%d"%index,"items":[],"pos":pos})
	for id in ["iron_fang","wind_feather","reed_vest"]:
		ps.bench_items_info.append({"item":gear.create(id)})
	service.TX.STOCK.ensure_inventory()

func room_for(id: String, chapter: int, seed_value := 135):
	var room = rooms.new()
	room.type = rooms.Type.EVENT
	room.rules_version = 5
	room.chapter_index = chapter
	room.event_kind = id
	room.room_seed = seed_value
	return room

func choices(room) -> Array:
	return service.view(room).options.map(func(opt):return opt.id)

func reload_room(room):
	var path := "user://event_room_check_%d.tres" % OS.get_process_id()
	var save_type = load("res://data/save_game/save_game.gd")
	var saved = save_type.new()
	saved.hp = ps.hp
	saved.last_room = room
	var ok: bool = saved.save_data(path) == OK
	var restored = save_type.load_data(path) if ok else null
	verify(restored != null and restored.last_room != null, "room persisted in a run save")
	save_type.delete_data(path)
	return restored.last_room if restored else null

func verify_catalog() -> void:
	var catalog: Array = service.CATALOG.entries()
	verify(catalog.size()==57,"art catalog")
	var missing := {}
	for definition in catalog:
		# A completed row promotes the line contract to its advanced version.
		# Use both formations so both versions are actually exercised.
		var staggered: bool = definition.id == "beaver_kitchen"
		setup(staggered)
		var room = room_for(definition.id,int(definition.chapters[0]))
		var info: Dictionary = service.view(room)
		verify(info.id == definition.id and ResourceLoader.exists(info.art_path), definition.id+" painting")
		verify(info.options.size() >= 3 and info.options[-1].id=="leave", definition.id+" alternatives")
		var restored = reload_room(room)
		verify(restored != null and choices(restored) == choices(room),definition.id+" room restore")
		for tag in definition.choices: missing[tag]=true
		for card in room.event_state.cards:
			covered[card.id] = true
			var leaves = card.get("choices",[card])
			if card.has("choices"):
				var preview = room.duplicate(true)
				verify(service.choose(preview,card.id).ok and not preview.event_resolved,"picker "+card.id)
				var midway = reload_room(preview)
				verify(midway != null and choices(midway)==choices(preview),"resume "+card.id)
				if card.id == "material":
					var option: Dictionary = info.options.filter(func(o): return o.id == card.id).front()
					var shown: Array = option.get("recipes", [])
					var picks: Array = service.view(midway).options.filter(func(o): return o.has("recipes"))
					verify(not shown.is_empty() and shown.size() == picks.size(),"material preview count")
					for i in picks.size():
						var row: Dictionary = picks[i].recipes.front()
						var recipe: Dictionary = service.OFFERS.FORGE.recipe_for_result(row.result)
						verify(i < shown.size() and shown[i] == row and picks[i].id.ends_with("|"+row.received)
							and row.received in recipe.sources, "material preview survives save "+picks[i].id)
					verify(not preview.event_resolved and ps.gold == 26, "preview has no charge")
				verify(service.choose(preview,"cancel").ok and choices(preview)==choices(room) and ps.gold==26,"no reroll "+card.id)
			for leaf in leaves:
				setup(staggered)
				var trial = room.duplicate(true)
				var grant = leaf.grant
				if card.has("choices"): verify(service.choose(trial,card.id).ok,"open "+card.id)
				var answer = service.choose(trial,leaf.id)
				verify(answer.ok,definition.id+" "+leaf.id+" "+str(answer.message))
				if answer.encounter:
					verify(trial.battle_stats.enemies.size()==1 and trial.event_state.battle_pending,"drill")
					verify(service.battle_complete(trial,true).return_to_event and ps.gold==33,"drill payout")
					verify(not service.battle_complete(trial,true).return_to_event and ps.gold==33,"drill once")
				else:
					verify(ps.gold==26+grant.get("gold",0)-grant.get("cost",0),"wallet "+leaf.id)
				verify(trial.event_resolved and choices(trial).is_empty() and not service.choose(trial,leaf.id).ok,"once "+leaf.id)
				verify(ps.free_rerolls==grant.get("rolls",0) and ps.hp==3+grant.get("heal",0),"supplies "+leaf.id)
				if grant.has("xp"): verify(ps.xp==2+grant.xp,"xp")
				if grant.has("train"): verify(service.TX.find_unit(grant.target).stats.personal_training.get(grant.train,0)==1,"training")
				if grant.has("animals"):
					var id = grant.unit_id
					verify(id in ps.candidate_ids,"draft only "+id)
					var count = 0
					for u in ps.current_units_info:
						if u.state.get_unit_id()==id: count+=service.TX.STOCK.copies_for_tier(u.state.tier)
					verify(service.TX.STOCK.owned(id)==count,"inventory "+id)
				if grant.has("gear"):
					verify(ps.bench_items_info.size()==4-grant.get("remove_items",[]).size() and ps.bench_items_info[-1].item.id==grant.gear,"equipment "+leaf.id)
				outcomes+=1
			setup()
	for tag in covered: missing.erase(tag)
	print("MISSING ",missing.keys()," COVERED ",covered.size())
	verify(missing.is_empty(),"every mechanic")

func verify_edges() -> void:
	setup()
	var room = room_for("mirror_pond",0)
	verify(not service.choose(room,"copy|orange_cat").ok,"no bypass")
	verify(service.choose(room,"copy").ok and choices(room)[0]=="copy|orange_cat","finish pairs first")
	verify(service.choose(room,"copy|orange_cat").ok and ps.current_units_info[0].state.tier==2,"promote in place")
	setup()
	room = room_for("badger_smith",0)
	verify(service.choose(room,"forge").ok,"forge")
	var option = choices(room)[0]
	ps.bench_items_info.clear()
	verify(not service.choose(room,option).ok and not room.event_resolved and ps.gold==26,"stale gear")
	setup()
	room = room_for("night_market",2)
	verify(service.choose(room,"advanced:physical").ok,"order")
	ps.gold=0
	verify(not service.choose(room,choices(room)[0]).ok and not room.event_resolved and ps.bench_items_info.size()==3,"no spending on stale offer")
	setup()
	var quest = service.RUNTIME.contract("line")
	quest.ready=true
	ps.event_progress.quests=[quest]
	verify(service.claim_pending("pending:line").ok and not service.claim_pending("pending:line").ok and ps.gold==33,"claim only once")
	setup()
	ps.restore_progression(10,0)
	ps.hp=7
	ps.gold=0
	for chapter in 3:
		var seen: Array = []
		for seed_value in 8:
			room = room_for("",chapter,seed_value)
			var ids=choices(room)
			verify(ids.size()>=3 and not "heal:1" in ids and not ids.any(func(id):return id.begins_with("xp:")),"no dead rewards")
			verify(room.event_kind not in seen,"variety "+room.event_kind)
			seen.append(room.event_kind)
			verify(service.choose(room,"leave").ok and ps.gold==0,"free skip")

func verify_inventory() -> void:
	setup()
	# A full ten-place reserve accepts the third copy, but not an unrelated reward.
	for i in range(2,10):
		var id = ps.candidate_ids[i+5]
		ps.current_units_info.append({"state":animals[id].duplicate(),"party_id":"reserve%d"%i,"items":[],"pos":Vector2(320+64*i,640)})
	ps.recruit_state = {}
	var plan = service.TX.plan_animals(["orange_cat"])
	verify(plan.error.is_empty() and plan.tier==2,"merge into full bench")
	verify(not service.TX.plan_animals(["lion"]).error.is_empty(),"no spill to board")
	ps.current_units_info[5].state.personal_training={"health":1}
	verify(not service.TX.can_exchange(ps.current_units_info[5]),"protect trained reserve")
	ps.current_units_info[6].items.append(gear.create("iron_fang"))
	verify(not service.TX.can_exchange(ps.current_units_info[6]),"protect equipped reserve")
	setup()
	var room = room_for("road_bell",0)
	ps.restore_progression(9,63)
	verify(service.choose(room,"xp:5").ok and ps.level==10 and ps.xp==0,"experience capped")
	setup()
	var table = service.CATALOG.get_event("owl_council")
	room=room_for("",2)
	ps.event_progress.lantern_key = true
	verify("advanced_free" in choices(room) and room.event_kind==table.id and not ps.event_progress.lantern_key,"lamp delivery")
	setup()
	var pond = room_for("mirror_pond",0)
	var initial = choices(pond)
	verify(not service.choose(pond,"fake").ok and initial==choices(pond),"reject unknown selection")
	var before = ps.current_units_info.size()
	service.choose(pond,"copy")
	var receipt = service.choose(pond,"copy|orange_cat")
	verify(receipt.ok and ps.current_units_info.size()==before-1 and ps.current_units_info[0].pos==Vector2(384,320),"surviving board piece")
	var restored = reload_room(pond)
	verify(restored.event_resolved and not service.choose(restored,"copy|orange_cat").ok,"reload claim protection")

func run() -> void:
	ps = root.get_node("PlayerStats")
	service = load("res://custom_nodes/adventure_event_service.gd")
	rooms = load("res://data/room/room.gd")
	gear = load("res://custom_nodes/equipment_catalog.gd")
	for id in load("res://scenes/roster_selector/roster_rules.gd").default_ids():
		animals[id] = load("res://data/units/%s.tres"%id)
	var locale = root.get_node("GameLocale")
	verify(locale.catalog_errors.is_empty(),"translation catalogs "+str(locale.catalog_errors))
	for e in service.CATALOG.entries():
		verify(locale.english.translate_text(e.title)!=e.title and locale.english.translate_text(e.story)!=e.story,"translate "+e.id)
	verify_catalog()
	verify_edges()
	verify_inventory()
	print("EVENT_CHECKS ",checks," OUTCOMES ",outcomes," FAILED ",failures)
	quit(1 if failures else 0)
