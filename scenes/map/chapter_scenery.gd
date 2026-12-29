extends Node2D
## All landmarks are anchored to the painted backdrop in a 320 × 180 reference frame.

const ART_SIZE := Vector2(320, 180)
const FRAME_SECONDS := 1.0 / 12.0
const WEATHER_SECONDS := 12.0
const BATTLE_WEATHER := preload("res://scenes/map/battlefield_weather.gdshader")

var on_map := true
var chapter := 0:
	set(value):
		chapter = value
		if _weather:
			_weather.set_shader_parameter(&"scenery_chapter", chapter)
		queue_redraw()
var _weather: ShaderMaterial
var _time := 0.0
var _draw_delay := 0.0
var _reduced := false

func _ready() -> void:
	var painting := get_parent() as TextureRect
	# Keep the map's exploration wash. The arena has no wash of its own.
	if on_map:
		_weather = painting.material as ShaderMaterial
	else:
		_weather = ShaderMaterial.new()
		_weather.shader = BATTLE_WEATHER
		painting.material = _weather
	if _weather:
		_weather.set_shader_parameter(&"scenery_chapter", chapter)
	painting.resized.connect(queue_redraw)
	GameSettings.settings_changed.connect(_sync_motion)
	visibility_changed.connect(_sync_motion)
	_sync_motion()

func _sync_motion() -> void:
	_reduced = GameSettings.values.get("reduce_motion", false)
	set_process(is_visible_in_tree() and not _reduced)
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	_draw_delay += delta
	if _draw_delay >= FRAME_SECONDS:
		_draw_delay = fmod(_draw_delay, FRAME_SECONDS)
		queue_redraw()

func _draw() -> void:
	var painting := get_parent() as TextureRect
	# Advance the ground and the small foreground sprites on the same tick.
	if _weather:
		var phase := fmod(_time, WEATHER_SECONDS) / WEATHER_SECONDS
		_weather.set_shader_parameter(&"scenery_phase", -1.0 if _reduced else phase)
	if _reduced or not painting or not painting.texture: return
	var source := painting.texture.get_size()
	var cover := maxf(painting.size.x / source.x, painting.size.y / source.y)
	var fitted := source * cover
	draw_set_transform((painting.size - fitted) * 0.5, 0, fitted / ART_SIZE)
	if on_map:
		match chapter:
			0:
				_stream_pool(Vector2(4.7, 94.6), 0.0)
				_stream_pool(Vector2(23.4, 113.5), 3.2)
			1:
				_gull(Vector2(19, 114), 0.0, 1.0)
				_gull(Vector2(293, 78), 3.6, -1.0)
			2:
				_lantern(Vector2(29.1, 106.4), 0.0, true)
				_lantern(Vector2(299.6, 106.0), 2.8, true)
	else:
		# The open strip beside the left board frame and the rocky shoulder above
		# its top-right corner remain visible with the preparation drawers open.
		match chapter:
			0:
				_butterfly(Vector2(66.8, 98), Color("efce6a"), 0.0)
				_butterfly(Vector2(237, 18), Color("e7d7a1"), 4.1)
			1:
				_sand_swirl(Vector2(65, 117), 0.0)
				_sand_swirl(Vector2(236, 20.5), 4.3)
			2:
				# Keep the flicker inside the lit glass beside each brass upright.
				_lantern(Vector2(51.4, 45.1), 0.0, false)
				_lantern(Vector2(258.3, 44.1), 2.8, false)

func _stream_pool(pool: Vector2, offset: float) -> void:
	var t := fmod(_time + offset, 6.8)
	var ripples := Color("c2e4d5")
	for i in 2:
		var p := fmod(t * 4.0 / 6.8 + i * 0.5, 1.0)
		var at := pool + Vector2(i * 3.0 - p * 3.0, i * 1.8 + p * 2.3)
		draw_rect(Rect2(at, Vector2(2.2 + p * 2.2, 0.55)), Color(ripples, 0.66 * sin(p * PI)))
	if t < 0.88:
		var leap := t / 0.88
		var fish := pool + Vector2(-3.5 + 6.0 * leap, -5.3 * sin(leap * PI))
		draw_rect(Rect2(fish, Vector2(2.1, 1.1)), Color("c78a59"))
		draw_rect(Rect2(fish + Vector2(-0.85, -0.45), Vector2(0.85, 1.65)), Color("966d53"))
	elif t < 1.7:
		var wake := (t - 0.88) / 0.82
		for side in [-1, 1]:
			var splash := pool + Vector2(3.0 + side * (0.6 + wake * 1.5), -1.8 * sin(wake * PI))
			draw_rect(Rect2(splash, Vector2(1.7, 0.8)), Color(ripples, 0.85 * (1.0 - wake)))

func _gull(center: Vector2, offset: float, direction: float) -> void:
	var t := (_time + offset) * 0.55
	var at := center + Vector2(direction * 13.0 * sin(t), 4.0 * sin(t * 1.55))
	var wing := -1.4 + 1.2 * sin(t * 6.3)
	for side in [-1, 1]:
		var elbow := at + Vector2(side * 2.0, wing)
		draw_line(at + Vector2(0, 0.5), elbow, Color("d7dfd5"), 1.2)
		draw_line(elbow, at + Vector2(side * 4.2, wing + 0.45), Color("596e70"), 0.85)

func _butterfly(center: Vector2, wing: Color, offset: float) -> void:
	var t := _time + offset
	var at := center + Vector2(4.0 * sin(t * 0.58) + 1.4 * sin(t * 1.8), 4.2 * sin(t * 0.93) + 1.4 * cos(t * 2.1))
	var spread := 0.7 + 1.9 * absf(sin(t * 6.6))
	for side in [-1, 1]:
		var x: float = at.x if side > 0 else at.x - spread
		draw_rect(Rect2(x, at.y - 1.4, spread, 1.7), wing)
		draw_rect(Rect2(x + (spread * 0.4 if side < 0 else 0.0), at.y + 0.3, spread * 0.6, 1.0), wing.darkened(0.24))
	draw_rect(Rect2(at - Vector2(0.27, 0.6), Vector2(0.55, 1.8)), Color("594d37"))

func _sand_swirl(center: Vector2, offset: float) -> void:
	var phase := fmod(_time + offset, 10.0) / 10.0
	var opacity := smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(0.64, 1.0, phase))
	var base := center + Vector2(phase * 8.0 - 4.0, sin(phase * TAU) * 2.5)
	for i in 12:
		var height := float(i) / 12.0
		var turn := _time * 2.3 - height * 8.2
		var at := base + Vector2(height * 2.0 + sin(turn) * (1.3 + height * 2.5), -height * 8.0)
		var ochre := Color("a87751") if cos(turn) < 0.0 else Color("fff0bc")
		draw_rect(Rect2(at, Vector2(1.5 + height * 1.1, 0.65)), Color(ochre, opacity * (0.72 - height * 0.26)))

func _lantern(at: Vector2, offset: float, with_moth: bool) -> void:
	var t := _time + offset
	var glow := 0.5 + 0.27 * sin(t * 2.6) + 0.21 * sin(t * 4.1 + 0.7)
	draw_circle(at, 3.4 + glow * 0.85, Color(0.98, 0.67, 0.24, 0.08 + glow * 0.13))
	draw_rect(Rect2(at - Vector2(0.55, 1.3), Vector2(1.1, 1.6 + 0.7 * glow)), Color(1.0, 0.86, 0.49, 0.5 + 0.35 * glow))
	if with_moth:
		var moth := at + Vector2(cos(t * 1.12) * (5.2 + 1.5 * sin(t * 1.8)), -2.7 + sin(t * 1.71) * 3.4)
		draw_rect(Rect2(moth, Vector2(0.9 + 0.9 * absf(sin(t * 7.7)), 0.85)), Color("e6d9a6"))

