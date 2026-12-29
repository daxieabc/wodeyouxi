extends RefCounted

const HALL := preload("res://scenes/expedition_room/camp_hall_art.gd")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const MORALE := preload("res://scenes/ui/morale_display.gd")
const PAINT := preload("res://scenes/ui/waypoint_art.gd")
const CHAPTERS := ["第一幕 · 森林", "第二幕 · 沙漠", "第三幕 · 墓地"]
const PALETTES := [
	{
		"ground": Color("243530"), "wallet": Color("4d6057"), "ink": Color("f7efda"),
		"muted": Color("d2dccc"), "gold": Color("dcbd86"), "empty": Color("889489"),
		"button": Color(0.99, 1.06, 1.02), "button_ink": Color("283932"),
	},
	{
		"ground": Color("382f28"), "wallet": Color("625144"), "ink": Color("fff0dc"),
		"muted": Color("ead7b9"), "gold": Color("dfb67b"), "empty": Color("9a8470"),
		"button": Color(1.10, 0.99, 0.84), "button_ink": Color("433226"),
	},
	{
		"ground": Color("283440"), "wallet": Color("485365"), "ink": Color("f4eef0"),
		"muted": Color("d9dde7"), "gold": Color("d7ba90"), "empty": Color("7d8596"),
		"button": Color(0.87, 0.98, 1.15), "button_ink": Color("283646"),
	},
]


static func build(camp: Control, chapter: int) -> void:
	var home: Control = camp.home_panel
	var palette: Dictionary = PALETTES[chapter]
	var body := FontVariation.new()
	body.base_font = preload(TYPOGRAPHY.PROPORTIONAL_FONT_PATH)
	var heading := _label(home, "Chapter", CHAPTERS[chapter], Rect2(52, 32, 440, 38), TYPOGRAPHY.NATIVE_COMPACT_FONT, 24, palette.ink)
	var title := _label(home, "EmbeddedCampTitle", HALL.TITLES[chapter], Rect2(50, 70, 470, 65), PIXELS.font_at(48), 48, palette.ink)
	for label: Label in [heading, title]:
		label.add_theme_color_override("font_outline_color", palette.ground.darkened(0.22))
		label.add_theme_constant_override("outline_size", 2)
	camp.home_gold_label = build_wallet(home, body, palette)

	var footer := Control.new()
	footer.name = "CampActions"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -202
	_ground_shadow(footer, palette.ground)
	var rule := _label(footer, "ActionRule", "每处营地只能行动一次", Rect2(66, 28, 354, 36), body, 20, palette.ink)
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule.add_theme_stylebox_override("normal", PAINT.frame(Color(palette.ground, 0.91), Color(palette.gold, 0.58)))
	var fire := PAINT.activity_icon(false)
	var target := PAINT.activity_icon(true)
	camp.rest_entrance = _entry(footer, "RestEntrance", "篝火休息", fire, 66, body, palette, camp.show_view.bind("rest"))
	camp.training_entrance = _entry(footer, "TrainingEntrance", "动物训练", target, 474, body, palette, camp.show_view.bind("training"))
	camp.continue_button = _continue_button(footer, palette, camp._continue)


static func build_wallet(home: Control, body: Font, palette: Dictionary) -> Label:
	var wallet := Control.new()
	wallet.name = "HomeWallet"
	wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(wallet)
	wallet.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	wallet.offset_left = -378
	wallet.offset_right = -35
	wallet.offset_top = 29
	wallet.offset_bottom = 101
	PAINT.panel_art(wallet, Rect2(0, 0, 343, 72), palette.wallet, 0.91)

	var morale := MORALE.attach(wallet, Rect2(19, 12, 170, 41), true, true)
	morale.text_font = body
	morale.text_size = 20
	morale.caption_color = palette.ink
	morale.compact_slots = true
	morale.filled_color = palette.gold
	morale.empty_fill = palette.empty
	_rule(wallet, Rect2(200, 16, 1, 33), Color(palette.muted, 0.23))
	_image(wallet, PIXELS.icon("coin", palette.gold, 2), Rect2(218, 21, 22, 22))
	return _label(wallet, "Gold", "金币 %d" % PlayerStats.gold, Rect2(248, 12, 87, 38), body, 20, palette.ink)


static func _ground_shadow(footer: Control, tint: Color) -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.54, 0.79, 1.0])
	gradient.colors = PackedColorArray([Color(tint, 0.0), Color(tint, 0.043), Color(tint, 0.204), Color(tint, 0.322), Color(tint, 0.412)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 4
	texture.height = 202
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(0, 1)
	var shadow := _image(footer, texture, Rect2())
	shadow.name = "GroundShade"
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shadow.stretch_mode = TextureRect.STRETCH_SCALE
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func _entry(footer: Control, node_name: String, title: String, icon: Texture2D, x: float, body: Font, palette: Dictionary, open: Callable) -> Button:
	var button := _button(footer, node_name, Rect2(x, 73, 354, 80), open)
	button.accessibility_name = title
	button.add_theme_stylebox_override("normal", PAINT.frame(Color(palette.ground, 0.86), Color(palette.gold, 0.73)))
	button.add_theme_stylebox_override("disabled", PAINT.frame(Color(palette.ground, 0.77), Color(palette.muted, 0.30)))
	button.add_theme_stylebox_override("hover", PAINT.frame(Color(palette.wallet, 0.95), palette.gold))
	button.add_theme_stylebox_override("pressed", PAINT.frame(Color(palette.ground, 0.78), palette.gold))
	button.add_theme_stylebox_override("focus", PAINT.frame(Color.TRANSPARENT, Color(palette.muted, 0.75)))
	var mark := _image(button, icon, Rect2(12, 17, 42, 45))
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_label(button, "EntranceTitle", title, Rect2(66, 0, 259, 45), PIXELS.font_at(32), 32, palette.ink)
	_label(button, "EntranceHint", "", Rect2(68, 42, 256, 33), body, 20, palette.muted)
	_label(button, "Chevron", "›", Rect2(327, 18, 17, 36), TYPOGRAPHY.NATIVE_COMPACT_FONT, 24, palette.muted)
	return button


static func _continue_button(footer: Control, palette: Dictionary, advance: Callable) -> Button:
	var button := _button(footer, "ContinueJourney", Rect2(1001, 84, 210, 55), advance)
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -279
	button.offset_right = -69
	button.offset_top = 84
	button.offset_bottom = 139
	button.text = "继续旅程"
	PAINT.style_button(button, palette.button, palette.button_ink, palette.muted)
	button.set_meta("exit_face", button.get_theme_stylebox("normal"))
	button.set_meta("skip_face", PAINT.frame(Color(palette.ground, 0.80), Color(palette.muted, 0.55)))
	FIT.bind(button, Vector2(210, 55), 24, 16)
	return button


static func emphasize_exit(button: Button, chapter: int, acted: bool) -> void:
	var colors: Dictionary = PALETTES[chapter]
	button.add_theme_stylebox_override("normal", button.get_meta("exit_face" if acted else "skip_face"))
	button.add_theme_color_override("font_color", colors.button_ink if acted else colors.muted)
	button.add_theme_color_override("font_focus_color", colors.button_ink if acted else colors.ink)


static func _button(parent: Control, node_name: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.position = rect.position
	button.size = rect.size
	button.set_meta("pixel_ui", true)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button


static func _label(parent: Control, node_name: String, text: String, rect: Rect2, font: Font, pixels: int, ink: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", ink)
	parent.add_child(label)
	FIT.bind(label, rect.size, pixels, 16)
	return label


static func _image(parent: Control, texture: Texture2D, rect: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture = texture
	image.material = preload("res://assets/shaders/expedition_icon.tres")
	image.position = rect.position
	image.size = rect.size
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


static func _rule(parent: Control, rect: Rect2, ink: Color) -> void:
	var line := ColorRect.new()
	line.position = rect.position
	line.size = rect.size
	line.color = ink
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
