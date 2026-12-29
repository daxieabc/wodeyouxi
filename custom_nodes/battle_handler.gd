class_name BattleHandler
extends Node

signal player_won
signal enemy_won
signal battle_resolved(won: bool, hp_lost: int)
signal defeat_choice_requested
signal casualty_charged(casualties: Dictionary)
signal party_progressed
signal leader_skill_changed
signal leader_cast(hero: String, affected: int)
signal lone_victory(animal: String)

@export var game_state: GameState
@export var game_area: PlayArea
@export var game_area_unit_grid: UnitGrid
@export var enemy_unit_grid: UnitGrid
@export var battle_unit_grid: UnitGrid
@export var trait_tracker: TraitTracker
@export var item_bench: PlayArea
@export var bench_item_scene: PackedScene
@export var apply_player_damage := true
var allow_retry_choice := false
var boss_opening: Dictionary = {}
const MORALE := preload("res://custom_nodes/morale_rules.gd")
var _starting_party_ids: Dictionary = {}
var _starting_enemy_ids: Dictionary = {}
var _pending_result: Dictionary = {}
const ATTEMPTS := preload("res://custom_nodes/battle_attempt_rules.gd")
const FAST_BATTLE_AFTER := 40.0
const FAST_BATTLE_SPEED := 2.0

@onready var scene_spawner: SceneSpawner = $SceneSpawner
@onready var battle_reward: Panel = %BattleReward
@onready var combat_statistics: Node = get_parent().get_node("CombatStatistics")

var _resolved := false
var _preparing := false
var _leaving := false
var elapsed := 0.0
var _opening_speed := 1.0
var synergy: Node
var animal_passives: Node
var enemy_counters: Node
var global_relics: Node
var leader_skill: Node
var blessing_combat: Node
var casualties: Dictionary = {}
var casualty_damage := 0
var elite_loot: Item
var last_enemy_death_position := Vector2(640, 320)
var combat_rng := RandomNumberGenerator.new()
const EVENT_RUNTIME := preload("res://custom_nodes/adventure_event_runtime.gd")
var event_start_damage := 0
var _equipment_battle_counter := 0
var equipment_battle_token := ""

func _process(delta: float) -> void:
	if game_state.current_phase != GameState.Phase.BATTLE or _resolved or _preparing:
		return
	var room: Room = get_parent().loot_room
	var training := EVENT_RUNTIME.is_dummy(room)
	var limit := EVENT_RUNTIME.battle_limit(room)
	var previous_elapsed := elapsed
	# Keep the same amount of combat before overtime and the deadline. Training
	# already runs on simulation time. Overtime replaces the opening speed.
	var active_seconds := delta if training else delta / Engine.time_scale
	if not training and _opening_speed == GameSettings.QUICK_BATTLE_SPEED and elapsed < FAST_BATTLE_AFTER:
		active_seconds *= _opening_speed
	elapsed = minf(elapsed + active_seconds, limit)
	# Match skill and attack timers, including during overtime. The deadline
	# clock above intentionally runs at a different rate from combat.
	combat_statistics.elapsed += delta
	if elapsed >= limit:
		_check_battle_result(true)
	elif not training and previous_elapsed < FAST_BATTLE_AFTER and elapsed >= FAST_BATTLE_AFTER:
		_sync_battle_timing()


func _ready() -> void:
	add_to_group("battle_random_sources")
	game_state.changed.connect(_on_game_state_changed)


func has_automatic_speedup() -> bool:
	return elapsed >= FAST_BATTLE_AFTER and not EVENT_RUNTIME.is_dummy(get_parent().loot_room)


func battle_speed_multiplier() -> float:
	return FAST_BATTLE_SPEED if has_automatic_speedup() else _opening_speed


func _start_battle_clock() -> void:
	elapsed = 0.0
	_opening_speed = GameSettings.get_battle_speed()


func _sync_battle_timing() -> void:
	var in_battle := game_state.is_battling() and not _resolved
	GameSettings.apply_battle_timing(in_battle, GameSettings.BASE_BATTLE_PACE * battle_speed_multiplier())

func pick_target(targets: Array) -> Node:
	return targets[combat_rng.randi_range(0, targets.size() - 1)] if not targets.is_empty() else null


func _exit_tree() -> void:
	_leaving = true
	_clear_projectiles()


func _clear_projectiles() -> void:
	# Attacks spawn at the scene root, so arena teardown must remove them too.
	get_tree().call_group("battle_projectiles", "queue_free")
	get_tree().call_group("battle_attack_effects", "queue_free")
	get_tree().call_group("battle_feedback_effects", "queue_free")
	get_tree().call_group("battle_particles", "hide")
	get_tree().call_group("battle_particles", "queue_free")


func _setup_battle_unit(unit_coord: Vector2i, new_unit: BattleUnit) -> void:
	new_unit.stats.reset_health()
	new_unit.stats.reset_mana()
	new_unit.global_position = game_area.get_global_from_tile(unit_coord)
	new_unit.tree_exited.connect(_on_battle_unit_died.bind(new_unit))
	battle_unit_grid.add_unit(unit_coord, new_unit)
	new_unit.set_meta("unmodified_max_health", new_unit.stats.max_health.duplicate())
	new_unit.modifier_handler.get_modifier(Modifier.Type.UNIT_MAXHEALTH).changed.connect(_refresh_max_health.bind(new_unit))


func _refresh_max_health(unit: BattleUnit) -> void:
	if not is_instance_valid(unit) or unit.is_dying:
		return
	var previous_max := unit.stats.get_max_health()
	var base: Array = unit.get_meta("unmodified_max_health")
	var adjusted: Array[int] = []
	for health: int in base:
		# Growth is part of the base, just like permanent attack. Keep the exported
		# growth separate so it is added exactly once by UnitStats.get_max_health().
		var modified := roundi(unit.modifier_handler.get_modified_value(health + unit.stats.permanent_health, Modifier.Type.UNIT_MAXHEALTH))
		adjusted.append(maxi(1, modified - unit.stats.permanent_health))
	unit.stats.max_health = adjusted
	if unit.get_meta("equipment_adjusting", false):
		# Equipping/unequipping max-health items is not healing. In particular,
		# removing armor at 1 HP and re-equipping it must not manufacture HP.
		unit.stats.health = clampi(unit.stats.health, 1, unit.stats.get_max_health())
	else:
		unit.stats.health = maxi(1, unit.stats.health + unit.stats.get_max_health() - previous_max)


func _add_items(unit: Unit, new_unit: BattleUnit) -> void:
	new_unit.set_meta("equipment_battle_token", equipment_battle_token)
	unit.item_handler.copy_items_to(new_unit.item_handler)
	new_unit.item_handler.items_changed.connect(_on_battle_unit_items_changed.bind(unit, new_unit))
	new_unit.item_handler.item_removed.connect(_on_battle_unit_item_removed.bind(new_unit))

	for item: Item in new_unit.item_handler.equipped_items:
		item.ensure_combat_state(equipment_battle_token)
		item.apply_modifiers(new_unit.modifier_handler)


func _clean_up_fight() -> void:
	if not is_inside_tree():
		return
	var terrain := get_parent().get_node_or_null("BattlefieldTerrain")
	if terrain: terrain.stop()
	CombatSounds.stop_for(get_instance_id())
	combat_statistics.finish_battle()
	if is_instance_valid(blessing_combat):
		blessing_combat.stop()
		blessing_combat.queue_free()
		blessing_combat = null
	if is_instance_valid(leader_skill):
		leader_skill.stop()
		leader_skill.queue_free()
		leader_skill = null
	if is_instance_valid(global_relics):
		global_relics.stop()
		global_relics.queue_free()
		global_relics = null
	if is_instance_valid(enemy_counters):
		enemy_counters.stop()
		enemy_counters.queue_free()
		enemy_counters = null
	if is_instance_valid(animal_passives):
		animal_passives.stop()
		animal_passives.queue_free()
		animal_passives = null
	if is_instance_valid(synergy):
		synergy.stop()
		synergy.queue_free()
		synergy = null
	get_tree().call_group("player_units", "queue_free")
	get_tree().call_group("enemy_units", "queue_free")
	get_tree().call_group("unit_abilities", "queue_free")
	_clear_projectiles()
	get_tree().call_group("units", "show")


func _freeze_fight() -> void:
	CombatSounds.finish_for(get_instance_id())
	var terrain := get_parent().get_node_or_null("BattlefieldTerrain")
	if terrain: terrain.stop()
	# Keep allied combat actors and their temporary modifiers for read-only review.
	# Original party units stay hidden; their grid still owns the next formation.
	if is_instance_valid(leader_skill): leader_skill.stop()
	for actor in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units"):
		if actor is BattleUnit and not actor.is_queued_for_deletion():
			var winning_team := UnitStats.Team.PLAYER if battle_reward.was_victory else UnitStats.Team.ENEMY
			if actor.stats.team == winning_team and not actor.is_dying and actor.stats.health > 0:
				actor.skin.face_direction(Vector2.DOWN)
			actor.freeze_after_battle()
	for service in [synergy, animal_passives, enemy_counters, global_relics, blessing_combat]:
		if is_instance_valid(service):
			service.active = false
			service.set_process(false)
			service.set_physics_process(false)
	if is_instance_valid(enemy_counters): enemy_counters.hide()
	get_tree().call_group("unit_abilities", "queue_free")
	_clear_projectiles()
	combat_statistics.finish_battle()
	_clear_finished_enemies()


func _clear_finished_enemies() -> void:
	# Grade, damage, drops and the report have already been captured. Removing
	# a survivor here is cleanup, never a death, reward or growth trigger.
	# Pending-defeat reloads have preparation pieces instead of combat actors.
	var enemies: Array = get_tree().get_nodes_in_group("enemy_units") + enemy_unit_grid.get_all_units()
	for actor: Node in enemies:
		if not is_instance_valid(actor) or not get_parent().is_ancestor_of(actor): continue
		actor.hide()
		if actor.is_queued_for_deletion(): continue
		if actor is BattleUnit: actor.freeze_after_battle()
		actor.queue_free()


func _prepare_fight() -> void:
	var boss_room: Room = get_parent().loot_room
	if boss_room and boss_room.type == Room.Type.BOSS and boss_room.battle_retry_count == 0:
		boss_room.boss_opening_morale = PlayerStats.hp
	_start_battle_clock()
	var reference := get_parent().get_node_or_null("UI/BattleHeader/CombatPowerPreview")
	if reference: reference.capture_opening()
	_resolved = false
	_starting_party_ids.clear()
	_starting_enemy_ids.clear()
	_pending_result.clear()
	_preparing = true
	_equipment_battle_counter += 1
	equipment_battle_token = "%s:%s" % [get_instance_id(), _equipment_battle_counter]
	CombatSounds.begin_battle(self)
	combat_rng = preload("res://custom_nodes/expedition_random.gd").rng("combat:" + str(get_parent().get_meta("settlement_id", "battle")))
	casualties = get_parent().get_meta("restored_casualties", {}).duplicate(true)
	casualty_damage = 0
	combat_statistics.begin_battle()
	var spawned: Array[Unit] = []
	# 处理棋子
	for unit_coord: Vector2i in game_area_unit_grid.get_all_occupied_tiles():
		var unit: Unit = game_area_unit_grid.units[unit_coord]
		unit.hide()
		# Consumed pieces stay in their grid until their merge effect finishes.
		# Only the surviving piece should become a combat actor.
		if not unit.is_in_group("units") or unit.is_queued_for_deletion():
			continue
		if spawned.has(unit):
			continue
		spawned.append(unit)
		var new_unit := scene_spawner.spawn_scene(battle_unit_grid) as BattleUnit
		new_unit.add_to_group("player_units")
		var player_stats := unit.stats.duplicate() as UnitStats
		player_stats.team = UnitStats.Team.PLAYER
		player_stats.attack_damage = player_stats.attack_damage.duplicate()
		player_stats.max_health = player_stats.max_health.duplicate()
		new_unit.stats = player_stats
		_setup_battle_unit(unit_coord, new_unit)
		var party_id := preload("res://custom_nodes/casualty_rules.gd").ensure_party_id(unit)
		_starting_party_ids[party_id] = true
		new_unit.set_meta("party_id",party_id)
		new_unit.set_meta("source_unit",weakref(unit))
		new_unit.died.connect(_on_animal_died.bind(party_id))
		_add_items(unit, new_unit)
		preload("res://custom_nodes/battle_bonuses.gd").apply(new_unit, unit_coord, trait_tracker, get_parent().get_meta("encounter_kind", "normal") == "boss", get_parent().loot_room)
		combat_statistics.register_unit(new_unit, unit, unit_coord)
	# Party ids are now stable. Record the opening before effects, rewards or
	# mid-fight purchases can change the wallet.
	if boss_room and boss_room.type == Room.Type.BOSS:
		boss_opening = preload("res://custom_nodes/map_battle_history.gd").boss_opening(boss_room, game_area_unit_grid)
	# 处理敌人
	for unit_coord: Vector2i in enemy_unit_grid.get_all_occupied_tiles():
		var unit: Unit = enemy_unit_grid.units[unit_coord]
		if spawned.has(unit) or unit.is_queued_for_deletion():
			continue
		spawned.append(unit)
		var new_unit := scene_spawner.spawn_scene(battle_unit_grid) as BattleUnit
		new_unit.add_to_group("enemy_units")
		# Track original encounter members, not later summons or terrain bodies.
		_starting_enemy_ids[new_unit.get_instance_id()] = true
		var enemy_stats := unit.stats.duplicate() as UnitStats
		enemy_stats.unit_id = unit.stats.get_unit_id()
		enemy_stats.team = UnitStats.Team.ENEMY
		new_unit.stats = enemy_stats
		new_unit.set_meta("enemy_spawn_slot","%d:%d" % [unit_coord.x,unit_coord.y])
		# The first encounter unit carries the guaranteed elite reward.
		if elite_loot:
			new_unit.set_meta("elite_loot", elite_loot)
			elite_loot = null
		new_unit.died.connect(_on_enemy_died)
		_setup_battle_unit(unit_coord, new_unit)
		combat_statistics.register_enemy_unit(new_unit)
		unit.queue_free()


	preload("res://custom_nodes/battle_bonuses.gd").apply_opening(get_tree().get_nodes_in_group("player_units"))
	var event_receipt := EVENT_RUNTIME.begin_battle(get_parent().loot_room, get_tree().get_nodes_in_group("player_units"), get_tree().get_nodes_in_group("enemy_units"), str(get_parent().get_meta("settlement_id", "")))
	event_start_damage = int(event_receipt.get("start_damage", 0))
	blessing_combat = preload("res://custom_nodes/blessing_combat.gd").new()
	add_child(blessing_combat)
	blessing_combat.prepare(get_tree().get_nodes_in_group("player_units"), get_tree().get_nodes_in_group("enemy_units"))
	var terrain := get_parent().get_node_or_null("BattlefieldTerrain")
	if terrain:
		terrain.active = true
		for actor: BattleUnit in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units"):
			terrain.attach(actor)
	UnitNavigation.update_occupied_tiles()
	var battle_units := get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units")
	for index in range(battle_units.size() - 1, 0, -1):
		var other := combat_rng.randi_range(0, index)
		var previous: Node = battle_units[index]
		battle_units[index] = battle_units[other]
		battle_units[other] = previous

	for battle_unit: BattleUnit in battle_units:
		battle_unit.unit_ai.enabled = not battle_unit.get_meta("event_dummy", false)

		for item: Item in battle_unit.item_handler.equipped_items:
			item.apply_bonus_effect(battle_unit)
	if PlayerStats.design_version == "expedition_v0.3":
		synergy = preload("res://custom_nodes/synergy_combat.gd").new()
		add_child(synergy)
		synergy.prepare_team(get_tree().get_nodes_in_group("player_units"), get_tree().get_nodes_in_group("enemy_units"), combat_rng.seed)
		animal_passives = preload("res://custom_nodes/animal_passive_combat.gd").new()
		animal_passives.allow_progression = not EVENT_RUNTIME.is_dummy(get_parent().loot_room)
		add_child(animal_passives)
		animal_passives.progression_changed.connect(func(): party_progressed.emit())
		animal_passives.prepare_team(get_tree().get_nodes_in_group("player_units"),get_tree().get_nodes_in_group("enemy_units"),str(get_parent().get_meta("settlement_id","battle")))
	global_relics = preload("res://custom_nodes/global_relic_combat.gd").new()
	add_child(global_relics)
	global_relics.prepare(get_tree().get_nodes_in_group("player_units"), get_tree().get_nodes_in_group("enemy_units"))
	enemy_counters = preload("res://custom_nodes/enemy_counter_combat.gd").new()
	add_child(enemy_counters)
	var enemy_skill_marks := preload("res://components/enemy_skill_marks.gd").new()
	enemy_counters.add_child(enemy_skill_marks)
	enemy_skill_marks.follow(enemy_counters)
	# Reserve the previewed graves before opening boss products claim grid cells.
	# Keep the original encounter list so terrain is never treated as a guard
	# or as a corpse eligible for enemy revival mechanics.
	var encounter_enemies := get_tree().get_nodes_in_group("enemy_units")
	if terrain: terrain.begin(self)
	enemy_counters.prepare(self, get_tree().get_nodes_in_group("player_units"), encounter_enemies)
	_preparing = false
	leader_skill = preload("res://custom_nodes/leader_active_skill.gd").new()
	add_child(leader_skill)
	leader_skill.changed.connect(func(): leader_skill_changed.emit())
	leader_skill.cast.connect(func(hero: String, affected: int):
		leader_cast.emit(hero, affected)
		if is_instance_valid(blessing_combat): blessing_combat.on_leader_cast()
		party_progressed.emit())
	leader_skill.prepare(self, get_tree().get_nodes_in_group("player_units"), PlayerStats.hero_id)
	party_progressed.emit()
	_check_battle_result.call_deferred(false, PlayerStats.hp <= 0 and apply_player_damage)


func spawn_enemy_spirit(dead: BattleUnit, health_ratio: float) -> BattleUnit:
	if _resolved or _leaving or _is_tearing_down() or not game_state.is_battling(): return null
	var tile := battle_unit_grid.get_first_empty_tile()
	if tile == Vector2i(-1, -1): return null
	var spirit := scene_spawner.scene.instantiate() as BattleUnit
	# Mark before entering the tree: no observer can mistake a temporary copy
	# for an owned party animal or an original loot-bearing encounter slot.
	spirit.set_meta("enemy_counter_spirit", true)
	spirit.add_to_group("enemy_units")
	var copy := dead.stats.duplicate() as UnitStats
	copy.team = UnitStats.Team.ENEMY
	# Preserve the enemy spirit's cadence for non-attacking animal sources.
	if copy.attack_speed <= 0.0: copy.attack_speed = 0.7 if copy.get_unit_id() == "pig" else 1.0
	copy.counter_skills_enabled = false
	copy.name = dead.stats.name + "（幽体）"
	copy.drop_items = []
	copy.ability = null
	copy.max_mana = 0
	copy.starting_mana = 0
	copy.permanent_attack = 0
	copy.permanent_health = 0
	copy.permanent_healing = 0
	copy.permanent_power = 0
	copy.personal_training = {}
	copy.max_health = []
	copy.attack_damage = []
	for tier in 3:
		copy.max_health.append(maxi(1, roundi(dead.stats.get_max_health() * health_ratio)))
		copy.attack_damage.append(maxi(1, roundi(dead.get_basic_attack_damage() * 0.5)))
	spirit.stats = copy
	battle_unit_grid.add_child(spirit)
	var position: Vector2 = enemy_counters._clear_point(spirit, dead.get_battle_center()) if is_instance_valid(enemy_counters) else UnitNavigation.NO_POSITION
	if position == UnitNavigation.NO_POSITION:
		spirit.queue_free()
		return null
	_setup_battle_unit(tile, spirit)
	var terrain := get_parent().get_node_or_null("BattlefieldTerrain")
	if terrain: terrain.attach(spirit)
	spirit.global_position = position - Vector2(spirit.stats.footprint - Vector2i.ONE) * Arena.HALF_CELL_SIZE
	_observe_product(spirit)
	combat_statistics.register_enemy_unit(spirit)
	UnitNavigation.update_occupied_tiles()
	spirit.unit_ai.enabled = true
	return spirit


func spawn_terrain_enemy(path: String, center: Vector2) -> BattleUnit:
	if _resolved or _leaving or not game_state.is_battling(): return null
	var tile := battle_unit_grid.get_first_empty_tile()
	if tile == Vector2i(-1, -1): return null
	var unit := scene_spawner.scene.instantiate() as BattleUnit
	unit.stats = load(path).duplicate(true)
	unit.stats.unit_id = path.get_file().get_basename()
	unit.stats.team = UnitStats.Team.ENEMY
	unit.stats.drop_items = []
	unit.set_meta("terrain_summon", true)
	unit.set_meta("temporary_unit",true)
	unit.add_to_group("enemy_units")
	battle_unit_grid.add_child(unit)
	var clear_point: Vector2 = enemy_counters._clear_point(unit, center) if is_instance_valid(enemy_counters) else UnitNavigation.NO_POSITION
	if clear_point == UnitNavigation.NO_POSITION:
		unit.queue_free()
		return null
	_setup_battle_unit(tile, unit)
	unit.global_position = clear_point
	_observe_product(unit)
	var terrain := get_parent().get_node_or_null("BattlefieldTerrain")
	if terrain: terrain.attach(unit)
	combat_statistics.register_enemy_unit(unit)
	UnitNavigation.update_occupied_tiles()
	unit.unit_ai.enabled = true
	return unit


func spawn_encounter_actor(template: UnitStats, center: Vector2, options: Dictionary = {}) -> BattleUnit:
	if _resolved or _leaving or _is_tearing_down(): return null
	if not _preparing and not game_state.is_battling(): return null
	var tile := battle_unit_grid.get_first_empty_tile()
	if tile == Vector2i(-1,-1): return null
	var actor := scene_spawner.scene.instantiate() as BattleUnit
	var copy := template.duplicate(true) as UnitStats
	copy.unit_id = template.get_unit_id()
	copy.drop_items = []
	copy.counter_skills_enabled = bool(options.get("counter", false))
	copy.name = str(options.get("name",copy.name))
	copy.stationary = bool(options.get("stationary",copy.stationary))
	actor.stats = copy
	actor.set_meta("enemy_counter_spirit", bool(options.get("temporary",true)))
	actor.set_meta("encounter_product", bool(options.get("temporary",true)))
	for key in options.get("metadata",{}): actor.set_meta(key, options.metadata[key])
	actor.add_to_group("enemy_units" if copy.team == UnitStats.Team.ENEMY else "player_units")
	battle_unit_grid.add_child(actor)
	var point: Vector2 = enemy_counters._clear_point(actor,center) if is_instance_valid(enemy_counters) else UnitNavigation.NO_POSITION
	if point == UnitNavigation.NO_POSITION:
		actor.queue_free()
		return null
	_setup_battle_unit(tile,actor)
	actor.global_position = point-Vector2(copy.footprint-Vector2i.ONE)*Arena.HALF_CELL_SIZE
	actor.modulate = options.get("tint",Color.WHITE)
	var terrain := get_parent().get_node_or_null("BattlefieldTerrain")
	if terrain: terrain.attach(actor)
	if copy.team == UnitStats.Team.ENEMY:
		combat_statistics.register_enemy_unit(actor)
		actor.died.connect(_on_enemy_died)
	else:
		combat_statistics.register_unit(actor, null)
	if is_instance_valid(enemy_counters) and enemy_counters.has_method("observe_actor"): enemy_counters.observe_actor(actor)
	_observe_product(actor)
	UnitNavigation.update_occupied_tiles()
	actor.unit_ai.enabled = not _preparing and bool(options.get("active",true))
	return actor

func _torward_to_reward() -> void:
	battle_reward.show()

func _on_animal_died(unit: BattleUnit, party_id: String) -> void:
	if not apply_player_damage or _preparing or _resolved or _leaving or _is_tearing_down() or not game_state.is_battling():
		return
	if not unit.is_dying or unit.stats.team != UnitStats.Team.PLAYER or party_id.is_empty() or casualties.has(party_id):
		return
	# Keep the roster receipt for reporting and perfect-victory grading only.
	# Losses are charged once from the room and surviving enemies at settlement.
	casualties[party_id] = {"name": unit.stats.name, "tier": unit.stats.tier, "rarity": unit.stats.rarity, "cost": 0, "damage": 0}
	casualty_charged.emit(casualties.duplicate(true))

func _on_battle_unit_died(unit: BattleUnit) -> void:
	# We already concluded the battle!
	# or we are quitting the game
	if not is_inside_tree() or _is_tearing_down() or _leaving or _preparing or _resolved or game_state.current_phase != GameState.Phase.BATTLE:
		return

	_check_battle_result()


func _living_units(group: StringName) -> Array[Node]:
	var living: Array[Node] = []
	for unit in get_tree().get_nodes_in_group(group):
		if unit is BattleUnit and unit.is_inside_tree() and not unit.is_dying and not unit.is_queued_for_deletion() and unit.stats.health > 0:
			living.append(unit)
	return living


func _total_remaining_health(units: Array[Node]) -> int:
	var total := 0
	for unit: BattleUnit in units:
		if not unit.get_meta("terrain_structure", false):
			total += unit.stats.health
	return total


func _is_tearing_down() -> bool:
	var ancestor: Node = self
	while ancestor:
		if ancestor.is_queued_for_deletion():
			return true
		ancestor = ancestor.get_parent()
	return false


func _check_battle_result(timed_out := false, commander_defeated := false) -> void:
	if not is_inside_tree() or _is_tearing_down() or _leaving or _preparing or _resolved or game_state.current_phase != GameState.Phase.BATTLE:
		return
	var enemies := _living_units(&"enemy_units")
	var players := _living_units(&"player_units")
	var both_sides_alive := not enemies.is_empty() and not players.is_empty()
	if not timed_out and not commander_defeated and both_sides_alive:
		return
	# Death clips can finish before a warned corpse burst. Resolve that impact
	# before awarding victory; ordinary pending casts never delay an empty field.
	if not timed_out and not commander_defeated and enemies.is_empty() and not players.is_empty() and is_instance_valid(enemy_counters) and enemy_counters.has_pending_death_bursts():
		return
	_resolved = true
	var training := EVENT_RUNTIME.is_dummy(get_parent().loot_room)
	var won := enemies.is_empty() and not players.is_empty()
	var reason := ""
	if commander_defeated or (apply_player_damage and PlayerStats.hp <= 0):
		won = false
		reason = "commander"
	elif timed_out and training:
		won = false
		reason = "timeout"
	elif timed_out and both_sides_alive:
		var player_health := _total_remaining_health(players)
		var enemy_health := _total_remaining_health(enemies)
		won = player_health > enemy_health
		reason = "timeout_tie" if player_health == enemy_health else "timeout_health"
	elif enemies.is_empty() and players.is_empty():
		reason = "annihilation"
	var survivors := 0
	for actor in players:
		if _starting_party_ids.has(str(actor.get_meta("party_id", ""))): survivors += 1
	var enemy_survivors := 0
	for actor in enemies:
		if _starting_enemy_ids.has(actor.get_instance_id()): enemy_survivors += 1
	var result_grade := ATTEMPTS.grade(won, _starting_party_ids.size(), survivors, _starting_enemy_ids.size(), enemy_survivors)
	if won and not training and _starting_party_ids.size() >= 2 and players.size() == 1 and survivors == 1:
		lone_victory.emit(players[0].stats.name)
	# A mid-battle reload restores preparation, but it must not erase a death
	# already recorded in this attempt. Paid retries explicitly clear receipts.
	if result_grade == "perfect" and not casualties.is_empty(): result_grade = ""
	if training: result_grade = ""
	var passive_gold := 0
	if is_instance_valid(animal_passives):
		# Utility rewards are earned on victory and paid once with this result.
		animal_passives.defer_settlement_income = true
		animal_passives.settle(won)
		passive_gold = animal_passives.settlement_income
	var damage := 0
	if not won and apply_player_damage:
		damage = preload("res://custom_nodes/enemy_settlement.gd").defeat_damage(enemies,str(get_parent().get_meta("encounter_kind","normal")),0,result_grade)
	_pending_result = {
		"opening_power": get_parent().get_meta("opening_power", {}).duplicate(),
		"won": won, "grade": result_grade, "enemy_damage": damage,
		"casualty_damage": casualty_damage, "casualties": casualties.duplicate(true),
		"gold": battle_reward._configured_gold, "xp": battle_reward._configured_xp,
		"passive_gold": passive_gold,
		"reason": reason,
	}
	_commit_result()


func restore_pending_defeat() -> void:
	var room: Room = get_parent().loot_room
	if not room or room.pending_defeat.is_empty(): return
	_resolved = true
	_pending_result = room.pending_defeat.duplicate(true)
	boss_opening = _pending_result.get("boss_opening", {})
	combat_statistics.restored_summary = _pending_result.get("battle_summary", {}).duplicate(true)
	get_parent().set_meta("opening_power", _pending_result.get("opening_power", {}).duplicate())
	casualties = _pending_result.casualties.duplicate(true)
	casualty_damage = 0
	battle_reward.set_goldlabel(int(_pending_result.gold))
	battle_reward.set_xplabel(int(_pending_result.xp))
	_present_pending_defeat()


func _present_pending_defeat() -> void:
	# This receipt is already paid. Reopening it never charges morale again.
	var loss := int(_pending_result.paid_loss)
	battle_reward.set_outcome(false, loss, str(_pending_result.reason), 0, str(_pending_result.grade))
	battle_reward.show_defeat_choice(loss, accept_defeat)
	# The retry action shows the available total, including any rally rolls.
	var note := str(get_parent().loot_room.event_state.get("contract_note", ""))
	if not note.is_empty(): battle_reward.append_hint(note)
	game_state.current_phase = GameState.Phase.BATTLE_FINISH


func accept_defeat() -> void:
	if _pending_result.is_empty() or get_parent().loot_room.pending_defeat.is_empty(): return
	var result := _pending_result
	_pending_result = {}
	get_parent().loot_room.pending_defeat.clear()
	var loss := int(result.paid_loss)
	battle_reward.set_outcome(false, loss, str(result.reason), 0, str(result.grade))
	var note := str(get_parent().loot_room.event_state.get("contract_note", ""))
	if not note.is_empty(): battle_reward.append_hint(note)
	enemy_won.emit()
	battle_resolved.emit(false, loss)


func _commit_result() -> void:
	if _pending_result.is_empty(): return
	var result := _pending_result
	_pending_result = {}
	var won := bool(result.won)
	var result_grade := str(result.grade)
	get_parent().set_meta("result_grade", result_grade)
	var blessing_service = preload("res://data/campaign/blessing_service.gd")
	var settlement_id: String = get_parent().get_meta("settlement_id", "isolated:%d" % get_instance_id())
	casualty_damage = 0
	var damage := int(result.enemy_damage)
	var encounter_kind: String = get_parent().get_meta("encounter_kind", "normal")
	var parts: Dictionary = preload("res://custom_nodes/casualty_rules.gd").cap_total(0,damage,won,encounter_kind,result_grade)
	for record: Dictionary in casualties.values():
		record.damage = 0
	damage = int(parts.enemy) if apply_player_damage else 0
	var previous_morale := PlayerStats.hp
	if damage > 0:
		damage = mini(damage, PlayerStats.hp)
		PlayerStats.hp -= damage
	if apply_player_damage and not won:
		PlayerStats.gold += blessing_service.defeat_gold_bonus(clampi(get_parent().chapter_index, 0, 2), settlement_id, encounter_kind == "boss")
	var event_result := EVENT_RUNTIME.finish_battle(get_parent().loot_room, won, settlement_id)
	var rolls := 0
	if damage > 0:
		rolls = MORALE.rally_rolls(previous_morale, PlayerStats.hp)
		if rolls > 0:
			PlayerStats.free_rerolls += rolls
			result.rally_rolls = rolls
	if won and result_grade == "perfect" and apply_player_damage:
		PlayerStats.heal(1)
	var passive_gold := int(result.get("passive_gold", 0))
	PlayerStats.gold += passive_gold
	if is_instance_valid(animal_passives): animal_passives.flush_settlement_rewards()
	battle_reward.set_outcome(won, damage, str(result.reason), passive_gold, result_grade)
	battle_reward.set_morale_change(PlayerStats.hp - previous_morale)
	if rolls > 0:
		battle_reward.append_hint(MORALE.rally_hint(rolls))
	if EVENT_RUNTIME.is_dummy(get_parent().loot_room):
		# This prize is paid by the event, outside normal arena loot.
		battle_reward.gold_label.text = "+%d" % (EVENT_RUNTIME.DRILL_GOLD if won else 0)
		battle_reward.get_node("RewardCard/Title").text = "试炼成功" if won else "试炼未完成"
	else:
		if int(event_result.get("gold", 0)) > 0:
			battle_reward.append_hint(GameLocale.format("金币+%d", [int(event_result.gold)]))
		if event_result.has("contract_note"): battle_reward.append_hint(event_result.contract_note)
	game_state.current_phase = GameState.Phase.BATTLE_FINISH
	var room: Room = get_parent().loot_room
	if not won and allow_retry_choice and ATTEMPTS.can_retry(room):
		result["paid_loss"] = damage
		result["battle_summary"] = combat_statistics.battle_summary()
		result["boss_opening"] = boss_opening
		room.pending_defeat = result.duplicate(true)
		_pending_result = result
		_present_pending_defeat()
		defeat_choice_requested.emit()
		return
	if won:
		player_won.emit()
	else:
		enemy_won.emit()
	battle_resolved.emit(won, damage)


func _spawn_dropped_items(unit: BattleUnit) -> void:
	var arena := get_parent() as Arena
	# Only these room types generate new relics. Already-saved ground receipts
	# are collected through Arena/CombatLoot and are unaffected by this gate.
	if not arena or str(arena.get_meta("encounter_kind", "normal")) not in ["elite", "boss"]: return
	if unit.get_meta("enemy_counter_spirit", false): return
	if unit.has_meta("elite_loot"):
		arena.drop_equipment(unit.get_meta("elite_loot"), unit.global_position, "elite")
	for index in unit.stats.drop_items.size():
		var receipt := "enemy:%s:%d" % [unit.get_meta("enemy_spawn_slot", "unknown"), index]
		arena.drop_equipment(unit.stats.drop_items[index], unit.global_position, receipt)


func _on_enemy_died(unit: BattleUnit) -> void:
	# Listen to actual death, before the death animation or scene cleanup removes it.
	if not is_inside_tree() or _is_tearing_down() or _leaving or _preparing or _resolved or not game_state.is_battling(): return
	if not unit.is_dying or unit.stats.team != UnitStats.Team.ENEMY: return
	if unit.get_meta("enemy_counter_spirit", false): return
	last_enemy_death_position = unit.global_position
	_spawn_dropped_items(unit)


func _on_battle_unit_items_changed(unit: Unit, battle_unit: BattleUnit) -> void:
	if not is_instance_valid(unit) or not is_instance_valid(battle_unit): return
	battle_unit.item_handler.copy_items_to(unit.item_handler)
	var protected := _protect_equipment_health()
	for item: Item in battle_unit.item_handler.equipped_items:
		# Sources are updated in place; only item_removed removes a source.
		# Cycling unchanged HP modifiers would restore health after clamping.
		item.apply_modifiers(battle_unit.modifier_handler)
		item.ensure_combat_state(equipment_battle_token)
		item.apply_bonus_effect(battle_unit)
	if is_instance_valid(global_relics): global_relics.sync_equipment()
	_restore_equipment_health(protected)


func _on_battle_unit_item_removed(item: Item, battle_unit: BattleUnit) -> void:
	if not is_instance_valid(battle_unit): return
	var protected := _protect_equipment_health()
	item.remove_modifiers(battle_unit.modifier_handler)
	item.remove_bonus_effect(battle_unit)
	_restore_equipment_health(protected)


func _protect_equipment_health() -> Array[BattleUnit]:
	var protected: Array[BattleUnit] = []
	for actor: BattleUnit in get_tree().get_nodes_in_group("player_units"):
		if not is_instance_valid(actor) or not get_parent().is_ancestor_of(actor): continue
		if actor.get_meta("equipment_adjusting", false): continue
		actor.set_meta("equipment_adjusting", true)
		protected.append(actor)
	return protected


func _restore_equipment_health(protected: Array[BattleUnit]) -> void:
	for actor in protected:
		if is_instance_valid(actor): actor.remove_meta("equipment_adjusting")


func _on_game_state_changed() -> void:
	match game_state.current_phase:
		GameState.Phase.PREPARATION:
			_clean_up_fight()
		GameState.Phase.BATTLE:
			_prepare_fight()
		GameState.Phase.BATTLE_FINISH:
			_freeze_fight()
			_torward_to_reward()
	_sync_battle_timing()


func _observe_product(actor: BattleUnit) -> void:
	if actor.stats.team != UnitStats.Team.ENEMY: return
	for service in [animal_passives,synergy]:
		if is_instance_valid(service) and service.has_method("observe_enemy"): service.observe_enemy(actor)
