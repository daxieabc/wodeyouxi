extends Control
## Annotations use Visuals-local coordinates; the viewport only clips their ink.
signal changed
const DATA = preload("res://scenes/map/map_ink_data.gd")
const MIN_DISTANCE := 2.0
const INK := Color("bd6637")
var map_view: Node2D
var _strokes: Array = []
var _points := PackedVector2Array()
var _stroke_button := MOUSE_BUTTON_NONE
var _last_transform := Transform2D()
var _last_view_size := Vector2.ZERO
var _last_stroke_count := -1

func configure(value: Node2D) -> void:
	map_view = value
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	map_view.hud.ink_pen.toggled.connect(_set_pen_mode)
	clip_contents = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	map_view.visibility_changed.connect(func():
		visible = map_view.visible
		if not visible: _exit_pen_mode())
	visible = map_view.visible
	_refresh_layout()
	map_view.hud.ink_swatch.self_modulate = INK

func export_marks() -> Dictionary:
	return {"local": _strokes.duplicate(true)} if not _strokes.is_empty() else {}

func import_marks(value: Dictionary) -> void:
	var strokes: Variant = value.get("local", [])
	if not DATA.valid_strokes(strokes): return
	_strokes = strokes.duplicate(true)
	_refresh_buttons()
	queue_redraw()

func reset() -> void:
	_exit_pen_mode()
	_strokes.clear()
	_refresh_buttons()
	queue_redraw()

func is_drawing() -> bool:
	return map_view.hud.ink_pen.button_pressed or not _points.is_empty()

func _set_pen_mode(active: bool) -> void:
	_cancel_stroke()
	mouse_filter = Control.MOUSE_FILTER_PASS if active else Control.MOUSE_FILTER_IGNORE
	if active: map_view.clear_room_hover()

func _exit_pen_mode() -> void:
	map_view.hud.ink_pen.button_pressed = false
	_cancel_stroke()

func undo() -> void:
	if not _enabled(): return
	_cancel_stroke()
	if _strokes.is_empty(): return
	_strokes.pop_back()
	_commit()

func clear_marks() -> void:
	if not _enabled(): return
	_cancel_stroke()
	if _strokes.is_empty(): return
	_strokes.clear()
	_commit()

func _commit() -> void:
	_refresh_buttons()
	queue_redraw()
	changed.emit()

func _enabled() -> bool:
	return is_instance_valid(map_view) and map_view.is_visible_in_tree() and map_view.can_process() and not get_tree().paused

func _refresh_buttons() -> void:
	if not is_instance_valid(map_view) or not is_instance_valid(map_view.hud): return
	var count := _strokes.size()
	if count != _last_stroke_count:
		_last_stroke_count = count
		map_view.hud.ink_count.text = "%d / %d" % [count, DATA.MAX_STROKES]
		map_view.hud.ink_count.accessibility_name = GameLocale.format("%d / %d 笔", [count, DATA.MAX_STROKES])
	var disabled := count == 0 or not _enabled()
	map_view.hud.ink_undo_button.disabled = disabled
	map_view.hud.ink_clear_button.disabled = disabled

func _refresh_layout() -> void:
	var view_size := get_viewport_rect().size
	position = Vector2(58, 118)
	size = Vector2(maxf(0, view_size.x - 116), maxf(0, view_size.y - 226))
	_last_view_size = view_size

func _process(_delta: float) -> void:
	if not is_instance_valid(map_view): return
	if not _enabled(): _cancel_stroke()
	_refresh_buttons()
	var transform: Transform2D = map_view.visuals.get_global_transform_with_canvas()
	if transform != _last_transform or get_viewport_rect().size != _last_view_size:
		_last_transform = transform
		_refresh_layout()
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _cancel_stroke()

func _input(event: InputEvent) -> void:
	# Start only after GUI handling, but always notice release over a button/modal.
	if event.is_action_pressed("pause") and (not _points.is_empty() or map_view.hud.ink_pen.button_pressed) and _enabled():
		_exit_pen_mode()
		get_viewport().set_input_as_handled()
		return
	if _points.is_empty(): return
	if not _enabled(): _cancel_stroke(); return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if event.button_index == _stroke_button and not event.pressed:
				if get_global_rect().has_point(event.position) and not _over_gui():
					_add_point(event.position, true)
				_finish_stroke()
			get_viewport().set_input_as_handled()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_finish_stroke()
	elif event is InputEventMouseMotion:
		var mask := MOUSE_BUTTON_MASK_LEFT if _stroke_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		if not (event.button_mask & mask) or not get_global_rect().has_point(event.position) or _over_gui():
			_finish_stroke()

func _over_gui() -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return is_instance_valid(hovered) and hovered != self and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE

func _unhandled_input(event: InputEvent) -> void:
	if not _enabled(): return
	if event is InputEventMouseButton and event.pressed:
		var left_draw: bool = event.button_index == MOUSE_BUTTON_LEFT and map_view.hud.ink_pen.button_pressed
		if not left_draw and event.button_index != MOUSE_BUTTON_RIGHT: return
		if get_global_rect().has_point(event.position) and not _over_gui():
			_stroke_button = event.button_index
			_add_point(event.position)
			map_view.clear_room_hover()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and not _points.is_empty():
		_add_point(event.position)
		get_viewport().set_input_as_handled()

func _add_point(at: Vector2, last := false) -> void:
	var local: Vector2 = map_view.visuals.get_global_transform_with_canvas().affine_inverse() * at
	local = local.snapped(Vector2(0.25, 0.25))
	if not _points.is_empty():
		var distance := local.distance_to(_points[-1])
		if distance == 0.0 or (distance < MIN_DISTANCE and (not last or _points.size() == 1)): return
	_points.append(local)
	if _points.size() >= DATA.MAX_POINTS * 4:
		_simplify_to(DATA.MAX_POINTS * 2)
	queue_redraw()

# Keep the entire gesture as one undoable stroke. Simplify by geometric error
# so corners and loops survive even when the cursor sends many tiny movements.
func _simplify_to(limit: int) -> void:
	var tolerance := 0.5
	while _points.size() > limit:
		_points = NavigationServer2D.simplify_path(_points, tolerance)
		tolerance *= 1.5

func _finish_stroke() -> void:
	if _points.size() < 2: _cancel_stroke(); return
	_simplify_to(DATA.MAX_POINTS)
	var stroke: Array = []
	for point in _points: stroke.append([point.x, point.y])
	_points.clear()
	if not DATA.valid_strokes([stroke]): return
	_strokes.append(stroke)
	if _strokes.size() > DATA.MAX_STROKES: _strokes.pop_front()
	_commit()
	UISounds.play(&"pencil_stop")

func _cancel_stroke() -> void:
	if _points.is_empty(): return
	_points.clear()
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(map_view): return
	var transform: Transform2D = map_view.visuals.get_global_transform_with_canvas().translated(-position)
	for stroke: Array in _strokes:
		var points := PackedVector2Array()
		for point: Array in stroke: points.append(transform * Vector2(float(point[0]), float(point[1])))
		_draw_stroke(points)
	if _points.size() >= 2: _draw_stroke(transform * _points)

func _draw_stroke(points: PackedVector2Array) -> void:
	draw_polyline(points, Color(0.97, 0.94, 0.84, 0.85), 6.0, true)
	draw_polyline(points, INK, 3.0, true)
	for at: Vector2 in [points[0], points[-1]]: draw_circle(at, 1.5, INK, true, -1.0, true)
