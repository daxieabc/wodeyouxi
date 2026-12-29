extends RefCounted
## Painted terrain from the nine-cell sheet, in reading order.
const SHEET := preload("res://assets/environments/battle/storybook_terrain.png")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
static var _grave_sprite: Texture2D

static func _tile(index: int, gutter := 0.0) -> AtlasTexture:
	var cell := SHEET.get_size() / 3.0
	var origin := Vector2(index % 3, floori(index / 3.0)) * cell
	return PIXELS.atlas(SHEET.resource_path, Rect2(origin, cell).grow(-gutter))

static func grave_texture() -> Texture2D:
	if not _grave_sprite:
		# Static units use the skin's natural pixel size.
		var image := _tile(7).get_image()
		image.resize(64, 64, Image.INTERPOLATE_LANCZOS)
		_grave_sprite = ImageTexture.create_from_image(image)
	return _grave_sprite

static func draw_cell(canvas: CanvasItem, rect: Rect2, kind: String, variant_index: int, _chapter := 0, covered := false) -> void:
	var tile: int
	match kind:
		"grass": tile = posmod(variant_index, 3)
		"quicksand": tile = 3 + posmod(variant_index, 2)
		"spring": tile = 5 + posmod(variant_index, 2)
		"grave":
			# The plot sits beneath the marker and remains when it is destroyed.
			rect = Rect2(rect.position + rect.size * Vector2(0.0625, 0.4375), rect.size * Vector2(0.875, 0.6))
			canvas.draw_texture_rect(_tile(8), rect, false)
			return
		_: return
	# The art has a clear gutter. Keep the painted surface close to a full board cell.
	var foliage := Color("91a295d0") if covered and kind == "grass" else Color.WHITE
	canvas.draw_texture_rect(_tile(tile, 24.0), rect, false, foliage)
