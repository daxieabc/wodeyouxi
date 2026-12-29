extends Control
## Only visible in preparation. Draw below the pieces, in board coordinates.
const RULES := preload("res://data/enemies/enemy_counter_rules.gd")
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")
const UMBER := Color("81412f")
const PAPER := Color("fff1c8")
var arena: Arena

func setup(value: Arena) -> void:
	arena = value
	name = "FlankVolleyPreview"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_as_relative = false
	z_index = -6
	clip_contents = true
	global_position = arena.game_area.global_position
	size = Vector2(BOARD.COLUMNS, BOARD.ROWS) * BOARD.CELL_SIZE
	arena.arena_unit_grid.unit_grid_changed.connect(queue_redraw)
	arena.unit_spawner.enemy_grid.unit_grid_changed.connect(queue_redraw)
	queue_redraw()

func _centers(grid: UnitGrid) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for tile: Vector2i in grid.get_all_occupied_tiles():
		var unit := grid.units[tile] as Unit
		if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_in_group("units"): continue
		result.append((Vector2(tile) + Vector2(unit.stats.footprint)*0.5) * BOARD.CELL_SIZE)
	return result

func _draw() -> void:
	if not arena: return
	var anchors := RULES.flank_anchors(_centers(arena.arena_unit_grid))
	if anchors.is_empty(): return
	var enemy_grid := arena.unit_spawner.enemy_grid
	for tile: Vector2i in enemy_grid.get_all_occupied_tiles():
		var unit := enemy_grid.units[tile] as Unit
		if not is_instance_valid(unit): continue
		var effect: Dictionary = unit.stats.get_meta("reinforced_action", {})
		if not effect.has("wing"): continue
		var at := (Vector2(tile) + Vector2(unit.stats.footprint)*0.5) * BOARD.CELL_SIZE
		var target := anchors[mini(effect.wing, anchors.size() - 1)]
		var axis := at.direction_to(target)
		var start := at + axis * 27
		var end := target - axis * 29
		draw_dashed_line(start, end, Color(PAPER, 0.84), 3, 6)
		draw_dashed_line(start, end, UMBER, 1.5, 6)
		var point := start.lerp(end, 0.55)
		var wing := axis.orthogonal()*6
		var arrow := PackedVector2Array([point-axis*7-wing, point, point-axis*7+wing])
		draw_polyline(arrow, PAPER, 5)
		draw_polyline(arrow, UMBER, 2)
	for target in anchors:
		draw_circle(target, RULES.FLANK_RADIUS, Color("cb593522"))
		for i in 36:
			var angle := i * TAU / 36
			draw_arc(target, RULES.FLANK_RADIUS, angle, angle+0.105, 4, Color(PAPER,0.93), 3.5)
			draw_arc(target, RULES.FLANK_RADIUS, angle, angle+0.105, 4, UMBER, 1.5)
		draw_arc(target, 26, 0, TAU, 40, PAPER, 3)
		draw_arc(target, 26, 0, TAU, 40, UMBER, 1.6)
