extends Node2D
const RULES := preload("res://data/campaign/battlefield_terrain_rules.gd")
const ART := preload("res://scenes/arena/terrain_art.gd")
var arena: Arena
var cells: Dictionary = {}
var graves: Array[BattleUnit] = []
var active := false
var elapsed := 0.0
var _grass_rng := RandomNumberGenerator.new()
var _tooltip: PanelContainer
var _tooltip_text: Label
var _hover_cell := Vector2i(-1, -1)
var _covered_grass: Array[Vector2i] = []
var _cover_time := 0.0

func setup(owner_arena: Arena) -> void:
	arena = owner_arena
	z_index = -10
	var excluded: Array[Vector2i] = arena.unit_spawner.enemy_grid.get_occupied_cells()
	excluded.append_array(arena.battle_stats.blocked_deployment_cells)
	excluded.append_array(arena.arena_unit_grid.get_occupied_cells())
	var key := "battlefield_terrain:%d:%d" % [arena.chapter_index, arena.floor_number]
	var rng := preload("res://custom_nodes/expedition_random.gd").room_rng(arena.loot_room, key)
	# Preserve this room layout when the player rearranges for a retry or reload.
	if arena.loot_room and arena.loot_room.event_state.has(key):
		cells = arena.loot_room.event_state[key].duplicate()
	else:
		cells = RULES.generate(arena.chapter_index, rng, excluded)
		if arena.loot_room: arena.loot_room.event_state[key] = cells.duplicate()
	if preload("res://custom_nodes/adventure_event_runtime.gd").is_dummy(arena.loot_room): cells.clear()
	var blocked: Array[Vector2i] = arena.battle_stats.blocked_deployment_cells.duplicate()
	for cell: Vector2i in cells:
		if cells[cell] == RULES.GRAVE and not blocked.has(cell): blocked.append(cell)
	arena.arena_unit_grid.set_blocked_deployment(blocked)
	arena.arena_unit_grid.unit_grid_changed.connect(_update_cover)
	arena.unit_spawner.enemy_grid.unit_grid_changed.connect(_update_cover)
	_update_cover()
	_tooltip = PanelContainer.new()
	_tooltip.name = "TerrainExplanation"
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.z_index = 40
	var box := StyleBoxFlat.new()
	box.bg_color = Color("f1eedc")
	box.border_color = Color("77896f")
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 9
	box.content_margin_bottom = 9
	_tooltip.add_theme_stylebox_override("panel", box)
	_tooltip_text = Label.new()
	_tooltip_text.custom_minimum_size.x = 252
	_tooltip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_text.add_theme_font_size_override("font_size", 15)
	_tooltip_text.add_theme_color_override("font_color", Color("3c5045"))
	_tooltip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.add_child(_tooltip_text)
	arena.get_node("UI").add_child(_tooltip)
	_tooltip.hide()
	queue_redraw()

func _exit_tree() -> void:
	if is_instance_valid(_tooltip): _tooltip.queue_free()

func attach(unit: BattleUnit) -> void:
	unit.battlefield_terrain = self

func begin(handler: BattleHandler) -> void:
	active = true
	elapsed = 0.0
	_grass_rng = preload("res://custom_nodes/expedition_random.gd").room_rng(arena.loot_room, "grass_miss:%d:%d" % [arena.chapter_index, arena.floor_number])
	for unit: BattleUnit in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units"):
		attach(unit)
	for cell: Vector2i in cells:
		if cells[cell] != RULES.GRAVE: continue
		var grave := handler.scene_spawner.scene.instantiate() as BattleUnit
		grave.set_script(preload("res://scenes/arena/terrain_gravestone.gd"))
		grave.set_meta("terrain_structure", true)
		var stats := UnitStats.new()
		stats.unit_id = "terrain_gravestone"
		stats.name = "墓碑"
		stats.team = UnitStats.Team.ENEMY
		stats.stationary = true
		stats.counter_skills_enabled = false
		stats.max_health.assign([RULES.GRAVE_HEALTH, RULES.GRAVE_HEALTH, RULES.GRAVE_HEALTH])
		stats.attack_damage.assign([0, 0, 0])
		stats.attack_speed = 1
		stats.attack_range = 1
		stats.skin_texture = ART.grave_texture()
		stats.visual_scale = 0.84
		grave.stats = stats
		grave.add_to_group("enemy_units")
		handler.battle_unit_grid.add_child(grave)
		handler._setup_battle_unit(cell, grave)
		grave.died.connect(func(_unit): queue_redraw())
		graves.append(grave)
	UnitNavigation.update_occupied_tiles()
	queue_redraw()

func stop() -> void:
	active = false
	_update_cover()
	if is_instance_valid(_tooltip): _tooltip.hide()

func kind_at(point: Vector2) -> String:
	return str(cells.get(arena.game_area.get_tile_from_global(point), ""))

func avoids_attack(unit: BattleUnit, source: Dictionary) -> bool:
	# Roll on impact, including projectiles: stepping out of grass ends cover.
	# This RNG is independent of targeting, drops and other combat procs.
	if not active or not arena.unit_spawner.game_state.is_battling(): return false
	if not source.get("normal_attack", false) or source.get("team", unit.stats.team) == unit.stats.team: return false
	if kind_at(unit.get_battle_center()) != RULES.GRASS: return false
	return _grass_rng.randf() < RULES.GRASS_MISS_CHANCE

func in_quicksand(unit: BattleUnit) -> bool:
	return active and arena.unit_spawner.game_state.is_battling() and kind_at(unit.get_battle_center()) == RULES.SAND

func defense_bonus(unit: BattleUnit) -> float:
	return RULES.SAND_DEFENSE_BONUS if in_quicksand(unit) else 0.0

func mana_regen_bonus(unit: BattleUnit) -> float:
	if not active or not arena.unit_spawner.game_state.is_battling() or unit.stats.team != UnitStats.Team.PLAYER: return 0.0
	return RULES.SPRING_MANA_PER_SECOND if kind_at(unit.get_battle_center()) == RULES.SPRING else 0.0

func _physics_process(delta: float) -> void:
	if not active or not arena.unit_spawner.game_state.is_battling(): return
	elapsed += delta
	graves = graves.filter(func(grave): return is_instance_valid(grave) and not grave.is_dying and not grave.is_queued_for_deletion())
	for grave in graves.duplicate():
		grave.countdown.text = "%.1f秒" % maxf(0.0, RULES.GRAVE_DELAY-elapsed)
		if elapsed >= RULES.GRAVE_DELAY: _hatch(grave)

func _hatch(grave: BattleUnit) -> void:
	# Free the physical obstacle before finding room for its replacement.
	var origin := grave.get_battle_center()
	grave.is_dying = true
	var handler := arena.get_node("BattleHandler") as BattleHandler
	var zombie := handler.spawn_terrain_enemy(RULES.GRAVE_ENEMY, origin)
	if not zombie:
		# A temporarily crowded board retries safely; never overlaps another body.
		grave.is_dying = false
		return
	graves.erase(grave)
	grave.hide()
	grave.queue_free()
	queue_redraw()

func _update_cover() -> void:
	_hover_cell = Vector2i(-1, -1)
	if arena.chapter_index != 0 or not is_inside_tree(): return
	var covered: Array[Vector2i] = []
	if active:
		for group in [&"player_units", &"enemy_units"]:
			for piece in get_tree().get_nodes_in_group(group):
				if not piece is BattleUnit or piece.is_dying or not piece.is_visible_in_tree(): continue
				var tile := arena.game_area.get_tile_from_global(piece.global_position)
				if cells.get(tile) == RULES.GRASS and tile not in covered: covered.append(tile)
	else:
		for tile: Vector2i in cells:
			if cells[tile] == RULES.GRASS and (arena.arena_unit_grid.get_unit_at_cell(tile) or arena.unit_spawner.enemy_grid.get_unit_at_cell(tile)):
				covered.append(tile)
	if covered != _covered_grass:
		_covered_grass = covered
		queue_redraw()

func _process(delta: float) -> void:
	if not is_instance_valid(_tooltip): return
	if active and arena.chapter_index == 0:
		_cover_time -= delta
		if _cover_time <= 0:
			_cover_time = 0.1
			_update_cover()
	var cell := _hovered_terrain()
	if cell.x < 0:
		_tooltip.hide()
		return
	if not _tooltip.visible or cell != _hover_cell:
		_show_explanation(cell)

func _hovered_terrain() -> Vector2i:
	var none := Vector2i(-1, -1)
	if arena.unit_spawner.game_state.current_phase != GameState.Phase.PREPARATION or get_tree().paused or get_tree().get_first_node_in_group("dragging"): return none
	var mouse := get_global_mouse_position()
	# A timed income notification elsewhere must not delay terrain inspection.
	if TooltipHandler.popup.visible and TooltipHandler.popup.get_global_rect().has_point(get_viewport().get_mouse_position()): return none
	var cell := arena.game_area.get_tile_from_global(mouse)
	if not cells.has(cell): return none
	# Animal inspection has priority on occupied deployment cells.
	if arena.arena_unit_grid.get_unit_at_cell(cell) or arena.unit_spawner.enemy_grid.get_unit_at_cell(cell): return none
	return cell

func _show_explanation(cell: Vector2i) -> void:
	_tooltip.show()
	_hover_cell = cell
	_tooltip_text.text = RULES.description(str(cells[cell]))
	_tooltip.reset_size()
	_tooltip.position = _explanation_position(cell)
	# Autowrapped labels settle after the first container layout.
	_align_explanation.call_deferred(cell)

func _align_explanation(cell: Vector2i) -> void:
	if is_instance_valid(_tooltip) and _tooltip.visible and _hover_cell == cell:
		_tooltip.reset_size()
		_tooltip.position = _explanation_position(cell)

func _explanation_position(cell: Vector2i) -> Vector2:
	# Terrain is in the zoomed world. The explanation lives on the HUD.
	var to_ui := _tooltip.get_canvas_transform().affine_inverse()
	var board := to_ui * arena.game_area.get_global_transform_with_canvas()
	var area := (to_ui * get_viewport_rect()).grow(-8)
	# Prefer the empty board and its side margins to the morale bar,
	# reserve and shop. An occupied square still has the highest cost.
	var free_area := (board * Rect2(Vector2.ZERO, Vector2(arena.battle_grid.size) * Arena.CELL_SIZE)).grow_individual(68, 0, 68, 0)
	var target := board * Rect2(Vector2(cell) * Arena.CELL_SIZE, Arena.CELL_SIZE)
	var occupied: Array[Rect2] = []
	for tile in arena.arena_unit_grid.get_occupied_cells() + arena.unit_spawner.enemy_grid.get_occupied_cells():
		occupied.append((board * Rect2(Vector2(tile) * Arena.CELL_SIZE, Arena.CELL_SIZE)).grow(4))
	var extent := _tooltip.size
	var best := area.position
	var best_cost := INF
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var center: Vector2 = target.get_center() + direction * ((target.size + extent) * 0.5 + Vector2.ONE * 8)
		for offset in [0, -1, 1, -2, 2, -3, 3]:
			var at: Vector2 = center - extent * 0.5 + direction.orthogonal() * target.size * offset
			at = at.clamp(area.position, area.end - extent).round()
			var test := Rect2(at, extent)
			var cost := test.get_center().distance_to(target.get_center())
			cost += (test.get_area() - test.intersection(free_area).get_area()) * 0.25
			if test.intersects(target): cost += 1e6
			for obstacle in occupied:
				cost += test.intersection(obstacle).get_area() * 10.0
			if cost < best_cost:
				best_cost = cost
				best = at
	return best

func _draw() -> void:
	if not is_instance_valid(arena): return
	# Draw each shape once before repeating, with a stable order for restored rooms.
	var ordered_cells := cells.keys()
	ordered_cells.sort()
	for index in ordered_cells.size():
		var cell: Vector2i = ordered_cells[index]
		var center := to_local(arena.game_area.get_global_from_tile(cell))
		var kind: String = cells[cell]
		var rect := Rect2(center - Vector2(32, 32), Vector2(64, 64))
		ART.draw_cell(self, rect, kind, index + arena.floor_number - 1, arena.chapter_index, cell in _covered_grass)
		if kind == RULES.GRAVE and arena.unit_spawner.game_state.current_phase == GameState.Phase.PREPARATION:
			draw_texture_rect(ART.grave_texture(), Rect2(center-Vector2(27,27),Vector2(54,54)), false)
