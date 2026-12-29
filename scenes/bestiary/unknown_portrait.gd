extends Control
## The same neutral pixel silhouette for every undiscovered animal.
## No species texture, outline, animation or identifier is loaded here.

const OUTLINE := Color("657168")
const FILL := Color("919d91")
const QUESTION := Color("f0f3e7")
const QUESTION_PIXELS := [
	"01110",
	"11011",
	"00011",
	"00110",
	"00100",
	"00000",
	"00100",
]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)

func _draw() -> void:
	var unit := maxf(1.0, floorf(minf(size.x, size.y) / 56.0))
	var origin := ((size - Vector2.ONE * 56.0 * unit) / 2.0).floor()
	draw_set_transform(origin, 0.0, Vector2.ONE * unit)
	# Rounded, stepped ears and a broad body deliberately avoid species-specific marks.
	var body := PackedVector2Array([
		Vector2(8,11), Vector2(12,7), Vector2(19,7), Vector2(23,12),
		Vector2(33,12), Vector2(37,7), Vector2(44,7), Vector2(48,11),
		Vector2(48,23), Vector2(44,27), Vector2(45,37), Vector2(49,41),
		Vector2(49,48), Vector2(43,52), Vector2(13,52), Vector2(7,48),
		Vector2(7,41), Vector2(11,37), Vector2(12,27), Vector2(8,23),
	])
	draw_colored_polygon(body, FILL)
	var closed := body.duplicate()
	closed.append(body[0])
	draw_polyline(closed, OUTLINE, 2.0, false)
	for row in QUESTION_PIXELS.size():
		for col in QUESTION_PIXELS[row].length():
			if QUESTION_PIXELS[row][col] == "1":
				draw_rect(Rect2(Vector2(20 + col * 3, 20 + row * 3), Vector2(3,3)), QUESTION)
