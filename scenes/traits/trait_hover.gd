extends CanvasLayer
## Two persistent hover surfaces; their panels alone intercept mouse input.

const CATALOG = preload("res://data/roster/animal_catalog.gd")
const PASSIVES = preload("res://data/roster/animal_passive_rules.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")
const STYLE = preload("res://scenes/arena/sidebar_style.gd")
const UNKNOWN = preload("res://scenes/bestiary/unknown_portrait.gd")
const LINK_TEXT = preload("res://scenes/traits/link_text.gd")
const OPEN_DELAY := 160
const CLOSE_DELAY := 260
const GAP := 8.0
const MARGIN := 12.0
const WIDTH := 350.0
const DETAIL_WIDTH := 356.0

var primary: PanelContainer
var secondary: PanelContainer
var primary_content: VBoxContainer
var secondary_content: VBoxContainer
var primary_scroll: ScrollContainer
var secondary_scroll: ScrollContainer
var member_buttons: Dictionary = {}
var source_chip: Control
var pending_chip: Control
var detail_source: Control
var animal_id := ""
var _open_at := 0
var _close_at := 0
var _detail_close_at := 0
var _status: Label
var _thresholds: Label
var _arena: Node
var _cursor := Vector2.ZERO

func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	_arena = get_parent().find_parent("Arena")
	_cursor = get_viewport().get_mouse_position()
	get_window().mouse_exited.connect(dismiss)
	get_viewport().size_changed.connect(dismiss)

func _blocked() -> bool:
	return get_tree().paused

func request_show(chip: Control) -> void:
	if _blocked() or not is_instance_valid(chip): return
	if chip == source_chip and is_instance_valid(primary): return
	pending_chip = chip
	_open_at = Time.get_ticks_msec() + OPEN_DELAY

func dismiss() -> void:
	pending_chip = null
	source_chip = null
	_hide_detail()
	_dispose(primary)
	primary = null
	primary_content = null
	primary_scroll = null
	member_buttons.clear()

func _dispose(control: Control) -> void:
	if not is_instance_valid(control): return
	control.hide()
	remove_child(control)
	control.queue_free()

func _hide_detail() -> void:
	_dispose(secondary)
	secondary = null
	secondary_content = null
	secondary_scroll = null
	detail_source = null
	animal_id = ""

func _source_valid(chip: Variant) -> bool:
	if not is_instance_valid(chip) or chip.is_queued_for_deletion() or not chip.is_visible_in_tree(): return false
	var owner_scroll: ScrollContainer = get_parent().scroll
	return owner_scroll.get_global_rect().intersects(chip.get_global_rect())

func _process(_delta: float) -> void:
	if _blocked() or not get_parent().is_visible_in_tree():
		dismiss()
		return
	var cursor := _cursor
	var now := Time.get_ticks_msec()
	if is_instance_valid(pending_chip):
		if not _source_valid(pending_chip) or not pending_chip.get_global_rect().has_point(cursor):
			pending_chip = null
		elif now >= _open_at:
			_open_trait(pending_chip)
	if not is_instance_valid(primary): return
	if not _source_valid(source_chip):
		dismiss()
		return
	_refresh_status()
	_place_panels()
	var over_primary := primary.get_global_rect().has_point(cursor)
	var over_secondary := is_instance_valid(secondary) and secondary.get_global_rect().has_point(cursor)
	var over_source := source_chip.get_global_rect().has_point(cursor)
	var crossing_to_primary := _between(source_chip.get_global_rect(), primary.get_global_rect(), cursor)
	var crossing_to_detail := is_instance_valid(secondary) and is_instance_valid(detail_source) and _between(detail_source.get_global_rect(), secondary.get_global_rect(), cursor)
	var hovered_icon: Control
	if over_primary and primary_scroll.get_global_rect().has_point(cursor):
		for button: Control in member_buttons.values():
			if button.get_global_rect().has_point(cursor):
				hovered_icon = button
				break
	if hovered_icon:
		if detail_source != hovered_icon: _open_animal(str(hovered_icon.get_meta("animal_id")), hovered_icon)
		_detail_close_at = now + CLOSE_DELAY
	elif not over_secondary and not crossing_to_detail and now > _detail_close_at:
		_hide_detail()
	if over_primary or over_secondary or over_source or crossing_to_primary or crossing_to_detail:
		_close_at = now + CLOSE_DELAY
	elif now > _close_at:
		dismiss()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_cursor = event.position
	if not is_instance_valid(primary) or not event is InputEventMouseButton or not event.pressed: return
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return
	if primary.get_global_rect().has_point(_cursor) or (is_instance_valid(secondary) and secondary.get_global_rect().has_point(_cursor)): return
	dismiss()

func _surface(panel_name: String, width: float) -> Array:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.theme = MapArt.paper_theme()
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := STYLE.style(Color("edf5f3"), Color("6c9ca2"), 8)
	paper.shadow_color = Color(0.05, 0.13, 0.10, 0.3)
	paper.shadow_size = 4
	paper.shadow_offset = Vector2(2, 3)
	paper.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", paper)
	panel.custom_minimum_size.x = width
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	panel.size = Vector2(width, 100)
	return [panel, content, scroll]

func _label(parent: Node, text: String, font_size := 16, color := Color("363744")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 6)
	parent.add_child(label)
	return label

func _paragraph(parent: Node, text: String) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.text = text
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", MapArt.map_font())
	label.add_theme_font_size_override("normal_font_size", 16)
	label.add_theme_color_override("default_color", Color("363744"))
	label.add_theme_constant_override("line_separation", 6)
	label.add_theme_constant_override("paragraph_separation", 6)
	parent.add_child(label)
	return label

func _portrait(parent: Node, texture: Texture2D, dimensions: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = dimensions
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon

func members_for(trait_data: Trait) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	var entries := CATALOG.get_animals()
	for id: String in trait_data.required_ids:
		for entry: Dictionary in entries:
			if entry.id == id:
				members.append(entry)
				break
	return members

func _open_trait(chip: Control) -> void:
	dismiss()
	source_chip = chip
	var surface := _surface("TraitDescription", WIDTH)
	primary = surface[0]
	primary_content = surface[1]
	primary_scroll = surface[2]
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	primary_content.add_child(heading)
	_portrait(heading, chip.trait_icon.texture, Vector2(40, 40))
	var title := _label(heading, LINK_TEXT.display_name(chip.trait_data), 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(primary_content, chip.trait_data.get_kind_label(), 16, Color("687e64"))
	_status = _label(primary_content, "")
	_thresholds = _label(primary_content, "", 16, Color("687e64"))
	_paragraph(primary_content, LINK_TEXT.description(chip.trait_data))
	if not LINK_TEXT.is_known(chip.trait_data):
		_refresh_status()
		_close_at = Time.get_ticks_msec() + CLOSE_DELAY
		_place_panels()
		return
	var entries := members_for(chip.trait_data)
	_label(primary_content, "同族群成员 · %d位" % entries.size())
	var icons := GridContainer.new()
	icons.name = "AnimalIcons"
	icons.columns = 4
	icons.add_theme_constant_override("h_separation", 6)
	icons.add_theme_constant_override("v_separation", 6)
	primary_content.add_child(icons)
	var unlocked := PROGRESSION.get_unlocked_ids()
	for entry: Dictionary in entries:
		var known: bool = entry.id in unlocked
		var button := PanelContainer.new()
		button.name = entry.id
		button.set_meta("animal_id", entry.id)
		button.custom_minimum_size = Vector2(72, 88)
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var border: Color = [Color("a3b2a6"),Color("78a276"),Color("759cbc"),Color("a18abb"),Color("bc9b56")][int(entry.cost) - 1] if known else Color("a3b2a6")
		var tile := STYLE.style(Color("e0e9dc"), border, 4)
		tile.set_content_margin_all(4)
		button.add_theme_stylebox_override("panel", tile)
		icons.add_child(button)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(column)
		if known:
			var stats := load(entry.resource_path) as UnitStats
			_portrait(column, stats.skin_texture, Vector2(48, 48))
		else:
			var unknown := UNKNOWN.new()
			unknown.custom_minimum_size = Vector2(48, 48)
			column.add_child(unknown)
		var name_label := _label(column, entry.name, 16)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.custom_minimum_size = Vector2(64, 18)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var presence := _label(column, "", 12, Color("718475"))
		presence.name = "Presence"
		presence.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.set_meta("presence_label", presence)
		member_buttons[entry.id] = button
	_refresh_status()
	_close_at = Time.get_ticks_msec() + CLOSE_DELAY
	_place_panels()

func _refresh_status() -> void:
	if not LINK_TEXT.is_known(source_chip.trait_data):
		_status.text = "未解锁"
		_thresholds.text = "解锁任一成员后揭晓"
		return
	_status.text = "%s · 不同动物 %d / %d" % ["已激活" if source_chip.active else "等待集结", source_chip.unique_units, source_chip.trait_data.next_requirement(source_chip.unique_units)]
	_status.add_theme_color_override("font_color", Color("477d56") if source_chip.active else Color("7d826d"))
	_thresholds.text = "族群门槛 %s · 全体友军受益" % "/".join(source_chip.trait_data.unit_requirements.map(func(n): return str(n)))
	var deployed: Array[String] = []
	if is_instance_valid(_arena):
		for unit in _arena.arena_unit_grid.get_all_units():
			deployed.append(unit.stats.get_unit_id())
	for id: String in member_buttons:
		var button: Control = member_buttons[id]
		var presence: Label = button.get_meta("presence_label")
		var present := id in deployed
		presence.text = "已上阵" if present else "未上阵"
		presence.add_theme_color_override("font_color", Color("477d56") if present else Color("879286"))
		button.modulate = Color.WHITE if present else Color(0.85,0.88,0.84,1.0)

func _open_animal(id: String, source: Control) -> void:
	_hide_detail()
	detail_source = source
	animal_id = id
	var surface := _surface("AnimalDescription", DETAIL_WIDTH)
	secondary = surface[0]
	secondary_content = surface[1]
	secondary_scroll = surface[2]
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	secondary_content.add_child(heading)
	if not PROGRESSION.is_unlocked("", id):
		var unknown := UNKNOWN.new()
		unknown.custom_minimum_size = Vector2(48,48)
		heading.add_child(unknown)
		_label(heading, (load("res://data/units/%s.tres" % id) as UnitStats).name, 32)
		_paragraph(secondary_content, "%s解锁" % PROGRESSION.unlock_requirement(id))
		_place_panels()
		return
	var stats := (load("res://data/units/%s.tres" % id) as UnitStats).duplicate() as UnitStats
	stats.tier = 1
	_portrait(heading, stats.skin_texture, Vector2(48, 48))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(names)
	_label(names, stats.name, 32)
	_label(names, "%s · %d金 · 1星" % [stats.get_rarity_name(), stats.gold_cost], 16, Color("718475"))
	_paragraph(secondary_content, LINK_TEXT.compact(stats))
	_label(secondary_content, "1星基础数值", 16, Color("718475"))
	_paragraph(secondary_content, "生命 %d    攻击 %d\n攻速 %.2f次/秒    %s\n护甲 %d    魔抗 %d" % [stats.get_max_health(),stats.get_attack_damage(),stats.attack_speed,stats.get_attack_range_text() if PASSIVES.can_attack(id) else "不攻击",stats.armor,stats.magic_resist])
	_paragraph(secondary_content, PASSIVES.description_for(id, 1))
	var evolution := LINK_TEXT.evolution_source(id)
	if not evolution.is_empty(): _paragraph(secondary_content, evolution)
	_place_panels()

func _fit(panel: PanelContainer, content: VBoxContainer, width: float) -> void:
	var available := get_viewport().get_visible_rect().size
	panel.size = Vector2(minf(width, available.x - MARGIN * 2), minf(content.get_combined_minimum_size().y + 28, available.y - MARGIN * 2))

func _clamp_position(at: Vector2, dimensions: Vector2) -> Vector2:
	var available := get_viewport().get_visible_rect().size
	return Vector2(clampf(at.x, MARGIN, maxf(MARGIN,available.x - dimensions.x - MARGIN)), clampf(at.y, MARGIN, maxf(MARGIN,available.y - dimensions.y - MARGIN)))

func _between(origin: Rect2, target: Rect2, cursor: Vector2) -> bool:
	# Keep the chain open along the mouse's route to either reading surface.
	# This is only geometry; no invisible Control blocks the board or badges.
	var points := PackedVector2Array()
	for rect: Rect2 in [origin, target]:
		points.append_array(PackedVector2Array([rect.position, Vector2(rect.end.x,rect.position.y), rect.end, Vector2(rect.position.x,rect.end.y)]))
	return Geometry2D.is_point_in_polygon(cursor, Geometry2D.convex_hull(points))

func _place_panels() -> void:
	if not is_instance_valid(primary) or not _source_valid(source_chip): return
	_fit(primary, primary_content, WIDTH)
	var anchor := source_chip.get_global_rect()
	var sidebar: Rect2 = get_parent().get_global_rect()
	var sidebar_right := sidebar.end.x
	if is_instance_valid(_arena):
		var handle := _arena.get_node_or_null("UI/TraitsDrawer") as Button
		if handle and handle.is_visible_in_tree():
			sidebar_right = maxf(sidebar_right, handle.get_global_rect().end.x)
	var at := Vector2(sidebar_right + GAP, anchor.position.y - 8)
	var right_edge := get_viewport().get_visible_rect().size.x - MARGIN
	if at.x + primary.size.x > right_edge: at.x = sidebar.position.x - primary.size.x - GAP
	primary.position = _clamp_position(at, primary.size)
	if not is_instance_valid(secondary) or not is_instance_valid(detail_source): return
	_fit(secondary, secondary_content, DETAIL_WIDTH)
	var detail_at := Vector2(primary.position.x + primary.size.x + GAP, detail_source.get_global_rect().position.y - 8)
	if detail_at.x + secondary.size.x > right_edge: detail_at.x = primary.position.x - secondary.size.x - GAP
	secondary.position = _clamp_position(detail_at, secondary.size)
