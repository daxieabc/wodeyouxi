class_name UnitGrid
extends Node2D

signal unit_grid_changed

@export var size: Vector2i
@export var unit_grid_name: String
@export var unit_visual_offset := Vector2.ZERO
@export var unit_visual_floor := -1.0

var units: Dictionary
var tile_pixel_size := 64
var blocked_deployment_cells: Array[Vector2i] = []
var _update_depth := 0
var _change_pending := false

func begin_update() -> void:
	_update_depth += 1

func end_update() -> void:
	if _update_depth == 0: return
	_update_depth -= 1
	if _update_depth == 0 and _change_pending:
		_change_pending = false
		unit_grid_changed.emit()

func _notify_changed() -> void:
	if _update_depth > 0:
		_change_pending = true
	else:
		unit_grid_changed.emit()

func set_blocked_deployment(cells: Array[Vector2i]) -> void:
	blocked_deployment_cells.clear()
	for cell: Vector2i in cells:
		if units.has(cell) and not blocked_deployment_cells.has(cell): blocked_deployment_cells.append(cell)
	_notify_changed()

func is_deployment_allowed(anchor: Vector2i, footprint := Vector2i.ONE) -> bool:
	for y in maxi(1, footprint.y):
		for x in maxi(1, footprint.x):
			if blocked_deployment_cells.has(anchor + Vector2i(x, y)): return false
	return true

func has_illegal_deployment() -> bool:
	for tile: Vector2i in get_all_occupied_tiles():
		var unit: Node = units[tile]
		if is_instance_valid(unit) and not is_deployment_allowed(tile, get_unit_footprint(unit)): return true
	return false

func _ready() -> void:
	var offset_x := int(position.x / tile_pixel_size)
	var offset_y := int(position.y / tile_pixel_size)

	# 先行后列填充，遍历时优先横排
	for j in size.y:
		for i in size.x:
			units[Vector2i(i + offset_x, j + offset_y)] = null


func add_unit(tile: Vector2i, unit: Node) -> void:
	if not can_place_unit(tile, get_unit_footprint(unit), unit):
		push_error("Cannot place unit outside the grid or over an occupied cell: %s" % tile)
		return
	units[tile] = unit
	if unit is Unit:
		unit.set_grid_visual_offset(unit_visual_offset, unit_visual_floor)
	var callback := _on_unit_tree_exited.bind(unit, tile)
	if not unit.tree_exited.is_connected(callback):
		unit.tree_exited.connect(callback)
	_notify_changed()


func remove_unit(tile: Vector2i) -> void:
	var unit := units.get(tile) as Node

	if not unit:
		return

	var callback := _on_unit_tree_exited.bind(unit, tile)
	if unit.tree_exited.is_connected(callback):
		unit.tree_exited.disconnect(callback)
	units[tile] = null
	_notify_changed()


func is_tile_occupied(tile: Vector2i) -> bool:
	return get_unit_at_cell(tile) != null


func get_unit_footprint(unit: Node) -> Vector2i:
	if unit is Unit or unit is BattleUnit:
		if unit.stats:
			return unit.stats.footprint.max(Vector2i.ONE)
	return Vector2i.ONE


func get_occupied_cells(unit: Node = null) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for anchor: Vector2i in units:
		var occupant := units[anchor] as Node
		if not is_instance_valid(occupant) or occupant.is_queued_for_deletion():
			continue
		if occupant is BattleUnit and occupant.is_dying:
			continue
		if unit != null and occupant != unit:
			continue
		var footprint := get_unit_footprint(occupant)
		for y in footprint.y:
			for x in footprint.x:
				cells.append(anchor + Vector2i(x, y))
	return cells


func get_unit_at_cell(tile: Vector2i) -> Node:
	for anchor: Vector2i in units:
		var occupant := units[anchor] as Node
		if not is_instance_valid(occupant) or occupant.is_queued_for_deletion():
			continue
		if occupant is BattleUnit and occupant.is_dying:
			continue
		if Rect2i(anchor, get_unit_footprint(occupant)).has_point(tile):
			return occupant
	return null


func can_place_unit(anchor: Vector2i, footprint: Vector2i = Vector2i.ONE, ignored_unit: Node = null) -> bool:
	if not is_deployment_allowed(anchor, footprint): return false
	for y in maxi(1, footprint.y):
		for x in maxi(1, footprint.x):
			var cell := anchor + Vector2i(x, y)
			if not units.has(cell):
				return false
			var occupant := get_unit_at_cell(cell)
			if occupant != null and occupant != ignored_unit:
				return false
	return true


func is_grid_full() -> bool:
	return get_first_empty_tile() == Vector2i(-1, -1)


func get_first_empty_tile() -> Vector2i:
	for tile in units:
		if can_place_unit(tile):
			return tile

	# no empty tile
	return Vector2i(-1, -1)


func get_all_units() -> Array[Unit]:
	var unit_array: Array[Unit] = []

	for unit: Node in units.values():
		if unit is Unit and is_instance_valid(unit) and not unit.is_queued_for_deletion():
			unit_array.append(unit)

	return unit_array


func get_all_occupied_tiles() -> Array[Vector2i]:
	var tile_array: Array[Vector2i] = []

	for tile: Vector2i in units.keys():
		if units[tile]:
			tile_array.append(tile)

	return tile_array

# 保证节点从树中删除时，置为null
func _on_unit_tree_exited(unit: Node, tile: Vector2i) -> void:
	if units.get(tile) == unit:
		units[tile] = null
		_notify_changed()
