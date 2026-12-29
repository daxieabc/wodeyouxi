extends Control
## A UI view of the owned animal, fitted to visible pixels instead of battle size.
## Original atlas pixels are drawn directly; no generated or resampled textures.

static var _clip_cache: Dictionary = {}
var source_frames: SpriteFrames
var _stats: UnitStats
var _large := false
var _frames: Array[Dictionary] = []
var _union := Rect2()
var _frame := 0
var _elapsed := 0.0
var _speed := 4.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	resized.connect(queue_redraw)
	set_process(false)


func setup(stats: UnitStats, large: bool = false) -> void:
	if _stats and _stats.changed.is_connected(_on_stats_changed):
		_stats.changed.disconnect(_on_stats_changed)
	_stats = stats
	_large = large
	_frame = 0
	_elapsed = 0.0
	_frames.clear()
	_union = Rect2()
	source_frames = null
	material = preload("res://assets/shaders/expedition_icon.tres") if stats else null
	if stats:
		stats.changed.connect(_on_stats_changed)
		source_frames = stats.get_sprite_frames()
		if source_frames:
			_build_clip()
		elif stats.skin_texture:
			_append_frame(stats.skin_texture, 1.0, {})
		for frame_data: Dictionary in _frames:
			_union = _union.merge(frame_data.bounds) if _union.has_area() else frame_data.bounds
	set_process(large and _frames.size() > 1)
	queue_redraw()


func _on_stats_changed() -> void:
	setup(_stats, _large)


func _build_clip() -> void:
	var clip: StringName = &"idle_down"
	if not source_frames.has_animation(clip):
		var names := source_frames.get_animation_names()
		if names.is_empty(): return
		clip = names[0]
	_speed = maxf(0.01, source_frames.get_animation_speed(clip))
	var cache_key := "%d:%s:%s" % [source_frames.get_instance_id(), clip, str(_stats.sprite_anchor)]
	if _clip_cache.has(cache_key):
		_frames.assign(_clip_cache[cache_key])
		return
	# Read each atlas once while computing alpha bounds; keep only tiny geometry.
	var images: Dictionary = {}
	for index in source_frames.get_frame_count(clip):
		_append_frame(source_frames.get_frame_texture(clip, index), source_frames.get_frame_duration(clip, index), images)
	_clip_cache[cache_key] = _frames.duplicate()


func _append_frame(texture: Texture2D, duration: float, images: Dictionary) -> void:
	if not texture: return
	var source := texture
	var region := Rect2(Vector2.ZERO, texture.get_size())
	var margin := Vector2.ZERO
	if texture is AtlasTexture:
		source = texture.atlas
		region = texture.region
		margin = texture.margin.position
	if not source: return
	if not images.has(source): images[source] = source.get_image()
	var image: Image = images[source]
	if not image or image.is_empty(): return
	var used := image.get_region(Rect2i(region)).get_used_rect()
	if not used.has_area(): return
	var draw_scale := float(texture.get_meta("v13_draw_scale", 1.0))
	var anchor: Vector2 = texture.get_meta("v13_anchor", _stats.sprite_anchor)
	# Match UnitSprite's frame geometry. The shared +16 ground offset cancels
	# when fitting the whole clip, so it must not consume portrait space.
	var bounds := Rect2((Vector2(used.position) + margin - texture.get_size() * anchor) * draw_scale, Vector2(used.size) * draw_scale)
	_frames.append({"texture":source, "source_rect":Rect2(region.position + Vector2(used.position), Vector2(used.size)), "bounds":bounds, "duration":duration})


func get_frame_count() -> int:
	return _frames.size()


func set_preview_frame(index: int) -> void:
	_frame = clampi(index, 0, maxi(0, _frames.size() - 1))
	_elapsed = 0.0
	queue_redraw()


func _fit_scale() -> float:
	if not _union.has_area(): return 0.0
	var padding := 8.0 if _large else 4.0
	var available := (size - Vector2.ONE * padding * 2.0).max(Vector2.ZERO)
	return minf(available.x / _union.size.x, available.y / _union.size.y)


func get_content_rect() -> Rect2:
	var drawn := _union.size * _fit_scale()
	return Rect2((size - drawn) * 0.5, drawn)


func get_drawn_rect() -> Rect2:
	if _frames.is_empty(): return Rect2()
	var bounds: Rect2 = _frames[_frame].bounds
	var scale_factor := _fit_scale()
	return Rect2(get_content_rect().position + (bounds.position - _union.position) * scale_factor, bounds.size * scale_factor)


func _process(delta: float) -> void:
	if _frames.size() < 2 or not is_visible_in_tree(): return
	_elapsed += delta
	var duration: float = _frames[_frame].duration / _speed
	while _elapsed >= duration:
		_elapsed -= duration
		_frame = (_frame + 1) % _frames.size()
		duration = _frames[_frame].duration / _speed
	queue_redraw()


func _draw() -> void:
	if _frames.is_empty(): return
	var frame_data: Dictionary = _frames[_frame]
	draw_texture_rect_region(frame_data.texture, get_drawn_rect(), frame_data.source_rect)
