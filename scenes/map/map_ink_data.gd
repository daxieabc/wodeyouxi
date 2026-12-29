extends RefCounted
## Bounds for route annotations stored in a run save.
const MAX_STROKES := 24
const MAX_POINTS := 192

static func valid_strokes(value: Variant) -> bool:
	if not value is Array or value.size() > MAX_STROKES: return false
	for stroke: Variant in value:
		if not stroke is Array or stroke.size() < 2 or stroke.size() > MAX_POINTS: return false
		for point: Variant in stroke:
			if not point is Array or point.size() != 2: return false
			for axis in 2:
				if typeof(point[axis]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(point[axis])): return false
			if absf(float(point[0])) > 8192.0 or absf(float(point[1])) > 16384.0: return false
	return true

