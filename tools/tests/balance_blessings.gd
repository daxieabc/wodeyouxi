extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Run headless with Dummy audio and APPDATA isolated under balance_20261213/blessing.

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("balance_20261213/blessing/"):
		push_error("Isolate the blessing regression profile before running.")
		quit(2)
		return
	var player := root.get_node("PlayerStats")
	player.design_version = "expedition_v0.3"
	player.hero_id = "priest"
	player.hp = 3
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	var service = load("res://data/campaign/blessing_service.gd")
	var bonuses = load("res://custom_nodes/battle_bonuses.gd")
	var gear = load("res://custom_nodes/equipment_catalog.gd")
	var handler = load("res://custom_nodes/battle_handler.gd").new()
	var combat = load("res://custom_nodes/blessing_combat.gd").new()
	root.add_child(combat)
	var solo = make_unit("orange_cat", Vector2.ZERO)
	var paired = make_unit("mouse", Vector2(64, 64))
	var armed = make_unit("turtle", Vector2(128, 64))
	var team := [solo, paired, armed]
	var cells := [Vector2i(0, 3), Vector2i(1, 4), Vector2i(2, 4)]
	player.blessings.assign(["lone_pioneer", "coordinated_rush"])
	for i in team.size():
		var actor = team[i]
		actor.stats.attack_speed = 1.0
		actor.set_meta("unmodified_max_health", actor.stats.max_health.duplicate())
		actor.modifier_handler.get_modifier(Modifier.Type.UNIT_MAXHEALTH).changed.connect(handler._refresh_max_health.bind(actor))
		bonuses.apply(actor, cells[i], null, false)
	combat.prepare(team, [])
	check(is_equal_approx(solo.get_basic_attack_damage(), 11.5), "diagonal ally allows 15% attack")
	check(is_equal_approx(paired.get_basic_attack_damage(), 10.0), "orthogonal pair blocks attack bonus")
	check(is_equal_approx(1.0 / solo.get_attack_interval(), 1.35), "rush and pioneer stack additively")
	check(is_equal_approx(service.battle_effects(false).opening_attack_speed_percent, 0.25), "rush preview")
	for actor in team:
		actor.effects.tick(5.75)
	check(is_equal_approx(1.0 / paired.get_attack_interval(), 1.25), "rush is active before 6s")
	for actor in team:
		actor.effects.tick(0.25)
	check(is_equal_approx(1.0 / paired.get_attack_interval(), 1.0), "rush expires at 6s")
	check(is_equal_approx(1.0 / solo.get_attack_interval(), 1.10), "pioneer persists after rush")
	combat.stop()
	player.blessings.assign(["unburdened"])
	paired.item_handler.equipped_items.append(gear.create("rally_banner"))
	armed.item_handler.equipped_items.append(gear.create("iron_fang"))
	combat.prepare(team, [])
	for actor in [solo, paired]:
		check(actor.stats.get_max_health() == 1008 and actor.stats.health == 1008, "travel light adds 8 HP with no item or a team item")
		check(is_equal_approx(1.0 / actor.get_attack_interval(), 1.1), "travel light adds 10% speed")
	check(armed.stats.get_max_health() == 1000 and is_equal_approx(armed.get_attack_interval(), 1.0), "personal item blocks travel light")
	combat.free()
	for actor in team: actor.free()
	handler.free()
	_check_preview()

	check(service.defeat_gold_bonus(1, "absent") == 0, "must own retreat")
	player.blessings.assign(["orderly_retreat"])
	check(service.defeat_gold_bonus(0, "early") == 0 and service.defeat_gold_bonus(3, "late") == 0, "act bounds")
	for chapter in [1, 2]:
		check(service.defeat_gold_bonus(chapter, "boss", true) == 0, "boss does not spend retreat")
		check(service.defeat_gold_bonus(chapter, "") == 0, "empty receipt ignored")
		check(service.defeat_gold_bonus(chapter, "first") == 12, "first non-boss defeat pays 12")
		check(service.defeat_gold_bonus(chapter, "first") == 0 and service.defeat_gold_bonus(chapter, "second") == 0, "retreat paid once per act")
	check(player.hp == 3, "bonus does not refund morale")
	_check_chapter_choices(service, player)
	var locale := root.get_node("GameLocale")
	locale.set_language("en")
	var expected := {"lone_pioneer": ["15%", "10%"], "unburdened": ["10%", "+8"], "coordinated_rush": ["25%", "6"], "orderly_retreat": ["12", "Act 2"]}
	for id in expected:
		var description: String = service.get_definition(id).description
		var translated: String = locale.text(description)
		check(translated != description and expected[id].all(func(token): return translated.contains(token)), id + " translated values")
	var hover: Array = service.get_definition("unburdened").hover_stats
	check(locale.text(hover[0]) == "AS +10%" and locale.text(hover[1]) == "Max HP +8", "travel light tooltip")
	await process_frame
	finish()

func _check_chapter_choices(service: Script, player: Node) -> void:
	var stock = load("res://custom_nodes/recruit_inventory.gd")
	var recruit = load("res://custom_nodes/recruit_service.gd")
	player.candidate_ids = load("res://scenes/roster_selector/roster_rules.gd").default_ids()
	player.blessings.clear()
	player.gold = 8
	var seeds := {}
	for chapter in 3:
		for draw in 64:
			player.chapter_blessing_choices.clear()
			var offers: Array = service.enter_chapter(chapter, draw)
			check(offers.map(func(item): return item.category) == service.LANES[chapter], "one choice per plan")
			for offer in offers: seeds[offer.id] = draw
	for id in ["starter_pair", "scar_journal", "boundless_company"]:
		check(seeds.has(id), "can offer " + id)
		if not seeds.has(id): return
	player.chapter_blessing_choices.clear()
	var opening: Array = service.enter_chapter(0, seeds.starter_pair)
	var animal: String = player.chapter_blessing_choices["0"].pair_id
	var stats = load("res://data/units/%s.tres" % animal)
	check(stats.gold_cost == 1 and stats.get_basic_attack_damage() > 0, "one-slot attacker")
	check(stats.name in opening[1].description, "pair preview matches target")
	check(service.enter_chapter(0, -1)[1].description == opening[1].description, "reopening preserves target")
	check(service.choose(0, "starter_pair"), "take pair")
	var saved = load("res://data/save_game/save_game.gd").new()
	saved.capture_player()
	saved.restore_player()
	check(not service.choose(0, "starter_pair") and player.free_rerolls == 4, "no double grant")
	check(stock.owned(animal) == 2 and player.current_units_info.size() == 2, "pair consumes stock")
	player.recruit_state.offers = [animal, "", "", "", ""]
	player.recruit_state.bought = [false, false, false, false, false]
	check(recruit.purchase_offboard(0), "purchase third copy")
	check(stock.owned(animal) == 3 and player.current_units_info.size() == 1 and player.current_units_info[0].state.tier == 2, "normal three-to-one merge")
	player.restore_progression(6, 0)
	service.enter_chapter(1, seeds.scar_journal)
	check(player.free_rerolls == 0 and service.choose(1, "scar_journal"), "new act expires rolls")
	for index in 10:
		service.complete_battle(str(index), false)
		service.complete_battle(str(index), true)
	check(player.xp == 24, "eight unique battle rooms grant XP regardless of result")
	service.enter_chapter(2, seeds.boundless_company)
	check(service.choose(2, "boundless_company"), "expand army")
	check(player.get_population_limit() == 7 and recruit.BLESSING.effective_level() == 6, "population leaves shop odds unchanged")

func _check_preview() -> void:
	var matchup = load("res://custom_nodes/combat_matchup.gd")
	var unit := {"id": "orange_cat", "position": [1, 4], "power": 300, "unburdened_eligible": true,
		"values": {"max_health": 100, "attack": 10.0, "attack_speed": 1.0, "armor": 0, "magic_resist": 0}}
	var baseline: Dictionary = matchup.from_profiles([unit], [unit])
	for id in ["unburdened", "lone_pioneer", "coordinated_rush"]:
		var result: Dictionary = matchup.from_profiles([unit], [unit], {"blessings": [id]})
		check(result.allies > baseline.allies and result.raw_allies == baseline.raw_allies, id + " affects only the player estimate")
		check(result.enemies == baseline.enemies and result.raw_enemies == baseline.raw_enemies, id + " keeps the enemy unchanged")
	var other := unit.duplicate(true)
	other.position = [2, 4]
	var paired: Dictionary = matchup.from_profiles([unit, other], [unit], {"blessings": ["lone_pioneer"]})
	check(paired.allies == matchup.from_profiles([unit, other], [unit]).allies, "paired preview blocks pioneer")
	check(unit.values.max_health == 100, "preview leaves original stats untouched")
	unit.unburdened_eligible = false
	check(matchup.from_profiles([unit], [unit], {"blessings": ["unburdened"]}).allies == baseline.allies, "personal gear blocks travel light preview")
