extends RefCounted
## Environment surfaces only. Units, relic artwork and game state are never altered.

const ROOT := "res://assets/environments/scenes/"
const PAPER := Color("eee9d4")

static func backdrop(parent: Control, file := "field_station", veil := 0.0) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = "ExpeditionBackdrop"
	picture.material = preload("res://scenes/expedition_room/storybook_still.tres")
	picture.texture = load(ROOT + file + ".png")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if veil > 0.0:
		var wash := ColorRect.new()
		wash.color = Color(PAPER, veil)
		wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(wash)
		wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return picture
