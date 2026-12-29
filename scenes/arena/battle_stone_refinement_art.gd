extends RefCounted
## Original generated sheets, sampled directly without editing their pixels.
const KEYS := ["forest", "desert", "graveyard"]
const BOARDS := [Rect2(29,140,964,724),Rect2(36,149,926,692),Rect2(18,146,951,686)]
static var _images: Dictionary = {}

static func board_path(chapter: int) -> String:
	return "res://assets/ui/battle_stone/%s.png" % KEYS[clampi(chapter, 0, 2)]

static func board(chapter: int) -> AtlasTexture:
	var key := board_path(chapter)
	if not _images.has(key):
		var image := AtlasTexture.new()
		image.atlas = preload("res://scenes/ui/transition_assets.gd").take(key)
		image.region = BOARDS[clampi(chapter, 0, 2)]
		image.filter_clip = true
		_images[key] = image
	return _images[key]
