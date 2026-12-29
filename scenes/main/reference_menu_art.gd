extends TextureRect
## Fixed Chinese UI artwork from the approved preview, on real Godot controls.
## Keep the source untouched; the material keys its glyphs at draw time.
const SOURCE = preload("res://assets/ui/main_menu/reference_ui_source.png")
const MASK = preload("res://scenes/main/reference_menu_art.gdshader")
const JOURNEY_CAPTION_SIZE := Vector2(232, 51)
const JOURNEY_HOVER_SCALE := 1.12
const REGIONS := {
	"title": Rect2(495, 121, 645, 114),
	"start": Rect2(703, 319, 262, 58),
	"menu_paw": Rect2(616, 328, 46, 40),
	"continue": Rect2(694, 428, 232, 51),
	"recruit": Rect2(186, 915, 236, 42),
	"bestiary": Rect2(565, 915, 231, 42),
	"settings": Rect2(945, 913, 146, 47),
	"exit": Rect2(1222, 915, 233, 41),
	"profile": Rect2(46, 26, 55, 49),
}
var button: Button
var key := ""
var _translated_caption: Label
var _caption_hovered := false

func _init(art_key: String, parent_button: Button = null) -> void:
	key = art_key
	name = "ReferenceArtwork"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var atlas := AtlasTexture.new()
	atlas.atlas = SOURCE
	atlas.region = REGIONS[key]
	atlas.filter_clip = true
	texture = atlas
	var mask := ShaderMaterial.new()
	mask.shader = MASK
	mask.set_shader_parameter("light_glyph", key in ["start", "menu_paw"])
	material = mask
	if parent_button and key in ["start", "continue"]:
		_translated_caption = Label.new()
		_translated_caption.name = "TranslatedCaption"
		_translated_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_translated_caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_translated_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_translated_caption.add_theme_color_override("font_color", Color.WHITE)
		_translated_caption.hide()
		add_child(_translated_caption)
		_translated_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent_button.mouse_entered.connect(_zoom_caption.bind(true))
		parent_button.mouse_exited.connect(_zoom_caption.bind(false))
	set_button(parent_button)

func set_button(target: Button) -> void:
	if button == target: return
	if is_instance_valid(button): button.draw.disconnect(refresh)
	button = target
	if is_instance_valid(button):
		# BaseButton redraws when hover, press, focus or disabled state changes.
		# Reading it here keeps artwork and native button feedback in sync.
		button.draw.connect(refresh)
		refresh()

func place(scale_factor: float, center: Vector2) -> void:
	var display_size: Vector2 = REGIONS[key].size
	size = (display_size * scale_factor).round()
	position = (center - size * 0.5).round()
	refresh()

func place_journey_caption(scale_factor: float, center: Vector2, use_art: bool) -> void:
	# The Chinese artwork and translated label share one hover transform.
	self_modulate = Color.WHITE if use_art else Color.TRANSPARENT
	_translated_caption.visible = not use_art
	var dimensions := (JOURNEY_CAPTION_SIZE * scale_factor).round()
	if not use_art:
		var font := button.get_theme_font("font")
		var pixels := button.get_theme_font_size("font_size")
		var caption := GameLocale.text(button.text)
		_translated_caption.add_theme_font_override("font", font)
		_translated_caption.add_theme_font_size_override("font_size", pixels)
		_translated_caption.text = caption
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		dimensions = Vector2(ceilf(width), ceilf(font.get_height(pixels)))
	size = dimensions
	pivot_offset = size * 0.5
	position = (center - pivot_offset).round()
	refresh()

func _zoom_caption(hovered: bool) -> void:
	_caption_hovered = hovered
	refresh()

func refresh() -> void:
	if not is_instance_valid(button): return
	var state := "normal"
	match button.get_draw_mode():
		BaseButton.DRAW_DISABLED: state = "disabled"
		BaseButton.DRAW_HOVER: state = "hover"
		BaseButton.DRAW_PRESSED: state = "pressed"
		BaseButton.DRAW_HOVER_PRESSED: state = "hover_pressed"
	if _translated_caption:
		scale = Vector2.ONE * (JOURNEY_HOVER_SCALE if _caption_hovered and not button.disabled else 1.0)
	if not button.disabled and (_caption_hovered or key == "menu_paw"):
		state = "hover"
	elif state == "normal" and button.has_focus(true):
		state = "focus"
	var color := button.get_theme_color("icon_%s_color" % state)
	material.set_shader_parameter("ink", color)
	if _translated_caption: _translated_caption.self_modulate = color
