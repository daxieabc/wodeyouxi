extends Node2D
## Enemy reference labels and marked deployment cells on the production board.
const TAG := preload("res://scenes/arena/enemy_preparation_tag.gd")
var arena: Arena
var _tags: Dictionary = {}

func response_hints(battle: BattleStats) -> Array[String]:
	var present := {}
	if not battle: return []
	var rules = preload("res://data/enemies/enemy_counter_rules.gd")
	for stats: UnitStats in battle.enemies:
		for label: String in rules.mechanism_names(rules.for_stats(stats)):
			present[label] = true
	var hints: Array[String] = []
	for pair: Array in [
		["轰击", "分散站位，减少同时被轰击。"],
		["疗愈", "优先压制治疗者，并准备枯萎或持续输出。"],
		["闪现", "后排旁留一名保护者，防备闪现。"],
		["回魂", "优先处理回魂者，再清理其他敌人。"],
		["役魂", "保护脆弱动物，限制敌方影子产物。"],
		["分组号令", "优先压制号令者，打断敌方协击。"],
		["护盾", "准备削盾或集中火力，避免输出被护盾吸收。"],
		["余爆", "近战分散，准备抵挡临近阵亡的余爆。"],
		["封印", "分配多个输出点，带净化或普通控制保护。"],
		["反伤", "留意主力血量，搭配治疗、护盾与远程输出。"],
		["迟缓", "带加速或净化，保护接敌与施法节奏。"],
		["破甲", "避免单一前排连续承压，带护盾或减伤。"],
		["枯萎", "净化枯萎，或用护盾分担治疗压力。"],
		["汲取", "集中火力压制汲取者，防止持续回血。"],
		["蚀能", "搭配被动战力，保护依赖法力的核心。"],
		["拉取", "保护被拉走的后排，准备救援或减伤。"],
		["召唤", "带清理产物的群攻，避免敌方数量累积。"],
	]:
		if present.has(pair[0]): hints.append(pair[1])
	return hints.slice(0, 2)

func setup(owner_arena: Arena) -> void:
	arena = owner_arena
	# prepare_arena queues the old overlay for deletion before adding this one.
	# Release its name now so retries still expose exactly one named preview.
	var previous := arena.get_node_or_null("EnemyCounterPreview")
	if previous != self and is_instance_valid(previous) and previous.is_queued_for_deletion():
		previous.name = "RetiredEnemyCounterPreview"
		previous.hide()
		previous.set_process(false)
	name = "EnemyCounterPreview"
	z_index = 3
	arena.unit_spawner.game_state.changed.connect(_phase_changed)
	GameLocale.language_changed.connect(queue_redraw.unbind(1))
	# Enemy spawning intentionally does not emit UnitSpawner.unit_spawned.
	# The grid signal fires after stats/placement and after a batched restore.
	arena.unit_spawner.enemy_grid.unit_grid_changed.connect(_sync_tags)
	if arena.battle_stats and arena.battle_stats.mechanic_variant == "flank_volley":
		var forecast := preload("res://scenes/arena/flank_volley_preview.gd").new()
		add_child(forecast)
		forecast.setup(arena)
	_phase_changed()
	_sync_tags()

func _phase_changed() -> void:
	if is_queued_for_deletion(): return
	visible = arena.unit_spawner.game_state.current_phase == GameState.Phase.PREPARATION
	set_process(visible)
	if visible: _sync_tags()
	queue_redraw()

func _sync_tags() -> void:
	if is_queued_for_deletion() or not is_inside_tree(): return
	var present := {}
	for unit: Unit in arena.unit_spawner.enemy_grid.get_all_units():
		if TAG.titles_for(unit.stats).is_empty(): continue
		var id := unit.get_instance_id()
		present[id] = true
		if _tags.has(id): continue
		var tag := TAG.new()
		add_child(tag)
		var mark := preload("res://scenes/arena/encounter_note.gd").marked_skill(arena.battle_stats, arena.unit_spawner.enemy_grid, unit)
		tag.setup(unit, arena.battle_stats, mark)
		_tags[id] = tag
	for id: int in _tags.keys():
		if present.has(id): continue
		var tag: Control = _tags[id]
		_tags.erase(id)
		remove_child(tag)
		tag.queue_free()
	_layout_tags()

func _process(_delta: float) -> void:
	_layout_tags()

func _layout_tags() -> void:
	var ordered := _tags.values().filter(func(tag): return is_instance_valid(tag.unit) and not tag.unit.is_queued_for_deletion())
	ordered.sort_custom(func(a, b): return a.unit.global_position.y < b.unit.global_position.y)
	var occupied := _header_rects()
	for tag in ordered:
		if not is_instance_valid(tag.unit) or tag.unit.is_queued_for_deletion():
			tag.hide()
			continue
		tag.position = _nearest_clear_position(tag.preferred_position().round(), tag.size, occupied)
		occupied.append(Rect2(tag.position, tag.size))

func _header_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	var header: Control = arena.battle_header
	var to_overlay := get_global_transform_with_canvas().affine_inverse()
	# UI lives on a CanvasLayer. Read its real rendered bounds instead of
	# assuming that world positions and header coordinates always coincide.
	for control: Control in [header, arena.battle_header.formation_badge, arena.battle_header.power_preview, arena.battle_header.morale_panel, arena.battle_header.event_rewards_button]:
		if not is_instance_valid(control) or not control.is_visible_in_tree(): continue
		result.append(to_overlay * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size))
	return result

func _clear_position(at: Vector2, dimensions: Vector2, occupied: Array[Rect2]) -> bool:
	var rect := Rect2(at, dimensions).grow(1)
	for blocker: Rect2 in occupied:
		if rect.intersects(blocker.grow(1)): return false
	return true

func _nearest_clear_position(preferred: Vector2, dimensions: Vector2, occupied: Array[Rect2]) -> Vector2:
	if _clear_position(preferred, dimensions, occupied): return preferred
	var candidates: Array[Vector2] = []
	for blocker: Rect2 in occupied:
		candidates.append(Vector2(preferred.x, ceilf(blocker.end.y + 3)))
		candidates.append(Vector2(preferred.x, floorf(blocker.position.y - dimensions.y - 3)))
		for x: float in [floorf(blocker.position.x - dimensions.x - 3), ceilf(blocker.end.x + 3)]:
			# A lateral adjustment may clear a HUD edge, but never detach a label
			# by more than half a cell from the unit whose traits it describes.
			if absf(x - preferred.x) <= 32: candidates.append(Vector2(x, preferred.y))
	candidates.sort_custom(func(a: Vector2, b: Vector2): return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
	var viewport_bounds: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	for candidate: Vector2 in candidates:
		if viewport_bounds.encloses(Rect2(candidate, dimensions)) and _clear_position(candidate, dimensions, occupied): return candidate
	return preferred

func _draw() -> void:
	if not arena or not arena.battle_stats or arena.unit_spawner.game_state.current_phase != GameState.Phase.PREPARATION: return
	for cell: Vector2i in arena.arena_unit_grid.blocked_deployment_cells:
		var at := to_local(arena.game_area.get_global_from_tile(cell)) - Arena.HALF_CELL_SIZE
		var rect := Rect2(at + Vector2(3, 3), Vector2(58, 58))
		draw_rect(rect, Color(0.5, 0.07, 0.10, 0.35))
		draw_rect(rect, Color("fda487"), false, 2)
		draw_line(rect.position + Vector2(14, 14), rect.end - Vector2(14, 14), Color("ffb297"), 3)
		draw_line(rect.position + Vector2(14, 44), rect.position + Vector2(44, 14), Color("ffb297"), 3)

	# Preview opening buds without adding owned pieces or a second battle mode.
	for unit: Unit in arena.unit_spawner.enemy_grid.get_all_units():
		if unit.stats.get_unit_id() != "briar_matriarch": continue
		var center := unit.global_position + Vector2(unit.stats.footprint-Vector2i.ONE)*Arena.HALF_CELL_SIZE
		for offset: Vector2 in [Vector2(-100,125),Vector2(100,125)]:
			_draw_opening_bud(to_local(center+offset).round())
		var pixels = preload("res://scenes/ui/pixel_style.gd")
		var middle := to_local(center + Vector2(0, 125)).round()
		var font: Font = pixels.font_at(pixels.FONT_GRID)
		var title := GameLocale.text("开局花苞")
		var width := minf(138, ceilf(font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels.FONT_GRID).x) + 12)
		var plate := Rect2((middle - Vector2(width * .5, 10)).round(), Vector2(width, 20))
		draw_rect(plate, Color("46513b"))
		draw_rect(plate.grow(-1), Color("f4e6be"))
		draw_string(font,plate.position+Vector2(0,15),title,HORIZONTAL_ALIGNMENT_CENTER,width,pixels.FONT_GRID,Color("394833"))


func _draw_opening_bud(at: Vector2) -> void:
	draw_circle(at, 17, Color("f6ebc7", .76))
	for index in 8:
		var first := TAU * index / 8.0
		draw_arc(at, 17, first + .06, first + .72, 6, Color("405135"), 3)
		draw_arc(at, 16, first + .06, first + .72, 6, Color("f9ddb0"), 1)
	# Closed petals in the same vermilion and olive as the mother plant.
	var colors := [Color.TRANSPARENT, Color("59382f"), Color("bc4135"), Color("f98146"), Color("ffe599"), Color("648045"), Color("adbe60")]
	var rows := ["    1    ","   131   ","  12331  "," 1234311 "," 1334321 "," 1233221 ","112222111","165121561"," 1565611 ","  11511  ","    1    "]
	for y in rows.size():
		for x in rows[y].length():
			var shade := int(rows[y][x])
			if shade: draw_rect(Rect2(at + Vector2(x * 2 - 9, y * 2 - 11), Vector2(2, 2)), colors[shade])
