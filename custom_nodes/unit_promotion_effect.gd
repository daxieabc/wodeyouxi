extends Node2D
## Draws the preview merge at the real source and destination positions.

const SECOND_STAR_TIME := 0.25
const THIRD_STAR_TIME := 0.55
const SILVER_TRAIL := Color("b8d2dc")
const GOLD_EDGE := Color("a87536")

var duration := SECOND_STAR_TIME
var origins := PackedVector2Array()
var _tier: int
var _elapsed := 0.0
var _skin: UnitSprite
var _badge: TierIcon


func setup(skin: UnitSprite, badge: TierIcon, tier: int, consumed_positions: PackedVector2Array) -> void:
	_skin = skin
	_badge = badge
	_tier = tier
	duration = THIRD_STAR_TIME if tier == 3 else SECOND_STAR_TIME
	origins = consumed_positions
	z_index = 4
	_badge.set_promotion_progress(0.0)


func _process(delta: float) -> void:
	if not is_instance_valid(_skin) or not is_instance_valid(_badge):
		queue_free()
		return
	_elapsed += delta
	_badge.set_promotion_progress(minf(_elapsed / duration, 1.0))
	if _elapsed >= duration:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_skin): return
	var center := to_local(_skin.global_position)
	if _tier == 2:
		_draw_silver(center)
	else:
		var feet := center + Vector2(0, _skin.rest_body_rect.end.y + 3.0)
		_draw_gold(feet)


func _draw_silver(center: Vector2) -> void:
	var progress := smoothstep(0.0, 0.16, _elapsed)
	var alpha := 1.0 - smoothstep(0.13, 0.21, _elapsed)
	for origin in origins:
		var from := to_local(origin)
		for index in 3:
			var travel := maxf(0.0, progress - index * 0.11)
			var at := from.lerp(center, travel)
			at.y -= sin(travel * PI) * 9.0 + index * 3.0
			_pixel(at, 4 if index == 0 else 2, TierIcon.SILVER if index == 0 else SILVER_TRAIL, alpha)
	var settle := sin(clampf((_elapsed - 0.11) / 0.14, 0.0, 1.0) * PI)
	_spark(center + Vector2(-21, -8), TierIcon.SILVER, settle)
	_spark(center + Vector2(21, -8), TierIcon.SILVER, settle)


func _draw_gold(feet: Vector2) -> void:
	var expansion := smoothstep(0.02, 0.32, _elapsed)
	var radius := lerpf(12.0, 26.0, expansion)
	var alpha := smoothstep(0.0, 0.065, _elapsed) * (1.0 - smoothstep(0.20, 0.43, _elapsed))
	for index in 24:
		var angle := TAU * index / 24.0
		var at := feet + Vector2(cos(angle) * radius, sin(angle) * radius * 0.28)
		draw_rect(Rect2(at.round() - Vector2(2, 1), Vector2(5, 3)), Color(GOLD_EDGE, alpha * 0.75))
		draw_rect(Rect2(at.round() - Vector2(1, 1), Vector2(3, 2)), Color(TierIcon.GOLD, alpha))
	var gleam := sin(clampf((_elapsed - 0.07) / 0.30, 0.0, 1.0) * PI)
	_spark(feet + Vector2(-23, -14 - 5 * expansion), TierIcon.GOLD, gleam)
	_spark(feet + Vector2(23, -9 - 6 * expansion), TierIcon.GOLD, gleam)


func _pixel(at: Vector2, width: int, tint: Color, alpha: float) -> void:
	var corner := (at - Vector2.ONE * width * 0.5).round()
	draw_rect(Rect2(corner - Vector2.ONE, Vector2.ONE * (width + 2)), Color("46585a", alpha * 0.60))
	draw_rect(Rect2(corner, Vector2.ONE * width), Color(tint, alpha))


func _spark(at: Vector2, tint: Color, alpha: float) -> void:
	at = at.round()
	draw_rect(Rect2(at - Vector2(1, 4), Vector2(3, 9)), Color(tint, alpha))
	draw_rect(Rect2(at - Vector2(4, 1), Vector2(9, 3)), Color(tint, alpha))
