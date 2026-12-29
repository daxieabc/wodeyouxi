class_name UnitCombiner
extends Node

const MERGE_LOCATION = preload("res://custom_nodes/unit_merge_location.gd")

@export var game_state: GameState
@export var buffer_timer: Timer
@export var combine_sound: AudioStream
@export var item_bench: PlayArea
@export var bench_item_scene: PackedScene = preload("res://scenes/bench_item/bench_item.tscn")

var queued_updates := 0
var tween: Tween
var enabled := true
var _processing_combinations := false


func _ready() -> void:
	# Coalesce purchases from one frame; the upgrade itself has no travel delay.
	buffer_timer.wait_time = 0.02
	buffer_timer.timeout.connect(_on_buffer_timer_timeout)
	game_state.changed.connect(_on_game_state_changed)
	enabled = game_state.current_phase == GameState.Phase.PREPARATION
	if not item_bench:
		item_bench = get_parent().get_node_or_null("ItemBench") as PlayArea
	if item_bench and item_bench.unit_grid:
		item_bench.unit_grid.unit_grid_changed.connect(queue_unit_combination_update)


func queue_unit_combination_update() -> void:
	if enabled and is_inside_tree() and buffer_timer.is_inside_tree():
		buffer_timer.start()


func _exit_tree() -> void:
	enabled = false
	cancel_pending_combinations()
	if is_instance_valid(item_bench) and item_bench.unit_grid:
		if item_bench.unit_grid.unit_grid_changed.is_connected(queue_unit_combination_update):
			item_bench.unit_grid.unit_grid_changed.disconnect(queue_unit_combination_update)

func cancel_pending_combinations() -> void:
	# A purchase can atomically replace units referenced by this queued tween.
	# Cancel the old snapshot before that transaction, then scan the live army.
	if is_instance_valid(buffer_timer):
		buffer_timer.stop()
	if tween and tween.is_valid():
		tween.kill()
	tween = null
	queued_updates = 0


func _update_unit_combinations(tier: int) -> void:
	if _processing_combinations or not enabled or game_state.current_phase != GameState.Phase.PREPARATION or PlayerStats.gambling_active:
		return
	_processing_combinations = true
	cancel_pending_combinations()
	# Rescan between stars. A nine-copy cascade finishes in this transaction;
	# its gold highlight runs independently without holding old unit callbacks.
	for current_tier in range(maxi(1,tier),3):
		var groups := _group_units_in_tier_by_name(current_tier)
		var triplets: Array[Array] = _get_triplets_for_groups(groups)
		for combination in triplets:
			_combine_units(combination[0],combination[1],combination[2])
	_processing_combinations = false
	queued_updates = 0


func _combine_units(unit1: Variant, unit2: Variant, unit3: Variant) -> void:
	if not enabled or game_state.current_phase != GameState.Phase.PREPARATION or PlayerStats.gambling_active:
		return
	for unit in [unit1, unit2, unit3]:
		# Variant accepts a freed bound Object without Godot raising a cast error
		# before this validity guard can run.
		if not is_instance_valid(unit) or not unit is Unit or not unit.is_in_group("units") or unit.is_queued_for_deletion() or not unit.stats:
			return
	if unit1 == unit2 or unit1 == unit3 or unit2 == unit3:
		return
	var tier: int = unit1.stats.tier
	var id: String = unit1.stats.get_unit_id()
	if tier not in [1, 2] or id.is_empty():
		return
	for unit in [unit1, unit2, unit3]:
		if unit.stats.tier != tier or unit.stats.get_unit_id() != id or unit.stats.team != UnitStats.Team.PLAYER:
			return
	var arena := get_parent() as Arena
	if arena:
		var bench_rect := Rect2(arena.get_node("Bench").global_position, Vector2(arena.bench_unit_grid.size) * Arena.CELL_SIZE)
		var candidates := [unit1, unit2, unit3]
		var positions := candidates.map(func(unit: Unit): return unit.global_position)
		candidates.push_front(candidates.pop_at(MERGE_LOCATION.preferred_index(positions, bench_rect)))
		unit1 = candidates[0]
		unit2 = candidates[1]
		unit3 = candidates[2]
	var plan := _plan_equipment_transfer(unit1, [unit2, unit3])
	if not plan["error"].is_empty():
		TooltipHandler.show_timed_popup(plan["error"], 3.0)
		return
	# Instantiate every overflow node before changing a star or owner.
	var staged: Array[BenchItem] = []
	for item: Item in plan["overflow"]:
		var node: BenchItem = unit1.item_handler._make_bench_item(item)
		if not node:
			for previous in staged: previous.free()
			return
		staged.append(node)
	# Commit the planned final loadout directly, after upgrading its capacity.
	# Replaying add_item here could recombine equipment or reject the new slot.
	unit1.stats.tier += 1
	unit1.item_handler.equipped_items.assign(plan["equip"])
	unit1.item_handler._reindex()
	unit2.item_handler.equipped_items.clear()
	unit3.item_handler.equipped_items.clear()
	for node in staged:
		unit1.item_handler._commit_bench_item(item_bench, node, item_bench.unit_grid.get_first_empty_tile())
	unit1.item_handler.items_changed.emit()
	unit1.stats.permanent_attack += unit2.stats.permanent_attack + unit3.stats.permanent_attack
	unit1.stats.permanent_health += unit2.stats.permanent_health + unit3.stats.permanent_health
	unit1.stats.permanent_healing += unit2.stats.permanent_healing + unit3.stats.permanent_healing
	unit1.stats.permanent_power += unit2.stats.permanent_power + unit3.stats.permanent_power
	unit1.stats.purchase_discount += unit2.stats.purchase_discount + unit3.stats.purchase_discount
	unit1.stats.merge_personal_training(unit2.stats)
	unit1.stats.merge_personal_training(unit3.stats)
	var consumed_positions := PackedVector2Array([unit2.skin.global_position, unit3.skin.global_position])
	_remove_consumed_unit(unit2)
	_remove_consumed_unit(unit3)
	if arena:
		arena.play_merge_feedback(unit1, consumed_positions)
	else:
		unit1.animations.play_upgrade_flash(unit1.stats.tier, consumed_positions)
	UISounds.upgrade(unit1.stats.tier)

func _remove_consumed_unit(unit: Unit) -> void:
	unit.remove_from_group("units")
	unit.hide()
	unit.drag_and_drop.enabled = false
	# A grid may own the unit directly or track a sibling under its PlayArea.
	# Release every anchor now, before another purchase checks available space.
	var arena := get_parent() as Arena
	if arena:
		for grid: UnitGrid in [arena.arena_unit_grid,arena.bench_unit_grid]:
			for tile: Vector2i in grid.units:
				if grid.units[tile] == unit: grid.remove_unit(tile)
	unit.queue_free()


func _plan_equipment_transfer(survivor: Unit, consumed: Array[Unit]) -> Dictionary:
	var simulated: Array[Item] = []
	var overflow: Array[Item] = []
	var final_stats := survivor.stats.duplicate() as UnitStats
	final_stats.tier += 1
	var capacity := ItemHandler.get_item_limit(final_stats)
	var all_units: Array[Unit] = [survivor]
	all_units.append_array(consumed)
	for unit in all_units:
		for item in unit.item_handler.equipped_items:
			if not item:
				continue
			var recipe := survivor.item_handler.item_db.get_recipe_for_new_item(simulated, item) if survivor.item_handler.item_db else null
			if recipe:
				if not recipe.result:
					return {"error": "装备合成配方尚未配置，暂时保留三个棋子。"}
				var index := Item.find_item(simulated, recipe.get_other_source_item(item))
				simulated[index] = recipe.result.duplicate(true)
			elif simulated.size() < capacity:
				simulated.append(item)
			else:
				overflow.append(item)
	var free_slots := 0
	if item_bench and item_bench.unit_grid and bench_item_scene:
		for tile: Vector2i in item_bench.unit_grid.units:
			if not item_bench.unit_grid.is_tile_occupied(tile):
				free_slots += 1
	if overflow.size() > free_slots:
		return {"error": "物品备战区已满，请腾出空间后再合成。装备与棋子已保留。"}
	return {"error": "", "equip": simulated, "overflow": overflow}


# Returns a dictionary of units grouped by name and tier where
# keys are unit names,
# values are Arrays of Unit instances.
func _group_units_in_tier_by_name(tier: int) -> Dictionary:
	var units := get_tree().get_nodes_in_group("units")
	var filtered_units := units.filter(
		func(unit: Unit): 
			return not unit.is_queued_for_deletion() and unit.stats.tier == tier and unit.stats.team == UnitStats.Team.PLAYER
	)
	var unit_groups := {}
	
	for unit: Unit in filtered_units:
		var id := unit.stats.get_unit_id()
		if unit_groups.has(id):
			unit_groups[id].append(unit)
		else:
			unit_groups[id] = [unit]
	
	return unit_groups


# Returns all the combinations found in the Dictionary
# returned from the previous method. Combinations are 
# stored in an Array of Arrays, which consist of 3 Unit instances.
func _get_triplets_for_groups(groups: Dictionary) -> Array[Array]:
	var upgrades: Array[Array] = []
	
	for unit_name in groups:
		var current_units: Array = groups[unit_name]
		while current_units.size() >= 3:
			var combination := [current_units[0], current_units[1], current_units[2]]
			upgrades.append(combination)
			current_units = current_units.slice(3)
	
	return upgrades


func _on_buffer_timer_timeout() -> void:
	if not enabled or game_state.current_phase != GameState.Phase.PREPARATION:
		return
	_update_unit_combinations(1)


func _on_game_state_changed() -> void:
	match game_state.current_phase:
		GameState.Phase.PREPARATION:
			enabled = true
			queue_unit_combination_update()
		GameState.Phase.BATTLE, GameState.Phase.BATTLE_FINISH:
			enabled = false
			cancel_pending_combinations()
