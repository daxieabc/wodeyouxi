extends RefCounted
## The generated art is copied/cut losslessly; only Godot display geometry scales it.
const CHAPTERS := ["forest","desert","graveyard"]
static var _textures: Dictionary = {}

static func texture(chapter: int, prop: String) -> Texture2D:
	var path := "res://assets/ui/camp_board/%s/%s.png" % [CHAPTERS[clampi(chapter,0,2)],prop]
	if not _textures.has(path): _textures[path] = load(path) as Texture2D
	return _textures[path]

static func fitted_rect(image: Texture2D, bounds: Rect2) -> Rect2:
	if image == null: return Rect2()
	var dimensions := image.get_size()
	var scale_factor := minf(bounds.size.x/dimensions.x,bounds.size.y/dimensions.y)
	var fitted := (dimensions*scale_factor).floor()
	return Rect2((bounds.position+(bounds.size-fitted)/2).floor(),fitted)

static func draw_prop(canvas: CanvasItem, chapter: int, prop: String, bounds: Rect2, tint := Color.WHITE) -> void:
	var image := texture(chapter,prop)
	if image: canvas.draw_texture_rect(image,fitted_rect(image,bounds),false,tint)
