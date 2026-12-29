extends SceneTree
## Exercises real recruit, merge and save paths with isolated player data.
var failures: Array[String] = []
var player: Node
var recruit: Script

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/evolution_qa/"):
		push_error("Use isolated evolution QA player data")
		quit(90)
		return
	player = root.get_node("PlayerStats")
	recruit = load("res://custom_nodes/recruit_service.gd")
	var selected_ids: Array[String] = []
	player.start_new_run(load("res://data/character/warrior.tres"), selected_ids, 0, false)
	_offer_final_cat()
	var cat = load("res://data/units/orange_cat.tres")
	var plan: Dictionary = recruit.plan_purchase(player.current_units_info, player.bench_items_info, cat)
	_check(plan.error.is_empty() and plan.party.size() == 1 and plan.party[0].state.tier == 3, "the ninth copy really merges to three stars")
	var service = load("res://custom_nodes/evolution_service.gd")
	var profile = load("res://custom_nodes/save_profiles.gd")
	profile.directory = "user://evo_test_%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(profile.directory)
	_check(profile.select(0) == OK, "isolated profile selected")
	_check(service.discovered().is_empty(), "previews do not discover an evolution")
	_check(recruit.purchase_offboard(0), "offboard ninth-copy purchase")
	var unit = player.current_units_info[0].state
	_check(service.can_evolve(unit) and unit.evolution_branch == -1, "pending three-star animal")
	_check(not service.choose(unit.duplicate(), 0), "unowned copy cannot evolve")
	_check(not service.choose(unit, 2) and not service.choose(unit, -1), "invalid path")
	var phase = load("res://data/game_state/game_state.tres")
	phase.current_phase = 1
	_check(not service.choose(unit, 0), "cannot commit while the battle clock runs")
	phase.current_phase = 0
	var cost: int = player.gold
	_check(service.choose(unit, 1) and player.gold == cost, "free choice in preparation")
	_check(not service.choose(unit, 0) and not service.choose(unit, 1), "choice is final")
	_check(service.discovered() == {"orange_cat":2}, "only one branch discovered")
	var save = load("res://data/save_game/save_game.gd").new()
	save.capture_player()
	var save_path := "user://evolution-check.tres"
	_check(ResourceSaver.save(save, save_path) == OK, "run snapshot saves")
	player.current_units_info.clear()
	var restored = ResourceLoader.load(save_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	restored.restore_player()
	var reloaded = player.current_units_info[0].state
	_check(reloaded.evolution_branch == 1 and not service.choose(reloaded, 0), "choice survives disk restore")
	_offer_final_cat()
	_check(recruit.purchase_offboard(0), "another copy reaches three stars")
	var other = player.current_units_info[0].state
	_check(service.choose(other, 0) and reloaded.evolution_branch == 1, "independent animals")
	_check(service.discovered() == {"orange_cat":3}, "second path recorded without erasing first")
	_check(profile.select(1) == OK and service.discovered().is_empty(), "profile isolation")
	_check(profile.select(0) == OK and service.discovered() == {"orange_cat":3}, "archive restored")
	var hero = load("res://custom_nodes/hero_progression.gd")
	var seen := 0
	for id: String in hero.STARTER_IDS + hero.COLLECTION_IDS:
		var member = _unit_at(id, 2, 0).state
		_check(not service.can_evolve(member), "two-star blocked " + id)
		member.tier = 3
		_check(service.can_evolve(member), "three-star eligible " + id)
		member.team = 1
		_check(not service.can_evolve(member), "enemy blocked " + id)
		seen += 1
	_check(seen == 65, "all 65 species")
	_finish()

func _offer_final_cat() -> void:
	var party: Array[Dictionary] = []
	for index in 4:
		party.append(_unit_at("orange_cat", 2 if index < 2 else 1, index))
	player.current_units_info = party
	_offer("orange_cat", 8)

func _offer(id: String, owned_copies: int) -> void:
	player.gold = 60
	player.recruit_state = {
		"inventory_version": 1, "capacity": {id: 18}, "owned_copies": {id: owned_copies},
		"offers": [id, "", "", "", ""], "bought": [false, false, false, false, false],
	}

func _unit_at(id: String, stars: int, column: int) -> Dictionary:
	var stats = load("res://data/units/%s.tres" % id).duplicate()
	stats.tier = stars
	stats.unit_id = id
	return {"state": stats, "pos": Vector2(320 + 64 * column, 640), "items": [], "party_id": "evolution-qa-%d" % column}

func _check(ok: bool, description: String) -> void:
	if not ok:
		failures.append(description)
		print("FAIL: ", description)

func _finish() -> void:
	print("EVOLUTION PROGRESSION: ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
