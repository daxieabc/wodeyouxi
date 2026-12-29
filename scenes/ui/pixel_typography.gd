extends RefCounted
## Normalize live text after construction and theme changes, without frame polling.
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const NATIVE_COMPACT_FONT := preload("res://assets/font/fusion-pixel-12px-proportional-zh_hans.ttf")
const PROPORTIONAL_FONT_PATH := "res://assets/font/fusion-pixel-10px-proportional-zh_hans.ttf"
const PROPORTIONAL_BODY_SIZE := 20
const PROPORTIONAL_TITLE_SIZE := 30
const PROPORTIONAL_DISPLAY_SIZE := 40

static func is_proportional_font(face: Font, pixels: int) -> bool:
	if pixels not in [PROPORTIONAL_BODY_SIZE, PROPORTIONAL_TITLE_SIZE, PROPORTIONAL_DISPLAY_SIZE]:
		return false
	return face is FontVariation and face.base_font != null and face.base_font.resource_path == PROPORTIONAL_FONT_PATH

static func uses_native_override(face: Font, pixels: int) -> bool:
	return (face == NATIVE_COMPACT_FONT and (pixels == 12 or pixels == 24)) or is_proportional_font(face, pixels)

static func observe(node: Node) -> void:
	if node is Label or node is BaseButton or node is RichTextLabel or node is LineEdit or node is TextEdit or node is PopupMenu:
		_bind.call_deferred(node.get_instance_id())

static func _bind(instance_id: int) -> void:
	var control = instance_from_id(instance_id)
	if not is_instance_valid(control) or control.is_queued_for_deletion(): return
	var update := _queue.bind(instance_id)
	if not control.theme_changed.is_connected(update):
		control.theme_changed.connect(update)
	_queue(instance_id)

static func _queue(instance_id: int) -> void:
	var control = instance_from_id(instance_id)
	if not is_instance_valid(control) or control.is_queued_for_deletion(): return
	if control.get_meta("pixel_font_applying", false) or control.get_meta("pixel_font_queued", false): return
	control.set_meta("pixel_font_queued", true)
	_apply.call_deferred(instance_id)

static func _apply(instance_id: int) -> void:
	var control = instance_from_id(instance_id)
	if not is_instance_valid(control) or control.is_queued_for_deletion(): return
	control.set_meta("pixel_font_queued", false)
	control.set_meta("pixel_font_applying", true)
	if control is CanvasItem: control.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var faces := ["normal", "bold", "italics", "bold_italics", "mono"] if control is RichTextLabel else [""]
	for face: String in faces:
		var font_key := face + "_font" if not face.is_empty() else "font"
		var size_key := face + "_font_size" if not face.is_empty() else "font_size"
		var current: Font = control.get_theme_font(font_key)
		var requested: int = control.get_theme_font_size(size_key)
		# Both alternate faces are authored at integer multiples of their own grids.
		if uses_native_override(current, requested): continue
		if not PIXELS.is_pixel_font(current):
			control.add_theme_font_override(font_key, PIXELS.FONT)
		var pixels := PIXELS.native_font_size(requested)
		# Keep local FontVariations: compact HUD labels adjust line spacing while
		# retaining the same pixel glyphs. Replacing them would clip those rows.
		if requested != pixels: control.add_theme_font_size_override(size_key, pixels)
	# Tiny outlines/shadows turn one-pixel Chinese strokes into solid blocks.
	# Headings can retain their authored shadow; reading-size text stays clean.
	if control.get_theme_font_size("normal_font_size" if control is RichTextLabel else "font_size") <= PIXELS.FONT_GRID:
		for key in ["outline_size", "shadow_outline_size", "shadow_offset_x", "shadow_offset_y"]:
			if control.get_theme_constant(key) != 0: control.add_theme_constant_override(key, 0)
	if control is Label and control.label_settings:
		var settings: LabelSettings = control.label_settings
		if not uses_native_override(settings.font, settings.font_size) and (not PIXELS.is_pixel_font(settings.font) or settings.font_size != PIXELS.native_font_size(settings.font_size)):
			settings = settings.duplicate()
			settings.font = PIXELS.FONT
			settings.font_size = PIXELS.native_font_size(settings.font_size)
			control.label_settings = settings
	control.set_meta("pixel_font_applying", false)
