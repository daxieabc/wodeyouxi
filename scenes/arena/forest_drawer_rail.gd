extends Button
## A thin edge along the panel with a wider target around the arrow.

const WIDTH := 16.0
const CAP_INSET := 7.0
const EDGE_WIDTH := 4.0
const CURVE_HALF_HEIGHT := 64.0
const CURVE_SEGMENTS := 20
const RAIL_PALETTES := [
	[Color("75886a"), Color("485a46"), Color("9eaa83")],
	[Color("ac7956"), Color("694632"), Color("dbaf7e")],
	[Color("6a817e"), Color("394d54"), Color("a6b8b5")],
]

var _outward := 0
var _expanded := true
var _chapter := 0
var _outline := PackedVector2Array()


func _ready() -> void:
	resized.connect(_update_outline)


func set_rail_side(outward: int, chapter := 0) -> void:
	_outward = outward
	_chapter = chapter
	if _outward != 0:
		text = ""
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, empty)
	_update_outline()


func set_expanded(expanded: bool) -> void:
	if _expanded != expanded:
		_expanded = expanded
		queue_redraw()


func _update_outline() -> void:
	_outline.clear()
	queue_redraw()
	if _outward == 0 or size.y < 32.0:
		return
	var seam_x := size.x if _outward < 0 else 0.0
	var bottom := roundf(size.y) - CAP_INSET
	var middle := roundf(size.y * 0.5)
	var half_height := minf(CURVE_HALF_HEIGHT, minf(middle - CAP_INSET, bottom - middle) - 4.0)
	_outline.append_array(PackedVector2Array([
		Vector2(0, CAP_INSET), Vector2(2, CAP_INSET), Vector2(EDGE_WIDTH, CAP_INSET + 3),
	]))
	# Ease smoothly away from the straight edge and around the arrow.
	for segment in range(CURVE_SEGMENTS + 1):
		var fraction := float(segment) / CURVE_SEGMENTS
		var curve := (1.0 - cos(TAU * fraction)) * 0.5
		var depth := lerpf(EDGE_WIDTH, WIDTH, curve)
		var y := lerpf(middle - half_height, middle + half_height, fraction)
		_outline.append(Vector2(depth, y))
	_outline.append_array(PackedVector2Array([
		Vector2(EDGE_WIDTH, bottom - 3), Vector2(2, bottom), Vector2(0, bottom),
	]))
	for index in _outline.size():
		_outline[index].x = seam_x + _outward * _outline[index].x


func _has_point(point: Vector2) -> bool:
	if _outward == 0:
		return Rect2(Vector2.ZERO, size).has_point(point)
	return Geometry2D.is_point_in_polygon(point, _outline)


func _draw() -> void:
	if _outline.is_empty():
		return
	var palette: Array = RAIL_PALETTES[_chapter]
	var fill: Color = palette[0]
	if disabled:
		fill = fill.darkened(0.14)
	elif is_pressed():
		fill = fill.darkened(0.10)
	elif is_hovered():
		fill = fill.lightened(0.11)
	draw_colored_polygon(_outline, fill)
	var border := _outline.duplicate()
	border.append(_outline[0])
	var edge: Color = palette[1]
	draw_polyline(border, Color("efe7cb") if has_focus() else edge, 1.0)
	var seam_x := size.x if _outward < 0 else 0.0
	var line_x := seam_x + _outward
	draw_line(Vector2(line_x, CAP_INSET + 5), Vector2(line_x, size.y - CAP_INSET - 5),
		palette[2], 1.0)
	var arrow := Vector2(seam_x + _outward * (WIDTH * 0.5 + 1.0), roundf(size.y * 0.5))
	var direction := -_outward if _expanded else _outward
	draw_polyline(PackedVector2Array([
		arrow + Vector2(-direction * 2, -4),
		arrow + Vector2(direction * 2, 0),
		arrow + Vector2(-direction * 2, 4),
	]), Color("faf2dd"), 1.8)
