extends Control
## Expedition morale, distinct from an animal's combat health.
const RULES := preload("res://custom_nodes/morale_rules.gd")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const CAP := RULES.MAXIMUM
const INK := Color("62472f")
const LOW := Color("b97158")
const NORMAL := Color("cca15a")
const EMPTY := Color("e4dac6")
const PAPER_EDGE := Color("bda884")
const GOLD_EDGE := Color("98733e")
const LOW_EDGE := Color("91543f")
const PAPER_LIGHT := Color("fff4d8")

var value := RULES.INITIAL
var follow_player := true
var stacked := false
var compact_slots := false
var caption := "士气"
var text_font: Font = PIXELS.font_at(PIXELS.FONT_GRID)
var text_size := PIXELS.FONT_GRID
var caption_color := INK
var filled_color := NORMAL
var empty_fill := EMPTY
var empty_edge := PAPER_EDGE

static func attach(parent: Node, bounds: Rect2, live := true, two_rows := false) -> Control:
	var display := preload("res://scenes/ui/morale_display.gd").new()
	display.name = "MoraleDisplay"
	display.position = bounds.position
	display.size = bounds.size
	display.follow_player = live
	display.stacked = two_rows
	parent.add_child(display)
	return display

static func description(amount: int) -> String:
	var percent := roundi(RULES.bonus_ratio(amount) * 100)
	if percent > 0:
		return GameLocale.format("全队属性 +%d%%", [percent])
	var warning := GameLocale.text("士气归零，远征结束。")
	if amount <= 0: return warning
	return GameLocale.text("从第4格起，每格全队属性 +3%。") + "\n" + warning

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if follow_player:
		PlayerStats.player_hp_changed.connect(_refresh)
	GameLocale.language_changed.connect(_refresh.unbind(1))
	resized.connect(queue_redraw)
	_refresh()

func set_value(amount: int) -> void:
	value = clampi(amount, 0, CAP)
	tooltip_text = description(value)
	queue_redraw()

func _refresh() -> void:
	set_value(PlayerStats.hp if follow_player else value)

func _draw() -> void:
	var font_size := text_size
	var font := text_font
	var label := GameLocale.text(caption)
	var count := "%d/7" % value
	var color := LOW_EDGE if value <= 0 else caption_color
	var left := maxf(34, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 7)
	var right := maxf(30.0, font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 5.0)
	var top := (size.y - 13) * 0.5
	var slot_height := 6.0 if compact_slots else 13.0
	if stacked:
		var baseline := font.get_ascent(font_size)
		draw_string(font, Vector2(1, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - right - 8, font_size, caption_color)
		draw_string(font, Vector2(size.x - right - 1, baseline), count, HORIZONTAL_ALIGNMENT_RIGHT, right, font_size, color)
		left = 1
		right = 1
		top = size.y - slot_height - 2
	else:
		var baseline := roundf((size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size))
		draw_string(font, Vector2(0, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, left - 4, font_size, caption_color)
		draw_string(font, Vector2(size.x - right, baseline), count, HORIZONTAL_ALIGNMENT_RIGHT, right, font_size, color)
	var gap := 5.0 if compact_slots else 3.0
	var width := maxf(3, (size.x - left - right - gap * (CAP - 1)) / CAP)
	for index in CAP:
		var x := left + index * (width + gap)
		var rect := Rect2(x, top, width, slot_height)
		var fill := LOW if value <= 0 else filled_color
		var filled := index < value
		if compact_slots:
			draw_rect(rect, fill if filled else empty_fill)
			continue
		var edge := LOW_EDGE if value <= 0 and filled else GOLD_EDGE if filled else empty_edge
		draw_style_box(_slot(fill if filled else empty_fill, edge), rect)
		# Narrow paper strips keep their solid color at every HUD size.
		if width >= 8:
			var fold := minf(4.0, width * 0.22)
			var corner := rect.position + Vector2(width - 1, 1)
			draw_colored_polygon(PackedVector2Array([
				corner - Vector2(fold, 0),
				corner,
				corner + Vector2(0, fold),
			]), Color(PAPER_LIGHT, 0.55 if filled else 0.30))
			draw_line(rect.position + Vector2(2, 2), corner - Vector2(fold + 1, -1), Color(PAPER_LIGHT, 0.45 if filled else 0.25), 1.0)
			draw_line(rect.position + Vector2(2, slot_height - 2), rect.end - Vector2(2, 2), Color(edge, 0.24), 1.0)

func _slot(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(1)
	style.shadow_color = Color(Color("765332"), 0.14)
	style.shadow_offset = Vector2(0, 1)
	style.shadow_size = 1
	return style
