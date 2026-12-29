extends Control
## A visual-only mask in viewport coordinates. Input belongs to the real scene.
const GOLD := Color("e9ba63")
const MASK := preload("res://scenes/ui/journey_spotlight.gdshader")
const MAX_TARGETS := 8 # Five shop offers plus a preview, or four terrain cells.
const OUTSET := 6.0
const VIEW_MARGIN := 8 # Leave room for the outset and the stroke on the viewport edge.
const ARROW_TRAVEL := 5.0
const ARROW_LENGTH := 34.0
var target_rects: Array[Rect2] = []
var arrow_offset := 0.0
var _phase := 0.0
var _card_rect := Rect2()
var _avoid: Array[Rect2] = []
var _range_focus := false
var _visual_bounds: Array[Rect2] = []
var _mask := ColorRect.new()
var _material := ShaderMaterial.new()

func _init() -> void:
	name = "Spotlight"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = MASK
	_mask.material = _material
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.show_behind_parent = true
	add_child(_mask)

func present(rects: Array[Rect2], viewport_size: Vector2, card_rect: Rect2, reduced_motion: bool, delta: float, avoid: Array[Rect2] = [], range_focus := false) -> void:
	_avoid = avoid
	if target_rects != rects or size != viewport_size or _range_focus != range_focus:
		_range_focus = range_focus
		target_rects = rects
		size = viewport_size
		_rebuild_mask()
	_card_rect = card_rect
	_phase = fmod(_phase + delta * 4.0, TAU)
	arrow_offset = 0.0 if reduced_motion else sin(_phase) * ARROW_TRAVEL
	visible = not target_rects.is_empty()
	queue_redraw()

func _rebuild_mask() -> void:
	# Preserve actual hit boxes for the lesson. Only the mask and arrow use
	# the circumscribed circle, so the original controls still handle input.
	_visual_bounds.clear()
	var shapes := PackedVector4Array()
	var radii := PackedFloat32Array()
	var separate_outlines := target_rects.size() > 1 and target_rects[-1].encloses(target_rects[0])
	for rect: Rect2 in target_rects:
		var center := rect.get_center()
		var half := rect.size * 0.5
		var short_side := minf(rect.size.x, rect.size.y)
		var long_side := maxf(rect.size.x, rect.size.y)
		var room := center.min(size - center)
		var radius: float
		# A circle around an entire row, item rack or sheet would light up
		# neighbouring controls too. Give these a rounded footprint instead.
		if _range_focus:
			# The real attack ring is already outlined in blue.
			half += Vector2.ONE * 3.0
			radius = half.x
		elif long_side <= 120.0 and long_side <= 1.6 * short_side:
			# The animal and the drop zone must remain distinct when they touch.
			separate_outlines = true
			var corner := half.length()
			# Keep the stroke on screen even as the shop lock grows on hover.
			radius = clampf(minf(room.x, room.y) - 1.5, corner + 3.0, corner + OUTSET)
			half = Vector2.ONE * radius
		else:
			# The corner arc must clear the original corners as well as the sides.
			var margin := clampf(minf(room.x - half.x, room.y - half.y) - 1.5, 4.0, OUTSET)
			half += Vector2.ONE * margin
			radius = margin + 4.0
		_visual_bounds.append(Rect2(center - half, half * 2.0))
		shapes.append(Vector4(center.x, center.y, half.x, half.y))
		radii.append(radius)
	assert(shapes.size() <= MAX_TARGETS)
	shapes.resize(MAX_TARGETS)
	radii.resize(MAX_TARGETS)
	_mask.size = size
	_material.set_shader_parameter("view_size", size)
	_material.set_shader_parameter("outline", Color.TRANSPARENT if _range_focus else GOLD)
	_material.set_shader_parameter("target_count", mini(target_rects.size(), MAX_TARGETS))
	_material.set_shader_parameter("separate_outlines", separate_outlines)
	_material.set_shader_parameter("shapes", shapes)
	_material.set_shader_parameter("radii", radii)

func _draw() -> void:
	if _visual_bounds.is_empty(): return
	_draw_arrow()

func _draw_arrow() -> void:
	var target := _visual_bounds[0]
	var center := target.get_center()
	var viewport := Rect2(Vector2.ZERO, size).grow(-8.0)
	var best_score := -INF
	var arrow_tip := Vector2.ZERO
	var arrow_direction := Vector2.DOWN
	# Prefer a side facing the card, but keep the whole arrow clear of the card,
	# other targets and the screen edge. It never covers the target itself.
	for direction: Vector2 in [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP]:
		var edge := center - direction * target.size * 0.5
		# Score the whole bobbing motion once so the arrow never switches
		# sides just because it moved a few pixels closer to a neighbour.
		var tip := edge - direction * 12.0
		var tail := tip - direction * (ARROW_LENGTH + ARROW_TRAVEL)
		var bounds := Rect2(tip + direction * ARROW_TRAVEL, Vector2.ZERO).expand(tail).grow(12.0)
		var score := -tail.distance_to(_card_rect.get_center())
		if not viewport.encloses(bounds): score -= 10000.0
		if _card_rect.grow(5.0).intersects(bounds): score -= 5000.0
		for occupied in _avoid:
			if occupied.intersects(bounds): score -= 4200.0
		if not _avoid.is_empty() and direction == Vector2.DOWN: score += 1100.0
		for i in range(1, _visual_bounds.size()):
			if _visual_bounds[i].intersects(bounds): score -= 2500.0
		if score > best_score:
			best_score = score
			arrow_tip = tip - direction * arrow_offset
			arrow_direction = direction
	var normal := arrow_direction.orthogonal()
	var neck := arrow_tip - arrow_direction * 14.0
	var tail := arrow_tip - arrow_direction * ARROW_LENGTH
	var polygon := PackedVector2Array([
		arrow_tip, neck + normal * 12.0, neck + normal * 4.0,
		tail + normal * 4.0, tail - normal * 4.0,
		neck - normal * 4.0, neck - normal * 12.0])
	var shadow := PackedVector2Array()
	for point: Vector2 in polygon: shadow.append(point + Vector2(0, 2))
	draw_colored_polygon(shadow, Color("182b2899"))
	draw_colored_polygon(polygon, GOLD)
	polygon.append(polygon[0])
	draw_polyline(polygon, Color("fff1c7"), 1.1, true)
