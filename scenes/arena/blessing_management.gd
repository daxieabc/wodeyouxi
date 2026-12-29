extends Control
## Blessings live on the reserve bench: choose an animal, cancel its nest, or sell a sprout.
const CULTIVATION := preload("res://custom_nodes/blessing_cultivation.gd")
const INVENTORY := preload("res://custom_nodes/recruit_inventory.gd")
const CASUALTY := preload("res://custom_nodes/casualty_rules.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const ReserveMarker := preload("res://scenes/arena/blessing_bench_marker.gd")
const MAX_SPROUT_VALUE := 6
const NEST_BATTLES := 3

var arena: Arena
var markers: Array[Node2D] = []
var nest_actions: Dictionary = {}
var pending_label: Label
var pending_panel: PanelContainer
var _refresh_queued := false
var _refreshing := false
var _restored := false

func setup(value: Arena) -> void:
	arena = value
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 90
	_create_pending_panel()
	arena.unit_spawner.game_state.changed.connect(_queue_refresh)
	# A defeat kept open for retry can settle after its phase has already changed.
	(arena.get_node("BattleHandler") as BattleHandler).battle_resolved.connect(_queue_refresh.unbind(2))
	arena.bench_unit_grid.unit_grid_changed.connect(_queue_refresh)
	arena.arena_unit_grid.unit_grid_changed.connect(_queue_refresh)
	PlayerStats.recruit_changed.connect(_queue_refresh)
	GameLocale.language_changed.connect(_queue_refresh.unbind(1))
	refresh_layout()

func _create_pending_panel() -> void:
	pending_panel = PanelContainer.new()
	pending_panel.name = "PendingSprouts"
	pending_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pending_panel.hide()
	var paper := STONE.face(Color("f1ecd8"), Color("7b8668"))
	paper.content_margin_left = 6
	paper.content_margin_right = 7
	paper.content_margin_top = 1
	paper.content_margin_bottom = 1
	pending_panel.add_theme_stylebox_override("panel", paper)
	add_child(pending_panel)
	var row := HBoxContainer.new()
	row.name = "Content"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	pending_panel.add_child(row)
	var seedling := TextureRect.new()
	seedling.texture = ReserveMarker.SMALL_SPROUT
	seedling.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seedling.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seedling.custom_minimum_size = Vector2(17, 16)
	seedling.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(seedling)
	pending_label = Label.new()
	pending_label.name = "PendingCount"
	pending_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pending_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pending_label.custom_minimum_size.x = 116
	pending_label.add_theme_font_override("font", preload("res://scenes/ui/pixel_typography.gd").NATIVE_COMPACT_FONT)
	pending_label.add_theme_font_size_override("font_size", 12)
	pending_label.add_theme_constant_override("line_spacing", 1)
	pending_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	STONE.mark_label(pending_label, Color("435747"))
	row.add_child(pending_label)

func refresh_layout() -> void:
	if not is_inside_tree() or not is_instance_valid(arena) or not arena.is_inside_tree() or not is_instance_valid(pending_panel): return
	# These controls are in the HUD canvas, while animals live in the scaled
	# battle canvas. Reposition only; resizing must not rebuild cultivation state.
	var viewport_to_local := get_global_transform_with_canvas().affine_inverse()
	var profile: Panel = arena.battle_header.profile_panel
	var profile_bounds := (viewport_to_local * profile.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, profile.size)
	pending_label.custom_minimum_size.y = 44 if GameLocale.uses_wide_layout() else 20
	pending_panel.size = Vector2(149, pending_label.custom_minimum_size.y + 2)
	pending_panel.position = Vector2(profile_bounds.end.x + 6.0, profile_bounds.get_center().y - pending_panel.size.y * 0.5).round()
	for action: Button in nest_actions.values():
		var reference: WeakRef = action.get_meta("nest_animal", null)
		var unit := reference.get_ref() as Unit if reference else null
		if not is_instance_valid(unit): continue
		var unit_to_local := viewport_to_local * unit.get_global_transform_with_canvas()
		action.position = unit_to_local * Vector2(43, -4)
		action.scale = unit_to_local.get_scale()

func _preparing() -> bool:
	return arena.unit_spawner.game_state.current_phase == GameState.Phase.PREPARATION

func _queue_refresh() -> void:
	# A move removes then adds a piece. Read the completed transaction next frame.
	if not is_inside_tree() or _refreshing or _refresh_queued or not _restored or is_queued_for_deletion(): return
	_refresh_queued = true
	refresh.call_deferred()

func refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree() or not is_instance_valid(arena) or not arena.is_inside_tree() or not _restored or _refreshing or is_queued_for_deletion() or arena.is_queued_for_deletion(): return
	_refreshing = true
	if _preparing():
		arena.capture_party()
		CULTIVATION.claim_pending()
	_sync_markers()
	for action: Button in nest_actions.values():
		remove_child(action)
		action.queue_free()
	nest_actions.clear()
	var data := CULTIVATION.state()
	if "warm_nest" in PlayerStats.blessings and int(data.used) < 2:
		for unit: Unit in arena.bench_unit_grid.get_all_units():
			if unit.stats.tier != 1 or unit.stats.gold_cost < 1 or unit.stats.gold_cost > 3: continue
			var party_id := CASUALTY.ensure_party_id(unit)
			var action := _button(_begin_nest.bind(party_id))
			action.name = "NestAction"
			action.set_meta("nest_animal", weakref(unit))
			action.size = Vector2(20, 20)
			action.icon = ReserveMarker.WARM_NEST
			action.expand_icon = true
			action.add_theme_color_override("icon_disabled_color", Color(0.68, 0.68, 0.63, 0.90))
			action.tooltip_text = GameLocale.format("育成 %s · 预留2只库存", [GameLocale.text(unit.stats.name)]) + "\n" + GameLocale.format("暖巢育成 · 本局已使用 %d / 2 次", [data.used])
			action.accessibility_name = action.tooltip_text
			action.disabled = not _preparing() or INVENTORY.remaining(unit.stats.get_unit_id()) < 2
			add_child(action)
			nest_actions[party_id] = action
	var pending := 0
	for sprout: Dictionary in data.sprouts:
		if sprout.tile == CULTIVATION.EMPTY: pending += 1
	pending_label.text = GameLocale.format("%d 株幼苗等待入席", [pending]) if pending > 0 else ""
	pending_panel.visible = pending > 0
	refresh_layout()
	_refreshing = false

func _button(callback: Callable, transparent := false) -> Button:
	var action := preload("res://scenes/ui/reading_button.gd").new() as Button
	action.focus_mode = Control.FOCUS_NONE
	action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	action.mouse_filter = Control.MOUSE_FILTER_STOP
	for key in ["normal", "hover", "pressed", "disabled", "focus"]:
		var face: StyleBox = StyleBoxEmpty.new() if transparent else STONE.face(Color("b6b59c") if key == "hover" else Color("929b87"), Color("657061"), 1)
		action.add_theme_stylebox_override(key, face)
	action.disabled = not _preparing()
	action.pressed.connect(callback)
	return action

func restore_reservations() -> void:
	if "traveling_garden" in PlayerStats.blessings: CULTIVATION.initialize_on_choose("traveling_garden")
	CULTIVATION.claim_pending()
	_refreshing = true
	_sync_markers()
	_refreshing = false
	_restored = true

func _sync_markers() -> void:
	for marker: Node2D in markers:
		if is_instance_valid(marker):
			for tile: Vector2i in arena.bench_unit_grid.units:
				if arena.bench_unit_grid.units[tile] == marker: arena.bench_unit_grid.remove_unit(tile)
			marker.get_parent().remove_child(marker)
			marker.queue_free()
	markers.clear()
	var data := CULTIVATION.state()
	for record: Dictionary in data.nests + data.sprouts:
		var tile: Vector2i = record.tile
		if tile == CULTIVATION.EMPTY: continue
		var marker := ReserveMarker.new()
		marker.z_index = 2
		marker.nest = record.has("info")
		marker.interactive = _preparing() and not bool(record.get("ready", false))
		marker.progress_limit = NEST_BATTLES if marker.nest else MAX_SPROUT_VALUE - 1
		var progress := int(record.battles) if marker.nest else int(record.value) - 1
		marker.progress = clampi(progress, 0, marker.progress_limit)
		marker.name = "%s%d" % ["NurseryReserve" if marker.nest else "GardenSprout", tile.x + 1]
		arena.bench_unit_grid.add_child(marker)
		marker.global_position = arena.unit_spawner.bench.get_global_from_tile(tile)
		arena.bench_unit_grid.add_unit(tile, marker)
		var tooltip: String
		var callback: Callable
		if marker.nest:
			var animal: UnitStats = record.info.state
			var sprite := UnitSprite.new()
			sprite.name = "Animal"
			sprite.center_in_cell = true
			marker.add_child(sprite)
			sprite.configure(animal)
			sprite.position = Vector2(0, -10)
			tooltip = GameLocale.format("%s · %d / 3 场 · %s", [GameLocale.text(animal.name), record.battles, GameLocale.text("已育成，下次备战归队" if record.ready else "育成中，占用备战席")])
			if not record.ready:
				tooltip += "\n" + GameLocale.text("取消育成会返还动物和2只预留库存" if marker.interactive else "仅备战时可取消育成")
			callback = _cancel_nest.bind(str(record.info.party_id))
		else:
			tooltip = _sprout_tooltip(int(record.value), marker.interactive)
			callback = _sell_sprout.bind(str(record.id))
		var caption := Label.new()
		caption.name = "Caption"
		caption.theme = theme
		caption.text = "%d/3" % record.battles if marker.nest else GameLocale.format("%d金", [record.value])
		var caption_bounds := ReserveMarker.NEST_CAPTION if marker.nest else ReserveMarker.GARDEN_CAPTION
		caption.position = caption_bounds.position
		caption.size = caption_bounds.size
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 12)
		STONE.mark_label(caption, Color("51432b") if marker.nest else Color("593a25"))
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.add_child(caption)
		var action := _button(callback, true)
		action.name = "Action"
		action.position = Vector2(-30, -31)
		action.size = Vector2(60, 64)
		action.tooltip_text = tooltip
		action.accessibility_name = tooltip
		action.disabled = not marker.interactive
		action.mouse_entered.connect(marker.set_highlighted.bind(true))
		action.mouse_exited.connect(marker.set_highlighted.bind(false))
		marker.add_child(action)
		markers.append(marker)

func _sprout_tooltip(value: int, interactive: bool) -> String:
	var growth := GameLocale.text("幼苗已成熟，售价达到上限")
	if value < MAX_SPROUT_VALUE:
		growth = GameLocale.format("再完成 %d 场不同战斗可成熟，每场售价 +1 金币", [MAX_SPROUT_VALUE - value])
	var lines := [GameLocale.text("随行苗圃"), GameLocale.format("出售幼苗 · %d 金币", [value]), growth]
	if not interactive:
		lines.append(GameLocale.text("仅备战时可出售幼苗"))
	return "\n".join(lines)

func _begin_nest(party_id: String) -> void:
	if not _preparing(): return
	arena.capture_party()
	if not CULTIVATION.begin_nest(party_id):
		TooltipHandler.show_timed_popup(GameLocale.text("育成需要候补席上的1星1～3费动物与2只可用库存。"), 2.0)
		return
	for tile: Vector2i in arena.bench_unit_grid.units:
		var unit := arena.bench_unit_grid.units[tile] as Unit
		if unit and str(unit.get_meta("party_id", "")) == party_id:
			arena.bench_unit_grid.remove_unit(tile)
			unit.queue_free()
	refresh()

func _cancel_nest(party_id: String) -> void:
	if not _preparing(): return
	arena.capture_party()
	if not CULTIVATION.cancel_nest(party_id): return
	_refreshing = true
	_sync_markers()
	for info: Dictionary in PlayerStats.current_units_info:
		if str(info.get("party_id", "")) != party_id: continue
		var pos := arena.BATTLEFIELD.saved_position_for_display(info.pos, arena)
		var unit := arena.unit_spawner.spawn_player_unit(info.state, pos)
		if unit:
			unit.set_meta("party_id", party_id)
			for item: Item in info.get("items", []): unit.item_handler.add_item(item)
	_refreshing = false
	refresh()

func _sell_sprout(id: String) -> void:
	if not _preparing(): return
	var gold_before := PlayerStats.gold
	if CULTIVATION.sell_sprout(id):
		TooltipHandler.show_status_toast(GameLocale.format("出售幼苗，获得 %d 金币", [PlayerStats.gold - gold_before]))
		refresh()

