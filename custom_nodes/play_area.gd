class_name PlayArea
extends TileMapLayer

@export var unit_grid: UnitGrid

var bounds: Rect2i


func _ready() -> void:
	var start_point = local_to_map(unit_grid.position)
	bounds = Rect2i(start_point, unit_grid.size)


func get_tile_from_global(global: Vector2) -> Vector2i:
	return local_to_map(to_local(global))


func get_global_from_tile(tile: Vector2i) -> Vector2:
	return to_global(map_to_local(tile))


func get_hovered_tile() -> Vector2i:
	return local_to_map(get_local_mouse_position())


func is_tile_in_bounds(tile: Vector2i) -> bool:
	return bounds.has_point(tile)


func get_closest_empty_tile(global: Vector2, moving_item: Node = null) -> Vector2i:
	if not is_tile_in_bounds(get_tile_from_global(global)):
		return Vector2i(-1, -1)
	var closest := Vector2i(-1, -1)
	var best_distance := INF
	for tile: Vector2i in unit_grid.units:
		if not unit_grid.can_place_unit(tile, Vector2i.ONE, moving_item):
			continue
		var distance := global.distance_squared_to(get_global_from_tile(tile))
		if distance < best_distance:
			closest = tile
			best_distance = distance
	return closest
