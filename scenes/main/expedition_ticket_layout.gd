extends RefCounted
## A single sheet of painted paper under the native confirmation controls.
const STYLE = preload("res://scenes/main/profile_journal_style.gd")
const LAYOUT = preload("res://scenes/ui/localized_layout.gd")
const NOTE = preload("res://assets/ui/expedition_ticket/journey_note.png")
const WINDOW_SIZE := Vector2i(640, 386)
const SIDE_MARGIN := 38
const TOP_MARGIN := 24
const BOTTOM_MARGIN := 22
const CONTENT_SIZE := Vector2(WINDOW_SIZE) - Vector2(SIDE_MARGIN * 2, TOP_MARGIN + BOTTOM_MARGIN)

static func frame() -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = NOTE
	box.content_margin_left = SIDE_MARGIN
	box.content_margin_right = SIDE_MARGIN
	box.content_margin_top = TOP_MARGIN
	box.content_margin_bottom = BOTTOM_MARGIN
	return box

static func build(view: AcceptDialog) -> void:
	view.content = Control.new()
	view.content.name = "ExpeditionCard"
	view.content.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.content.custom_minimum_size = CONTENT_SIZE
	view.content.size = CONTENT_SIZE
	view.add_child(view.content)

	var profile_width := 202.0
	var profile_x := CONTENT_SIZE.x - profile_width - 12
	var emblem_x := profile_x - 32
	var heading := label(view.content, "开始新游戏？", Vector2.ZERO, Vector2(emblem_x - 24, 52), 32)
	heading.name = "Heading"

	var emblem := STYLE.PIXELS.icon("paw", Color("68745d"), 2)
	STYLE.artwork(view.content, "ProfileEmblem", emblem, Vector2(emblem_x, 6), emblem.get_size())
	var caption := label(view.content, "当前档案", Vector2(profile_x, 0), Vector2(profile_width, 30), 16)
	caption.name = "ProfileCaption"
	caption.add_theme_color_override("font_color", STYLE.ARCHIVE_MUTED)
	view.profile_name = label(view.content, "", Vector2(profile_x, 30), Vector2(profile_width, 42), 16)
	view.profile_name.name = "ProfileName"
	view.profile_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	var message := label(view.content, "这份档案还有一场未完成的游戏。", Vector2(0, 68), Vector2(CONTENT_SIZE.x, 34), 16)
	message.name = "Message"

	var notice := Panel.new()
	notice.name = "ReplacementNotice"
	notice.position = Vector2(0, 114)
	notice.size = Vector2(CONTENT_SIZE.x, 66)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_theme_stylebox_override("panel", STYLE.paper(Color("f1e0d5"), Color("bc9580")))
	view.content.add_child(notice)
	_warning_icon(notice)
	var warning := label(notice, "完成开局选择后，当前游戏进度将被替换。", Vector2(54, 7), Vector2(CONTENT_SIZE.x - 70, 52), 16)
	warning.name = "WarningText"
	warning.add_theme_color_override("font_color", Color("6d4133"))

	var retained := label(view.content, "以下内容保留", Vector2(0, 195), Vector2(138, 28), 16)
	retained.name = "RetainedHeading"
	retained.add_theme_color_override("font_color", STYLE.ARCHIVE_MUTED)
	var rule := ColorRect.new()
	rule.color = Color("b3ab96")
	rule.position = Vector2(146, 209)
	rule.size = Vector2(CONTENT_SIZE.x - 146, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.content.add_child(rule)

	var captions := ["动物收藏", "远征币", "难度解锁"]
	var icons := ["paw", "coin", "mountain"]
	var column_width := CONTENT_SIZE.x / captions.size()
	for index in captions.size():
		var left := column_width * index
		var tint := Color("947956") if icons[index] == "coin" else STYLE.ARCHIVE_MUTED
		var icon := STYLE.PIXELS.icon(icons[index], tint, 2)
		STYLE.artwork(view.content, "RetainedIcon%d" % index, icon, Vector2(left + 2, 235), icon.get_size())
		var item := label(view.content, captions[index], Vector2(left + 32, 226), Vector2(column_width - 40, 40), 16)
		item.name = "Retained%d" % index

static func label(parent: Control, text: String, at: Vector2, bounds: Vector2, font_size: int) -> Label:
	var node := Label.new()
	node.text = text
	node.position = at
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.clip_text = true
	node.size = bounds
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", STYLE.PIXELS.font_at(font_size))
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", STYLE.INK)
	parent.add_child(node)
	LAYOUT.bind(node, bounds, font_size, 16)
	return node

static func _warning_icon(parent: Control) -> void:
	var icon := Control.new()
	icon.name = "WarningIcon"
	icon.position = Vector2(12, 17)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		for row in 16:
			icon.draw_rect(Rect2(17 - row, row * 2, row * 2 + 1, 2), Color("985d49"))
		icon.draw_rect(Rect2(16, 9, 3, 11), Color("fff3e9"))
		icon.draw_rect(Rect2(16, 24, 3, 3), Color("fff3e9"))
	)
	parent.add_child(icon)
