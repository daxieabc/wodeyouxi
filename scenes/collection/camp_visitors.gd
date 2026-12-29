extends Control
## Visual state only. The screen persists payment/claim before calling this node.
signal focused(id: String)
signal picked(id: String)
signal arrived
signal departed
const VISITOR = preload("res://scenes/collection/camp_visitor.gd")
const WARMUP = preload("res://scenes/ui/transition_assets.gd")
const STAGE_SIZE := Vector2(1280, 720)
const BELL := Rect2(152, 195, 58, 79)
const VISITOR_Y := 354.0
const VISITOR_ROW_BOTTOM := VISITOR_Y + VISITOR.PLATE_BOTTOM
const STARTS := [Vector2(342, 284), Vector2(484, 274), Vector2(630, 245), Vector2(765, 267), Vector2(897, 280)]
const FLAG := Vector2(1020, 333)
var state := "empty"
var visitors: Dictionary = {}
var _tweens: Array[Tween] = []
var _arrivals := 0
var _batch := {}
var _cue_time := 0.0
var _actors: Node2D
var _stamped := false
var _stage_scale := 1.0
var _stage_offset := Vector2.ZERO
var _background_offset := Vector2.ZERO

func _ready() -> void:
	name = "CampVisitors"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_actors = Node2D.new()
	_actors.y_sort_enabled = true
	add_child(_actors)
	set_process(false)

func set_stage_transform(zoom: float, offset: Vector2, background_offset: Vector2) -> void:
	_stage_scale = zoom
	_stage_offset = offset
	_background_offset = background_offset
	_actors.scale = Vector2.ONE * zoom
	_actors.position = offset
	queue_redraw()

func clear() -> void:
	_stop_tweens()
	_batch.clear()
	for visitor in visitors.values():
		_actors.remove_child(visitor)
		visitor.queue_free()
	visitors.clear()
	state = "empty"
	_stamped = false
	set_process(false)
	queue_redraw()

func present(ids: Array, quick: bool, mode: String, new_animals: Array = []) -> void:
	clear()
	state = "arriving"
	_arrivals = 0
	# The collection has already been saved. Ring immediately and stage all
	# visitors together when their animation sheets are available.
	var paths: Array[String] = []
	for id: String in ids:
		var path := UnitStats.get_template(id).sprite_frames_path
		if path.is_empty() or ResourceLoader.has_cached(path): continue
		paths.append(path)
		WARMUP.request(path)
	_batch = {"paths": paths, "ids": ids.duplicate(), "new_animals": new_animals.duplicate(), "quick": quick}
	_cue_time = 2.0 if quick else 0.0
	if not quick: _play_cue(mode)
	set_process(true)
	_stage_visitors()

func _stage_visitors() -> void:
	for path: String in _batch.paths:
		if WARMUP.pending(path): return
	var ids: Array = _batch.ids
	var new_animals: Array = _batch.new_animals
	var quick: bool = _batch.quick
	_batch.clear()
	for index in ids.size():
		var id: String = ids[index]
		var visitor = VISITOR.new()
		_actors.add_child(visitor)
		visitor.configure(id)
		visitor.set_new_discovery(id in new_animals)
		visitor.focused.connect(func(value): focused.emit(value))
		visitor.picked.connect(func(value): picked.emit(value))
		visitor.position = STARTS[index]
		visitor.button.disabled = true
		visitor.modulate.a = 0.0
		visitors[id] = visitor
		if quick: continue
		var tween := create_tween()
		_tweens.append(tween)
		visitor.walk_to(_spot(index, ids.size()))
		tween.tween_interval(index * 0.18)
		tween.tween_property(visitor, "modulate:a", 1.0, 0.16)
		tween.parallel().tween_property(visitor, "position", _spot(index, ids.size()), 1.8 + index * 0.1)
		tween.tween_callback(func(): visitor.idle(); _arrivals += 1; if _arrivals == visitors.size(): finish_arrival())
	if quick: finish_arrival()

func _spot(index: int, count: int) -> Vector2:
	return Vector2(640 + (index - (count - 1) / 2.0) * 166, VISITOR_Y)

func finish_arrival() -> void:
	if state != "arriving": return
	if not _batch.is_empty():
		# A skip during loading must not block on the worker or lose its input.
		_batch.quick = true
		_cue_time = 2.0
		queue_redraw()
		return
	_stop_tweens()
	var index := 0
	for visitor in visitors.values():
		visitor.position = _spot(index, visitors.size())
		visitor.modulate.a = 1.0
		visitor.button.disabled = false
		visitor.idle()
		visitor.reveal_discovery()
		index += 1
	state = "choosing"
	set_process(false)
	queue_redraw()
	arrived.emit()

func focus_animal(id: String) -> void:
	if state != "choosing": return
	for key: String in visitors: visitors[key].highlight(key == id)

func send_off(chosen: String, quick: bool) -> void:
	if state != "choosing": return
	state = "departing"
	_stop_tweens()
	var index := 0
	for id: String in visitors:
		var visitor = visitors[id]
		visitor.button.disabled = true
		visitor.highlight(false)
		var destination: Vector2 = FLAG if id == chosen else STARTS[index]
		visitor.walk_to(destination)
		if not quick:
			var tween := create_tween()
			_tweens.append(tween)
			tween.tween_property(visitor, "position", destination, 1.15)
			tween.tween_callback(visitor.idle)
			if id != chosen: tween.tween_property(visitor, "modulate:a", 0.0, 0.18)
			else: tween.tween_callback(func(): _stamped = true; queue_redraw())
		index += 1
	if quick:
		finish_departure()
	else:
		var end := create_tween()
		_tweens.append(end)
		end.tween_interval(1.85)
		end.tween_callback(finish_departure)

func finish_departure() -> void:
	if state != "departing": return
	clear()
	departed.emit()

func _stop_tweens() -> void:
	for tween in _tweens:
		if tween.is_valid(): tween.kill()
	_tweens.clear()

func _process(delta: float) -> void:
	if not _batch.is_empty(): _stage_visitors()
	_cue_time += delta
	queue_redraw()
	if _cue_time > 1.3 and _batch.is_empty(): set_process(false)

func _draw() -> void:
	draw_set_transform(_stage_offset, 0.0, Vector2.ONE * _stage_scale)
	if _stamped:
		# A small pixel paw stamp marks the successful invitation at the team flag.
		var at := FLAG + Vector2(-18, 53)
		for part in [Rect2(10, 16, 16, 8), Rect2(6, 24, 24, 8), Rect2(0, 6, 8, 10), Rect2(10, 0, 8, 10), Rect2(22, 0, 8, 10), Rect2(32, 6, 8, 10)]:
			draw_rect(Rect2(at + part.position, part.size), Color(0.22, 0.43, 0.42, 0.78))
	if state != "arriving" or _cue_time > 1.3: return
	draw_set_transform(_background_offset, 0.0, Vector2.ONE * _stage_scale)
	for index in 2:
		var progress := fmod(_cue_time * 0.9 + index * 0.4, 1.0)
		draw_arc(BELL.get_center(), 12 + progress * 28, -PI * 0.4, PI * 0.4, 12, Color(0.93, 0.91, 0.75, (1.0 - progress) * 0.8), 2, false)

func _play_cue(mode: String) -> void:
	UISounds.play(&"arrival" if mode in ["new", "search"] else &"confirm")
