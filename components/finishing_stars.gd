extends Node2D
## Three small, staggered glints outside a defeated enemy's silhouette.
var radius := 16.0
var elapsed := 0.0
const RAYS := [Vector2(-0.92, -0.4), Vector2(0.26, -0.97), Vector2(0.96, 0.28)]

func _ready() -> void:
	name = "FinishingStars"
	z_index = 2

func _process(delta: float) -> void:
	elapsed += delta / maxf(1.0, Engine.time_scale)
	if elapsed > 0.34 or GameSettings.values.get("reduce_motion", false):
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	for i in RAYS.size():
		var t := (elapsed - 0.025 * i) / 0.28
		if t < 0.0 or t >= 1.0: continue
		var at: Vector2 = (RAYS[i] * (radius + 11.0 * (1.0 - (1.0-t)*(1.0-t)))).round()
		var size := 2.0 * ceilf(2.0 * minf(1.0, (1.0-t)*1.8))
		var shade := Color("9a572b", minf(1.0, (1.0-t)*3.0))
		var gold := Color("ffcd5b", shade.a)
		draw_rect(Rect2(at - Vector2(size+1,1), Vector2(size*2+2,4)), shade)
		draw_rect(Rect2(at - Vector2(2,size+1), Vector2(4,size*2+4)), shade)
		draw_rect(Rect2(at - Vector2(size,1), Vector2(size*2,2)), gold)
		draw_rect(Rect2(at - Vector2(1,size+1), Vector2(2,size*2+2)), gold)
		draw_rect(Rect2(at - Vector2.ONE, Vector2(2,2)), Color("fff6c2",shade.a))

