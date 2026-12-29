extends Control
## A compact view of the previous boss attempt. The board marker uses the
## original continuous board coordinate; neither it nor the label picks input.
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const LEAF := preload("res://scenes/arena/forest_leaf_sidebar_style.gd")
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const DURATION := 6.0
const CONTENT := LEAF.WIDTH - 2.0 * LEAF.INSET
var _sidebar: Control
var _first: Dictionary
var _colors: Dictionary
var _marker: Node2D
var _tip: Label
var _remaining := DURATION
var _labels: Dictionary = {}
var _pointer := Vector2.INF
var _previous_formation: Dictionary
var _previous: Dictionary
var _formation_grid: UnitGrid
var _reserve_grid: UnitGrid
var _reserve_button: Button
var _reserve_cells: Array[Vector2i] = []
var _reserve_marks: Node2D
var _wanted_marks: Array[Node2D] = []
var _check_after := 0.0

func setup(sidebar: Control, first: Dictionary, formation: Dictionary = {}, previous: Dictionary = {}) -> void:
	_sidebar = sidebar
	_first = first
	_previous = previous
	_colors = LEAF.colors(sidebar.chapter_index)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := _label("heading", 17, 0, false, 18.0, LEAF.WIDTH - LEAF.TITLE_RIGHT_INSET - 18.0)
	STONE.sidebar_heading(title, sidebar.chapter_index)
	_label("first", 52, 0, true, LEAF.INSET, CONTENT - 71)
	_label("time", 52, 2, false, LEAF.INSET + CONTENT - 71, 71)
	_label("animal", 77, 0, false, LEAF.INSET + 23, CONTENT - 23)
	var top := 111
	if first.has("finisher"):
		_label("last", top, 0, true)
		_label("hit", top+23)
		_label("kind", top+46, 0, true)
		top += 77
	if not first.get("sources", []).is_empty():
		_label("main", top, 0, true)
		_label("source", top+23)
		top += 50
	if not formation.is_empty():
		_previous_formation = formation
		_formation_grid = sidebar.get_parent().get_parent().arena_unit_grid
		_label("unchanged", top, 1).hide()
		_reserve_grid = sidebar.get_parent().get_parent().bench_unit_grid
		_setup_reserve_hint()
	if first.has("fell_at"): _create_marker(first.fell_at)
	_update_text()
	GameLocale.language_changed.connect(_update_text.unbind(1))

func _setup_reserve_hint() -> void:
	_reserve_button = Button.new()
	_reserve_button.name = "ShowLinkedReserves"
	_reserve_button.position = _labels.unchanged.position
	_reserve_button.size = _labels.unchanged.size
	_reserve_button.toggle_mode = true
	_reserve_button.clip_text = true
	_sidebar._style_metric_button(_reserve_button)
	_reserve_button.add_theme_stylebox_override("normal", STONE.face(_colors.badge, _colors.edge))
	_reserve_button.add_theme_stylebox_override("hover", STONE.face(_colors.badge.lightened(0.1), _colors.accent))
	_reserve_button.hide()
	add_child(_reserve_button)
	preload("res://scenes/ui/localized_layout.gd").bind(_reserve_button, _reserve_button.size)
	_reserve_button.toggled.connect(_show_reserves)
	_formation_grid.unit_grid_changed.connect(_grid_changed)
	_reserve_grid.unit_grid_changed.connect(_grid_changed)
	if not _previous.get("wanted", []).is_empty():
		for grid in [_formation_grid, _reserve_grid]:
			var mark := Node2D.new()
			mark.name = "PreviousWanted"
			mark.z_index = 7
			mark.hide()
			grid.add_child(mark)
			mark.draw.connect(_draw_wanted.bind(mark, grid))
			_wanted_marks.append(mark)

func _draw_wanted(mark: Node2D, grid: UnitGrid) -> void:
	var previous: String = _previous.wanted.back().party_id
	if previous.is_empty(): return
	for cell: Vector2i in grid.get_all_occupied_tiles():
		var unit := grid.units[cell] as Unit
		if not unit or str(unit.get_meta("party_id", "")) != previous: continue
		var box := Rect2(Vector2(cell) * BOARD.CELL_SIZE, BOARD.CELL_SIZE).grow(-5)
		mark.draw_rect(box, Color("743423"), false, 4)
		mark.draw_rect(box, Color("ffac73"), false, 2)

func _grid_changed() -> void:
	_cancel_highlight()
	# Refresh after the drag settles even on fast displays. The slower poll is
	# only for upgrades that do not emit unit_grid_changed.
	_check_after = 0.0
	for mark in _wanted_marks: mark.queue_redraw()

func _linked_reserves(formation: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var hero := PlayerStats.hero_id
	var deployed := formation.values().map(func(piece): return piece.unit_id)
	var needed := LINKS.REQUIRED - LINKS.count_deployed(hero, deployed)
	if needed <= 0 or PlayerStats.get_population_limit() < LINKS.REQUIRED: return cells
	# Duplicate copies never fill two link slots. For each eligible type mark
	# the highest-tier copy, leaving the choice of replacement to the player.
	var by_type := {}
	for cell: Vector2i in _reserve_grid.get_all_occupied_tiles():
		var unit := _reserve_grid.units[cell] as Unit
		if not Trait._eligible(unit) or not unit.is_in_group("units"): continue
		var id := unit.stats.get_unit_id()
		if id in deployed or not LINKS.matches(hero, id): continue
		if not by_type.has(id) or unit.stats.tier > _reserve_grid.units[by_type[id]].stats.tier:
			by_type[id] = cell
	if by_type.size() >= needed: cells.assign(by_type.values())
	return cells

func _refresh_formation() -> void:
	var current := preload("res://custom_nodes/map_battle_history.gd").formation(_formation_grid)
	var same := current == _previous_formation
	var cells := _linked_reserves(current)
	if cells != _reserve_cells:
		_cancel_highlight()
		_reserve_cells = cells
		_review_tip()
	_labels.unchanged.visible = same and cells.is_empty()
	_reserve_button.visible = not cells.is_empty()
	_reserve_button.text = "阵容未变 · 高亮联动候补" if same else "高亮联动候补"

func _show_reserves(enabled: bool) -> void:
	if not enabled or get_tree().get_first_node_in_group("dragging"):
		_cancel_highlight()
		return
	_refresh_formation()
	if _reserve_cells.is_empty() or not _reserve_button.button_pressed: return
	_reserve_marks = Node2D.new()
	_reserve_marks.name = "RetryReserveHighlights"
	_reserve_marks.z_index = 7
	_reserve_marks.draw.connect(_draw_reserves)
	_reserve_grid.add_child(_reserve_marks)

func _draw_reserves() -> void:
	for cell in _reserve_cells:
		var bounds := Rect2(Vector2(cell) * BOARD.CELL_SIZE, BOARD.CELL_SIZE).grow(-2)
		_reserve_marks.draw_rect(bounds, Color("3e351f"), false, 4)
		_reserve_marks.draw_rect(bounds, Color("ffdf76"), false, 2)

func _cancel_highlight() -> void:
	if _reserve_button: _reserve_button.set_pressed_no_signal(false)
	if is_instance_valid(_reserve_marks):
		_reserve_marks.hide()
		_reserve_marks.queue_free()
		_reserve_marks = null

func _label(key: String, y: int, align := 0, muted := false, x := LEAF.INSET, width := CONTENT) -> Label:
	var label: Label = _sidebar._text(self, "", Vector2(x,y), Vector2(width,24), _colors.ink, 16)
	label.name = key
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.clip_text = true
	label.horizontal_alignment = align
	STONE.mark_label(label, _colors.muted if muted else _colors.ink)
	_labels[key] = label
	return label

func _source_name(source: Dictionary) -> String:
	return GameLocale.text(source.name) + "  ·  " + str(source.amount)

func _review_tip() -> void:
	var lines := PackedStringArray()
	var wanted: Array = _previous.get("wanted", [])
	var leader: Dictionary = _previous.get("leader", {})
	var gap := LINKS.loss_gap(leader)
	if not gap.is_empty(): lines.append(gap)
	if not _reserve_cells.is_empty() and leader.get("link_count", 0) < LINKS.REQUIRED:
		lines.append(LINKS.detail(PlayerStats.hero_id))
	if not wanted.is_empty():
		_labels.heading.text = GameLocale.text("上次通缉")
		if not GameLocale.uses_wide_layout(): _labels.heading.text += " · " + GameLocale.text(wanted.back().name)
		for target: Dictionary in wanted:
			var time := (GameLocale.text("%.1f秒") % float(target.time)).replace(".0", "")
			lines.append("%s · %s ★%d" % [time, GameLocale.text(target.name), target.tier])
		lines.append(GameLocale.text("通缉锁定累计伤害最高的存活伙伴。击败全部斥候后，不再发起通缉。"))
	var tip := "\n".join(lines)
	for part in _labels.values():
		part.tooltip_text = tip
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE if tip.is_empty() else Control.MOUSE_FILTER_PASS
	if _reserve_button: _reserve_button.tooltip_text = tip

func _update_text() -> void:
	_labels.heading.text = GameLocale.text("上次首领战")
	_review_tip()
	_labels.first.text = GameLocale.text("首位阵亡")
	_labels.time.text = "—" if _first.is_empty() else (GameLocale.text("%.1f秒") % _first.time).replace(".0", "")
	_labels.animal.text = "" if _first.is_empty() else GameLocale.text(_first.name) + "  ★" + str(_first.tier)
	if _labels.has("unchanged"):
		_labels.unchanged.text = GameLocale.text("阵容和站位与上次相同")
	if _first.has("finisher"):
		_labels.last.text = GameLocale.text("致命一击")
		_labels.hit.text = _source_name(_first.finisher)
		var kinds := PackedStringArray()
		for part in str(_first.finisher.kind).split("·"):
			kinds.append(GameLocale.text(part))
		_labels.kind.text = " · ".join(kinds)
	if _labels.has("main"):
		_labels.main.text = GameLocale.text("主要承伤")
		_labels.source.text = _source_name(_first.sources[0])
	if _tip:
		_tip.text = GameLocale.text(_first.name) + "  ·  " + _labels.time.text
		if _labels.has("hit"): _tip.text += "\n" + _labels.hit.text
		_tip.reset_size()
		var bounds := BOARD.CELL_SIZE * Vector2(BOARD.COLUMNS, BOARD.ROWS)
		var at := _marker.position + Vector2(-_tip.size.x/2, -_tip.size.y-19)
		if at.y < 0: at.y = _marker.position.y + 19
		_tip.position = at.clamp(Vector2.ZERO, bounds - _tip.size) - _marker.position

func _draw() -> void:
	if _first.is_empty(): return
	var paw := PIXELS.icon("paw", _colors.ink, 1)
	draw_texture_rect(paw, Rect2(LEAF.INSET,81,16,16), false)
	for y in [105, 182]:
		if y == 182 and not (_labels.has("main") and _labels.has("last")): continue
		draw_rect(Rect2(LEAF.INSET,y,CONTENT,1), Color(_colors.edge,0.75))

func _create_marker(at: Vector2) -> void:
	_marker = Node2D.new()
	_marker.name = "PreviousLossFootprint"
	_marker.position = at
	_marker.z_index = 9
	_marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sidebar.get_parent().get_parent().game_area.add_child(_marker)
	_marker.draw.connect(_draw_paw)
	_tip = Label.new()
	_tip.name = "LossDetail"
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.add_theme_font_override("font", MapArt.map_font())
	_tip.add_theme_font_size_override("font_size", 16)
	_tip.add_theme_color_override("font_color", _colors.ink)
	var panel := STONE.face(_colors.paper, _colors.edge)
	panel.set_content_margin_all(5)
	_tip.add_theme_stylebox_override("normal",panel)
	_tip.hide()
	_marker.add_child(_tip)

func _draw_paw() -> void:
	_marker.draw_circle(Vector2.ZERO, 14, Color("624534bb"))
	_marker.draw_circle(Vector2.ZERO, 12, Color("fff2cfed"))
	_marker.draw_texture(PIXELS.icon("paw", Color("8a472e"), 2), Vector2(-11,-11))

func _input(event: InputEvent) -> void:
	# Observe the same event the board receives without claiming the pointer.
	if event is InputEventMouse: _pointer = event.position
	if event.is_action_pressed("cancel_drag") or event.is_action_pressed("pause"): _cancel_highlight()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer = Vector2.INF

func _process(delta: float) -> void:
	# A merge can upgrade a deployed piece using two reserves without a board
	# move. Sample the settled grid, skipping intermediate drag and swap states.
	var dragging := get_tree().get_first_node_in_group("dragging") != null
	if _reserve_marks and (dragging or not is_visible_in_tree()): _cancel_highlight()
	if is_instance_valid(_formation_grid) and not dragging:
		_check_after -= delta
		if _check_after <= 0.0:
			_check_after = 0.1
			_refresh_formation()
	var on_note := is_visible_in_tree() and get_global_rect().has_point(_pointer)
	for mark in _wanted_marks: mark.visible = on_note and not dragging
	if not is_instance_valid(_marker) or not _marker.get_parent().is_visible_in_tree(): return
	_remaining = maxf(0, _remaining - delta)
	var transform := _marker.get_global_transform_with_canvas()
	var on_paw := _marker.visible and _pointer.distance_to(transform.origin) <= 16.0 * transform.x.length()
	_marker.visible = not dragging and (_remaining > 0 or on_note or on_paw)
	# A stationary ally can still be deployed on its previous death position.
	var opacity := 1.0 if on_note or on_paw else 0.68
	if not on_note and not on_paw and not GameSettings.values.get("reduce_motion", false):
		opacity *= minf(1.0, _remaining * 2.5)
	_marker.modulate.a = opacity
	_tip.visible = on_paw

func dismiss() -> void:
	_cancel_highlight()
	for mark in _wanted_marks:
		if is_instance_valid(mark):
			mark.hide()
			mark.queue_free()
	_wanted_marks.clear()
	if is_instance_valid(_marker):
		_marker.hide()
		_marker.queue_free()
	hide()
	set_process(false)
	queue_free()
