extends Panel

const Guide = preload("res://scenes/bestiary/field_guide_style.gd")
const Camp = preload("res://scenes/collection/observation_style.gd")
const PAPER_TINT := [Color("fbfff5"), Color("fff2dc"), Color("f3f0fc")]

var chapter := 0:
	set(value):
		if chapter == value: return
		chapter = clampi(value, 0, PAPER_TINT.size() - 1)
		if is_node_ready(): _paint()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint()

func _paint() -> void:
	var sheet := Camp.surface("note") if name == &"EventTitleFrame" else Guide.sheet(Vector2(4, 4))
	sheet.modulate_color = PAPER_TINT[chapter]
	add_theme_stylebox_override("panel", sheet)
