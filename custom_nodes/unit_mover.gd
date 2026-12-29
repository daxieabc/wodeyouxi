class_name UnitMover
extends Node

@export var play_areas: Array[PlayArea]
@export var game_state: GameState
@export var unit_place_sound: AudioStream


func _ready() -> void:
	game_state.changed.connect(_sync_drag_state)
	var units := get_tree().get_nodes_in_group("units")
	for unit: Unit in units:
		setup_unit(unit)
	return

func setup_unit(unit: Unit) -> void:
	unit.drag_and_drop.drag_canceled.connect(_on_unit_drag_canceled.bind(unit))
	unit.drag_and_drop.dropped.connect(_on_unit_dropped.bind(unit))
	_update_drag_state(unit)


func _sync_drag_state() -> void:
	for area: PlayArea in play_areas:
		for unit: Unit in area.unit_grid.get_all_units():
			_update_drag_state(unit)


func _update_drag_state(unit: Unit) -> void:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion(): return
	unit.drag_and_drop.enabled = game_state.current_phase != GameState.Phase.BATTLE_FINISH and unit.is_in_group("units") and unit.stats.team == UnitStats.Team.PLAYER
	# Ending a battle must also roll back a drag that began on the reserve bench.
	if not unit.drag_and_drop.enabled and unit.drag_and_drop.dragging:
		unit.drag_and_drop._cancel_dragging()


func _get_play_area_for_position(global: Vector2) -> int:
	var dropped_area_index := -1

	for i in play_areas.size():
		var tile := play_areas[i].get_tile_from_global(global)
		if play_areas[i].is_tile_in_bounds(tile):
			dropped_area_index = i

	return dropped_area_index


func _reset_unit_to_starting_position(starting_position: Vector2, unit: Unit) -> void:
	unit.reset_after_dragging(starting_position)
	UISounds.play_stream(unit_place_sound)


func _move_unit(unit: Unit, play_area: PlayArea, tile: Vector2i) -> void:
	if game_state.current_phase == GameState.Phase.BATTLE_FINISH: return
	if not play_area.unit_grid.can_place_unit(tile, unit.stats.footprint, unit): return
	# Reparent emits tree_exited. Register the destination only afterwards so
	# UnitGrid's exit cleanup cannot remove the piece from its new cell.
	unit.reparent(play_area.unit_grid)
	unit.global_position = play_area.get_global_from_tile(tile) - Arena.HALF_CELL_SIZE
	play_area.unit_grid.add_unit(tile, unit)


func _on_unit_drag_canceled(starting_position: Vector2, unit: Unit) -> void:
	_reset_unit_to_starting_position(starting_position, unit)


func get_drop_preview(unit: Unit, starting_position: Vector2, cursor: Vector2) -> Dictionary:
	# The cell light and the release use the same rules and mouse tile, even when
	# the animal was grabbed off-centre. This query never changes either grid.
	var result := {"status": "none", "area": null, "tile": Vector2i(-1,-1)}
	if not is_instance_valid(unit) or game_state.current_phase == GameState.Phase.BATTLE_FINISH:
		return result
	var old_index := _get_play_area_for_position(starting_position)
	var new_index := _get_play_area_for_position(cursor)
	if old_index < 0: return result
	if new_index < 0:
		# Enemy territory is still part of the visible board: show a rejected
		# landing there; outside the board and reserve there is no cell to light.
		var board := play_areas[0]
		var board_tile := board.get_tile_from_global(cursor)
		if board.get_used_rect().has_point(board_tile):
			result.merge({"status":"blocked", "area":board, "tile":board_tile}, true)
		return result
	var old_area := play_areas[old_index]
	var new_area := play_areas[new_index]
	var old_tile := old_area.get_tile_from_global(starting_position)
	var tile := new_area.get_tile_from_global(cursor)
	result.merge({"status":"blocked", "area":new_area, "tile":tile,
		"old_area":old_area, "old_tile":old_tile, "swap_unit":null}, true)
	if old_index == 1 and new_index == 0 and game_state.is_battling(): return result
	var occupant := new_area.unit_grid.get_unit_at_cell(tile) as Unit
	if occupant == unit: occupant = null
	# A swap targets an anchor, never the interior of a larger animal.
	if occupant and new_area.unit_grid.units.get(tile) != occupant: return result
	if not _can_land(new_area, tile, unit.stats.footprint, unit, occupant): return result
	if occupant and not _can_land(old_area, old_tile, occupant.stats.footprint, unit, occupant): return result
	result.status = "swap" if occupant else "valid"
	result.swap_unit = occupant
	return result


func _can_land(area: PlayArea, tile: Vector2i, footprint: Vector2i, moving: Unit, swapping: Unit) -> bool:
	if not area.unit_grid.is_deployment_allowed(tile, footprint): return false
	for y in maxi(1, footprint.y):
		for x in maxi(1, footprint.x):
			var cell := tile + Vector2i(x,y)
			if not area.unit_grid.units.has(cell): return false
			var occupant := area.unit_grid.get_unit_at_cell(cell)
			if occupant != null and occupant != moving and occupant != swapping: return false
	return true


func _on_unit_dropped(starting_position: Vector2, unit: Unit) -> void:
	if game_state.current_phase == GameState.Phase.BATTLE_FINISH:
		_reset_unit_to_starting_position(starting_position, unit)
		return
	# A click inspects the piece; only an actual drag should change its formation.
	if unit.global_position.distance_squared_to(starting_position) < 16.0:
		unit.reset_after_dragging(starting_position)
		return
	var arena := get_parent() as Arena
	var cursor := unit.drag_and_drop.pointer_position()
	if arena and is_instance_valid(arena.farewell_button) and arena.farewell_button.accepts_drop(cursor):
		# Restore the original position before checking equipment or asking
		# to confirm. A failed return must never remove the animal from its grid.
		unit.reset_after_dragging(starting_position)
		arena.farewell_button.request_farewell(unit)
		return
	var landing := get_drop_preview(unit, starting_position, unit.get_canvas_transform().affine_inverse() * cursor)
	if landing.status not in ["valid", "swap"]:
		_reset_unit_to_starting_position(starting_position, unit)
		return
	var old_area: PlayArea = landing.old_area
	var old_tile: Vector2i = landing.old_tile
	var new_area: PlayArea = landing.area
	var new_tile: Vector2i = landing.tile

	# remove dragged unit from old grid
	old_area.unit_grid.remove_unit(old_tile)

	# swap units if we have to
	if landing.swap_unit != null:
		var old_unit: Unit = landing.swap_unit
		new_area.unit_grid.remove_unit(new_tile)
		_move_unit(old_unit, old_area, old_tile)

	_move_unit(unit, new_area, new_tile)
	UISounds.play_stream(unit_place_sound)
