extends RefCounted
## Keep an existing deployed copy whenever one participates. Only an entirely
## reserved group merges to its leftmost reserve slot; ignore the incoming copy.

static func preferred_index(positions: Array, bench_rect: Rect2) -> int:
	var preferred := 0
	var leftmost := INF
	for index in positions.size():
		var position: Vector2 = positions[index]
		if position == Vector2(-1, -1): continue # Incoming shop copy has no slot yet.
		if not bench_rect.has_point(position): return index
		if position.x < leftmost:
			preferred = index
			leftmost = position.x
	# All placed participants are on the reserve: keep the leftmost one.
	return preferred
