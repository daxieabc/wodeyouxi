class_name MapArt
extends RefCounted

const THEME := preload("res://assets/ui/map_icons/expedition_theme.tres")
const TAVERN_ATLAS := "res://assets/art/tavern_pixel/landmarks.png"
const TAVERN_REGIONS := [Rect2(132, 72, 545, 384), Rect2(855, 75, 551, 385), Rect2(138, 560, 547, 395)]
const TAVERN_SIGN := Rect2(1002, 641, 247, 253)
const LANDMARKS := [
	{"path": "res://assets/ui/map_icons/miniature_landmarks.png", "regions": {
		Room.Type.MONSTER: Rect2(125, 169, 336, 257),
		Room.Type.ELITE: Rect2(615, 109, 282, 320),
		Room.Type.TREASURE: Rect2(1070, 164, 355, 254),
		Room.Type.EVENT: Rect2(558, 632, 401, 259),
		Room.Type.BOSS: Rect2(1026, 632, 438, 259),
	}},
	{"path": "res://assets/ui/map_icons/miniature_landmarks_desert.png", "regions": {
		Room.Type.MONSTER: Rect2(131, 163, 309, 269),
		Room.Type.ELITE: Rect2(622, 106, 275, 327),
		Room.Type.TREASURE: Rect2(1064, 184, 363, 245),
		Room.Type.EVENT: Rect2(561, 624, 400, 279),
		Room.Type.BOSS: Rect2(1022, 633, 433, 270),
	}},
	{"path": "res://assets/ui/map_icons/miniature_landmarks_graveyard.png", "regions": {
		Room.Type.MONSTER: Rect2(96, 150, 342, 285),
		Room.Type.ELITE: Rect2(589, 85, 314, 351),
		Room.Type.TREASURE: Rect2(1053, 151, 388, 281),
		Room.Type.EVENT: Rect2(536, 595, 417, 302),
		Room.Type.BOSS: Rect2(1003, 598, 475, 294),
	}},
]
const NAMES := {
	Room.Type.MONSTER: "遭遇战", Room.Type.TREASURE: "训练营地",
	Room.Type.CAMPFIRE: "歇脚营火", Room.Type.SHOP: "旅人酒馆",
	Room.Type.BOSS: "首领要塞", Room.Type.EVENT: "旅途见闻",
	Room.Type.ELITE: "精英据点",
}
const FILES := {
	Room.Type.MONSTER: "battle", Room.Type.TREASURE: "training",
	Room.Type.CAMPFIRE: "campfire",
	Room.Type.BOSS: "boss", Room.Type.EVENT: "event",
	Room.Type.ELITE: "elite",
}
const DEFEAT_DESCRIPTION := "\n战败扣1格士气，敌方全员存活时扣2格。"
const BOSS_DEFEAT_DESCRIPTION := "战败扣3格士气，归零结束。\n尚有士气可免费重打，金币和经验减半。\n首次重打保留初战的士气属性加成。"
const CAMP_DESCRIPTION := "训练强化一名伙伴，合成后保留。\n也可休息恢复2格士气，满士气时改为本幕免费刷新2次。"
static var _textures: Dictionary = {}
static var _font: FontFile

static func room_description(type: Room.Type, chapter: int, difficulty: int) -> String:
	var text := ""
	match type:
		Room.Type.MONSTER:
			text = "普通战斗 · 金币与经验\n失利仍获得一半奖励。"
			if chapter == 0 and difficulty <= 1:
				text = "普通战斗 · 失利奖励减半，前三场普通战保底1经验。"
		Room.Type.ELITE: text = "精英战斗 · 额外金币、经验与一件装备\n敌人更强，失利仍获得一半金币与经验。"
		Room.Type.BOSS:
			text = BOSS_DEFEAT_DESCRIPTION
		Room.Type.TREASURE, Room.Type.CAMPFIRE:
			text = CAMP_DESCRIPTION
		Room.Type.SHOP:
			text = "装备铺 · 药坊 · 游乐桌\n可花5金选择一项战术，持续3战。"
		Room.Type.EVENT: text = "招募、装备或战术补给，可免费离开。"
	if type in [Room.Type.MONSTER, Room.Type.ELITE]:
		text += DEFEAT_DESCRIPTION
	return text

static func map_font() -> Font:
	return preload("res://scenes/ui/pixel_style.gd").font()

static func icon(type: Room.Type) -> Texture2D:
	if type == Room.Type.SHOP:
		return preload("res://scenes/ui/pixel_style.gd").atlas(TAVERN_ATLAS, TAVERN_SIGN)
	if not FILES.has(type):
		return null
	if not _textures.has(type):
		_textures[type] = preload("res://scenes/ui/pixel_style.gd").icon(FILES[type],Color("637d76"),6)
	return _textures.get(type)

static func landmark(type: Room.Type, chapter := 0) -> Texture2D:
	if type == Room.Type.SHOP:
		var region: Rect2 = TAVERN_REGIONS[clampi(chapter, 0, TAVERN_REGIONS.size() - 1)]
		return preload("res://scenes/ui/pixel_style.gd").atlas(TAVERN_ATLAS, region)
	if type == Room.Type.CAMPFIRE:
		type = Room.Type.TREASURE
	var sheet: Dictionary = LANDMARKS[clampi(chapter, 0, LANDMARKS.size() - 1)]
	var region: Rect2 = sheet.regions.get(type, Rect2())
	if not region.has_area():
		return null
	return preload("res://scenes/ui/pixel_style.gd").atlas(sheet.path, region)

static func landmark_draw_size(texture: Texture2D, bounds: Vector2) -> Vector2:
	var dimensions := texture.get_size()
	return dimensions * minf(bounds.x / dimensions.x, bounds.y / dimensions.y)

static func icon_hit_radius(type: Room.Type) -> float:
	return 66.0 if type == Room.Type.BOSS else 47.0

static func room_name(type: Room.Type) -> String:
	return NAMES.get(type, "未知地点")

static func paper_theme() -> Theme:
	var theme := THEME.duplicate(true) as Theme
	theme.default_font = map_font()
	theme.default_font_size = 16
	for state in ["normal", "hover", "pressed", "disabled", "focus", "panel"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("eee9d4") if state == "panel" else Color("bdcebd")
		if state == "hover":
			style.bg_color = Color("e0e5bc")
		elif state == "pressed":
			style.bg_color = Color("9fbabd")
		elif state == "disabled":
			style.bg_color = Color("cdd0c4")
		elif state == "focus":
			style.bg_color = Color.TRANSPARENT
		style.border_color = Color("4b6670") if state != "focus" else Color("397c84")
		style.set_border_width_all(2)
		style.border_width_bottom = 4 if state != "focus" else 2
		style.set_corner_radius_all(2)
		style.corner_detail = 1
		style.anti_aliasing = false
		if state != "focus":
			style.shadow_color = Color("38594e")
			style.shadow_size = 0
			style.shadow_offset = Vector2(4, 4)
		style.content_margin_left = 16 if state == "panel" else 12
		style.content_margin_right = style.content_margin_left
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		for type in ["Button", "OptionButton", "PanelContainer", "Panel"]:
			theme.set_stylebox(state, type, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		theme.set_color(state, "Button", Color("343842"))
		theme.set_color(state, "OptionButton", Color("343842"))
	theme.set_color("font_disabled_color", "Button", Color("87908a"))
	theme.set_color("font_color", "Label", Color("363744"))
	for type in ["Label", "Button", "OptionButton"]:
		theme.set_constant("outline_size", type, 0)
		theme.set_constant("shadow_offset_x", type, 0)
		theme.set_constant("shadow_offset_y", type, 0)
	var tooltip := StyleBoxFlat.new()
	tooltip.bg_color = Color("f5f1df")
	tooltip.border_color = Color("688a7b")
	tooltip.set_border_width_all(2)
	tooltip.set_content_margin_all(12)
	theme.set_stylebox("panel", "TooltipPanel", tooltip)
	theme.set_color("font_color", "TooltipLabel", Color("304d49"))
	theme.set_constant("outline_size", "TooltipLabel", 0)
	return theme
