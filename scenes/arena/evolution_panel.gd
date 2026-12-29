extends CanvasLayer
## Choosing is deliberately separate from merging. Each marker belongs to a
## specific board or bench instance, even if two copies have the same species.
const SERVICE := preload("res://custom_nodes/evolution_service.gd")
const STYLE := preload("res://scenes/ui/evolution_style.gd")
const PIXEL := preload("res://scenes/ui/pixel_style.gd")
const CARD := preload("res://scenes/arena/evolution_card.gd")
const LESSON := preload("res://custom_nodes/battle_tutorial_rules.gd")
const FIELD := preload("res://scenes/arena/battlefield_layout.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const MODAL_SIZE := Vector2(824, 534)

var arena
var _card: Panel
var _title: Label
var _identity: Label
var _hint: Label
var _branches: Array[Button] = []
var _selected_branch := -1
var _selected_unit: Unit
var _confirm: Button
var _close_button: Button
var _markers := {}
var _queued := false
var _owns_pause := false

func setup(owner_arena: Node2D) -> void:
	arena = owner_arena
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	_build()
	apply_chapter()
	PlayerStats.evolutions_changed.connect(_queue_refresh)
	GameLocale.language_changed.connect(_queue_refresh.unbind(1))
	arena.visibility_changed.connect(_queue_refresh)
	arena.unit_spawner.game_state.changed.connect(_queue_refresh)
	arena.arena_unit_grid.unit_grid_changed.connect(_queue_refresh)
	arena.bench_unit_grid.unit_grid_changed.connect(_queue_refresh)
	_refresh()

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color("141c2eb0")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = Panel.new()
	_card.name = "EvolutionOptions"
	_card.process_mode = Node.PROCESS_MODE_DISABLED
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shade.add_child(_card)
	_card.size = MODAL_SIZE
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_title = _label("Heading", Rect2(30, 19, 764, 42), 32)
	_identity = _label("Subject", Rect2(30, 62, 764, 26), 16)
	_identity.add_theme_color_override("font_color", STYLE.MUTED)
	for branch in 2:
		var card := CARD.new()
		card.name = "Branch%d" % branch
		_card.add_child(card)
		card.position = Vector2(24 + branch * 396, 94)
		card.pressed.connect(_select.bind(branch))
		_branches.append(card)
	_hint = _label("Commitment", Rect2(20, 440, 784, 24), 16)
	_close_button = _button("Later", Vector2(170, 471), STYLE.SURFACE, _close)
	_confirm = _button("ConfirmEvolution", Vector2(422, 471), STYLE.ACCENT, _apply)

func _label(key: String, bounds: Rect2, pixels: int) -> Label:
	var label := Label.new()
	label.name = key
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = bounds.position
	label.size = bounds.size
	label.add_theme_font_override("font", PIXEL.font())
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", STYLE.TEXT)
	_card.add_child(label)
	return label

func _button(key: String, at: Vector2, fill: Color, callback: Callable) -> Button:
	var button := Button.new()
	button.name = key
	STYLE.button(button, fill)
	button.position = at
	button.size = Vector2(232, 42)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	_card.add_child(button)
	return button

func apply_chapter() -> void:
	var tone: Color = STONE.palette(arena.chapter_index).header
	_card.add_theme_stylebox_override("panel", STYLE.relief(Color("394f66").lerp(tone, .12), STYLE.FRAME, 6))
	_queue_refresh()

func _can_edit() -> bool:
	return (
		is_instance_valid(arena) and arena.is_visible_in_tree() and not arena.is_queued_for_deletion()
		and not arena.get_meta("event_reward_review", false)
		and not PlayerStats.run_finished and not ItemHandler.equipment_locked() and not arena.battle_reward.visible
		and (not LESSON.active() or LESSON.step() == "evolution")
	)

func _resolve(unit: Unit) -> String:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_in_group("units"): return ""
	if not SERVICE.can_evolve(unit.stats): return ""
	if LESSON.active() and unit.stats.get_unit_id() != "orange_cat": return ""
	for grid: UnitGrid in [arena.arena_unit_grid, arena.bench_unit_grid]:
		var cell: Variant = grid.units.find_key(unit)
		if cell == null: continue
		if grid == arena.arena_unit_grid:
			# During battle, deployed units are represented by separate combat actors.
			if arena.unit_spawner.game_state.is_battling(): return ""
			return GameLocale.format("上阵 %d-%d", [cell.y - FIELD.PLAYER_FIRST_ROW + 1, cell.x + 1])
		return GameLocale.format("备战席 %d", [cell.x + 1])
	return ""

func marker_for(unit: Unit) -> Control:
	if not is_instance_valid(unit): return null
	if not is_instance_valid(_markers.get(unit.get_instance_id())): return null
	return _markers.get(unit.get_instance_id()) as Control

func _mark(unit: Unit) -> void:
	var marker := marker_for(unit) as Button
	if not marker:
		marker = Button.new()
		marker.name = "EvolutionMarker"
		marker.z_index = 3
		marker.set_meta("pixel_ui", true)
		marker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		marker.icon = STYLE.stamp("evolve", 2)
		marker.expand_icon = true
		marker.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		marker.focus_mode = Control.FOCUS_NONE
		marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for state in ["normal", "hover", "pressed"]:
			var frame := StyleBoxFlat.new()
			frame.bg_color = STYLE.FRAME if state == "normal" else Color("834726")
			frame.set_border_width_all(1)
			frame.border_color = Color("ffde8a") if state == "normal" else Color("fff7cb")
			frame.set_corner_radius_all(6)
			frame.anti_aliasing = false
			frame.set_content_margin_all(1)
			marker.add_theme_stylebox_override(state, frame)
			marker.add_theme_color_override("icon_%s_color" % state, Color.WHITE if state == "normal" else Color(1.25, 1.25, 1.25))
		marker.pressed.connect(_open.bind(unit))
		unit.add_child(marker)
		_markers[unit.get_instance_id()] = marker
	marker.size = Vector2(18, 18)
	# Top left, away from the stars, equipment and the drag hit at cell center.
	marker.position = Vector2(unit.get_node("CollisionShape2D").position.x - 35, 0)
	marker.tooltip_text = GameLocale.text("可进化") + " · " + GameLocale.text(unit.stats.name)
	marker.accessibility_name = marker.tooltip_text

func _queue_refresh() -> void:
	if is_inside_tree() and not is_queued_for_deletion() and not _queued:
		_queued = true
		_refresh.call_deferred()

func _refresh() -> void:
	_queued = false
	if not is_inside_tree() or not is_instance_valid(arena) or arena.is_queued_for_deletion(): return
	var active := {}
	if _can_edit():
		for grid: UnitGrid in [arena.arena_unit_grid, arena.bench_unit_grid]:
			for unit in grid.get_all_units():
				if not SERVICE.can_evolve(unit.stats) or _resolve(unit).is_empty(): continue
				_mark(unit)
				active[unit.get_instance_id()] = true
	for key in _markers.keys():
		if active.has(key): continue
		if is_instance_valid(_markers[key]):
			_markers[key].hide()
			_markers[key].queue_free()
		_markers.erase(key)
	if not visible: return
	if not is_instance_valid(_selected_unit) or not active.has(_selected_unit.get_instance_id()):
		_close()
		return
	_present()

func _open(unit: Unit) -> void:
	if visible or not _can_edit() or get_tree().paused or get_tree().get_first_node_in_group("dragging"): return
	if _resolve(unit).is_empty(): return
	_selected_unit = unit
	_selected_branch = -1
	arena.traits.hover_details.dismiss()
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()
	_owns_pause = true
	get_tree().paused = true
	_card.process_mode = Node.PROCESS_MODE_INHERIT
	_present()
	show()

func _present() -> void:
	var stats := _selected_unit.stats
	var paths := SERVICE.CATALOG.branches(stats.get_unit_id())
	_title.text = GameLocale.text("选择进化方向")
	_identity.text = "%s   ·   %s   ·   %s" % [GameLocale.text(stats.name), GameLocale.text("三星进化"), _resolve(_selected_unit)]
	_hint.text = GameLocale.text("进化后，本次远征中无法更改。")
	_close_button.text = GameLocale.text("稍后再选")
	_confirm.text = GameLocale.text("确认进化")
	var title_size := 32
	for path in paths:
		if PIXEL.font().get_string_size(path.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x > 352:
			title_size = 16
	for index in 2:
		_branches[index].present(stats, index, paths[index], title_size)
	_select(_selected_branch)

func _select(index: int) -> void:
	_selected_branch = index
	_confirm.disabled = index not in [0, 1]
	for i in _branches.size(): _branches[i].set_chosen(i == index)

func _apply() -> void:
	if not visible or _selected_branch not in [0, 1]: return
	if not _owns_pause or not _can_edit() or _resolve(_selected_unit).is_empty():
		_close()
		return
	arena.capture_party()
	var unit := _selected_unit
	if SERVICE.choose(unit.stats, _selected_branch, LESSON.active()):
		_close()
		unit.animations.play_upgrade_flash(3)
		UISounds.upgrade(3)
		_refresh()
	else:
		_hint.text = GameLocale.text("保存失败")

func _close() -> void:
	hide()
	_card.process_mode = Node.PROCESS_MODE_DISABLED
	_selected_branch = -1
	_selected_unit = null
	for card in _branches:
		card.release_focus()
	_release_pause()

func _release_pause() -> void:
	if not _owns_pause: return
	_owns_pause = false
	get_tree().paused = false

func _exit_tree() -> void:
	_release_pause()

func _input(event: InputEvent) -> void:
	if not visible: return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
