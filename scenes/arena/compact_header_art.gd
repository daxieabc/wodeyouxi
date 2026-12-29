extends RefCounted
## Approved A: a light continuous rail, painted separately for each chapter.
const CHAPTER_KEYS := ["forest", "desert", "graveyard"]
const PALETTES := [
	{"ink": Color("30452e"), "muted": Color("58684b"), "edge": Color("a18e61"), "frame": Color("e1d8ae"), "track": Color("c6ceab"), "xp": Color("879f66")},
	{"ink": Color("55432b"), "muted": Color("756141"), "edge": Color("b28b59"), "frame": Color("e7c995"), "track": Color("d7c59e"), "xp": Color("74a29a")},
	{"ink": Color("304751"), "muted": Color("52676e"), "edge": Color("7c9398"), "frame": Color("c3d0cf"), "track": Color("aabdbc"), "xp": Color("789ba2")},
]
static var _textures: Dictionary = {}

static func texture(part: String, chapter := 0) -> Texture2D:
	return preload("res://scenes/arena/pixel_battle_art.gd").texture(chapter,"panel" if part == "bar" else "blue_button")

static func palette(chapter: int) -> Dictionary:
	return PALETTES[clampi(chapter, 0, PALETTES.size() - 1)]

static func add(parent: Control, node_name: String, part: String, bounds: Rect2, chapter := 0) -> Control:
	var sprite := preload("res://scenes/arena/pixel_battle_frame.gd").new()
	sprite.name = node_name
	sprite.part = "panel" if part == "bar" else "blue_button"
	sprite.edge = 18
	sprite.chapter_index = chapter
	sprite.position = bounds.position
	sprite.size = bounds.size
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(sprite)
	return sprite
