extends Control

const HANDBOOK := preload("res://scenes/ui/journey_handbook.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const FOREST_NAVIGATION := preload("res://scenes/arena/forest_navigation_style.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
var chapter_index := 0

const SELL_SOUND := preload("res://assets/sfx/interface/sell.wav")
const ACTIONS := ["quick_deploy", "quick_recall", "quick_sell", "quick_unequip", "refresh_shop", "buy_xp", "start_battle", "pause"]
const TEXT := Color("f7f8ee")
const GOLD := Color("ffe0a2")
const MINT := Color("e1f3df")
const OUTLINE := Color("111b20")

@onready var arena: Arena = get_parent().get_parent() as Arena
var key_labels: Dictionary = {}
var status_label: Label
var status_panel: PanelContainer
var _status_error := false
var _notice_until := 0
var _compact_font: FontVariation
var help_button: Button
var help_expanded := false
var help_details: Array[CanvasItem] = []
var leader_status: Control
var morale_display: Control
var handbook: CanvasLayer

func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 30
	_compact_font = MapArt.map_font().duplicate()
	_compact_font.spacing_top = -2
	_compact_font.spacing_bottom = -2
	help_button = preload("res://scenes/ui/reading_button.gd").new()
	help_button.name = "HelpButton"
	help_button.focus_mode = Control.FOCUS_ALL
	help_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	help_button.add_theme_font_override("font", MapArt.map_font())
	help_button.add_theme_font_size_override("font_size", 16)
	help_button.position = Vector2(-304, 66)
	help_button.pressed.connect(func(): _set_help_expanded(not help_expanded))
	add_child(help_button)
	help_button.size = Vector2(272, 36)
	_build_status_hint()
	handbook = HANDBOOK.new()
	handbook.name = "JourneyHandbook"
	add_child(handbook)
	key_labels = handbook.key_labels
	handbook.closed.connect(func(): help_expanded = false)
	_build_leader_status()
	apply_chapter(arena.chapter_index)
	GameSettings.settings_changed.connect(_update_keys)
	GameLocale.language_changed.connect(_update_keys.unbind(1))
	_update_keys()
	_set_help_expanded(false)
	_update_status_visibility()
	_bind_battle_status.call_deferred()

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index, 0, 2)
	leader_status.set_battle_shop_style(chapter_index)
	morale_display.chapter_index = chapter_index
	var p := GRAVEYARD.SIDEBAR if chapter_index == 2 else STONE.sidebar_palette(chapter_index)
	FOREST_NAVIGATION.button(help_button, "book", chapter_index)
	help_button.add_theme_constant_override("outline_size", 0)
	help_button.add_theme_constant_override("shadow_offset_x", 0)
	help_button.add_theme_constant_override("shadow_offset_y", 0)
	var hint_style := STONE.face(p.paper, p.edge, 1)
	hint_style.content_margin_left = 10
	hint_style.content_margin_right = 10
	hint_style.content_margin_top = 3
	hint_style.content_margin_bottom = 3
	status_panel.add_theme_stylebox_override("panel", hint_style)
	_set_status(status_label.text, _status_error)

func _build_status_hint() -> void:
	status_panel = PanelContainer.new()
	status_panel.name = "StatusHint"
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.position = Vector2(420, 86 - position.y)
	status_panel.size = Vector2(204, 32)
	status_panel.hide()
	add_child(status_panel)
	status_label = Label.new()
	status_label.name = "Status"
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.clip_text = true
	status_label.add_theme_font_override("font", preload("res://scenes/ui/pixel_style.gd").font())
	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_constant_override("outline_size", 0)
	status_label.add_theme_constant_override("shadow_offset_x", 0)
	status_label.add_theme_constant_override("shadow_offset_y", 0)
	status_panel.add_child(status_label)
	preload("res://scenes/ui/localized_layout.gd").bind(status_label, Vector2(184, 26), 16)

func _set_status(text: String, error := false) -> void:
	_status_error = error
	status_label.text = text
	status_label.add_theme_color_override("font_color", STONE.palette(chapter_index).warning if error else STONE.sidebar_palette(chapter_index).ink)
	status_panel.visible = not text.is_empty() and arena.unit_spawner.game_state.current_phase != GameState.Phase.BATTLE_FINISH


func _build_leader_status() -> void:
	leader_status = preload("res://scenes/arena/leader_status_panel.gd").new()
	leader_status.name = "LeaderStatus"
	leader_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Child _ready runs before Arena's @onready references are assigned.
	var shop_layout := arena.get_node("UI/CardShop/VBoxContainer") as VBoxContainer
	shop_layout.add_child(leader_status)
	shop_layout.move_child(leader_status, shop_layout.get_node("Actions").get_index() + 1)
	var cards := shop_layout.get_node("ShopCards") as VBoxContainer
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for card: Control in cards.get_children():
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var morale_panel: Panel = arena.get_node("UI/BattleHeader").morale_panel
	morale_display = preload("res://scenes/arena/battle_morale_meter.gd").new()
	morale_display.name = "MoraleMeter"
	morale_panel.add_child(morale_display)
	morale_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _update_status_visibility() -> void:
	var phase: GameState.Phase = arena.get_node("UnitSpawner").game_state.current_phase
	status_panel.visible = phase != GameState.Phase.BATTLE_FINISH and not status_label.text.is_empty()
	# Experience belongs to the shop. The two board indicators yield to results.
	leader_status.show()
	var header = arena.get_node("UI/BattleHeader")
	var show_indicators: bool = not arena.get_node("BattleReward").visible
	header.morale_panel.visible = show_indicators
	header.formation_badge.visible = show_indicators

func _bind_battle_status() -> void:
	arena.get_node("UnitSpawner").game_state.changed.connect(_update_status_visibility)
	arena.battle_reward.visibility_changed.connect(_update_status_visibility)
	_update_status_visibility()

func _position_help_card() -> void:
	if is_instance_valid(handbook): handbook._resize()

func _set_help_expanded(expanded: bool) -> void:
	help_expanded = expanded
	if expanded:
		if is_instance_valid(arena.traits.hover_details):
			arena.traits.hover_details.dismiss()
		arena.get_node("UI/CombatStatisticsPanel").metric_menu.hide()
		handbook.open(-1, help_button)
	else:
		handbook.close()
	help_button.text = GameLocale.text("远征手册")
	help_button.tooltip_text = GameLocale.text("查看远征规则与当前键位")

func _update_keys() -> void:
	help_button.text = GameLocale.text("远征手册")
	help_button.tooltip_text = GameLocale.text("查看远征规则与当前键位")
	for action: String in key_labels:
		key_labels[action].text = GameSettings.key_text(action)
	_update_status_visibility()

func _process(_delta: float) -> void:
	if arena.unit_spawner.game_state.current_phase == GameState.Phase.BATTLE_FINISH:
		_set_status("")
		return
	if Time.get_ticks_msec() < _notice_until:
		return
	_set_status("")

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var xp_button: XPButton = arena.card_shop.get_node("VBoxContainer/Actions/XPButton")
	if not event.is_action_pressed("buy_xp"):
		xp_button.cancel_shortcut()
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed:
		xp_button.cancel_shortcut()
		return
	if get_tree().paused or not is_visible_in_tree() or arena.battle_reward.visible or (is_instance_valid(arena.evolution_panel) and arena.evolution_panel.visible):
		xp_button.cancel_shortcut()
		return
	for action: String in ACTIONS:
		if action == "pause" or not event.is_action_pressed(action):
			continue
		get_viewport().set_input_as_handled()
		if (action == "quick_unequip" and ItemHandler.equipment_locked()) or (action not in ["refresh_shop", "start_battle", "quick_unequip"] and ItemHandler.preparation_locked()):
			xp_button.cancel_shortcut()
			_notice("当前无法调整编队、装备或购买经验")
			return
		if get_tree().get_first_node_in_group("dragging"):
			xp_button.cancel_shortcut()
			_notice("物品移动中，快捷键暂不可用")
			return
		match action:
			"quick_unequip":
				var unit := _hovered_unit()
				if unit: _unequip(unit)
			"quick_sell":
				var unit := _hovered_unit()
				if unit:
					arena.farewell_button.request_farewell(unit)
			"quick_deploy", "quick_recall":
				var unit := _hovered_unit()
				if unit:
					_reposition(unit, action == "quick_deploy")
			"refresh_shop":
				_press(arena.card_shop.get_node("VBoxContainer/Actions/RerollButton"), "金币不足，刷新需要%d金" % preload("res://custom_nodes/recruit_service.gd").reroll_price())
			"buy_xp":
				if xp_button.disabled:
					xp_button.cancel_shortcut()
					if preload("res://custom_nodes/blessing_population.gd").available():
						_notice("金币不足，扩充人口需要80金币。")
					else:
						_notice("等级已满" if PlayerStats.is_max_level() else "金币不足，经验需要4金")
				else:
					xp_button.purchase_from_shortcut()
			"start_battle":
				_press(arena.get_node("UI/StartBattleButton"), "请先完成合法上阵")
		return

func _unequip(unit: Unit) -> void:
	if not _valid_unit(unit) or not _grid_for(unit): return
	var count := unit.item_handler.equipped_items.size()
	if count == 0:
		_notice("%s没有穿戴装备" % unit.stats.name, false)
	elif unit.item_handler.unequip_all():
		UISounds.play(&"equip")
		_notice("已卸下%s的%d件装备" % [unit.stats.name,count], false)
	else:
		_notice(unit.item_handler.last_error)

func _press(button: Button, error: String) -> void:
	if button.disabled:
		_notice(error)
	else:
		button.pressed.emit()

func _hovered_unit(pointer := Vector2.INF) -> Unit:
	if not is_instance_valid(arena.arena_unit_grid) or get_tree().get_first_node_in_group("dragging"):
		return null
	var control := get_viewport().gui_get_hovered_control()
	if control and control.mouse_filter == Control.MOUSE_FILTER_STOP and (pointer == Vector2.INF or Rect2(Vector2.ZERO, control.size).has_point(control.get_global_transform_with_canvas().affine_inverse() * pointer)):
		# An equipped badge belongs to its animal, unlike menus and shop cards.
		# Keep shortcuts usable on the badge while retaining ownership/phase locks.
		var owner_ref := control.get_meta("equipment_unit", null) as WeakRef
		var owner_unit := owner_ref.get_ref() as Unit if owner_ref else null
		return owner_unit if _valid_unit(owner_unit) and _grid_for(owner_unit) else null
	var cursor := arena.get_global_mouse_position() if pointer == Vector2.INF else arena.get_canvas_transform().affine_inverse() * pointer
	var closest: Unit
	var distance := INF
	for grid: UnitGrid in [arena.arena_unit_grid, arena.bench_unit_grid]:
		for candidate in grid.units.values():
			var unit := candidate as Unit
			if not _valid_unit(unit):
				continue
			var collider := unit.get_node("CollisionShape2D") as CollisionShape2D
			var shape := collider.shape as RectangleShape2D
			if not shape or not Rect2(-shape.size / 2.0, shape.size).has_point(collider.to_local(cursor)):
				continue
			var squared := collider.global_position.distance_squared_to(cursor)
			if squared < distance:
				closest = unit
				distance = squared
	return closest

func _valid_unit(unit: Unit) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.is_visible_in_tree() and unit.is_in_group("units") and unit.stats and unit.stats.team == UnitStats.Team.PLAYER

func _grid_for(unit: Unit) -> UnitGrid:
	for grid: UnitGrid in [arena.arena_unit_grid, arena.bench_unit_grid]:
		if grid.units.values().has(unit):
			return grid
	return null

func _sale_error(unit: Unit) -> String:
	if is_instance_valid(unit) and not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("sell", unit.stats.get_unit_id()): return "请先完成当前教学操作"
	if ItemHandler.preparation_locked():
		return "战斗或牌局中无法送别"
	if not _valid_unit(unit) or not _grid_for(unit):
		return "无法送别这位伙伴"
	if arena.unit_spawner.game_state.current_phase == GameState.Phase.BATTLE_FINISH:
		return "请先完成战斗结算"
	if _grid_for(unit) == arena.arena_unit_grid and arena.unit_spawner.game_state.is_battling():
		return "战斗中的伙伴无法送别"
	return ""

func _sell(unit: Unit) -> bool:
	var error := _sale_error(unit)
	if not error.is_empty():
		_notice(error)
		return false
	var value := unit.stats.get_gold_value()
	var unit_name := unit.stats.name
	if not arena.item_handler.return_items_from_unit(unit):
		_notice(arena.item_handler.last_error)
		return false
	var grid := _grid_for(unit)
	grid.remove_unit(grid.units.find_key(unit))
	unit.remove_from_group("units")
	unit.drag_and_drop.enabled = false
	unit.queue_free()
	preload("res://custom_nodes/recruit_inventory.gd").return_copies(unit.stats.get_unit_id(), unit.stats.tier)
	arena.capture_party()
	PlayerStats.gold += value
	UISounds.play_stream(SELL_SOUND)
	_notice(GameLocale.format("已送别%s · +%d金", [GameLocale.text(unit_name), value]), false)
	return true

func _reposition(unit: Unit, deploy: bool) -> void:
	if ItemHandler.equipment_locked() or not _valid_unit(unit) or arena.unit_spawner.game_state.current_phase != GameState.Phase.PREPARATION:
		_notice("准备阶段才能上阵或撤回")
		return
	var source := _grid_for(unit)
	if not source:
		return
	var destination: PlayArea = arena.game_area if deploy else arena.get_node("Bench")
	if source == destination.unit_grid:
		return
	if deploy and arena.arena_unit_grid.get_all_units().size() >= PlayerStats.get_population_limit():
		_notice("已达到上阵人数上限")
		return
	var tile := destination.unit_grid.get_first_empty_tile()
	if tile == Vector2i(-1, -1):
		_notice("战场已满" if deploy else "备战席已满")
		return
	source.remove_unit(source.units.find_key(unit))
	arena.unit_mover._move_unit(unit, destination, tile)
	UISounds.play_stream(arena.unit_mover.unit_place_sound)

func _notice(text: String, error := true) -> void:
	if error: UISounds.play(&"error")
	_set_status(text, error)
	_notice_until = Time.get_ticks_msec() + 1800

func _label(node_name: String, text: String, at: Vector2, dimensions: Vector2, color := TEXT, font_size := 14) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _compact_font)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.16, 0.09, 0.8))
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.text = text
	label.position = at
	add_child(label)
	label.size = dimensions
	preload("res://scenes/ui/localized_layout.gd").bind(label, dimensions, 16)
	return label
