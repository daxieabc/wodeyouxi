extends RefCounted

const PLATE := preload("res://assets/ui/battle_stone/forest_shop_list.png")
const SMALL_FONT := preload("res://assets/font/fusion-pixel-12px-proportional-zh_hans.ttf")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const INK := Color("2b382d")
const DETAIL := Color("455744")
const PRICE := Color("735524")
const RULE := Color("a4aa95")
const HIGHLIGHT := Color("dbe1c9")
const ACCENT := Color("687c53")
const LIGHT_TEXT := Color("f3f0df")
const COLORS := {
	"ink": INK, "detail": DETAIL, "price": PRICE, "rule": RULE, "highlight": HIGHLIGHT, "accent": ACCENT,
	"button": Color("536654"), "xp": Color("64755d"),
}


static func colors(chapter: int) -> Dictionary:
	match chapter:
		1: return DESERT.SHOP
		2: return GRAVEYARD.SHOP
		_: return COLORS


static func panel(chapter := 0) -> StyleBox:
	if chapter != 0:
		var bare := StyleBoxEmpty.new()
		bare.content_margin_left = 10
		bare.content_margin_right = 10
		bare.content_margin_top = 8
		bare.content_margin_bottom = 8
		return bare
	var skin := StyleBoxTexture.new()
	skin.texture = PLATE
	skin.set_texture_margin_all(12)
	skin.content_margin_left = 10
	skin.content_margin_right = 10
	skin.content_margin_top = 8
	skin.content_margin_bottom = 8
	return skin


static func button(control: Button, fill: Color, ink := LIGHT_TEXT, edge := Color("4a594a")) -> void:
	var fills := {
		"normal": fill,
		"hover": fill.lightened(0.13),
		"pressed": fill.darkened(0.14),
		"hover_pressed": fill.darkened(0.06),
		"disabled": fill.lerp(Color("a4aa97"), 0.45),
	}
	for state: String in fills:
		control.add_theme_stylebox_override(state, STONE.face(fills[state], edge))
	var focus := STONE.face(Color.TRANSPARENT, Color("ebe9c9"))
	control.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		control.add_theme_color_override(state, ink)
	control.add_theme_color_override("font_disabled_color", Color(ink, 0.64))
