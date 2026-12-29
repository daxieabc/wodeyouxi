extends RefCounted

const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const ROOT := "res://assets/art/tavern_pixel/"
const CHROME := {
	"title": Rect2(60, 35, 1482, 442),
	"status": Rect2(118, 536, 1366, 199),
	"button": Rect2(122, 784, 1358, 169),
}
const PROPS := {
	"card_face": Rect2(219, 34, 284, 407),
	"card_back": Rect2(691, 34, 291, 407),
	"die": Rect2(1184, 119, 292, 281),
	"wheel": Rect2(145, 482, 421, 430),
	"coin": Rect2(712, 566, 259, 269),
	"pointer": Rect2(1211, 559, 247, 321),
}

static func texture(key: String) -> AtlasTexture:
	return PIXELS.atlas(ROOT + "chrome.png", CHROME[key])

static func prop(key: String) -> AtlasTexture:
	return PIXELS.atlas(ROOT + "games.png", PROPS[key])

static func heading_font() -> Font:
	return PIXELS.font()

