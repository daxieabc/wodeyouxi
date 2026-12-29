class_name UnitSpawner
extends Node

# 给棋子加上移动定位、售卖等功能的信号
signal unit_spawned(unit: Unit)

@export var bench: PlayArea
@export var game_area: PlayArea
@export var game_state: GameState
@export var enemy_grid: UnitGrid

@onready var unit_scene_spawner: SceneSpawner = $SceneSpawner


func _get_first_available_area() -> PlayArea:
	var bench_full := bench.unit_grid.is_grid_full()
	var game_area_full := game_area.unit_grid.is_grid_full()

	if not bench_full:
		return bench
	elif not game_area_full and not game_state.is_battling():
		return game_area

	return null


func spawn_unit(unit: UnitStats) -> Unit:
	var area := _get_first_available_area()

	if not area:
		TooltipHandler.show_timed_popup("候补席和己方棋盘都已满，请腾出位置。", 2.0)
		return null

	var new_unit := unit_scene_spawner.spawn_scene(area.unit_grid) as Unit
	var tile := area.unit_grid.get_first_empty_tile()
	new_unit.global_position = area.get_global_from_tile(tile) - Arena.HALF_CELL_SIZE
	new_unit.stats = unit
	new_unit.stats.reset_health()
	new_unit.stats.reset_mana()
	area.unit_grid.add_unit(tile, new_unit)
	unit_spawned.emit(new_unit)
	return new_unit

func spawn_enemy_unit(unit: UnitStats, tile: Vector2i) -> void:
	var new_unit := unit_scene_spawner.spawn_scene(enemy_grid) as Unit
	new_unit.global_position = game_area.get_global_from_tile(tile) - Arena.HALF_CELL_SIZE
	new_unit.stats = unit
	new_unit.stats.reset_health()
	new_unit.stats.reset_mana()
	new_unit.drag_and_drop.enabled = false
	enemy_grid.add_unit(tile, new_unit)

func spawn_player_unit(unit: UnitStats, pos: Vector2) -> Unit:
	var in_area:PlayArea
	if bench.is_tile_in_bounds(bench.get_tile_from_global(pos)) == true:
		in_area = bench
	elif game_area.is_tile_in_bounds(game_area.get_tile_from_global(pos)) == true:
		in_area = game_area
	else:
		return null
	# Restoring a saved formation may enter a newly marked room. Keep the
	# owned piece and its items, moving it to the nearest legal deployment cell.
	var tile := in_area.get_tile_from_global(pos)
	if not in_area.unit_grid.can_place_unit(tile, unit.footprint):
		tile = in_area.get_closest_empty_tile(pos)
		if tile == Vector2i(-1, -1):
			in_area = bench if in_area == game_area else game_area
			tile = in_area.unit_grid.get_first_empty_tile()
		if tile == Vector2i(-1, -1): return null
		pos = in_area.get_global_from_tile(tile) - Arena.HALF_CELL_SIZE
	var new_unit := unit_scene_spawner.spawn_scene(in_area) as Unit
	new_unit.global_position = pos
	new_unit.stats = unit
	in_area.unit_grid.add_unit(in_area.get_tile_from_global(pos), new_unit)
	# 这一步是为了给棋子加上移动定位、售卖等功能
	unit_spawned.emit(new_unit)
	return new_unit
