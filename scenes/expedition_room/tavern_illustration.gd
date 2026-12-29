extends TextureRect
## Effects use the original illustration's UVs, including when a wide room is cropped.

const CYCLE_SECONDS := 12.0
const PAINT_SHADER := preload("res://scenes/expedition_room/tavern_illustration.gdshader")
const STILL := preload("res://scenes/expedition_room/storybook_still.tres")
# Coordinates in the original 640 × 360 illustration. Rectangles are openings
# (left, top, right, bottom) trimmed around heads, shoulders, plaques and beams.
const PAINTINGS := [
	{
		"hall": {
			"sky": Vector4(270,12,425,59), "upper": Vector4(119,1,232,49),
			"vista": Vector4(269,16,426,66), "side": Vector4(373,96,424,161),
			"leaves": Vector4(375,96,423,161),
			"lamp": Vector2(243,106), "lantern": Vector2(56,185), "steam": Vector2(67,303), "motes": Vector2(399,127),
		},
		"blacksmith": {
			"sky": Vector4(280,2,433,37), "upper": Vector4(38,87,109,134),
			"vista": Vector4(32,85,107,137), "side": Vector4(32,128,75,175),
			"leaves": Vector4(32,94,85,164),
			"motes": Vector2(69,124), "glint": Vector2(177,98),
		},
		"apothecary": {
			"sky": Vector4(46,64,155,112), "vista": Vector4(37,67,161,116),
			"side": Vector4(36,107,73,154), "leaves": Vector4(42,95,74,155),
			"motes": Vector2(53,130), "glint": Vector2(184,215),
		},
		"gambler": {
			"sky": Vector4(9,56,58,102), "vista": Vector4(9,56,58,132),
			"side": Vector4(74,62,211,173), "leaves": Vector4(12,67,56,131),
			"lamp": Vector2(299,88), "glint": Vector2(503,80),
		},
	},
	{
		"hall": {
			"sky": Vector4(316,33,423,99), "upper": Vector4(66,6,188,39),
			"vista": Vector4(324,33,424,101), "side": Vector4(375,87,429,155),
			"pool": Vector4(388,156,430,183),
			"lamp": Vector2(242,99), "water": Vector2(404,170), "motes": Vector2(197,127),
		},
		"blacksmith": {
			"sky": Vector4(101,33,158,81), "upper": Vector4(187,33,263,62),
			"vista": Vector4(99,31,163,82), "side": Vector4(188,36,265,136),
			"motes": Vector2(215,83), "glint": Vector2(227,32),
		},
		"apothecary": {
			"sky": Vector4(55,68,166,115), "vista": Vector4(54,68,161,115),
			"side": Vector4(151,110,176,154),
			"lamp": Vector2(34,94), "motes": Vector2(209,150),
		},
		"gambler": {
			"sky": Vector4(54,14,143,86), "vista": Vector4(56,16,143,103),
			"side": Vector4(60,74,136,118), "pool": Vector4(82,136,110,149),
			"lamp": Vector2(280,91), "water": Vector2(95,141),
		},
	},
	{
		"hall": {
			"sky": Vector4(308,44,402,93), "upper": Vector4(136,10,185,45),
			"vista": Vector4(309,45,404,106), "side": Vector4(379,91,414,148),
			"lamp": Vector2(36,110), "steam": Vector2(98,301), "glint": Vector2(412,40),
		},
		"blacksmith": {
			"sky": Vector4(23,9,86,83), "vista": Vector4(20,9,90,85),
			"side": Vector4(19,68,90,144),
			"motes": Vector2(277,95), "glint": Vector2(376,330),
		},
		"apothecary": {
			"sky": Vector4(48,68,163,110), "vista": Vector4(46,68,158,110),
			"side": Vector4(49,119,70,144),
			"lamp": Vector2(32,74), "lantern": Vector2(28,251),
		},
		"gambler": {
			"sky": Vector4(33,37,124,94), "vista": Vector4(32,36,125,110),
			"side": Vector4(35,93,111,139),
			"lamp": Vector2(272,74), "glint": Vector2(112,94),
		},
	},
]

var _paint := ShaderMaterial.new()
var _time := 0.0
var _chapter := -1
var _view := ""

func _ready() -> void:
	_paint.shader = PAINT_SHADER
	GameSettings.settings_changed.connect(_sync_activity)
	visibility_changed.connect(_sync_activity)
	_sync_activity()

func select_painting(chapter: int, view: String) -> void:
	if _chapter == chapter and _view == view: return
	_chapter = chapter
	_view = view
	var effects: Dictionary = PAINTINGS[chapter][view]
	_paint.set_shader_parameter("sky_painting", texture)
	for key in ["lamp", "lantern", "steam", "motes", "glint", "water"]:
		_paint.set_shader_parameter(key, effects.get(key, Vector2(-100, -100)))
	for key in ["sky", "upper", "vista", "side", "pool", "leaves"]:
		_paint.set_shader_parameter(key, effects.get(key, Vector4.ZERO))
	_paint.set_shader_parameter("region_id", chapter)
	_time = 0.0
	_sync_activity()

func _sync_activity() -> void:
	var active: bool = _chapter >= 0 and not GameSettings.values.get("reduce_motion", false)
	material = _paint if active else STILL
	set_process(active and is_visible_in_tree())
	if active: _draw_phase()

func _process(delta: float) -> void:
	_time = fmod(_time + delta, CYCLE_SECONDS)
	_draw_phase()

func _draw_phase() -> void:
	_paint.set_shader_parameter(&"cycle", _time / CYCLE_SECONDS)
