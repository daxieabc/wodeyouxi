extends Node
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const COMPACT_FONT := preload("res://assets/font/fusion-pixel-12px-proportional-zh_hans.ttf")
## Fits translated text inside authored UI bounds without changing its source text.
## Updates on text/minimum-size and locale changes, never on a frame timer.

var target: Control
var bounds := Vector2.ZERO
var original_font := 16
var minimum_font := 12
var original_clip := false
var queued := false
var applying := false
var initialized := false
var centered_icon := false
var icon_styles: Dictionary = {}
var icon_faces: Dictionary = {}
var _regular_font: Font
var _had_font_override := false

static func bind(control: Control, dimensions: Vector2, font_size := 16, smallest := 12) -> void:
	if dimensions.x <= 0.0 or control.has_node("LocalizedLayout"):
		return
	var behavior = load("res://scenes/ui/localized_layout.gd").new()
	behavior.name = "LocalizedLayout"
	behavior.target = control
	behavior.bounds = dimensions
	behavior.original_font = font_size
	behavior.minimum_font = mini(font_size, smallest)
	behavior.original_clip = control.clip_text if control is Label or control is Button else false
	control.set_meta("localized_text_bounds", dimensions)
	control.add_child(behavior)

func _ready() -> void:
	GameLocale.language_changed.connect(_on_language_changed)
	target.minimum_size_changed.connect(_queue_fit)
	target.resized.connect(_queue_fit)
	target.draw.connect(_queue_fit)
	_queue_fit()

func _on_language_changed(_locale: String) -> void:
	_queue_fit()

func _queue_fit() -> void:
	if queued or applying or not is_inside_tree(): return
	queued = true
	call_deferred("_fit")

func _fit() -> void:
	queued = false
	if not is_instance_valid(target) or not target.is_inside_tree(): return
	if not initialized:
		# Constructors may apply their final font styling after binding us.
		# Preserve that finished Chinese style rather than an earlier default.
		original_font = target.get_theme_font_size("font_size")
		minimum_font = mini(minimum_font, original_font)
		initialized = true
	applying = true
	var font_size := original_font
	var literal_text: bool = target.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED
	if target is Label or target is Button:
		var translated := String(target.text) if literal_text else GameLocale.text(target.text)
		var available := bounds
		if target is Label:
			available -= target.get_theme_stylebox("normal").get_minimum_size()
		if target is Button:
			# Native Button pins a left icon to the margin even with centered text.
			# Fit the complete caption before centering that group below. Keep
			# OptionButtons and deliberately left-aligned lists unchanged.
			if target.icon and not target is OptionButton and target.alignment == HORIZONTAL_ALIGNMENT_CENTER:
				centered_icon = true
			var face: StyleBox = _base_icon_style("normal") if centered_icon else target.get_theme_stylebox("normal")
			available -= face.get_minimum_size()
			if target.icon:
				available.x -= target.icon.get_width() + target.get_theme_constant("h_separation")
		var font := target.get_theme_font("font")
		if _regular_font:
			# Re-measure in the full-size face as text, locale or bounds change.
			# A restyled control may already have replaced our compact override.
			# Some labels request 14px before typography snaps them to 16px.
			# Do not confuse our 12px fallback with that original request.
			if font == COMPACT_FONT:
				font = _regular_font
			else:
				_regular_font = null
		var pixel_text := PIXELS.is_pixel_font(font)
		var smallest := minimum_font
		if pixel_text:
			font_size = PIXELS.native_font_size(font_size)
			smallest = PIXELS.native_font_size(smallest)
		var wrapped: bool = target is Label and target.autowrap_mode != TextServer.AUTOWRAP_OFF
		while font_size > smallest:
			var measured := _text_extent(translated, font, font_size, available.x, wrapped)
			# A clipped Label drops the whole line when it is even one pixel too
			# tall. Paper-font metrics must fit the actual height, without tolerance.
			if measured.x <= available.x + 1.0 and (available.y <= 0 or ceilf(measured.y) <= available.y): break
			font_size = PIXELS.smaller_font_size(font_size) if pixel_text else font_size - 1
		# Unifont is a 16px grid. A 12px native proportional face keeps long
		# translated captions sharp where scaling that grid would lose strokes.
		var compact := false
		if pixel_text and font_size == PIXELS.FONT_GRID and minimum_font <= 12 and GameLocale.uses_wide_layout():
			var extent := _text_extent(translated, font, font_size, available.x, wrapped)
			compact = extent.x > available.x + 1.0 or (available.y > 0 and ceilf(extent.y) > available.y)
		if compact:
			if not _regular_font:
				_regular_font = font
				_had_font_override = target.has_theme_font_override("font")
				target.add_theme_font_override("font", COMPACT_FONT)
			font = COMPACT_FONT
			font_size = 12
		elif _regular_font:
			if _had_font_override:
				target.add_theme_font_override("font", _regular_font)
			else:
				target.remove_theme_font_override("font")
			_regular_font = null
		if target is Label or target is Button: target.clip_text = true
		if centered_icon and target.icon:
			_center_icon_caption(font.get_string_size(translated, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	else:
		if target is Label or target is Button: target.clip_text = original_clip
	if target.get_theme_font_size("font_size") != font_size:
		target.add_theme_font_size_override("font_size", font_size)
	# Fixed-position controls can already have expanded to the untranslated
	# minimum width. Restore their authored extent once the text fits.
	if not target.get_parent() is Container and bounds.y > 0:
		target.size = bounds
	applying = false

func _text_extent(text: String, font: Font, pixels: int, width: float, wrapped: bool) -> Vector2:
	# Font.get_multiline_string_size reports glyph bounds, which can be shorter
	# than Label's line boxes. Use shaped line counts and full ascent/descent so
	# fitting cannot approve a line that Label then hides completely.
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY
	if wrapped:
		paragraph.break_flags |= TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.width = maxf(1, width)
	paragraph.add_string(text, font, pixels)
	var extent := Vector2.ZERO
	for index in paragraph.get_line_count():
		var line := paragraph.get_line_size(index)
		extent.x = maxf(extent.x, line.x)
		extent.y += maxf(line.y, font.get_height(pixels))
	if target is Label:
		extent.y += maxi(0, paragraph.get_line_count() - 1) * target.get_theme_constant("line_spacing")
	return extent

func _base_icon_style(state: String) -> StyleBox:
	var current := target.get_theme_stylebox(state)
	# A selected tab can be restyled by its screen. Rebase on that new style,
	# never on an inset calculated by this helper, and never edit cached skins.
	if not icon_faces.has(state) or current != icon_faces[state]:
		icon_styles[state] = current
	return icon_styles[state]

func _center_icon_caption(text_width: float) -> void:
	var content_width: float = text_width + target.icon.get_width() + target.get_theme_constant("h_separation")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var original := _base_icon_style(state)
		var inset := maxf(original.get_content_margin(SIDE_LEFT), floorf((bounds.x - content_width) * 0.5))
		var applied: StyleBox = icon_faces.get(state)
		if applied and target.get_theme_stylebox(state) == applied and is_equal_approx(applied.content_margin_left, inset): continue
		var face := original.duplicate() as StyleBox
		face.content_margin_left = inset
		icon_faces[state] = face
		target.add_theme_stylebox_override(state, face)
	# Left alignment keeps icon and text together; the inset centers the group.
	target.alignment = HORIZONTAL_ALIGNMENT_LEFT
