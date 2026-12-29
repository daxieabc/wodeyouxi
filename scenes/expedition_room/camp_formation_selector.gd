extends Control
## Selects a piece by its deployment or reserve position.
signal selected(key: String)

const PORTRAIT := preload("res://scenes/expedition_room/camp_animal_portrait.gd")
const COMPACT_FONT := preload("res://assets/font/fusion-pixel-12px-proportional-zh_hans.ttf")
const LAYOUT_PATH := "res://scenes/arena/battlefield_layout.gd"
const TRAINING := preload("res://custom_nodes/camp_training_rules.gd")

var palette: Dictionary
var heading_text := "训练伙伴"
var training_status := true
var animal_buttons: Dictionary = {}
var board_slots: Dictionary = {}
var bench_slots: Dictionary = {}
var board_grid: Control
var bench_grid: Control
var unplaced_scroll: ScrollContainer
var unplaced_list: HBoxContainer
var empty_label: Label
var selected_key := ""
var _entries: Array[Dictionary] = []
var _locations: Dictionary = {}
var _labels: Array[Label] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	GameLocale.language_changed.connect(_on_language_changed)


static func get_location(entry: Dictionary) -> Dictionary:
	var invalid := {"area":"unplaced", "tile":Vector2i(-1, -1)}
	var position = entry.get("pos")
	if not (position is Vector2 or position is Vector2i): return invalid
	var saved := Vector2(position)
	if not saved.is_finite(): return invalid
	var layout = load(LAYOUT_PATH)
	var bench := Vector2i(((saved - layout.SAVED_BENCH_ORIGIN) / layout.CELL_SIZE).floor())
	if layout.BENCH_BOUNDS.has_point(bench): return {"area":"bench", "tile":bench}
	var board := Vector2i(((saved - layout.SAVED_BOARD_ORIGIN) / layout.CELL_SIZE).floor())
	if layout.PLAYER_BOUNDS.has_point(board): return {"area":"board", "tile":board}
	return invalid


func get_entry_location(key: String) -> Dictionary:
	return _locations.get(key, {"area":"unplaced", "tile":Vector2i(-1, -1)}).duplicate()


func setup(entries: Array[Dictionary], new_selected_key: String) -> void:
	_entries.assign(entries)
	selected_key = new_selected_key
	for child in get_children():
		remove_child(child)
		child.queue_free()
	animal_buttons.clear()
	board_slots.clear()
	bench_slots.clear()
	_locations.clear()
	_labels.clear()
	var occupied: Dictionary = {}
	var unplaced: Array[Dictionary] = []
	for entry: Dictionary in entries:
		var key := str(entry.key)
		var location := get_location(entry)
		var slot_key := "%s:%s" % [location.area, str(location.tile)]
		if location.area == "unplaced" or occupied.has(slot_key):
			location = {"area":"unplaced", "tile":Vector2i(-1, -1)}
			unplaced.append(entry)
		else:
			occupied[slot_key] = key
		_locations[key] = location
	_build(not unplaced.is_empty())
	for entry: Dictionary in entries:
		var key := str(entry.key)
		var location: Dictionary = _locations[key]
		var slot: Control = unplaced_list if location.area == "unplaced" else board_slots[location.tile] if location.area == "board" else bench_slots[location.tile]
		_add_animal(entry, slot, location.area == "unplaced")
	empty_label.visible = entries.is_empty()
	select_key(new_selected_key)


func _build(has_unplaced: bool) -> void:
	_label(self, "FormationHint", heading_text, Rect2(0, 0, 494, 33), 24)
	_label(self, "BoardHeading", "己方战场 · 前排在上方", Rect2(0, 38, 494, 28), 16)
	board_grid = Control.new()
	board_grid.name = "BoardGrid"
	board_grid.position = Vector2(0, 64 if has_unplaced else 73)
	var height := 30.0 if has_unplaced else 39.0
	board_grid.size = Vector2(490, 3 * height + 12)
	board_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board_grid)
	for y in 3:
		for x in 8:
			var tile := Vector2i(x, y + 3)
			var slot := _slot(board_grid, "Board_%d_%d" % [x, y + 3], Rect2(x * 62, y * (height + 6), 56, height))
			board_slots[tile] = slot
	var bench_heading_y := 168 if has_unplaced else 207
	_label(self, "BenchHeading", "备选席", Rect2(0, bench_heading_y, 494, 22), 16)
	bench_grid = Control.new()
	bench_grid.name = "BenchGrid"
	bench_grid.position = Vector2(0, bench_heading_y + 25)
	bench_grid.size = Vector2(484, 30 if has_unplaced else 36)
	bench_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bench_grid)
	for x in 10:
		var tile := Vector2i(x, 0)
		bench_slots[tile] = _slot(bench_grid, "Bench_%d" % x, Rect2(x * 49, 0, 43, bench_grid.size.y))
	var pending_heading := _label(self, "UnplacedHeading", "待归位", Rect2(0, 222, 494, 22), 16)
	pending_heading.visible = has_unplaced
	unplaced_scroll = ScrollContainer.new()
	unplaced_scroll.name = "UnplacedScroll"
	unplaced_scroll.position = Vector2(0, 245)
	unplaced_scroll.size = Vector2(494, 41)
	unplaced_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	unplaced_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	unplaced_scroll.visible = has_unplaced
	add_child(unplaced_scroll)
	unplaced_list = HBoxContainer.new()
	unplaced_list.name = "UnplacedAnimals"
	unplaced_list.add_theme_constant_override("separation", 6)
	unplaced_scroll.add_child(unplaced_list)
	empty_label = _label(self, "EmptyRoster", "队伍为空", Rect2(18, 106, 458, 56), 24, true)


func _slot(parent: Control, node_name: String, rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(Color(palette.cell, 0.26), palette.edge, 1))
	parent.add_child(panel)
	return panel


func _add_animal(entry: Dictionary, slot: Control, is_unplaced: bool) -> void:
	var key := str(entry.key)
	var stats := entry.stats as UnitStats
	var button := Button.new()
	button.name = "Animal_" + key
	button.toggle_mode = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.clip_contents = true
	if is_unplaced:
		button.custom_minimum_size = Vector2(58, 35)
		button.size = button.custom_minimum_size
	else:
		button.size = slot.size
	button.pressed.connect(_pick.bind(key))
	slot.add_child(button)
	var portrait := PORTRAIT.new()
	portrait.name = "AnimalPortrait"
	portrait.position = Vector2(2, 1)
	portrait.size = button.size - Vector2(4, 3)
	button.add_child(portrait)
	portrait.setup(stats)
	var stars := _label(button, "Stars", "★%d" % stats.tier, Rect2(2, button.size.y - 18, button.size.x - 4, 18), 16)
	stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stars.add_theme_color_override("font_color", palette.accent)
	stars.add_theme_color_override("font_outline_color", palette.wash)
	stars.add_theme_constant_override("outline_size", 2)
	var badge_text := str(entry.get("badge", ""))
	if training_status and TRAINING.is_trained(stats):
		badge_text = "训"
	if not badge_text.is_empty():
		var badge := Panel.new()
		badge.name = "training_marker" if training_status else "FormationBadge"
		badge.position = Vector2(2, 2)
		badge.size = Vector2(18, 18)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("panel", _style(palette.wash, palette.accent, 1))
		button.add_child(badge)
		_label(badge, "Status", badge_text, Rect2(0, 0, 18, 18), 13, true)
	animal_buttons[key] = button
	button.tooltip_text = _tooltip(entry)


func _tooltip(entry: Dictionary) -> String:
	var stats := entry.stats as UnitStats
	var location: Dictionary = _locations[str(entry.key)]
	var place := GameLocale.text("待归位")
	if location.area == "board":
		place = GameLocale.format("战场 · 第%d排第%d格", [location.tile.y - 2, location.tile.x + 1])
	elif location.area == "bench":
		place = GameLocale.format("备选席 · 第%d格", [location.tile.x + 1])
	var status := str(entry.get("status", ""))
	if training_status:
		status = GameLocale.text("可再次训练" if TRAINING.is_trained(stats) else "可训练")
	var caption := "%s %s\n%s" % [GameLocale.text(stats.name), "★".repeat(stats.tier), place]
	return caption if status.is_empty() else caption + "\n" + status


func _pick(key: String) -> void:
	select_key(key)
	selected.emit(key)


func select_key(key: String) -> void:
	selected_key = key
	var chosen := _style(Color(palette.selected, 0.60), palette.accent, 1)
	var hover := _style(Color(palette.selected, 0.73), palette.accent, 1)
	var focus := _style(Color.TRANSPARENT, palette.accent, 1)
	var idle := StyleBoxEmpty.new()
	for candidate: String in animal_buttons:
		var button: Button = animal_buttons[candidate]
		var active := candidate == key
		button.set_pressed_no_signal(active)
		button.add_theme_stylebox_override("normal", chosen if active else idle)
		button.add_theme_stylebox_override("pressed", chosen)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("hover_pressed", chosen)
		button.add_theme_stylebox_override("focus", focus)


func _label(parent: Node, node_name: String, source: String, rect: Rect2, font_size: int, centered := false) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = GameLocale.text(source)
	label.set_meta("source_text", source)
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_color_override("font_color", palette.ink)
	if font_size in [12, 24]:
		label.add_theme_font_override("font", COMPACT_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	# Restore authored bounds after the inherited paper font is available; the
	# default font's earlier minimum height can otherwise leave stars oversized.
	label.size = rect.size
	_labels.append(label)
	return label


func _on_language_changed(_language: String) -> void:
	for label: Label in _labels:
		label.text = GameLocale.text(label.get_meta("source_text"))
	for entry: Dictionary in _entries:
		animal_buttons[str(entry.key)].tooltip_text = _tooltip(entry)


func _style(background: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	style.anti_aliasing = false
	return style
