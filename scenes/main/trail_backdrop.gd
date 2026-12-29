extends TextureRect

const LOOP_SECONDS := 16.0
const WEATHER_SECONDS := LOOP_SECONDS * 10.0
const BREEZE = preload("res://scenes/main/trail_backdrop.gdshader")
const CLOUDS = preload("res://assets/ui/main_menu/trail_clouds.png")
const COMPANIONS = preload("res://scenes/main/trail_companions.gd")

var _breeze := ShaderMaterial.new()
var _elapsed := 0.0
var _covers: Array[Node] = []
var _application_focused := true
var _animals := COMPANIONS.new()
var _flock := Node2D.new()
var _had_swifts := false
var _extra_sky := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_breeze.shader = BREEZE
	_breeze.set_shader_parameter(&"clouds", CLOUDS)
	_flock.name = "ValleySwifts"
	add_child(_flock)
	_flock.draw.connect(_draw_swifts)
	_animals.name = "CampCompanions"
	add_child(_animals)
	resized.connect(_fit_animals)
	_fit_animals()
	GameSettings.settings_changed.connect(_refresh_motion)
	visibility_changed.connect(_refresh_motion)
	_refresh_motion()

func _fit_animals() -> void:
	if size.x <= 0.0: return
	var art_scale := size.x / texture.get_width()
	var margin := size.y - texture.get_height() * art_scale
	_extra_sky = margin / art_scale if margin > 1.0 else 0.0
	_breeze.set_shader_parameter(&"extra_sky", _extra_sky)
	_animals.position.y = _extra_sky * art_scale
	_animals.scale = Vector2.ONE * art_scale if _extra_sky > 0.0 else size / texture.get_size()
	_flock.transform = _animals.transform
	_refresh_motion()

func watch_cover(cover: Node) -> void:
	_covers.append(cover)
	cover.connect("visibility_changed", _refresh_motion)
	cover.tree_exiting.connect(_remove_cover.bind(cover), CONNECT_ONE_SHOT)
	_refresh_motion()

func _remove_cover(cover: Node) -> void:
	_covers.erase(cover)
	_refresh_motion()

func _refresh_motion() -> void:
	if not is_inside_tree(): return
	var reduced := bool(GameSettings.values.get("reduce_motion", false))
	_breeze.set_shader_parameter(&"still", reduced)
	material = _breeze
	_animals.visible = not reduced
	_flock.visible = not reduced
	var running := not reduced and _application_focused and is_visible_in_tree()
	for cover in _covers:
		if cover.visible:
			running = false
			break
	set_process(running)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_application_focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
		if is_node_ready(): _refresh_motion()

func _process(delta: float) -> void:
	# The high cloud banks travel in one direction for ten companion cycles.
	_elapsed = fmod(_elapsed + delta, WEATHER_SECONDS)
	var beat := fmod(_elapsed, LOOP_SECONDS)
	_breeze.set_shader_parameter(&"cycle", beat / LOOP_SECONDS)
	_breeze.set_shader_parameter(&"weather", _elapsed / WEATHER_SECONDS)
	_animals.pose(beat)
	var passing := fmod(_elapsed, 32.0) < 15.0
	if passing or _had_swifts:
		_had_swifts = passing
		_flock.queue_redraw()

func _draw_swifts() -> void:
	# A short climb from behind the aqueduct, then a long glide over the river.
	# The rear birds bank later and fly a little lower than the leader.
	var seconds := fmod(_elapsed, 32.0)
	for i in 4:
		var u := (seconds - i * 0.57) / 13.0
		if u <= 0.0 or u >= 1.0: continue
		var alpha := smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.76, 1.0, u))
		var x := 1348.0 - 380.0 * u
		var y := 593.0 - 105.0 * sin(u * 2.36) + 54.0 * smoothstep(0.59, 1.0, u)
		y += [0.0, -9.0, 6.0, 1.0][i] + 3.1 * sin(11.0 * u + i)
		var span := 4.4 + sin(PI * u) * 3.2 - i * 0.46
		var stroke := seconds * (15.6 + 0.44 * i) - i * 1.7
		var glide := smoothstep(-0.16, 0.42, sin(2.2 * seconds - i * 0.86))
		var tip := lerpf(0.63 * sin(stroke) - 0.07, -0.22, glide)
		var bank := 0.25 * sin(7.8 * u + i * 0.34)
		var shade := Color("426371", alpha * 0.68)
		var body := Vector2(x, y - 0.5 * sin(stroke) * (1.0 - glide))
		for side in [-1.0, 1.0]:
			var wrist := body + span * Vector2(side * 0.44, tip * 0.52 - 0.18 + side * bank * 0.5)
			var end := body + span * Vector2(side * (1.0 - absf(tip) * 0.21), tip + side * bank)
			_flock.draw_polyline(PackedVector2Array([body, wrist, end]), shade, 1.45, true)
