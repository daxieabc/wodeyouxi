extends Control
## The same draggable equipment badges serve preparation and live combat.
## Keep them outside Skin so turning and attack animations cannot flip the icons.
const ICON_SIZE := 18.0
const GAP := 2.0
const DRAG_THRESHOLD := 5.0
const BODY_GAP := 3.0
const GRADE_COLORS := [Color("9ba88a"), Color("78a7b1"), Color("c3a269")]

var actor: Area2D
var handler: ItemHandler
var chips: Array[Control] = []
var _pressed_chip: Control
var _pressed_item: Item
var _press_at := Vector2.ZERO
var _combat_position_index := -1
var _count_badge: Label
var _expanded := false


func _ready() -> void:
	actor = get_parent() as Area2D
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Clear a pending gesture as soon as a pause or window focus change occurs.
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().focus_exited.connect(_clear_press)
	z_index = 3
	hide()
	# Scene children are ready before their parent's onready fields. The first
	# refresh also reads any equipment restored or copied during that frame.
	_bind.call_deferred()


func _bind() -> void:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion(): return
	if not (actor is Unit or actor is BattleUnit): return
	handler = actor.item_handler
	handler.items_changed.connect(_refresh_items)
	_refresh_items()


func _refresh_items() -> void:
	_clear_press()
	_expanded = false
	_count_badge = null
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for chip in chips:
		TooltipHandler.hide_equipment(chip)
		chip.hide()
		remove_child(chip)
		chip.queue_free()
	chips.clear()
	for item: Item in handler.equipped_items:
		if not item: continue
		var chip := Panel.new()
		chip.name = "Equipment%d" % chips.size()
		chip.position.x = chips.size() * (ICON_SIZE + GAP)
		chip.size = Vector2.ONE * ICON_SIZE
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		chip.set_meta("item", item)
		chip.set_meta("equipment_unit", weakref(actor))
		var style := StyleBoxFlat.new()
		style.bg_color = Color("f4eedceb")
		style.border_color = GRADE_COLORS[clampi(item.grade, 0, GRADE_COLORS.size() - 1)]
		style.set_border_width_all(1)
		style.set_corner_radius_all(3)
		style.shadow_color = Color(0.12, 0.18, 0.14, 0.35)
		style.shadow_size = 1
		chip.add_theme_stylebox_override("panel", style)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = item.sprite_texture
		icon.material = preload("res://assets/shaders/expedition_icon.tres")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2.ONE
		icon.size = Vector2.ONE * (ICON_SIZE - 2)
		chip.add_child(icon)
		chip.mouse_entered.connect(_show_item.bind(chip, item))
		chip.mouse_exited.connect(func(): TooltipHandler.hide_equipment(chip))
		chip.gui_input.connect(_on_chip_input.bind(chip))
		add_child(chip)
		chips.append(chip)
	if actor is BattleUnit and chips.size() > 1:
		_count_badge = Label.new()
		_count_badge.name = "Count"
		_count_badge.text = str(chips.size())
		_count_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_count_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_count_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_count_badge.add_theme_font_size_override("font_size", 12)
		_count_badge.add_theme_color_override("font_color", Color("fff4c4"))
		_count_badge.add_theme_constant_override("outline_size", 0)
		var background := StyleBoxFlat.new()
		background.bg_color = Color("263d32")
		background.set_corner_radius_all(3)
		_count_badge.add_theme_stylebox_override("normal", background)
		chips[0].add_child(_count_badge)
		_count_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_count_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_count_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_count_badge.offset_left = -10
		_count_badge.offset_top = -12
		_count_badge.offset_right = 0
		_count_badge.offset_bottom = 0
	size = Vector2(maxf(0, chips.size() * (ICON_SIZE + GAP) - GAP), ICON_SIZE)
	_refresh_position()


func _process(_delta: float) -> void:
	if _expanded:
		var hovered := get_viewport().gui_get_hovered_control()
		if not _can_inspect() or (not _pressed_chip and hovered != self and not chips.has(hovered)):
			_expanded = false
			mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(handler): _refresh_position()
	if _pressed_item != null and (not is_instance_valid(_pressed_chip) or not _can_drag(_pressed_chip, _pressed_item)):
		_clear_press()
	for chip in chips:
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _can_drag(chip, chip.get_meta("item")) else Control.CURSOR_ARROW


func _refresh_position() -> void:
	visible = not chips.is_empty() and actor.stats != null and actor.stats.team == UnitStats.Team.PLAYER
	if actor is BattleUnit and actor.is_dying: hide()
	if not visible: return
	var skin: UnitSprite = actor.skin
	# Keep the item hitboxes and their art together. No reserve badge should
	# need extra viewport space below the stone or cover the star row.
	if actor is Unit and actor._grid_visual_floor >= 0.0:
		_arrange(true)
		scale = Vector2.ONE * (14.0 / ICON_SIZE)
		position = Vector2(Arena.CELL_SIZE.x - 16, maxf(1, roundf((actor._grid_visual_floor - 8 - size.y * scale.y) * 0.5)))
		return
	scale = Vector2.ONE
	# Lay out gear from the standing bounds so the slot stays put through a
	# turn, leap or attack. The strip itself follows the actor's transform.
	var body := skin.rest_body_rect
	body.position += skin.position
	var length := chips.size() * (ICON_SIZE + GAP) - GAP
	var column_size := Vector2(ICON_SIZE, length)
	var row_size := Vector2(length, ICON_SIZE)
	var candidates: Array[Rect2] = [
		Rect2(Vector2(body.end.x + BODY_GAP, body.get_center().y - length * 0.5), column_size),
		Rect2(Vector2(body.position.x - BODY_GAP - ICON_SIZE, body.get_center().y - length * 0.5), column_size),
		Rect2(Vector2(body.end.x + BODY_GAP, body.position.y), column_size),
		Rect2(Vector2(body.position.x - BODY_GAP - ICON_SIZE, body.position.y), column_size),
		Rect2(Vector2(body.end.x + BODY_GAP, body.end.y - length), column_size),
		Rect2(Vector2(body.position.x - BODY_GAP - ICON_SIZE, body.end.y - length), column_size),
		Rect2(Vector2(body.get_center().x - length * 0.5, body.end.y + BODY_GAP), row_size),
		Rect2(Vector2(body.get_center().x - length * 0.5, body.position.y - BODY_GAP - ICON_SIZE), row_size),
	]
	if actor is Unit:
		# Anchor the entire column to this row, including a third item on
		# short animals. Do this before choosing a side to avoid other markers.
		var bottom: float = Arena.CELL_SIZE.y * actor.stats.footprint.y - 2.0
		for i in candidates.size():
			var slot := candidates[i]
			slot.position.y = clampf(slot.position.y, 2.0, bottom - slot.size.y)
			candidates[i] = slot
	var selected := _combat_position_index
	if selected < 0:
		selected = _choose_position(candidates)
		# Passing combatants must not flip the strip while it follows the actor.
		if actor is BattleUnit:
			_combat_position_index = selected
	var collapsed: bool = actor is BattleUnit and not actor.combat_finished and _count_badge != null and not _expanded
	if _count_badge: _count_badge.visible = collapsed
	_arrange(selected < 6, collapsed)
	position = candidates[selected].position
	if actor is BattleUnit and actor.get_parent() is UnitGrid:
		# Clamp the full footprint even when folded. The first item's hitbox
		# must stay under the pointer as the other items appear at an edge.
		var area := _combat_area()
		position = position.clamp(area.position, area.end - candidates[selected].size)


func _combat_area() -> Rect2:
	var grid := actor.get_parent() as UnitGrid
	return Rect2(-actor.position, Vector2(grid.size) * Arena.CELL_SIZE).grow(-2.0)


func _choose_position(candidates: Array[Rect2]) -> int:
	var obstacles: Array[Rect2] = []
	var neighbors := get_tree().get_nodes_in_group("units") + get_tree().get_nodes_in_group("player_units")
	for other in neighbors:
		if not is_instance_valid(other) or not other.is_visible_in_tree(): continue
		if not (other is Unit or other is BattleUnit) or not other.stats: continue
		if other != actor:
			var other_body: Rect2 = other.skin.rest_body_rect
			other_body.position += other.skin.position
			obstacles.append(other.global_transform * other_body.grow(2))
			# Two adjacent animals can otherwise both choose the same gap.
			var gear := other.get_node_or_null("EquippedItems") as Control
			if gear and gear.is_visible_in_tree():
				obstacles.append(gear.get_global_rect().grow(1))
		for path in ["TierIcon", "HealthBar", "ManaBar"]:
			var header := other.get_node_or_null(path) as Control
			if not is_instance_valid(header) or not header.is_visible_in_tree(): continue
			obstacles.append(header.get_global_rect().grow(1))
	var selected := 0
	var best_score := INF
	var own_body: Rect2 = actor.skin.rest_body_rect
	own_body.position += actor.skin.position
	for index in candidates.size():
		var candidate: Rect2 = candidates[index]
		var world := actor.global_transform * candidate
		var score := float(index) * 0.01
		if actor is Unit:
			score += 3.0 * own_body.intersection(candidate).get_area()
		elif actor is BattleUnit and actor.get_parent() is UnitGrid and not _combat_area().encloses(candidate):
			score += 10000.0
		for obstacle in obstacles:
			score += world.intersection(obstacle).get_area()
		var viewport_rect := actor.get_canvas_transform() * world
		if not get_viewport_rect().encloses(viewport_rect): score += 10000
		if score < best_score:
			best_score = score
			selected = index
	return selected


func _arrange(vertical: bool, collapsed := false) -> void:
	for index in chips.size():
		chips[index].visible = index == 0 or not collapsed
		chips[index].position = Vector2(0, index * (ICON_SIZE + GAP)) if vertical else Vector2(index * (ICON_SIZE + GAP), 0)
	var length := ICON_SIZE if collapsed else maxf(0, chips.size() * (ICON_SIZE + GAP) - GAP)
	size = Vector2(ICON_SIZE, length) if vertical else Vector2(length, ICON_SIZE)


func _can_inspect() -> bool:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion(): return false
	var inspector := actor.get_node_or_null("UnitTooltipHandler") as UnitTooltipHandler
	return is_instance_valid(inspector) and inspector.can_inspect()


func _show_item(chip: Control, item: Item) -> void:
	if is_instance_valid(_pressed_chip) or not _can_inspect(): return
	if _count_badge and _count_badge.visible:
		_expanded = true
		# Bridge the two-pixel gaps without intercepting individual item clicks.
		mouse_filter = Control.MOUSE_FILTER_PASS
		_refresh_position()
	TooltipHandler.show_equipment(chip, item, chip.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, chip.size))


func _can_drag(chip: Control, item: Item) -> bool:
	return is_instance_valid(chip) and chips.has(chip) and chip.is_visible_in_tree() and is_instance_valid(handler) and handler.can_manage_item(item) and _can_inspect()


func _clear_press() -> void:
	_pressed_chip = null
	_pressed_item = null


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_pressed_chip):
		_clear_press()
		return
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event) or not _can_drag(_pressed_chip, _pressed_item):
		_clear_press()
		return
	if event.is_action_released("select") or event.is_action_pressed("cancel_drag") or event.is_action_pressed("pause"):
		_clear_press()
		return
	if not event is InputEventMouseMotion: return
	if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		_clear_press()
		return
	if event.position.distance_to(_press_at) < DRAG_THRESHOLD: return
	var item := _pressed_item
	_clear_press()
	if TooltipHandler.begin_equipment_drag(handler, item, event.position):
		get_viewport().set_input_as_handled()


func _on_chip_input(event: InputEvent, chip: Control) -> void:
	if not event is InputEventMouseButton: return
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return
	if event.button_index == MOUSE_BUTTON_LEFT:
		_clear_press()
		if event.pressed and is_instance_valid(chip) and chips.has(chip):
			var item: Item = chip.get_meta("item", null)
			if _can_drag(chip, item):
				_pressed_chip = chip
				_pressed_item = item
				_press_at = chip.get_global_transform_with_canvas() * event.position
				TooltipHandler.hide_equipment(chip)
	elif event.pressed:
		_clear_press()
		if _can_inspect():
			TooltipHandler.hide_equipment(chip)
			actor.input_event.emit(get_viewport(), event, 0)
	accept_event()
