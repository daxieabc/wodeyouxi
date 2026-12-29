extends TextureRect
## Coordinates refer to the painting in a 400 × 225 reference frame, before viewport cropping.

const MOTION := preload("res://scenes/expedition_room/camp_painting.gdshader")
const ART := preload("res://scenes/expedition_room/camp_hall_art.gd")
const WARMUP := preload("res://scenes/ui/transition_assets.gd")
const LOOP_SECONDS := 12.0

# Sky, valley and leaves are clipped to openings (left, top, right, bottom).
# Other strokes are ovals (centre and radii), with trunks and campsite edges pinned.
const STROKES := {
	"forest": {
		"valley": Vector4(93, 0, 246, 107), "leaves": Vector4(112, 12, 227, 96),
		"crown": Vector4(210, 29, 28, 36), "bough": Vector4(91, 28, 62, 29),
		"body": Vector4(132, 123, 23, 17), "body_travel": Vector2(0.5, 1.5),
		"detail": Vector4(115, 114, 7, 12), "detail_travel": Vector2(2.7, -0.8),
		"companion": Vector4(205, 114, 13, 13), "companion_travel": Vector2(1.0, 1.5),
		"cloth": Vector4(278, 77, 47, 27), "cloth_travel": Vector2(0.8, 2.8),
		"light": Vector4(174, 128, 12, 10), "flame": true,
	},
	"forest_rest": {
		"valley": Vector4(28, 0, 164, 82), "leaves": Vector4(47, 4, 146, 75),
		"crown": Vector4(88, 17, 28, 28), "bough": Vector4(49, 120, 40, 31),
		"body": Vector4(308, 108, 29, 22), "body_travel": Vector2(0.7, 2.4),
		"detail": Vector4(265, 103, 12, 12), "detail_travel": Vector2(1.4, -1.4),
		"cloth": Vector4(243, 48, 64, 31), "cloth_travel": Vector2(0.7, 2.1),
		"light": Vector4(350, 78, 13, 20),
	},
	"forest_training": {
		"valley": Vector4(95, 0, 176, 72), "leaves": Vector4(106, 0, 177, 71),
		"crown": Vector4(156, 22, 21, 26), "bough": Vector4(370, 15, 24, 28),
		"body": Vector4(219, 48, 28, 16), "body_travel": Vector2(1.5, 1.8),
		"detail": Vector4(186, 35, 13, 15), "detail_travel": Vector2(3.0, -2.3),
		"companion": Vector4(248, 61, 9, 9), "companion_travel": Vector2(1.9, 1.5),
		"cloth": Vector4(106, 7, 70, 17), "cloth_travel": Vector2(1.9, 1.0),
		"hanging": Vector4(341, 16, 10, 23),
	},
	"desert": {
		"sky": Vector4(178, 22, 270, 50), "valley": Vector4(85, 76, 155, 122),
		"crown": Vector4(97, 87, 15, 11), "bough": Vector4(130, 98, 19, 15),
		"body": Vector4(291, 133, 17, 10), "body_travel": Vector2(0.7, 1.1),
		"detail": Vector4(215, 116, 10, 16), "detail_travel": Vector2(1.5, 1.1),
		"cloth": Vector4(262, 70, 81, 31), "cloth_travel": Vector2(1.6, 3.8),
		"water": Vector4(128, 132, 28, 11),
		"hanging": Vector4(179, 58, 9, 24),
	},
	"desert_rest": {
		"sky": Vector4(143, 52, 184, 94), "valley": Vector4(124, 63, 181, 122),
		"crown": Vector4(153, 75, 19, 14),
		"body": Vector4(285, 127, 21, 18), "body_travel": Vector2(1.0, 2.4),
		"detail": Vector4(260, 112, 10, 17), "detail_travel": Vector2(1.8, -1.1),
		"cloth": Vector4(288, 58, 88, 31), "cloth_travel": Vector2(0.9, 3.7),
		"water": Vector4(147, 119, 19, 5),
	},
	"desert_training": {
		"sky": Vector4(204, 0, 283, 30), "valley": Vector4(4, 10, 110, 86),
		"haze": Vector4(159, -12, 292, 36),
		"crown": Vector4(22, 44, 24, 18), "bough": Vector4(76, 61, 16, 13),
		"body": Vector4(141, 63, 32, 20), "body_travel": Vector2(1.1, 1.8),
		"detail": Vector4(173, 48, 15, 12), "detail_travel": Vector2(2.4, -1.6),
		"cloth": Vector4(296, 22, 13, 32), "cloth_travel": Vector2(1.8, 1.0),
		"water": Vector4(58, 84, 47, 5), "hanging": Vector4(347, 22, 19, 58),
	},
	"graveyard": {
		"sky": Vector4(326, 21, 372, 62), "valley": Vector4(326, 36, 374, 102),
		"crown": Vector4(340, 78, 11, 10), "bough": Vector4(146, 30, 35, 30),
		"body": Vector4(146, 125, 27, 18), "body_travel": Vector2(0.8, 1.4),
		"detail": Vector4(301, 81, 10, 12), "detail_travel": Vector2(1.3, 1.2),
		"companion": Vector4(116, 138, 11, 10), "companion_travel": Vector2(1.6, -0.9),
		"cloth": Vector4(265, 91, 30, 32), "cloth_travel": Vector2(1.6, 2.6),
		"light": Vector4(196, 131, 15, 12), "flame": true,
	},
	"graveyard_rest": {
		"sky": Vector4(318, 3, 396, 64), "valley": Vector4(315, 33, 393, 96),
		"crown": Vector4(338, 92, 17, 10), "bough": Vector4(391, 12, 12, 21),
		"body": Vector4(278, 113, 24, 17), "body_travel": Vector2(0.8, 2.2),
		"detail": Vector4(253, 112, 9, 10), "detail_travel": Vector2(1.0, -1.0),
		"cloth": Vector4(202, 96, 27, 28), "cloth_travel": Vector2(1.5, 2.4),
		"light": Vector4(187, 117, 12, 6), "flame": true,
	},
	"graveyard_training": {
		"sky": Vector4(152, 1, 252, 39), "valley": Vector4(119, 15, 194, 89),
		"crown": Vector4(162, 58, 23, 12), "bough": Vector4(92, 23, 63, 26),
		"body": Vector4(226, 77, 26, 16), "body_travel": Vector2(0.6, 2.0),
		"detail": Vector4(244, 57, 15, 17), "detail_travel": Vector2(1.7, 2.1),
		"companion": Vector4(204, 80, 15, 11), "companion_travel": Vector2(2.2, -1.4),
		"cloth": Vector4(359, 21, 19, 29), "cloth_travel": Vector2(1.3, 1.7),
	},
}

var _paint := ShaderMaterial.new()
var _key := ""
var _seconds := 0.0


func _ready() -> void:
	_paint.shader = MOTION
	visibility_changed.connect(_sync_motion)
	GameSettings.settings_changed.connect(_sync_motion)
	_sync_motion()


func show_painting(chapter: int, view: String) -> void:
	var path := ART.background(chapter, view)
	var key := path.get_file().get_basename()
	if key == _key: return
	_key = key
	texture = WARMUP.take(path) as Texture2D
	if view == "home":
		for activity in ["training", "rest"]:
			WARMUP.request(ART.background(chapter, activity))
	else:
		WARMUP.request(ART.background(chapter))
	_paint.set_shader_parameter("sky_painting", texture)
	var strokes: Dictionary = STROKES[key]
	for region in ["body", "detail", "companion", "cloth", "water", "hanging",
			"sky", "valley", "leaves", "crown", "bough", "haze"]:
		_paint.set_shader_parameter(region, strokes.get(region, Vector4.ZERO))
	_paint.set_shader_parameter("lamp", strokes.get("light", Vector4.ZERO))
	for travel in ["body_travel", "detail_travel", "companion_travel", "cloth_travel"]:
		_paint.set_shader_parameter(travel, strokes.get(travel, Vector2.ZERO))
	_paint.set_shader_parameter("flame", strokes.get("flame", false))
	_paint.set_shader_parameter("region_id", chapter)
	_paint.set_shader_parameter("clearing", chapter if view == "home" else -1)
	_seconds = 0.0
	_paint.set_shader_parameter("phase", 0.0)
	_sync_motion()


func _sync_motion() -> void:
	var active := is_visible_in_tree() and texture != null and not bool(GameSettings.values.get("reduce_motion", false))
	material = _paint if active else preload("res://scenes/expedition_room/storybook_still.tres")
	set_process(active)


func _process(delta: float) -> void:
	_seconds = fmod(_seconds + delta, LOOP_SECONDS)
	_paint.set_shader_parameter("phase", _seconds / LOOP_SECONDS)
