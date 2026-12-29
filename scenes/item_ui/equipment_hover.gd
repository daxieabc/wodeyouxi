extends CanvasLayer
## A reading surface shared by warehouse icons and equipped-item slots.
const STYLE = preload("res://scenes/arena/sidebar_style.gd")
const WIDTH := 360.0
const MARGIN := 12.0
const MAX_HEIGHT := 440.0

var source: CanvasItem
var selected_item: Item
var anchor := Rect2()
var panel: PanelContainer
var content: VBoxContainer
var _keyboard_source := false
var _cursor_position := Vector2.ZERO

func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().mouse_exited.connect(dismiss)

func _input(event: InputEvent) -> void:
	# Use the same viewport coordinates that drive Control mouse-enter/exit.
	# Native pointer polling can be stale after synthetic input or window changes.
	if event is InputEventMouse:
		_cursor_position = event.position
		if event is InputEventMouseMotion: _keyboard_source = false
		if is_instance_valid(panel) and not anchor.has_point(_cursor_position):
			dismiss()
			return
	# Scroll long merchant comparisons while keeping the pointer on the item.
	if is_instance_valid(panel) and anchor.has_point(_cursor_position) and event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var scroll := content.get_parent() as ScrollContainer
			scroll.scroll_vertical += roundi(48 * event.factor) * (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			get_viewport().set_input_as_handled()

func request_show(origin: CanvasItem, item: Item, rect: Rect2) -> void:
	if origin == source and item == selected_item: return
	dismiss()
	if not is_instance_valid(origin) or not item: return
	source = origin
	selected_item = item
	source.set_meta("equipment_hover_item",item)
	_cursor_position = get_viewport().get_mouse_position()
	_keyboard_source = source is Control and source.has_focus() and not rect.has_point(_cursor_position) and not (source is BaseButton and source.is_hovered())
	# A newly created hover did not receive the mouse event that opened it.
	if not _keyboard_source and not rect.has_point(_cursor_position):
		_cursor_position = rect.get_center()
	anchor = rect
	_open()

func dismiss() -> void:
	source = null
	selected_item = null
	if is_instance_valid(panel):
		panel.hide()
		remove_child(panel)
		panel.queue_free()
	panel = null
	content = null
	_keyboard_source = false

func _valid_source() -> bool:
	if not is_instance_valid(source) or source.is_queued_for_deletion() or not source.is_visible_in_tree(): return false
	if source is BenchItem: return source._is_current_item() and source.item == selected_item
	if source is ItemUI: return source.item == selected_item
	return source.get_meta("equipment_hover_item",null) == selected_item

func _process(_delta: float) -> void:
	if not is_instance_valid(source):
		if is_instance_valid(panel): dismiss()
		return
	if get_tree().paused or get_tree().get_first_node_in_group("dragging") or not _valid_source():
		dismiss()
		return
	# Equipment can live in the scaled battle canvas or an unscaled UI canvas.
	# Pointer events and the hover panel always use viewport coordinates.
	var local_bounds := Rect2(Vector2.ZERO, source.size) if source is Control else Rect2(-18, -18, 36, 36)
	anchor = source.get_global_transform_with_canvas() * local_bounds
	var cursor := _cursor_position
	var over_source: bool = anchor.has_point(cursor) or (_keyboard_source and source is Control and source.has_focus())
	if not over_source: dismiss()
	else: _place()

func _open() -> void:
	panel = PanelContainer.new()
	panel.name = "EquipmentDescription"
	panel.theme = MapArt.paper_theme()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := STYLE.style(Color("f2f5e8"), Color("739580"), 8)
	paper.set_content_margin_all(14)
	paper.shadow_color = Color(0.05,0.13,0.10,0.3)
	paper.shadow_size = 4
	panel.add_theme_stylebox_override("panel", paper)
	panel.custom_minimum_size.x = WIDTH
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	content = VBoxContainer.new()
	# Give wrapping controls a real reading width before the scroll container's
	# first layout pass. Otherwise fit-content text can collapse into thin lines.
	content.custom_minimum_size.x = minf(WIDTH, get_viewport().get_visible_rect().size.x - MARGIN * 2) - 48
	content.add_theme_constant_override("separation",10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation",12)
	content.add_child(heading)
	var icon := TextureRect.new()
	icon.texture = selected_item.sprite_texture
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.custom_minimum_size = Vector2(40,40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(icon)
	var title := _text(selected_item.name,24)
	title.name = "EquipmentName"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	if source.has_meta("equipment_hover_price"):
		var price := _text("%d 金币" % int(source.get_meta("equipment_hover_price")), 18, Color("866438"))
		price.name = "EquipmentPrice"
		content.add_child(price)
	var grade_names: Array = preload("res://custom_nodes/equipment_catalog.gd").GRADE_NAMES.map(func(grade_name: String): return grade_name + "装备")
	content.add_child(_text(grade_names[clampi(selected_item.grade,0,2)],16,Color("526b62")))
	var description := _text(selected_item.description, 17)
	description.name = "RelicDescription"
	description.add_theme_constant_override("line_spacing", 5)
	content.add_child(description)
	content.add_child(_text("上阵后全队生效，同名效果不叠加。" if selected_item.is_global() else "仅限穿戴者。基础属性可叠加，同名特效不叠加。",14,Color("526b62")))
	if source.has_meta("equipment_unit"):
		var unit_ref: WeakRef = source.get_meta("equipment_unit")
		var unit = unit_ref.get_ref()
		var can_drag: bool = is_instance_valid(unit) and unit.item_handler.can_manage_item(selected_item) and not get_tree().paused
		if not can_drag:
			content.add_child(_text("当前阶段不可更换装备",14,Color("526b62")))
	for line: String in source.get_meta("equipment_hover_context", PackedStringArray()):
		content.add_child(_text(line, 16))
	# Details never become a hover target; only the equipment keeps them open.
	for control: Control in panel.find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size = Vector2(WIDTH,180)
	_place()

func _text(text: String, font_size: int, color := Color("35554f")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	return label

func _place() -> void:
	var viewport := get_viewport().get_visible_rect().size
	content.custom_minimum_size.x = minf(WIDTH, viewport.x - MARGIN * 2) - 48
	panel.size = Vector2(minf(WIDTH, viewport.x - MARGIN * 2), minf(maxf(150, content.get_combined_minimum_size().y + 28), minf(MAX_HEIGHT, viewport.y - MARGIN * 2)))
	# The active slot remains the hover target. Keep the description clear
	# of all its neighbors when a combat strip expands horizontally.
	var avoid := anchor
	if source.has_meta("equipment_unit"):
		var strip := source.get_parent() as Control
		if strip and strip.get_parent() is BattleUnit:
			avoid = strip.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, strip.size)
	var at := Vector2(avoid.end.x + 8, anchor.position.y)
	if at.x + panel.size.x > viewport.x - MARGIN: at.x = avoid.position.x - panel.size.x - 8
	panel.position = at.clamp(Vector2.ONE * MARGIN, (viewport - panel.size - Vector2.ONE * MARGIN).max(Vector2.ONE * MARGIN))

