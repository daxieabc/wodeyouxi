extends TextureRect
## Recruitment and the field guide share these two paintings with the roster
## and settings screens. Keep the weather on the illustration, below the UI.

const GLADE = preload("res://assets/ui/collection/pixel_gouache_recruitment_camp.png")
const LAKE = preload("res://assets/ui/settings/camp_settings_background.png")
const BREEZE = preload("res://scenes/ui/outdoor_backdrop.gdshader")
const PERIOD := 16.0

var _weather := ShaderMaterial.new()
var _time := 0.0

func _init(lakeside := false) -> void:
	texture = LAKE if lakeside else GLADE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather.shader = BREEZE
	_weather.set_shader_parameter(&"lake", lakeside)
	_weather.set_shader_parameter(&"paint", texture)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(_refresh)
	GameSettings.settings_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var active := is_visible_in_tree() and not bool(GameSettings.values.get("reduce_motion", false))
	material = _weather if active else preload("res://scenes/expedition_room/storybook_still.tres")
	set_process(active)

func _process(delta: float) -> void:
	_time = fmod(_time + delta, PERIOD)
	_weather.set_shader_parameter(&"phase", _time / PERIOD)
