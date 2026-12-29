extends Node2D
## Joint pivots and cut lines use pixels in the original trail illustration.

var _painting: Texture2D
var _parrot: Polygon2D
var _crest: Polygon2D
var _wing: Polygon2D
var _tail: Polygon2D
var _panda: Polygon2D
var _paw: Polygon2D
var _wolf: Polygon2D
var _ear: Polygon2D
var _faces := Node2D.new()
var _time := 0.0

func _ready() -> void:
	_painting = get_parent().texture
	_perch()
	_map_reader()
	_sleeping_wolf()
	_faces.name = "Expressions"
	add_child(_faces)
	_faces.draw.connect(_draw_expressions)
	pose(0.0)

# Each piece keeps the original painted linework and shares one texture.
func _piece(points: Array, sample_offset := Vector2.ZERO) -> Polygon2D:
	var shape := Polygon2D.new()
	var outline := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in range(0, points.size(), 2):
		var point := Vector2(points[i], points[i + 1])
		outline.append(point)
		uv.append(point + sample_offset)
	shape.polygon = outline
	shape.uv = uv
	shape.texture = _painting
	shape.material = preload("res://scenes/expedition_room/storybook_still.tres")
	add_child(shape)
	return shape

# Small shaded in-betweens complete the fur or feathers hidden in the resting pose.
func _underpaint(points: Array, upper: Color, lower: Color, joint: Node2D = self) -> void:
	var shape := _piece(points)
	shape.texture = null
	shape.material = null
	if joint != self: shape.reparent(joint, false)
	var bounds := Rect2(shape.polygon[0], Vector2.ZERO)
	for point in shape.polygon: bounds = bounds.expand(point)
	var tones := PackedColorArray()
	for point in shape.polygon:
		tones.append(upper.lerp(lower, (point.y - bounds.position.y) / bounds.size.y))
	shape.vertex_colors = tones

func _perch() -> void:
	_tail = _piece([
		209,515, 230,468, 239,441, 268,443, 255,462,
		238,485, 218,512, 212,517])
	_parrot = _piece([
		234,456, 236,447, 240,429, 251,413,
		267,401, 293,409, 298,419, 296,432, 288,445, 277,455, 255,462])
	_underpaint([232,466, 235,448, 240,431, 250,417, 265,410, 268,445, 249,455],
		Color("304f45"), Color("324d45"), _parrot)
	_underpaint([234,462, 237,447, 242,431, 250,418, 265,409, 277,424, 268,445,
		260,451, 251,453, 246,458], Color("4c8571"), Color("668574"), _parrot)
	_underpaint([248,450, 253,443, 255,445, 259,438, 261,439, 269,422, 279,435,
		272,447, 254,455], Color("b7b456"), Color("b7a749"), _parrot)
	_underpaint([235,458, 241,443, 245,437, 244,441, 255,432, 249,442, 251,441,
		246,447, 240,449, 241,451], Color("396455"), Color("4d7562"), _parrot)
	_underpaint([240,454, 246,447, 245,450, 253,444, 251,449, 255,448, 247,454],
		Color("9da253"), Color("758453"), _parrot)
	_crest = _piece([
		260,405, 267,392, 275,383, 284,379, 295,380, 305,385, 308,394,
		312,400, 311,408, 306,413, 298,412, 295,422, 287,424, 276,414])
	_wing = _piece([
		217,470, 231,454, 238,436, 249,417, 260,410, 268,408, 276,414,
		277,424, 270,437, 259,448, 240,457, 224,470])
	_piece([258,459, 268,454, 280,454, 288,460, 287,467, 259,467])

func _map_reader() -> void:
	# Fill the small area revealed below the lifted chin with the painted
	# shoulder, dark bib and distant hedge. The map stays pinned on the rug.
	_piece([310,661, 314,650, 327,649, 345,656, 374,661, 361,677, 306,680], Vector2(-9,-28))
	_piece([375,664, 385,657, 396,654, 402,657, 402,673, 398,685, 375,691], Vector2(29,6))
	_piece([377,681, 397,680, 400,691, 400,701, 395,706, 397,717, 389,726,
		376,736, 365,727], Vector2(30,-15))
	_piece([305,677, 331,680, 334,707, 318,721, 306,712, 303,691], Vector2(-34,4))
	_underpaint([310,697, 354,693, 373,704, 378,720, 385,734, 381,745, 369,746,
		355,742, 352,751, 340,758, 325,752, 305,730, 314,717], Color("503729"), Color("392c27"))
	_underpaint([323,723, 356,735, 360,742, 355,740, 353,744, 341,753,
		328,755, 321,751], Color("372820"), Color("3e302b"))
	_piece([367,742, 377,737, 382,730, 397,740, 401,749, 400,754, 395,759,
		380,758, 375,752, 366,748])
	_piece([325,760, 346,776, 345,787, 336,790, 323,788, 314,781], Vector2(41,1))
	_piece([302,756, 315,760, 327,781, 321,780, 308,775, 299,767], Vector2(-2,-18))
	_paw = _piece([
		293,735, 302,716, 316,722, 327,747, 334,760, 343,770, 345,778,
		342,784, 331,788, 321,786, 308,777, 297,766, 291,755])
	_panda = _piece([
		312,683, 311,665, 314,655, 318,651, 325,651, 335,655, 341,660,
		352,658, 364,659, 372,663, 379,659, 396,656, 401,658, 400,673,
		396,687, 399,694, 398,700, 392,701, 395,714, 392,721, 383,731,
		378,733, 376,739, 369,743, 359,743, 350,740, 345,736, 331,731,
		318,723, 310,715, 304,712, 307,705, 311,698, 304,695, 306,691, 308,685])

func _sleeping_wolf() -> void:
	_piece([1429,682, 1431,655, 1438,643, 1444,643, 1460,665, 1453,684], Vector2(-27,-5))
	_piece([1420,698, 1435,670, 1478,669, 1506,701, 1500,719, 1456,714, 1420,710], Vector2(-43,-29))
	# The neck is behind the muzzle, with the front paws in front of both.
	_piece([1420,696, 1448,699, 1450,732, 1422,731, 1416,706], Vector2(-34,-24))
	_underpaint([1440,717, 1455,683, 1484,689, 1505,708, 1491,732,
		1475,736, 1446,733], Color("736258"), Color("928475"))
	_underpaint([1442,716, 1464,697, 1486,706, 1480,716, 1484,715,
		1476,724, 1479,724, 1461,734, 1447,731, 1449,726, 1445,728],
		Color("b3a38e"), Color("ead8bf"))
	# Reconstruct the bag's top edge behind the chin, between the planted paws.
	_underpaint([1420,729, 1436,729, 1454,730, 1446,737, 1423,736],
		Color("564235"), Color("8b7054"))
	_underpaint([1422,731, 1435,731, 1451,732, 1445,739, 1423,736],
		Color("a18161"), Color("ddba85"))
	_piece([1472,668, 1499,653, 1501,672, 1497,694, 1488,697], Vector2(15,-18))
	_wolf = _piece([
		1417,707, 1425,697, 1428,683, 1431,678, 1432,663, 1436,650, 1441,645,
		1446,648, 1457,664, 1463,663, 1474,666, 1490,668, 1499,691, 1506,703,
		1501,706, 1504,710, 1498,712, 1503,717, 1497,719, 1500,723,
		1489,725, 1480,732, 1465,724, 1455,724, 1448,730, 1443,736,
		1436,736, 1429,733, 1425,729, 1421,725, 1422,715, 1418,711])
	# Fur hidden by the near paw at rest. Keep the paw outline on the bag.
	_underpaint([1440,734, 1447,729, 1459,722, 1475,729, 1480,731, 1474,733,
		1476,734, 1469,734, 1470,736, 1460,735, 1451,733, 1443,736],
		Color("fbe8cf"), Color("9f8a74"), _wolf)
	_underpaint([1441,734, 1447,728, 1458,721, 1470,724, 1479,730, 1473,731,
		1475,733, 1468,732, 1469,734, 1458,733, 1451,731],
		Color("ffefd5"), Color("f7e5ce"), _wolf)
	_ear = _piece([
		1470,675, 1476,666, 1490,656, 1496,654, 1500,660, 1500,681,
		1497,700, 1493,696, 1489,688, 1480,681])
	_piece([1405,732, 1411,724, 1418,721, 1422,721, 1426,728, 1431,732,
		1422,740, 1411,741, 1405,738])
	_piece([1442,740, 1448,730, 1458,724, 1467,724, 1485,733, 1491,741,
		1473,739, 1459,746, 1447,746])

func _turn(pivot: Vector2, angle: float, offset := Vector2.ZERO) -> Transform2D:
	var joint := Transform2D(angle, Vector2.ZERO)
	joint.origin = pivot + offset - joint * pivot
	return joint

func _beat(start: float, rise: float, hold: float, fall: float) -> float:
	var top := start + rise
	return smoothstep(start, top, _time) * (1.0 - smoothstep(top + hold, top + hold + fall, _time))

func pose(seconds: float) -> void:
	_time = seconds
	_pose_parrot()
	_pose_reader()
	_pose_wolf()
	_faces.queue_redraw()

func _pose_parrot() -> void:
	# The gaze snaps to a point, then stays there while the breast leans in.
	var scan := _beat(0.63, 0.16, 1.13, 0.21) + 0.68 * _beat(11.73, 0.19, 0.65, 0.18)
	var peer := _beat(0.81, 0.42, 0.75, 0.52) + 0.55 * _beat(11.95, 0.29, 0.28, 0.43)
	var check_below := _beat(1.42, 0.12, 0.23, 0.15)
	var glance_up := _beat(6.53, 0.15, 0.82, 0.23) + _beat(13.79, 0.18, 0.24, 0.21)
	var brace := _beat(3.15, 0.3, 0.74, 0.56)
	var lean := 0.17 * peer - 0.075 * brace - 0.046 * _beat(6.76, 0.27, 0.33, 0.35)
	var gaze := 0.35 * scan + 0.13 * check_below - 0.19 * glance_up + 0.12 * brace
	_parrot.transform = _turn(Vector2(270,457), lean)
	_crest.transform = _parrot.transform * _turn(Vector2(277,409), gaze - lean,
		Vector2(2.0 * scan, 1.3 * check_below - 1.3 * glance_up))

	# One sustained wing stretch and a small re-fold. Tail follows the weight change.
	var stretch := _beat(3.35, 0.46, 0.26, 0.58) + 0.19 * _beat(4.69, 0.14, 0.04, 0.21)
	var tuck := _beat(9.94, 0.18, 0.04, 0.27) + 0.54 * _beat(10.32, 0.12, 0.03, 0.21)
	var balance := _beat(0.90, 0.44, 0.72, 0.56) + 0.5 * _beat(12.04, 0.26, 0.34, 0.48)
	var tail_fan := _beat(3.59, 0.42, 0.19, 0.68) + 0.39 * _beat(10.07, 0.27, 0.10, 0.37)
	_tail.transform = _parrot.transform * _turn(Vector2(247,451), 0.09 * balance - 0.13 * tail_fan)
	_wing.transform = _parrot.transform * _turn(Vector2(266,418), 0.52 * stretch + 0.15 * tuck)

func _pose_reader() -> void:
	# Sniff along the map, brace on the forepaws, then lift the nose into the air.
	var dip := _beat(1.68, 0.46, 0.52, 0.72) + 0.7 * _beat(13.45, 0.43, 0.46, 0.57)
	var push := _beat(3.85, 0.64, 2.34, 1.04)
	var lift := _beat(4.01, 0.60, 2.21, 0.84)
	var scent := _beat(4.38, 0.29, 0.05, 0.36) + 0.81 * _beat(5.12, 0.18, 0.06, 0.27)
	var listen := _beat(5.64, 0.33, 0.38, 0.43)
	var return_to_map := _beat(6.88, 0.83, 0.04, 0.48)
	var follow := _beat(10.45, 0.53, 1.29, 0.79)
	var nose := Vector2(3.7 * dip + 2.4 * lift + 2.0 * scent + 4.5 * follow,
		3.0 * dip - 10.8 * push - 2.4 * scent + 1.5 * return_to_map + 2.3 * follow)
	var angle := 0.062 * dip - 0.145 * lift - 0.056 * scent + 0.13 * listen + 0.031 * return_to_map
	_panda.transform = _turn(Vector2(345,721), angle, nose)

	# Rotate about planted toes when bracing. Lift the paw before sliding it across the map.
	var reach := _beat(10.76, 0.46, 1.05, 0.67)
	var arc := _beat(10.63, 0.20, 0.16, 0.25) + 0.75 * _beat(12.22, 0.24, 0.11, 0.35)
	_paw.transform = _turn(Vector2(333,782), 0.064 * push - 0.036 * dip)
	_paw.transform *= _turn(Vector2(305,731), -0.154 * reach, Vector2(0.0, -3.8 * arc + 3.2 * reach))

func _pose_wolf() -> void:
	# First the ear localizes a sound. The chin leaves the paws much later.
	var flick := _beat(3.98, 0.125, 0.04, 0.23) - 0.25 * _beat(4.25, 0.1, 0.0, 0.2)
	flick += 0.74 * _beat(6.46, 0.11, 0.07, 0.24) + 0.50 * _beat(13.22, 0.12, 0.05, 0.24)
	var orient := _beat(6.80, 0.25, 1.77, 0.61)
	var wake := _beat(7.06, 0.76, 1.39, 1.18)
	var nose := _beat(7.23, 0.64, 0.13, 0.54) + 0.54 * _beat(8.51, 0.25, 0.15, 0.42)
	var settle := _beat(9.27, 0.86, 0.03, 0.69)
	_wolf.transform = _turn(Vector2(1491,708), 0.118 * wake + 0.059 * nose - 0.018 * settle,
		Vector2(-2.0 * wake - 1.5 * nose, -6.4 * wake + 0.85 * settle))
	_ear.transform = _wolf.transform * _turn(Vector2(1480,680), 0.26 * flick - 0.19 * orient + 0.058 * settle)

func _draw_expressions() -> void:
	var blink := _beat(1.98, 0.05, 0.04, 0.09) + _beat(4.16, 0.09, 0.08, 0.12)
	blink += _beat(8.58, 0.07, 0.035, 0.09) + _beat(13.73, 0.055, 0.035, 0.11)
	if blink > 0.01:
		_faces.draw_set_transform_matrix(_crest.transform)
		_eyelids(Vector2(291.5,395.5), Vector2(3.7,4.4), Color("fae5be"), blink)
	blink = _beat(2.86, 0.09, 0.05, 0.13) + _beat(5.54, 0.08, 0.05, 0.13)
	blink += _beat(7.16, 0.11, 0.06, 0.14) + _beat(12.53, 0.08, 0.08, 0.15)
	if blink > 0.01:
		_faces.draw_set_transform_matrix(_panda.transform)
		_eyelids(Vector2(352.8,717.6), Vector2(5.8,5.3), Color("aa6034"), blink)
		_eyelids(Vector2(377.1,718.7), Vector2(4.6,5.3), Color("a45b31"), blink)
	var alert := _beat(6.91, 0.54, 1.28, 0.94) * (1.0 - 0.88 * _beat(8.12, 0.14, 0.03, 0.28))
	if alert > 0.025:
		_wolf_eye(Vector2(1432,703), 0.48, 3.7, alert * 0.8)
		_wolf_eye(Vector2(1459,709), -0.12, 5.8, alert)

# Both lids travel over the original iris and meet along a shallow curve.
func _eyelids(center: Vector2, radius: Vector2, fur: Color, shut: float) -> void:
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var crease := PackedVector2Array()
	for i in range(13):
		var a := PI * i / 12.0
		var p := center + Vector2(-radius.x * cos(a), 0.0)
		var height := Vector2(0.0, radius.y * sin(a))
		top.append(p - height)
		bottom.append(p + height)
		crease.append(p + height * (1.22 * shut - 1.0))
	for i in range(11, 0, -1):
		top.append(crease[i])
		bottom.append(bottom[i].lerp(top[i], 0.39 * shut))
	_faces.draw_colored_polygon(top, fur)
	_faces.draw_colored_polygon(bottom, fur)
	_faces.draw_polyline(crease, Color("402b20", shut), 1.8, true)

func _wolf_eye(center: Vector2, angle: float, radius: float, amount: float) -> void:
	_faces.draw_set_transform_matrix(_wolf.transform * Transform2D(angle, center))
	# Lift just the upper lid off the painted sleeping line.
	var eye := PackedVector2Array()
	for i in range(-6, 7):
		var x := i / 6.0
		eye.append(Vector2(x * radius, -amount * radius * 0.66 * (1.0 - x * x)))
	var shade := Color("3a2c24", smoothstep(0.0, 0.22, amount))
	_faces.draw_polyline(eye, shade, 1.1, true)
	eye.append(Vector2(0.0, 0.7))
	_faces.draw_colored_polygon(eye, shade)
	if amount > 0.42:
		_faces.draw_circle(Vector2(-0.25 * radius, -0.28 * radius * amount), 0.95 * amount, Color("ffebc7", amount), true, -1.0, true)
