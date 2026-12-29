extends Node
## Scale the board and bench together while keeping their existing world grid.
const MOTION := preload("res://scenes/ui/ui_motion.gd")
const ART := preload("res://scenes/arena/pixel_battle_art.gd")
const DRAWER_RAIL := preload("res://scenes/arena/forest_drawer_rail.gd")
const BACKDROP := preload("res://scenes/arena/battlefield_backdrop.gd")
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")
const FOREST_BALANCE := preload("res://scenes/arena/forest_combat_balance_art.gd")
const LEAF_SIDEBAR := preload("res://scenes/arena/forest_leaf_sidebar_style.gd")
const DISPLAY_CELL_SIZE := 80.0
const BOARD_BENCH_GAP := 10.0
# Keep constant breathing room under the stone lip as the lineup changes.
const BENCH_BOTTOM_MARGIN := 17.0
const HUD_GAP := 6.0
const EQUIPMENT_FRAME_GAP := 8.5
const STORAGE_SCREEN_PITCH := 56.0
const DRAWER_LABELS := ["族群", "战报", "招募"]
const OPEN_DRAWER := ["展开族群", "展开战报", "动物招募"]
const CLOSE_DRAWER := ["收起族群", "收起战报", "收起招募"]
const SHOP := 2
const SHOP_WIDTH := 196
const BATTLE_SHOP_WIDTH := 204
const SHOP_RISE := 44.0
const DRAWER_SLIDE_TIME := 0.16
const LEFT_DRAWER_GAP := 2.0

var arena: Arena
var _owns_canvas := false
var _canvas_view := Transform2D.IDENTITY
var _panels: Array[Control] = []
var _tabs: Array[DRAWER_RAIL] = []
var _drawers_open := [true, true, true]
var _drawer_tweens: Array[Tween] = [null, null, null]
var _drawer_positions: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _side_handles_styled := [false, false, false]
var _drawer_chapter := -1
var _tutorial := false

func _ready() -> void:
	arena = get_parent() as Arena
	_tutorial = arena.get_meta("battle_tutorial", false)
	_panels = [arena.traits, arena.get_node("UI/CombatStatisticsPanel"), arena.card_shop]
	for panel in _panels: panel.set_meta("edge_drawer", true)
	# Apply the chapter's pixel finish to the painted parts, never a screen pass.
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://scenes/arena/battle_surface.gdshader")
	for panel in _panels: panel.material = finish
	for surface: CanvasItem in [arena.item_bench, arena.battle_header.profile_panel,
			arena.battle_header.formation_badge, arena.get_node("UI/StartBattleButton")]:
		surface.material = finish
	if not _tutorial:
		for index in _panels.size():
			var tab := DRAWER_RAIL.new()
			tab.name = ["TraitsDrawer", "ReportDrawer", "ShopDrawer"][index]
			tab.set_meta("pixel_ui", true)
			tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			tab.add_theme_font_override("font", preload("res://scenes/ui/pixel_style.gd").font())
			tab.add_theme_font_size_override("font_size", 16)
			arena.get_node("UI").add_child(tab)
			tab.pressed.connect(_toggle_drawer.bind(index))
			_tabs.append(tab)
			_panels[index].hide()
		_update_drawer_tabs()
	GameLocale.language_changed.connect(func(_language: String):
		_update_drawer_tabs()
		_refresh())
	get_viewport().size_changed.connect(_on_viewport_resized)
	arena.unit_spawner.game_state.changed.connect(_on_phase_changed)
	arena.visibility_changed.connect(_refresh)
	arena.get_node("UI/BlessingManagement").pending_panel.visibility_changed.connect(_layout_journey_row)
	_refresh.call_deferred()

func prepare_report(room: Room) -> void:
	if _tutorial: return
	var first: Dictionary = {}
	var formation: Dictionary = {}
	var previous: Dictionary = {}
	if room and room.type == Room.Type.BOSS and room.battle_retry_count > 0 and room.pending_defeat.is_empty() and not room.battle_history.is_empty():
		previous = room.battle_history.back()
		first = previous.get("first", {})
		formation = previous.get("formation", {})
	_panels[1].show_last_loss(first, formation, previous)
	_drawers_open[1] = not first.is_empty() or not formation.is_empty()
	_refresh()

func _on_phase_changed() -> void:
	if not _tutorial and arena.unit_spawner.game_state.current_phase == GameState.Phase.BATTLE:
		_panels[1].show_last_loss({})
		_drawers_open[1] = true
	_refresh()

func _exit_tree() -> void:
	_release_canvas()

func _on_viewport_resized() -> void:
	# Cancel first so a drag cannot restore a point from the old canvas.
	if is_instance_valid(arena) and arena.is_visible_in_tree():
		for dragged in get_tree().get_nodes_in_group("dragging"):
			if dragged.is_in_group("equipment_drag"):
				dragged.cancel()
			elif arena.is_ancestor_of(dragged):
				var drag := dragged.get_node_or_null("DragAndDrop")
				if drag and drag.dragging: drag._cancel_dragging()
	_refresh()

func _toggle_drawer(index: int) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	_drawers_open[index] = not _drawers_open[index]
	var panel := _panels[index]
	var return_focus: bool = not _drawers_open[index] and focus != null and (focus == panel or panel.is_ancestor_of(focus))
	if not _drawers_open[index]:
		if index == 0: arena.traits.hover_details.dismiss()
		if index == 1: panel.metric_menu.hide()
	_update_drawer_tabs()
	_apply_drawer_position(index, not GameSettings.values.get("reduce_motion", false))
	if return_focus:
		_tabs[index].grab_focus()

func _style_drawer_tab(tab: Button) -> void:
	tab.remove_theme_stylebox_override("hover_pressed")
	tab.remove_theme_color_override("font_hover_pressed_color")
	ART.button(tab, arena.chapter_index)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("f4eee0")
	focus.set_border_width_all(1)
	tab.add_theme_stylebox_override("focus", focus)

func _uses_side_handle(index: int) -> bool:
	return index != SHOP or arena.card_shop.uses_battle_list()

func _update_drawer_tabs() -> void:
	for index in _tabs.size():
		var tab := _tabs[index]
		var opened: bool = _drawers_open[index]
		var side_handle := _uses_side_handle(index)
		var is_shop := index == SHOP
		if _drawer_chapter != arena.chapter_index or _side_handles_styled[index] != side_handle:
			var outward := -1 if is_shop else 1
			tab.set_rail_side(outward if side_handle else 0, arena.chapter_index)
			if not side_handle:
				_style_drawer_tab(tab)
			_side_handles_styled[index] = side_handle
		if side_handle:
			tab.set_expanded(opened)
			tab.tooltip_text = GameLocale.text(CLOSE_DRAWER[index] if opened else OPEN_DRAWER[index])
		else:
			var caption := GameLocale.text(DRAWER_LABELS[index])
			if is_shop:
				tab.text = caption + "  >" if opened else "<  " + caption
			else:
				tab.text = "<  " + caption if opened else caption + "  >"
			tab.tooltip_text = ""
		tab.accessibility_name = tab.tooltip_text
	_drawer_chapter = arena.chapter_index

func _apply_drawer_position(index: int, animate := false) -> void:
	var tween := _drawer_tweens[index]
	if tween and tween.is_valid(): tween.kill()
	var panel := _panels[index]
	var target := _drawer_positions[index]
	var panel_width := panel.size.x * panel.scale.x
	var expanded: bool = _drawers_open[index]
	if not expanded:
		target.x = get_viewport().get_visible_rect().size.x if index == SHOP else -panel_width
	var handle: Button
	var handle_target := Vector2.ZERO
	if _uses_side_handle(index):
		handle = _tabs[index]
		var edge := -handle.size.x if index == SHOP else panel_width
		if expanded:
			edge += 1.0 if index == SHOP else -4.0
		handle_target = target + Vector2(edge, 0.0)
	if expanded: panel.show()
	if not animate:
		panel.position = target
		panel.visible = expanded
		if handle: handle.position = handle_target
		return
	tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_drawer_tweens[index] = tween
	tween.tween_property(panel, "position", target, DRAWER_SLIDE_TIME)
	if handle: tween.parallel().tween_property(handle, "position", handle_target, DRAWER_SLIDE_TIME)
	if not expanded: tween.tween_callback(panel.hide)

func _place_button(button: Control, at: Vector2, dimensions: Vector2) -> void:
	button.size = dimensions
	MOTION.set_rest_scale(button, Vector2.ONE)
	button.position = at

func _release_canvas() -> void:
	var viewport := get_viewport()
	if _owns_canvas and viewport and viewport.get_camera_2d() == null and viewport.canvas_transform == _canvas_view:
		viewport.canvas_transform = Transform2D.IDENTITY
	_owns_canvas = false

func _refresh() -> void:
	if not is_instance_valid(arena) or not arena.is_node_ready(): return
	if not arena.is_visible_in_tree():
		_release_canvas()
		return
	var view := get_viewport().get_visible_rect().size
	var cell := Arena.CELL_SIZE.x
	var world_board := cell * Vector2(BOARD.COLUMNS, BOARD.ROWS)
	var world_bench := cell * float(BOARD.BENCH_BOUNDS.size.x)
	var footprint_height := world_board.y + cell + 2.0 * BACKDROP.FRAME_RIM
	var header = arena.battle_header
	var hud_height: float = header.formation_badge.size.y + HUD_GAP * 2
	# Keep the full tutorial circle visible below a piece on the bench.
	var bench_gap := 5.0 if _tutorial else BOARD_BENCH_GAP
	# Keep the board and reserve on the same canvas. Split any surplus height
	# between their two ends instead of leaving it all above the indicators.
	var bottom_margin := BENCH_BOTTOM_MARGIN + floorf(maxf(0.0, view.y - 720.0) * 0.5)
	var board_space := view.y - hud_height - bench_gap - bottom_margin
	var zoom := minf(DISPLAY_CELL_SIZE / cell, minf(board_space / footprint_height, (view.x - 160) / world_bench))
	zoom = maxf(0.25, zoom)
	var board_size := world_board * zoom
	var rim := BACKDROP.FRAME_RIM * zoom
	var bench_at := Vector2((view.x - world_bench * zoom) * 0.5, view.y - cell * zoom - bottom_margin)
	var board_at := Vector2((view.x - board_size.x) * 0.5, bench_at.y - bench_gap - rim - board_size.y)
	var board := Rect2(board_at, board_size)
	var board_frame := board.grow(rim)
	_canvas_view = Transform2D(0.0, Vector2.ONE * zoom, 0.0, board_at - arena.game_area.global_position * zoom)
	get_viewport().canvas_transform = _canvas_view
	_owns_canvas = true
	var inverse := _canvas_view.affine_inverse()

	var bench := arena.unit_spawner.bench
	bench.position = arena.to_local(inverse * bench_at)
	var storage := arena.item_bench
	var storage_rect: Rect2 = storage.CONTENT_RECT
	var storage_screen_scale := minf(STORAGE_SCREEN_PITCH / storage.SLOT_PITCH, board.size.y / storage_rect.size.y)
	var storage_scale := storage_screen_scale / zoom
	var storage_at := Vector2(board_frame.end.x + EQUIPMENT_FRAME_GAP, board.get_center().y - storage_rect.size.y * storage_screen_scale * 0.5)
	storage.scale = Vector2.ONE * storage_scale
	storage.position = arena.to_local(inverse * storage_at) - storage_rect.position * storage_scale
	storage._update_contents()

	var ground = arena.get_node("BattlefieldBackdrop")
	ground.board_rect.position = arena.game_area.position
	ground.bench_origin = bench.position
	ground.queue_redraw()
	# The receipt draws in viewport coordinates, independent from board zoom.
	arena.battle_reward.scale = Vector2.ONE / zoom
	arena.battle_reward.position = arena.to_local(inverse * Vector2.ZERO)

	_layout_header(view, board, board_frame)
	_layout_drawers(view, bench_at.y, board_frame)
	_layout_controls(view, board, bench_at, bottom_margin)
	arena.get_node("UI/BlessingManagement").refresh_layout()

func _layout_header(view: Vector2, board: Rect2, board_frame: Rect2) -> void:
	var header = arena.battle_header
	header.position = Vector2.ZERO
	var banner: Control = header.formation_badge
	header.map_button.position = Vector2(view.x - 152, 5)
	header.menu_button.position = Vector2(view.x - 76, 5)
	var morale: Control = header.morale_panel
	var power: Control = header.power_preview
	var center := board.get_center().x
	var spacing := board.size.x / BOARD.COLUMNS * 2.5
	# During combat the comparison disappears, so center the two remaining signs.
	var preparing := arena.unit_spawner.game_state.current_phase == GameState.Phase.PREPARATION
	var row_bottom := floorf(board_frame.position.y) - (0.0 if preparing else HUD_GAP)
	var first := center if preparing else center - spacing * 0.5
	var second := center + spacing if preparing else center + spacing * 0.5
	banner.position = Vector2(roundf(first - banner.size.x * 0.5), row_bottom - banner.size.y)
	power.size = FOREST_BALANCE.FOOTPRINT
	power.position = Vector2(roundf(center - spacing - power.size.x * 0.5), row_bottom - power.size.y)
	morale.position = Vector2(roundf(second - morale.size.x * 0.5), row_bottom - morale.size.y)
	power.queue_redraw()

func _layout_drawers(view: Vector2, bench_top: float, board_frame: Rect2) -> void:
	var left_handles := not _tutorial
	var tab_height := 30.0 if not _tutorial else 0.0
	var battle_shop := arena.card_shop.uses_battle_list()
	var shop_width := BATTLE_SHOP_WIDTH if battle_shop else SHOP_WIDTH
	var navigation_bottom := maxf(
		arena.battle_header.map_button.get_rect().end.y,
		arena.battle_header.menu_button.get_rect().end.y
	)
	var navigation_clearance := navigation_bottom + HUD_GAP
	var top := 70.0 if left_handles else 78.0
	if battle_shop:
		# The drawers share a top edge while the shop's bottom follows the board.
		top = maxf(top, ceilf(navigation_clearance))
	var shop_top := top if battle_shop else maxf(top + tab_height - SHOP_RISE, navigation_clearance + tab_height)
	var shop_bottom := board_frame.end.y if battle_shop else bench_top - 8
	# Give the heading room above the visible species rows.
	var split := roundf(lerpf(top, bench_top, 0.46 if left_handles else 0.43) + 15.0)
	var traits_bottom := split - 6.0
	var report_top := traits_bottom + LEFT_DRAWER_GAP
	_drawer_positions[0] = Vector2(0, top)
	var report_inset := preload("res://scenes/ui/journey_spotlight.gd").VIEW_MARGIN if _tutorial else 0
	_drawer_positions[1] = Vector2(report_inset, report_top)
	_drawer_positions[SHOP] = Vector2(view.x - shop_width, shop_top)
	_update_drawer_tabs()
	for index in _panels.size():
		var panel := _panels[index]
		var bottom := traits_bottom if index == 0 else bench_top - 8
		if index == SHOP:
			bottom = shop_bottom
		panel.size = Vector2(shop_width if index == SHOP else LEAF_SIDEBAR.WIDTH, maxf(100, bottom - _drawer_positions[index].y))
		if index != SHOP:
			panel.layout_contents()
		panel.queue_redraw()
		if _tutorial:
			panel.position = _drawer_positions[index]
		else:
			var tab := _tabs[index]
			if _uses_side_handle(index):
				tab.size = Vector2(DRAWER_RAIL.WIDTH, panel.size.y)
			else:
				tab.size = Vector2(116 if GameLocale.uses_wide_layout() else 96, tab_height)
				tab.position = Vector2(view.x - tab.size.x if index == SHOP else 0, _drawer_positions[index].y - tab_height)
			_apply_drawer_position(index)

func _layout_controls(view: Vector2, board: Rect2, bench_at: Vector2, bottom_margin: float) -> void:
	var controls = arena.get_node("UI/BattleControls")
	controls.position = Vector2.ZERO
	var start := arena.get_node("UI/StartBattleButton") as Control
	start.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var start_dims := Vector2(floorf(clampf(bench_at.x - 12, 126, BATTLE_SHOP_WIDTH - 12)), 48)
	var start_y := roundf((bench_at.y + view.y - bottom_margin - start_dims.y) * 0.5)
	var start_x := view.x - roundf((arena.card_shop.size.x + start_dims.x) * 0.5)
	_place_button(start, Vector2(start_x, start_y), start_dims)
	var path_size := Vector2(start_dims.x, 44.0)
	var path_y := roundf(start_y + (start_dims.y - path_size.y) * 0.5)
	var path_x := roundf((arena.traits.size.x - path_size.x) * 0.5)
	_place_button(arena.farewell_button, Vector2(path_x, path_y), path_size)
	var map_button: Button = arena.battle_header.map_button
	var handbook_size := Vector2(192 if GameLocale.uses_wide_layout() else 120, map_button.size.y)
	_place_button(controls.help_button, map_button.position - Vector2(handbook_size.x + HUD_GAP, 0), handbook_size)
	_layout_journey_row()
	controls.status_panel.position = Vector2(board.end.x - 216, board.position.y + 18)
	controls._position_help_card.call_deferred()

func _layout_journey_row() -> void:
	if not arena.is_visible_in_tree() or not arena.is_node_ready(): return
	var header = arena.battle_header
	var pending: Control = arena.get_node("UI/BlessingManagement").pending_panel
	var left: float = header.profile_panel.get_rect().end.x + HUD_GAP
	if pending.visible: left += pending.size.x + HUD_GAP
	var handbook: Control = arena.get_node("UI/BattleControls").help_button
	header.layout_journey_row(left, handbook.position.x - HUD_GAP)

