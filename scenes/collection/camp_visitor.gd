extends Node2D
## A presentation actor using the same source frames and body sizes as combat.
signal focused(id: String)
signal picked(id: String)
const OBS = preload("res://scenes/collection/observation_style.gd")
const PLATE_SIZE := Vector2(156, 38)
const PLATE_BOTTOM := 52.0
const BADGE_POSITION := Vector2(-27, -144)
var animal_id := ""
var sprite: UnitSprite
var button: Button
var caption: Label
var selected := false
var plate: Panel
var mark: TextureRect
var new_badge: Panel
var _discovery_tween: Tween

func configure(id: String) -> void:
	animal_id = id
	var stats := UnitStats.get_template(id)
	var zoom := Node2D.new()
	zoom.scale = Vector2.ONE * 1.8
	# UnitSprite uses combat's +16px ground offset; anchor feet to this actor.
	zoom.position.y = -16.0 * 1.8
	add_child(zoom)
	sprite = UnitSprite.new()
	zoom.add_child(sprite)
	sprite.configure(stats)
	button = Button.new()
	button.name = "Visitor_" + id
	button.position = Vector2(-PLATE_SIZE.x * 0.5, -122)
	button.size = Vector2(PLATE_SIZE.x, PLATE_BOTTOM + 122)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	button.mouse_entered.connect(_focus)
	button.focus_entered.connect(_focus)
	button.pressed.connect(func(): picked.emit(animal_id))
	add_child(button)
	plate = Panel.new()
	plate.name = "VisitorNameplate"
	plate.position = Vector2(-PLATE_SIZE.x * 0.5, PLATE_BOTTOM - PLATE_SIZE.y)
	plate.size = PLATE_SIZE
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", OBS.surface("neutral"))
	add_child(plate)
	caption = Label.new()
	caption.text = stats.name
	caption.position = Vector2(22, 1)
	caption.size = Vector2(PLATE_SIZE.x - 44, PLATE_SIZE.y - 2)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_color_override("font_color", OBS.INK)
	caption.add_theme_font_override("font", OBS.heading_font())
	caption.add_theme_font_size_override("font_size", 16)
	plate.add_child(caption)
	preload("res://scenes/ui/localized_layout.gd").bind(caption, caption.size, 16, 16)
	var paw := OBS.PIXELS.icon("paw", OBS.LIGHT_INK, 1)
	mark = OBS.JOURNAL.artwork(plate, "SelectionPaw", paw, Vector2(9, 13), paw.get_size())
	mark.visible = false
	queue_redraw()

func set_new_discovery(value: bool) -> void:
	if not value: return
	new_badge = Panel.new()
	new_badge.name = "NewDiscovery"
	new_badge.position = BADGE_POSITION
	new_badge.size = Vector2(54, 24)
	new_badge.pivot_offset = new_badge.size / 2.0
	new_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	new_badge.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color("dfcb8e")
	style.border_color = Color("806b48")
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.corner_detail = 1
	style.shadow_color = Color(0.19, 0.22, 0.20, 0.25)
	style.shadow_size = 2
	style.shadow_offset = Vector2(0, 2)
	new_badge.add_theme_stylebox_override("panel", style)
	add_child(new_badge)
	var label := Label.new()
	label.text = "NEW"
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", OBS.heading_font())
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", OBS.INK)
	new_badge.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func reveal_discovery() -> void:
	if new_badge == null or new_badge.visible: return
	new_badge.show()
	if GameSettings.values.reduce_motion: return
	new_badge.modulate.a = 0.0
	new_badge.position.y += 8
	new_badge.scale = Vector2.ONE * 0.86
	_discovery_tween = create_tween()
	_discovery_tween.set_parallel(true)
	_discovery_tween.tween_property(new_badge, "modulate:a", 1.0, 0.16)
	_discovery_tween.tween_property(new_badge, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_discovery_tween.tween_property(new_badge, "position:y", BADGE_POSITION.y - 5, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_discovery_tween.chain().tween_property(new_badge, "position:y", BADGE_POSITION.y, 0.18)
	_discovery_tween.chain().tween_property(new_badge, "position:y", BADGE_POSITION.y - 3, 0.16)
	_discovery_tween.chain().tween_property(new_badge, "position:y", BADGE_POSITION.y, 0.16)

func _focus() -> void:
	if not button.disabled:
		focused.emit(animal_id)

func highlight(value: bool) -> void:
	selected = value
	plate.add_theme_stylebox_override("panel", OBS.surface("green" if value else "neutral"))
	caption.add_theme_color_override("font_color", OBS.LIGHT_INK if value else OBS.INK)
	mark.visible = value
	if value: sprite.face_direction(Vector2.DOWN)
	queue_redraw()

func walk_to(destination: Vector2) -> void:
	sprite.play_action(&"walk", destination - position)

func idle() -> void:
	sprite.play_action(&"idle", Vector2.DOWN)

func _draw() -> void:
	var shadow := PackedVector2Array()
	for index in 24:
		var angle := TAU * index / 24.0
		shadow.append(Vector2(cos(angle) * 39, sin(angle) * 11 + 6))
	draw_colored_polygon(shadow, Color(0.13, 0.25, 0.24, 0.18))
	if selected:
		# Broken warm-gold ground ring keeps the selected animal readable on grass.
		for index in 12:
			var segment := PackedVector2Array()
			for step in 4:
				var angle := TAU * (index + step / 5.0) / 12.0
				segment.append(Vector2(cos(angle) * 62, sin(angle) * 17 + 6))
			draw_polyline(segment, Color("9b8254"), 5, false)
			draw_polyline(segment, Color("eedaa0"), 3, false)
