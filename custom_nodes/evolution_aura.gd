extends Node2D
## Anchored to the feet, independent of the eight directional body clips.
## Runs only on evolved units. No timers, particles or changes to attack timing.
const STYLE := preload("res://scenes/ui/evolution_style.gd")
var element: String
var _tint: Color
var _time := 0.0
var _phase := 0
var _quiet := false

func setup(kind: String) -> void:
	element = kind
	_tint = STYLE.color(kind)
	_quiet = bool(GameSettings.values.get("reduce_motion", false))
	set_process(not _quiet)
	_phase = 3
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or get_parent().frozen: return
	_time += delta
	if _time < .1: return
	_time = fmod(_time, .1)
	_phase = (_phase + 1) % 32
	queue_redraw()

func _draw() -> void:
	# One unit in this space is a pixel on a medium animal. Shape the wisps to
	# either flank so that even a full nine-unit formation keeps its silhouettes.
	var light := _tint.lightened(.55)
	# Glints broken into two arcs, leaving the actual feet unobstructed.
	for i in 12:
		var angle := i * TAU / 12 + floorf(_phase * .5) * TAU / 192.0
		var spot := Vector2(roundi(cos(angle) * 16), roundi(sin(angle) * 2))
		draw_rect(Rect2(spot - Vector2(2, 1), Vector2(5, 1)), Color(light, .48 if spot.y > 0 else .29))
	for side in [-1, 1]:
		for i in 3:
			var t := float((_phase + i * 11 + (8 if side < 0 else 0)) % 32) / 32.0
			var offset_x := 15 + i * 3 + roundi(sin(t * TAU + i * .8) * 2)
			var p := Vector2(side * offset_x, -1 - roundi(t * 17.0))
			var alpha := .95 * sin(t * PI)
			var ink := Color(_tint, alpha)
			var glow := Color(light, alpha)
			match element:
				"fire":
					var drift := roundi(2 * sin(t * TAU))
					p.y += roundi(6 * t)
					draw_rect(Rect2(p + Vector2(-3, -1), Vector2(6, 4)), Color(_tint, alpha * .45))
					draw_rect(Rect2(p + Vector2(-2, -2), Vector2(4, 4)), ink)
					draw_rect(Rect2(p + Vector2(-1 + drift, -5), Vector2(2, 4)), ink)
					draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 3)), Color("ffe890", alpha))
				"lightning":
					if t < .24 or t > .86: continue
					var edge := Vector2(side * 3, -4)
					var ledge := Vector2(-side * 2, -4)
					draw_line(p, p + edge, ink, 2)
					draw_line(p + edge, p + ledge, glow, 2)
					draw_line(p + ledge, p + Vector2(side, -8), ink, 2)
				"wind":
					draw_rect(Rect2(p, Vector2(5, 1)), ink)
					draw_rect(Rect2(p + Vector2(2, -2), Vector2(5, 1)), glow)
					draw_rect(Rect2(p + Vector2(-1, 2), Vector2(3, 1)), ink)
				"water", "poison", "moon":
					draw_circle(p, 2.0, ink, false, 1.2)
					draw_rect(Rect2(p - Vector2.ONE, Vector2.ONE), glow)
				"nature", "earth":
					draw_rect(Rect2(p + Vector2(side, -1), Vector2(2, 2)), ink)
					draw_rect(Rect2(p, Vector2(2, 2)), ink)
					draw_rect(Rect2(p + Vector2(-side, 1), Vector2(1, 2)), glow)
				_:
					draw_rect(Rect2(p - Vector2(2, 0), Vector2(5, 1)), ink)
					draw_rect(Rect2(p - Vector2(0, 2), Vector2(1, 5)), ink)
					draw_rect(Rect2(p, Vector2.ONE), glow)
