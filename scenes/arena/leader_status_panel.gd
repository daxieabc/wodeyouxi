extends Control
## Level and experience live directly below the shop actions.
const INK := Color("574535")
const MUTED := Color("85725b")
const FOREST_STYLE := preload("res://scenes/card_shop/forest_shop_style.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const LEVEL_PLATES := [
	[Color("d2d5ba"), Color("7f8b74"), Color("6a785e")],
	[Color("e8d2ac"), DESERT.SHADE, DESERT.CLAY],
	[GRAVEYARD.SIDEBAR.header, GRAVEYARD.STONE, GRAVEYARD.PATINA],
]
const TRACKS := [
	[Color("9ca78e"), Color("8d6d3d")],
	[Color("c7a57f"), DESERT.TEAL_SHADOW],
	[GRAVEYARD.SIDEBAR.track, GRAVEYARD.PATINA],
]

var level_label: Label
var xp_label: Label
var xp_bar: ProgressBar
var _experience_caption: Label
var _last_level := -1
var _shop_chapter := -1

func _ready() -> void:
	custom_minimum_size = Vector2(0, 34)
	if size.x <= 0: size.x = 234
	if size.y <= 0: size.y = 34
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	level_label = _label("Level", "", Rect2(5, 4, 38, 26), Color("fff9e9"), 16, HORIZONTAL_ALIGNMENT_CENTER)
	level_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_experience_caption = _label("ExperienceCaption", "经验", Rect2(60, 6, 56, 20), MUTED, 12)
	xp_label = _label("Experience", "", Rect2(120, 6, 106, 20), INK, 13, HORIZONTAL_ALIGNMENT_RIGHT)
	xp_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	xp_bar = ProgressBar.new()
	xp_bar.name = "ExperienceBar"
	xp_bar.position = Vector2(60, 32)
	xp_bar.show_percentage = false
	xp_bar.add_theme_font_size_override("font_size", 1)
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(xp_bar)
	PlayerStats.player_level_changed.connect(_refresh)
	PlayerStats.player_xp_changed.connect(_refresh)
	GameLocale.language_changed.connect(_refresh.unbind(1))
	resized.connect(_layout_experience)
	set_battle_shop_style(0)

func set_battle_shop_style(chapter: int) -> void:
	if _shop_chapter == chapter:
		return
	_shop_chapter = chapter
	var list_colors := FOREST_STYLE.colors(chapter)
	_experience_caption.add_theme_color_override("font_color", list_colors.detail)
	xp_label.add_theme_color_override("font_color", list_colors.ink)
	_style_experience_bar()
	_layout_experience()
	_refresh()


func _style_experience_bar() -> void:
	var colors: Array = TRACKS[_shop_chapter]
	for part in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.bg_color = colors[0 if part == "background" else 1]
		style.set_corner_radius_all(1)
		xp_bar.add_theme_stylebox_override(part, style)


func _layout_experience() -> void:
	if not is_instance_valid(xp_bar): return
	var left := 51.0
	var label_top := 2.0
	var label_height := 19.0
	var available := maxf(1.0, size.x - left - 8.0)
	var caption_width := minf(56.0, available * 0.42)
	_fit_label(level_label, Rect2(5, 4, 38, 26))
	_fit_label(_experience_caption, Rect2(left, label_top, caption_width, label_height))
	_fit_label(xp_label, Rect2(left + 4.0 + caption_width, label_top,
		maxf(1.0, available - caption_width - 4.0), label_height))
	xp_bar.position = Vector2(left, 23)
	xp_bar.size = Vector2(available, 6)
	queue_redraw()

func _fit_label(label: Label, bounds: Rect2) -> void:
	label.position = bounds.position
	label.size = bounds.size
	var fit := label.get_node_or_null("LocalizedLayout")
	if fit:
		fit.bounds = bounds.size
		label.set_meta("localized_text_bounds", bounds.size)
		fit._queue_fit()

func _refresh() -> void:
	level_label.text = "Lv.%d" % PlayerStats.level
	if _last_level > 0 and _last_level != PlayerStats.level:
		preload("res://scenes/ui/ui_motion.gd").emphasize(level_label)
	_last_level = PlayerStats.level
	if PlayerStats.is_max_level():
		xp_label.text = GameLocale.text("经验已满")
		xp_bar.max_value = 1
		xp_bar.value = 1
	else:
		var needed := maxi(1, PlayerStats.get_current_xp_requirement())
		xp_label.text = "%d / %d" % [PlayerStats.xp, needed]
		xp_bar.max_value = needed
		xp_bar.value = PlayerStats.xp
	_refresh_hint()

func _refresh_hint() -> void:
	tooltip_text = "%s · Lv.%d\n%s %s" % [GameLocale.text(PlayerStats.character_name), PlayerStats.level,
		GameLocale.text("经验"), xp_label.text]

func _draw() -> void:
	var colors: Array = LEVEL_PLATES[_shop_chapter]
	draw_style_box(STONE.face(colors[0], colors[1]), Rect2(Vector2.ZERO, size))
	draw_style_box(STONE.face(colors[2], Color.TRANSPARENT, 0), Rect2(5, 5, 38, 24))

func _label(node_name: String, text: String, bounds: Rect2, color: Color, font_size: int, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = bounds.position
	label.size = bounds.size
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label, bounds.size, font_size, 11)
	return label
