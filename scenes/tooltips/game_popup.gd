class_name GamePopup
extends PanelContainer

## Only a deliberate dismissal counts as reading. Losing focus, pausing
## and replacing the inspected unit all close the panel without this signal.
signal inspection_dismissed(source: Node)

@onready var content_container: MarginContainer = %ContentContainer
var _generation := 0
var _default_surface: StyleBox
var _requested_position := Vector2i.ZERO
var _fit_pending := false
var _hover_source: WeakRef
var _dismiss_on_exit := true
var _cursor_position := Vector2.ZERO
const HOVER_GAP := 8.0


func _ready() -> void:
	_default_surface = get_theme_stylebox("panel")
	minimum_size_changed.connect(_queue_fit)
	# Container layout can change the actual extent after the minimum-size fit.
	# Reconcile that late resize too, so a short card cannot retain a tall surface.
	resized.connect(_queue_fit)
	get_viewport().size_changed.connect(_queue_fit)
	get_viewport().mouse_exited.connect(_dismiss_hover)
	_clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED: _dismiss_hover()


func _dismiss_hover() -> void:
	if _hover_source: hide_popup()


func is_inspecting_unit() -> bool:
	return visible and _hover_source != null and _hover_source.get_ref() is UnitTooltipHandler


func _process(_delta: float) -> void:
	if not _hover_source: return
	var source: Node = _hover_source.get_ref()
	if not is_instance_valid(source) or not source.can_inspect():
		hide_popup()
		return
	if not visible or not _dismiss_on_exit: return # Click-open panels only track source validity.
	var cursor := _cursor_position
	var origin: Rect2 = source.hover_rect()
	var paper := get_global_rect()
	# Keep a narrow bridge across the gap so the interactive panel is reachable.
	var bridge := Rect2(Vector2(minf(origin.end.x, paper.end.x), origin.position.y),
		Vector2(HOVER_GAP, origin.size.y)).grow(3)
	if not origin.grow(3).has_point(cursor) and not paper.has_point(cursor) and not bridge.has_point(cursor):
		hide_popup()


func _queue_fit() -> void:
	if _fit_pending: return
	_fit_pending = true
	_fit.call_deferred()


func _fit() -> void:
	_fit_pending = false
	if content_container.get_child_count() == 0: return
	reset_size()
	if _hover_source and is_instance_valid(_hover_source.get_ref()):
		var origin: Rect2 = _hover_source.get_ref().hover_rect()
		var at := Vector2(origin.end.x + HOVER_GAP, origin.position.y)
		if at.x + size.x > get_viewport_rect().end.x:
			at.x = origin.position.x - size.x - HOVER_GAP
		_requested_position = Vector2i(at)
	global_position = _get_position(_requested_position)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse: _cursor_position = event.position
	if not visible:
		return
	var inspection := content_container.get_child_count() > 0 and content_container.get_child(0).has_method("is_inspection_panel")
	if inspection:
		# Consume dismissal presses so the same click cannot buy, move or sell
		# something behind the panel. Releases still reach equipment drag targets.
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if not get_global_rect().has_point(event.position):
				var source: Node = _hover_source.get_ref() if _hover_source else null
				var on_source: bool = is_instance_valid(source) and source.hover_rect().has_point(event.position)
				# Let the offer receive its bookmark gesture without dismissing its inspector.
				if on_source and event.button_index == MOUSE_BUTTON_RIGHT and source is UnitCard and source.can_mark_offer(): return
				var dragging_source: bool = event.button_index == MOUSE_BUTTON_LEFT and on_source
				var inspect_another: bool = event.button_index == MOUSE_BUTTON_RIGHT and not _dismiss_on_exit and not on_source
				hide_popup()
				if not dragging_source and not inspect_another:
					get_viewport().set_input_as_handled()
					if is_instance_valid(source) and source is UnitTooltipHandler:
						inspection_dismissed.emit(source)
		return
	
	if event.is_action_pressed("select") or event.is_action_pressed("tooltip"):
		if not get_global_rect().has_point(get_global_mouse_position()):
			hide_popup()


func _clear() -> void:
	for node: Control in content_container.get_children():
		content_container.remove_child(node)
		node.queue_free()


func _get_position(mouse_pos: Vector2i) -> Vector2i:
	var screen_size := Vector2i(get_tree().root.get_visible_rect().size)
	var max_pos := (screen_size - Vector2i(size)).max(Vector2i.ZERO)
	var inset := Vector2i.ZERO
	if preload("res://custom_nodes/battle_tutorial_rules.gd").active():
		inset = (Vector2i.ONE * preload("res://scenes/ui/journey_spotlight.gd").VIEW_MARGIN).min(max_pos / 2)
	return mouse_pos.clamp(inset, max_pos - inset)


func show_popup(content: Control, pos: Vector2i, hover_source: Node = null, dismiss_on_exit := true) -> void:
	_generation += 1
	var generation := _generation
	_hover_source = weakref(hover_source) if hover_source else null
	_dismiss_on_exit = dismiss_on_exit
	_requested_position = pos
	_clear()
	content_container.add_child(content)
	var inspection := content.has_method("is_inspection_panel")
	add_theme_stylebox_override("panel", StyleBoxEmpty.new() if inspection else _default_surface)
	for side in ["left", "right", "top", "bottom"]:
		content_container.add_theme_constant_override("margin_" + side, 0 if inspection else 6 if side in ["left", "right"] else 4)
	await get_tree().process_frame
	if generation != _generation or not is_instance_valid(content) or content.is_queued_for_deletion(): return
	_fit()
	mouse_filter = Control.MOUSE_FILTER_STOP
	show()


func hide_popup() -> void:
	_generation += 1
	_hover_source = null
	_dismiss_on_exit = true
	_clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func center() -> void:
	var screen_size := get_tree().root.get_visible_rect().size
	_requested_position = Vector2i((screen_size - size) / 2)
	global_position = _get_position(_requested_position)
