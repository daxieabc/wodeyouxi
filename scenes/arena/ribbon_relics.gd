extends Control
## The header's owned blessings use the same illustrations as the chapter picker.

const BLESSINGS := preload("res://data/campaign/blessing_service.gd")
const HOVER := preload("res://scenes/arena/blessing_hover.gd")
const ICONS := preload("res://scenes/ui/blessing_icons.gd")
const ART := preload("res://scenes/arena/compact_header_art.gd")
const VISIBLE_COUNT := 3
const ICON_SIZE := 34
const ICON_GAP := 5
const ICON_STEP := ICON_SIZE + ICON_GAP
const ROW_WIDTH := VISIBLE_COUNT * ICON_STEP - ICON_GAP
const ARROW_SIZE := Vector2(16, 24)
const ARROW_SPACE := ARROW_SIZE.x + 2.0
const WIDTH := ROW_WIDTH + ARROW_SPACE * 2

var icons: HBoxContainer
var chapter_index := 0
var _previous: Button
var _next: Button
var _first_visible := 0
var _dragging := false
var _drag_distance := 0.0
var _hover_layer: CanvasLayer
var _hover_panel: PanelContainer
var _hover_source: BlessingButton

class BlessingButton extends Button:
	var definition: Dictionary
	var chapter := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	icons = HBoxContainer.new()
	icons.name = "BlessingSlots"
	icons.position.x = ARROW_SPACE
	icons.mouse_filter = Control.MOUSE_FILTER_PASS
	icons.add_theme_constant_override("separation", ICON_GAP)
	add_child(icons)
	_previous = _make_arrow("PreviousBlessing", -1, 0.0)
	_next = _make_arrow("NextBlessing", 1, WIDTH - ARROW_SIZE.x)
	# Keep the description over the battlefield without taking mouse input.
	_hover_layer = CanvasLayer.new()
	_hover_layer.name = "BlessingDescriptionLayer"
	_hover_layer.layer = 12
	add_child(_hover_layer)
	gui_input.connect(_browse)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_stop_drag()
			_hide_hover())
	get_viewport().mouse_exited.connect(_hide_hover)
	_show_from(0)
	set_process(false)
	set_process_input(false)

func populate(ids: Array) -> void:
	_hide_hover()
	_stop_drag()
	for child in icons.get_children():
		icons.remove_child(child)
		child.queue_free()
	for id: String in ids:
		var definition := BLESSINGS.get_definition(id)
		if definition.is_empty(): continue
		var slot := BlessingButton.new()
		slot.name = id
		slot.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.definition = definition
		slot.disabled = true
		slot.focus_mode = Control.FOCUS_NONE
		slot.mouse_default_cursor_shape = Control.CURSOR_HELP
		slot.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		slot.accessibility_name = GameLocale.text(definition.name)
		_paint_badge(slot)
		icons.add_child(slot)
		var icon := TextureRect.new()
		icon.name = "Badge"
		icon.texture = ICONS.for_definition(definition)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 1
		icon.offset_top = 1
		icon.offset_right = -1
		icon.offset_bottom = -1
		for event in [slot.mouse_entered, slot.mouse_exited, slot.focus_entered, slot.focus_exited]:
			event.connect(_refresh_badge_emphasis.bind(slot))
		slot.mouse_entered.connect(_show_hover.bind(slot))
		slot.mouse_exited.connect(_hide_hover_from.bind(slot))
	_previous.tooltip_text = GameLocale.text("上一页")
	_next.tooltip_text = GameLocale.text("下一页")
	_previous.accessibility_name = _previous.tooltip_text
	_next.accessibility_name = _next.tooltip_text
	_show_from(_first_visible)

func _make_arrow(node_name: String, step: int, x: float) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = "<" if step < 0 else ">"
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_constant_override("outline_size", 0)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, empty)
	button.position = Vector2(x, (ICON_SIZE - ARROW_SIZE.y) * 0.5)
	add_child(button)
	button.size = ARROW_SIZE
	button.pressed.connect(_move_window.bind(step))
	return button

func _paint_arrows() -> void:
	var ink: Color = ART.palette(chapter_index).ink
	var colors := {
		"font_color": ink.darkened(0.26),
		"font_hover_color": ink.darkened(0.58),
		"font_pressed_color": ink.darkened(0.44),
		"font_hover_pressed_color": ink.darkened(0.44),
		"font_focus_color": ink.darkened(0.58),
		"font_disabled_color": Color(ink, 0.55),
	}
	for button: Button in [_previous, _next]:
		for state: String in colors:
			button.add_theme_color_override(state, colors[state])

func _show_from(start: int) -> void:
	var count := icons.get_child_count()
	var last := maxi(0, count - VISIBLE_COUNT)
	_first_visible = clampi(start, 0, last)
	for index in count:
		var slot := icons.get_child(index) as Control
		slot.visible = index >= _first_visible and index < _first_visible + VISIBLE_COUNT
	icons.size = Vector2(ROW_WIDTH, ICON_SIZE)
	_previous.visible = last > 0
	_next.visible = last > 0
	_previous.disabled = _first_visible == 0
	_next.disabled = _first_visible == last
	visible = count > 0

func _paint_badge(slot: BlessingButton) -> void:
	slot.chapter = chapter_index
	# The atlas badge already has its own silhouette; do not add a colored tile.
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		slot.add_theme_stylebox_override(state, StyleBoxEmpty.new())

func _refresh_badge_emphasis(slot: BlessingButton) -> void:
	var badge := slot.get_node("Badge") as TextureRect
	badge.modulate = Color(1.12, 1.12, 1.12) if slot.is_hovered() or slot.has_focus() else Color.WHITE

func apply_chapter(index: int) -> void:
	_hide_hover()
	chapter_index = clampi(index, 0, 2)
	for slot: BlessingButton in icons.get_children(): _paint_badge(slot)
	_paint_arrows()

func _show_hover(slot: BlessingButton) -> void:
	_hide_hover()
	if _dragging or get_tree().paused or not slot.is_visible_in_tree(): return
	_hover_source = slot
	_hover_panel = HOVER.new()
	_hover_panel.configure(slot.definition, slot.chapter)
	_hover_panel.anchor_icon = weakref(slot)
	_hover_layer.add_child(_hover_panel)
	_hover_panel.reset_size()
	_hover_panel._align_to_icon()
	set_process(true)

func _hide_hover_from(slot: BlessingButton) -> void:
	if _hover_source == slot: _hide_hover()

func _hide_hover() -> void:
	_hover_source = null
	if is_instance_valid(_hover_panel):
		_hover_panel.hide()
		_hover_layer.remove_child(_hover_panel)
		_hover_panel.queue_free()
	_hover_panel = null
	set_process(false)

func _process(_delta: float) -> void:
	if not is_instance_valid(_hover_source) or not _hover_source.is_visible_in_tree() or not _hover_source.is_hovered() or get_tree().paused or get_tree().get_first_node_in_group("dragging"):
		_hide_hover()
	elif is_instance_valid(_hover_panel):
		_hover_panel.refresh_live_status()
		_hover_panel._align_to_icon()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED: _hide_hover()

func _move_window(steps: int) -> void:
	var next := clampi(_first_visible + steps, 0, maxi(0, icons.get_child_count() - VISIBLE_COUNT))
	if next != _first_visible:
		_hide_hover()
		_show_from(next)

func _browse(event: InputEvent) -> void:
	if not _next.visible:
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			_move_window(-1 if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			_drag_distance = 0.0
			if _dragging: _hide_hover()
			set_process_input(_dragging)
			accept_event()
	elif event is InputEventMouseMotion and _dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_drag_distance -= event.relative.x
		var steps := int(_drag_distance / ICON_STEP)
		if steps != 0:
			_drag_distance -= steps * ICON_STEP
			_move_window(steps)
		accept_event()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_stop_drag()

func _stop_drag() -> void:
	_dragging = false
	_drag_distance = 0.0
	set_process_input(false)
