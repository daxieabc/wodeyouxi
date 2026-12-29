extends Node

signal player_gold_changed()
signal player_hp_changed()
signal player_xp_changed()
signal player_level_changed()
signal player_population_changed()
signal recruit_changed()
signal relics_changed()
signal evolutions_changed()

const MAX_LEVEL := 10
const MORALE := preload("res://custom_nodes/morale_rules.gd")
const POPULATION_BLESSING_ID := "boundless_company"
const EXTRA_POPULATION_KEY := "_extra_population"
# Keys are the destination level; values are additional XP, not cumulative XP.
const XP_REQUIREMENTS := {
	1: 0,
	2: 1,
	3: 4,
	4: 8,
	5: 16,
	6: 32,
	7: 48,
	8: 56,
	9: 64,
	10: 64
}
const ROLL_CHANCES := {
	1: [100, 0, 0, 0, 0], 2: [70, 30, 0, 0, 0],
	3: [60, 35, 5, 0, 0], 4: [50, 35, 15, 0, 0],
	5: [40, 35, 23, 2, 0], 6: [33, 30, 30, 7, 0],
	7: [30, 30, 30, 10, 0], 8: [24, 30, 30, 15, 1],
	9: [22, 30, 25, 20, 3], 10: [19, 25, 25, 25, 6],
}
const ROSTER_RULES = preload("res://scenes/roster_selector/roster_rules.gd")

enum Type {NEW_RUN, CONTINUED_RUN}

var character_name: String
var description: String
var portrait: Texture
var hero_id: String = ""
var design_version: String = ""
var candidate_ids: Array[String] = []
var starting_resources_granted := false
var training_by_id: Dictionary = {}
var animal_health_bonus := 0.0
var apothecary_bonuses: Dictionary = {}
var blessings: Array[String] = []
var chapter_blessing_choices: Dictionary = {}
var free_rerolls: int = 0
var animal_free_refresh := false
var animal_refresh_shop := ""
var recruit_state: Dictionary = {}
var gambling_active := false
var interest_floor := -1
var last_interest := 0
var interest_total := 0
var difficulty_level := 0
var run_id := ""
var room_passive_claims: Dictionary = {}
var animal_utility_state: Dictionary = {}
var run_records: Dictionary = {}
var event_progress: Dictionary = {}
var guidance_state: Dictionary = {}
var balance_version := 5
var _restoring_progression := false

var gold: int : set = _set_gold
var hp: int = MORALE.INITIAL : set = _set_hp
# The player's HP fields count morale pips.
var max_hp: int = MORALE.MAXIMUM:
	set(_value):
		max_hp = MORALE.MAXIMUM
var run_finished := false
var xp: int : set = _set_xp
var level: int = 1 : set = _set_level
var current_type: Type = PlayerStats.Type.NEW_RUN

var current_units_info: Array[Dictionary]
var bench_items_info: Array[Dictionary] = []


func start_new_run(character: CharacterStats, selected_ids: Array[String] = [], requested_difficulty := 0, register_onboarding := true) -> void:
	current_type = Type.NEW_RUN
	difficulty_level = clampi(requested_difficulty,0,preload("res://custom_nodes/difficulty_progress.gd").get_unlocked_level())
	run_id = Crypto.new().generate_random_bytes(16).hex_encode()
	if register_onboarding:
		var onboarding_error: Error = preload("res://custom_nodes/hero_progression.gd").begin_first_game(run_id)
		if onboarding_error != OK: push_error("首次远征引导保存失败：%s" % error_string(onboarding_error))
	room_passive_claims.clear()
	animal_utility_state.clear()
	run_records.clear()
	event_progress.clear()
	guidance_state.clear()
	balance_version = 5
	hero_id = character.hero_id
	design_version = "expedition_v0.3"
	candidate_ids = selected_ids.duplicate() if ROSTER_RULES.validation_error(selected_ids, hero_id).is_empty() else ROSTER_RULES.default_ids(hero_id)
	starting_resources_granted = true
	training_by_id.clear()
	animal_health_bonus = 0.0
	apothecary_bonuses.clear()
	blessings.clear()
	chapter_blessing_choices.clear()
	free_rerolls = 0
	animal_free_refresh = false
	animal_refresh_shop = ""
	recruit_state.clear()
	gambling_active = false
	interest_floor = -1
	last_interest = 0
	interest_total = 0
	character_name = character.character_name
	description = character.description
	portrait = character.portrait
	max_hp = MORALE.MAXIMUM
	hp = MORALE.INITIAL
	level = 1
	xp = character.init_xp
	gold = character.init_gold
	current_units_info = []
	bench_items_info = []
	relics_changed.emit()
	run_finished = false


func heal(amount: int) -> int:
	if hp <= 0 or run_finished: return 0
	var recovered := mini(healing_amount(amount), maxi(0, max_hp - hp))
	hp += recovered
	return recovered

func healing_amount(amount: int) -> int:
	return maxi(0, amount)


func get_random_rarity_for_level(rng: RandomNumberGenerator = null) -> UnitStats.Rarity:
	if rng == null:
		rng = RandomNumberGenerator.new()
	var weights := PackedFloat32Array(ROLL_CHANCES[clampi(level, 1, MAX_LEVEL)])
	return rng.rand_weighted(weights) as UnitStats.Rarity


func get_current_xp_requirement() -> int:
	var next_level = clampi(level+1, 1, MAX_LEVEL)
	return XP_REQUIREMENTS[next_level]


func is_max_level() -> bool:
	return level == MAX_LEVEL


func get_population_limit() -> int:
	var bonus := maxi(0, int(chapter_blessing_choices.get(EXTRA_POPULATION_KEY, 0))) if POPULATION_BLESSING_ID in blessings else 0
	return level + bonus


func restore_progression(saved_level: int, saved_xp: int) -> void:
	# A shorter progression curve must not silently spend a legacy XP bank on
	# load. The next actual XP gain applies the current curve and keeps overflow.
	_restoring_progression = true
	level = clampi(saved_level, 1, MAX_LEVEL)
	xp = maxi(0, saved_xp)
	_restoring_progression = false


func update_current_units(units: Array[Unit], saved_positions: Dictionary = {}):
	current_units_info.clear()
	for unit: Unit in units:
		if not is_instance_valid(unit) or not unit.is_in_group("units") or unit.is_queued_for_deletion():
			continue
		var new_unitstats = unit.stats
		var unit_pos: Vector2 = saved_positions.get(unit.get_instance_id(), unit.global_position)
		var items: Array[Item] = []
		for item: Item in unit.item_handler.equipped_items:
			if item:
				items.append(item)
		var unit_dict = {
			"party_id": preload("res://custom_nodes/casualty_rules.gd").ensure_party_id(unit),
			"state" : new_unitstats,
			"pos" : unit_pos,
			"items" : items,
		}
		current_units_info.append(unit_dict)


func update_bench_items(item_grid: UnitGrid) -> void:
	bench_items_info.clear()
	for tile: Vector2i in item_grid.units.keys():
		var bench_item: BenchItem = item_grid.units[tile]
		if bench_item and bench_item.item:
			var item_dict = {
				"item" : bench_item.item,
				"pos" : bench_item.item_bench.get_global_from_tile(tile),
				"tile" : tile,
			}
			bench_items_info.append(item_dict)


func _set_gold(value: int) -> void:
	gold = value
	emit_signal("player_gold_changed")


func _set_hp(value: int) -> void:
	hp = clampi(value, 0, max_hp)
	emit_signal("player_hp_changed")


func _set_xp(value: int) -> void:
	xp = value
	emit_signal("player_xp_changed")

	if is_max_level() or _restoring_progression:
		return

	var xp_requirement: int = get_current_xp_requirement()

	while level < MAX_LEVEL and xp >= xp_requirement:
		level += 1
		xp -= xp_requirement
		xp_requirement = get_current_xp_requirement()
		emit_signal("player_xp_changed")


func _set_level(value: int) -> void:
	level = value
	emit_signal("player_level_changed")
