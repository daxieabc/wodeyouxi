extends Control
## A non-interactive circle using the same radius and origin as live targeting.

var selected_unit: Node2D
var radius := 0.0
var circle_center := Vector2.ZERO
var _arena: Arena

func _ready() -> void:
	_arena = get_parent().get_parent() as Arena
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(512, 384)
	clip_contents = true
	set_process_input(true)

func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused: return
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return
	var cursor := _arena.get_global_mouse_position()
	var closest: Node2D
	var distance := INF
	for candidate in _candidates():
		if not _valid(candidate): continue
		var shape_node := candidate.get_node("CollisionShape2D") as CollisionShape2D
		var shape := shape_node.shape as RectangleShape2D
		if not shape or not Rect2(-shape.size / 2, shape.size).has_point(shape_node.to_local(cursor)): continue
		var squared := shape_node.global_position.distance_squared_to(cursor)
		if squared < distance:
			closest = candidate
			distance = squared
	selected_unit = closest
	_refresh()

func _candidates() -> Array:
	var units: Array = []
	for grid: UnitGrid in [_arena.arena_unit_grid, _arena.get_node("GameArea/EnemyUnitGrid"), _arena.battle_grid]:
		for unit in grid.units.values():
			if is_instance_valid(unit) and not units.has(unit): units.append(unit)
	return units

func _valid(unit: Variant) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.is_visible_in_tree() and (unit is Unit or (unit is BattleUnit and not unit.is_dying))

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	if not is_instance_valid(selected_unit):
		selected_unit = null
		radius = 0
	visible = _valid(selected_unit)
	if not visible: return
	if selected_unit is Unit and selected_unit.drag_and_drop.dragging:
		visible = false
		return
	var stats: UnitStats = selected_unit.stats
	var center: Vector2
	if selected_unit is BattleUnit:
		center = selected_unit.detect_range.global_position
		radius = stats.get_attack_radius(selected_unit.detect_range.base_range_size)
	else:
		center = selected_unit.global_position + Unit.SKIN_OFFSET + Vector2(stats.footprint - Vector2i.ONE) * Arena.HALF_CELL_SIZE
		radius = stats.get_attack_radius(Arena.CELL_SIZE.x)
	if stats.team == UnitStats.Team.PLAYER and not preload("res://data/roster/animal_passive_rules.gd").can_attack(stats.get_unit_id()): radius = 0
	circle_center = get_global_transform().affine_inverse() * center
	queue_redraw()

func _draw() -> void:
	if not _valid(selected_unit): return
	var color := Color("d7b7f6") if selected_unit.stats.team == UnitStats.Team.ENEMY else Color("91ccf7")
	if radius > 0:
		draw_circle(circle_center, radius, Color(color, 0.07))
		draw_arc(circle_center, radius, 0, TAU, 128, Color("26344c"), 4, false)
		draw_arc(circle_center, radius, 0, TAU, 128, Color(color, 0.95), 2, false)
