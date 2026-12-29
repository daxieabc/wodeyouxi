extends Node2D
## Direct, non-interactive feedback beneath the animal at its actual drop cell.

const COLORS := {
	"valid": Color("b7efb2"),
	"swap": Color("f3ce83"),
	"blocked": Color("ef958a"),
}
var arena: Arena
var _target := {"area":"", "tile":Vector2i(-1,-1), "status":"none", "rects":[]}
var _swap_preview := preload("res://scenes/arena/deployment_swap_preview.gd").new()


func setup(owner_arena: Arena) -> void:
	arena = owner_arena
	z_index = -1
	# Continue clearing while paused; this component never handles input.
	process_mode = Node.PROCESS_MODE_ALWAYS
	arena.get_node("UI").add_child(_swap_preview)
	_swap_preview.setup(arena)


func get_target_state() -> Dictionary:
	return _target.duplicate(true)


func _process(_delta: float) -> void:
	var next := {"area":"", "tile":Vector2i(-1,-1), "status":"none", "rects":[]}
	var incoming: Unit
	var outgoing: Unit
	if is_instance_valid(arena) and not get_tree().paused and not arena.battle_reward.visible:
		var unit := get_tree().get_first_node_in_group("dragging") as Unit
		if is_instance_valid(unit) and unit.is_visible_in_tree() and unit.stats.team == UnitStats.Team.PLAYER and unit.drag_and_drop.dragging:
			var landing := arena.unit_mover.get_drop_preview(unit, unit.drag_and_drop.starting_position, unit.get_canvas_transform().affine_inverse() * unit.drag_and_drop.pointer_position())
			if landing.status != "none":
				var area: PlayArea = landing.area
				next.area = "board" if area == arena.game_area else "bench"
				next.tile = landing.tile
				next.status = landing.status
				if landing.status == "swap" and area == arena.game_area and landing.old_area == arena.unit_spawner.bench:
					incoming = unit
					outgoing = landing.swap_unit
				for y in maxi(1, unit.stats.footprint.y):
					for x in maxi(1, unit.stats.footprint.x):
						var cell: Vector2i = landing.tile + Vector2i(x,y)
						if area.get_used_rect().has_point(cell):
							next.rects.append(Rect2(area.get_global_from_tile(cell) - Arena.HALF_CELL_SIZE, Arena.CELL_SIZE))
	if incoming and arena.unit_spawner.game_state.current_phase == GameState.Phase.PREPARATION:
		_swap_preview.present(incoming, outgoing, next.tile)
	else:
		_swap_preview.clear()
	if next != _target:
		_target = next
		queue_redraw()


func _draw() -> void:
	if _target.status == "none": return
	var color: Color = COLORS[_target.status]
	for world: Rect2 in _target.rects:
		var rect := Rect2(to_local(world.position), world.size).grow(-2)
		# Inset light sits on the tile, leaving the feet and neighbouring cells clear.
		draw_rect(rect, Color(color, 0.20))
		draw_rect(rect.grow(-3), Color(color, 0.10))
		draw_rect(rect, Color("223934"), false, 4.0)
		draw_rect(rect, Color(color, 0.94), false, 2.0)
		for corner: Vector2 in [rect.position, Vector2(rect.end.x,rect.position.y), rect.end, Vector2(rect.position.x,rect.end.y)]:
			var dx := 1.0 if corner.x == rect.position.x else -1.0
			var dy := 1.0 if corner.y == rect.position.y else -1.0
			draw_line(corner, corner+Vector2(dx*10,0), color, 3.0)
			draw_line(corner, corner+Vector2(0,dy*10), color, 3.0)
		if _target.status == "blocked":
			var at := rect.position + Vector2(rect.size.x-13, 8)
			draw_line(at, at+Vector2(6,6), color, 2.0)
			draw_line(at+Vector2(6,0), at+Vector2(0,6), color, 2.0)
