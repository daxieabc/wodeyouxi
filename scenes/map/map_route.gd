extends Line2D

var route_points := PackedVector2Array()
var traversed := false
var preview := false:
	set(value):
		if preview == value: return
		preview = value
		queue_redraw()

func set_route(from: Vector2, to: Vector2, _route_seed: int) -> void:
	var direction := (to - from).normalized()
	var start := from + direction * 45.0
	var finish := to - direction * 45.0
	# Room jitter supplies the organic layout. Independent random curve bends
	# can cross even a planar graph, so ink follows the checked straight edges.
	route_points = PackedVector2Array([start, finish])
	queue_redraw()

func _draw() -> void:
	if traversed:
		_draw_trail()
	elif preview:
		# A dark rim keeps the bright dashes separate from the paper and the ochre pen.
		_draw_dashes(8.0, Color("305c58"))
		_draw_dashes(4.0, Color("b5f4ce"))
	else:
		_draw_dashes(width, default_color)

func _draw_dashes(size: float, ink: Color) -> void:
	var distance := 0.0
	var next_sample := 0.0
	var clip := Rect2(58, 118, get_viewport_rect().size.x - 116, get_viewport_rect().size.y - 212)
	for i in range(1, route_points.size()):
		var start := route_points[i - 1]
		var finish := route_points[i]
		var length := start.distance_to(finish)
		if is_zero_approx(length):
			continue
		while next_sample < distance + length:
			if fmod(next_sample, 16.0) < 10.0:
				var at := start.lerp(finish, (next_sample - distance) / length).snapped(Vector2(2, 2))
				if clip.has_point(get_global_transform_with_canvas() * at):
					draw_rect(Rect2(at - Vector2.ONE * size * 0.5, Vector2.ONE * size), ink)
			next_sample += 2.0
		distance += length

func _draw_trail() -> void:
	# Paw impressions replace the ink entirely on travelled links. Keep the
	# original straight edge, so this decoration cannot introduce crossings.
	var clip := Rect2(58, 118, get_viewport_rect().size.x - 116, get_viewport_rect().size.y - 212)
	for i in range(1, route_points.size()):
		var start := route_points[i - 1]
		var finish := route_points[i]
		var length := start.distance_to(finish)
		if length < 1.0:
			continue
		var direction := (finish - start).normalized()
		var side := direction.orthogonal()
		var count := maxi(1, int(length / 30.0))
		for step in count:
			var at := start.lerp(finish, (step + 0.5) / count) + side * (3.0 if step % 2 == 0 else -3.0)
			if clip.grow(-13).has_point(get_global_transform_with_canvas() * at):
				_draw_paw(at, direction)

func _draw_paw(at: Vector2, direction: Vector2) -> void:
	var angle := Vector2.UP.angle_to(direction)
	var pads: Array[Vector2] = [Vector2(-6, -3), Vector2(-2, -7), Vector2(3, -7), Vector2(7, -3), Vector2(0, 3)]
	# Rotate the footprint, then snap each pad back onto the two-pixel grid.
	# A pale keyline keeps the marks legible over all three map papers.
	for outline in [true, false]:
		for index in pads.size():
			var size := Vector2(8, 6) if index == 4 else Vector2(4, 4)
			var point := (at + pads[index].rotated(angle) - size * 0.5).snapped(Vector2(2, 2))
			var mark := Rect2(point, size)
			draw_rect(mark.grow(1) if outline else mark, Color("eee9d4") if outline else default_color)
