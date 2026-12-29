extends PlayArea

const CONTENT_RECT := Rect2(29, 52, 48, 384)
const DROP_RECT := Rect2(23, 50, 60, 388)
const NO_TILE := Vector2i(-1, -1)
const COLUMNS := 4
const ROWS_PER_PAGE := 2
const STORAGE_BATCH_SIZE := COLUMNS * ROWS_PER_PAGE
const ITEMS_PER_PAGE := 8
const MAGNET_MARGIN := 14.0
const SLOT_PITCH := 48.0
const FOREST_STONE := preload("res://scenes/arena/forest_stone_art.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const FOREST_PEDESTAL := preload("res://assets/ui/battle_stone/forest_equipment_pedestal_open.png")

var count_label: Label
var paper: StyleBoxFlat
var lining: StyleBoxFlat
var snap_style: StyleBoxFlat
var preview_tile := NO_TILE
var current_page := 0
var page_count := 1
var page_label: Label
var previous_page: Button
var next_page: Button
var chapter_index := 0
var _forest_stones: Node2D

func _ready() -> void:
	super._ready()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var pedestals: Array[Texture2D] = []
	pedestals.resize(ITEMS_PER_PAGE)
	pedestals.fill(FOREST_PEDESTAL)
	_forest_stones = FOREST_STONE.make_strip(pedestals, Vector2(0, SLOT_PITCH), Vector2(46, 45))
	_forest_stones.name = "ForestEquipmentStones"
	_forest_stones.position = CONTENT_RECT.position
	# Keep the landing highlight and item sprites above the stone material.
	_forest_stones.show_behind_parent = true
	_forest_stones.visible = chapter_index == 0
	add_child(_forest_stones)
	paper = _style(Color.TRANSPARENT, Color.TRANSPARENT, 4)
	lining = _style(Color.TRANSPARENT, Color.TRANSPARENT, 4)
	lining.set_border_width_all(1)
	snap_style = _style(Color(0.70, 0.83, 0.70, 0.50), Color("6e9a7a"), 12)
	previous_page = _page_button("PreviousPage", "<", Vector2(13,448), func(): set_page(current_page - 1))
	page_label = _label("Page", "", Vector2(35,448), Vector2(36,24), Color("dce5df"))
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	next_page = _page_button("NextPage", ">", Vector2(71,448), func(): set_page(current_page + 1))
	count_label = _label("Count", "", Vector2(29, 26), Vector2(48, 20), Color("dce5df"))
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.mouse_filter = Control.MOUSE_FILTER_PASS
	unit_grid.unit_grid_changed.connect(_update_contents)
	GameLocale.language_changed.connect(_update_contents.unbind(1))
	ensure_capacity(unit_grid.size.x * unit_grid.size.y)
	_update_contents()

func _update_contents() -> void:
	if not is_instance_valid(count_label):
		return
	var count := unit_grid.get_all_occupied_tiles().size()
	count_label.text = str(count)
	count_label.visible = count > 0
	count_label.tooltip_text = GameLocale.text("每页8件，自动扩容。")
	for tile: Vector2i in unit_grid.units:
		var item := unit_grid.units[tile] as BenchItem
		if not is_instance_valid(item) or item.is_queued_for_deletion(): continue
		item.current_tile = tile
		var on_page := is_tile_on_current_page(tile)
		item.visible = on_page
		item.input_pickable = on_page
		if not item.drag_and_drop.dragging:
			item.global_position = get_global_from_tile(tile)
		item._refresh_drag_state()
		if not on_page:
			item.hovered_unit = null
			item.hovered_bench_item = null
	_update_pager()
	queue_redraw()

func ensure_capacity(required_total: int) -> bool:
	if required_total < 0 or not is_instance_valid(unit_grid) or not unit_grid.is_inside_tree():
		return false
	# Grow the dictionary in place. Re-running UnitGrid._ready would erase items.
	# Each allocation batch corresponds to the eight visible stone cells.
	# Preserve four-column inventory coordinates for transactions and saves.
	var batches := maxi(1,ceili(float(required_total) / STORAGE_BATCH_SIZE))
	unit_grid.size = Vector2i(COLUMNS,maxi(unit_grid.size.y,ROWS_PER_PAGE*batches))
	page_count = maxi(1,ceili(float(unit_grid.size.x*unit_grid.size.y)/ITEMS_PER_PAGE))
	for y in unit_grid.size.y:
		for x in COLUMNS:
			var tile := Vector2i(x,y)
			if not unit_grid.units.has(tile): unit_grid.units[tile] = null
	bounds = Rect2i(Vector2i.ZERO, unit_grid.size)
	_update_contents()
	return true

func ensure_free_slots(required: int = 1) -> bool:
	if required < 0: return false
	return ensure_capacity(unit_grid.get_all_occupied_tiles().size() + required)

func is_tile_on_current_page(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.x < COLUMNS and tile.y >= 0 and page_for_tile(tile) == current_page and unit_grid.units.has(tile)

func page_for_tile(tile: Vector2i) -> int:
	return (tile.y*COLUMNS+tile.x)/ITEMS_PER_PAGE

func set_page(index: int) -> bool:
	if index < 0 or index >= page_count or _is_dragging():
		return false
	current_page = index
	preview_tile = NO_TILE
	_update_contents()
	return true

func _is_dragging() -> bool:
	return is_inside_tree() and get_tree().get_first_node_in_group("dragging") != null

func _update_pager() -> void:
	var show_pager := page_count > 1 and (not unit_grid.get_all_occupied_tiles().is_empty() or current_page > 0)
	previous_page.visible = show_pager
	next_page.visible = show_pager
	page_label.visible = show_pager
	page_label.text = "%d/%d" % [current_page + 1, page_count]
	previous_page.disabled = current_page == 0 or _is_dragging()
	next_page.disabled = current_page >= page_count - 1 or _is_dragging()

func get_closest_empty_tile(global: Vector2, moving_item: Node = null) -> Vector2i:
	if not DROP_RECT.grow(MAGNET_MARGIN).has_point(to_local(global)):
		return NO_TILE
	var closest := NO_TILE
	var distance := INF
	for tile: Vector2i in unit_grid.units:
		if not is_tile_on_current_page(tile) or not unit_grid.can_place_unit(tile, Vector2i.ONE, moving_item):
			continue
		var next_distance := global.distance_squared_to(get_global_from_tile(tile))
		if next_distance < distance:
			distance = next_distance
			closest = tile
	return closest

func resolve_drop(center: Vector2, moving_item: BenchItem = null) -> Dictionary:
	if not DROP_RECT.grow(MAGNET_MARGIN).has_point(to_local(center)):
		return {"tile": NO_TILE, "error": "请放到装备区或己方动物上"}
	var can_swap := is_instance_valid(moving_item) and moving_item.item_bench == self and moving_item._is_current_item()
	var closest := NO_TILE
	var distance := INF
	for tile: Vector2i in unit_grid.units:
		if not is_tile_on_current_page(tile): continue
		if not can_swap and unit_grid.is_tile_occupied(tile): continue
		var next_distance := center.distance_squared_to(get_global_from_tile(tile))
		if next_distance < distance:
			distance = next_distance
			closest = tile
	if closest == NO_TILE and not can_swap:
		closest = unit_grid.get_first_empty_tile()
	return {"tile": closest, "error": "装备区已满" if closest == NO_TILE else ""}

func commit_drop(moving_item: BenchItem, plan: Dictionary) -> bool:
	if ItemHandler.equipment_locked() or not is_instance_valid(moving_item) or moving_item.item_bench != self: return false
	if not moving_item._is_current_item(): return false
	var tile: Vector2i = plan.get("tile", NO_TILE)
	if not is_tile_on_current_page(tile) or not unit_grid.units.has(tile): return false
	var source: Vector2i = moving_item.current_tile
	var other := unit_grid.units[tile] as BenchItem
	if is_instance_valid(other) and (not other._is_current_item() or other.item_bench != self): return false
	# Exchange both ownership records before observers redraw or capture a save.
	var was_blocked := unit_grid.is_blocking_signals()
	unit_grid.set_block_signals(true)
	unit_grid.remove_unit(source)
	if is_instance_valid(other) and other != moving_item:
		unit_grid.remove_unit(tile)
		other.current_tile = source
		unit_grid.add_unit(source, other)
	moving_item.current_tile = tile
	unit_grid.add_unit(tile, moving_item)
	unit_grid.set_block_signals(was_blocked)
	unit_grid.unit_grid_changed.emit()
	return true

func _process(_delta: float) -> void:
	_update_pager()
	var dragged := get_tree().get_first_node_in_group("dragging") as BenchItem
	var next_tile := NO_TILE
	if is_instance_valid(dragged) and dragged.item_bench == self:
		# The parent processes before its item's movement component; derive this
		# frame's center directly so the landing hint never trails the icon.
		next_tile = resolve_drop(dragged.drag_and_drop.drag_position(), dragged).tile
	else:
		var proxy := get_tree().get_first_node_in_group("equipment_drag")
		if is_instance_valid(proxy) and proxy.storage == self:
			next_tile = resolve_drop(proxy.world_drag_center()).tile
	if next_tile != preview_tile:
		preview_tile = next_tile
		queue_redraw()

func get_tile_from_global(global: Vector2) -> Vector2i:
	var local := to_local(global)
	if not DROP_RECT.has_point(local):
		return NO_TILE
	var index := current_page*ITEMS_PER_PAGE+clampi(floori((local.y-CONTENT_RECT.position.y)/SLOT_PITCH),0,ITEMS_PER_PAGE-1)
	var tile := Vector2i(index%COLUMNS,index/COLUMNS)
	return tile if unit_grid.units.has(tile) else NO_TILE

func get_global_from_tile(tile: Vector2i) -> Vector2:
	# Keep the persisted four-column slots; visual pages can cross saved rows.
	var index := posmod(tile.y*COLUMNS+tile.x,ITEMS_PER_PAGE)
	return to_global(CONTENT_RECT.position + Vector2(24, index * SLOT_PITCH + 24))

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index, 0, 2)
	if is_instance_valid(_forest_stones):
		_forest_stones.visible = chapter_index == 0
	queue_redraw()

func get_hovered_tile() -> Vector2i:
	return get_tile_from_global(get_global_mouse_position())

func _draw() -> void:
	if not paper:
		return

	if chapter_index != 0:
		for index in ITEMS_PER_PAGE:
			var at := CONTENT_RECT.position + Vector2(1, index * SLOT_PITCH + 1)
			var bounds := Rect2(at, Vector2(46, 45))
			if chapter_index == 1:
				DESERT.draw_pedestal(self, bounds, index)
			else:
				GRAVEYARD.draw_pedestal(self, bounds, index)
	# A single landing hint appears only while arranging equipment.
	if preview_tile != NO_TILE and is_tile_on_current_page(preview_tile):
		var center := to_local(get_global_from_tile(preview_tile))
		draw_style_box(snap_style, Rect2(center - Vector2(20, 20), Vector2(40, 40)))

func _style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.corner_detail = 4
	style.anti_aliasing = false
	return style

func _label(node_name: String, text: String, at: Vector2, dimensions: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme = MapArt.paper_theme()
	label.text = text
	label.position = at
	label.size = dimensions
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 16)
	preload("res://scenes/arena/battle_text.gd").apply(label)
	add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label, dimensions, 16)
	return label

func _page_button(node_name: String, caption: String, at: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.theme = MapArt.paper_theme()
	button.position = at
	button.size = Vector2(22,24)
	button.add_theme_font_size_override("font_size", 16)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("f7f8ee"))
	button.add_theme_color_override("font_disabled_color", Color(0.78,0.85,0.79,0.38))
	for state in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, _style(Color.TRANSPARENT, Color.TRANSPARENT, 4))
	for state in ["hover", "pressed"]:
		button.add_theme_stylebox_override(state, _style(Color(0.12,0.21,0.15,0.35), Color(0.66,0.78,0.58,0.35), 4))
	preload("res://scenes/arena/battle_text.gd").apply(button)
	button.pressed.connect(action)
	add_child(button)
	return button
