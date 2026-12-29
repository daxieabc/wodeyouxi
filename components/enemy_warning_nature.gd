extends RefCounted
## Physical and botanical enemy tells. Progress belongs to the battle clock.
## After release, let only the loose material settle, never the hit footprint.

const CAP := [
	"    11111    ",
	"   1544331   ",
	"  155344221  ",
	" 14433552221 ",
	" 13433333221 ",
	"1433335522221",
	"1222222222111",
	" 16566464661 ",
	"   1111111   ",
]
const HUES := ["000000", "482e4c", "763f79", "ac5da1", "e088b7", "ffefd6", "cf9d88"]
static var _cap: ImageTexture


static func paint(canvas: CanvasItem, row: Dictionary, release_age: float) -> void:
	var p := 1.0 if release_age >= 0.0 else clampf(row.progress, 0.0, 1.0)
	var out := clampf(release_age / .32, 0.0, 1.0)
	if out >= 1.0:
		return
	var active := release_age < 0.0
	var a: Vector2 = row.a
	var b: Vector2 = row.b
	var radius := clampf(row.radius, 2.0, 1152.0)
	var foot := b + Vector2.DOWN * clampf(radius * .58, 5.0, 26.0)
	var reach := clampf(radius, 20.0, 43.0)
	match str(row.kind):
		"volley", "death_burst", "王杖重击", "骨刺爆发":
			_quake(canvas, b, radius, p, out, active, row.kind, row.get("inner", 0.0))
		"pull":
			_briar(canvas, b, a, radius, p, out, active)
		"seal":
			_fairy_ring(canvas, a, foot, p, out, active)
		"吞沙引潮":
			_sand(canvas, a, (b - a).angle(), radius, row.angle, p, out, active)
		"blight", "疫种播撒", "疫种蔓延":
			if row.shape == "zone":
				_spread(canvas, b, radius, p, out, active, row.kind == "疫种播撒")
			else:
				_wilt(canvas, a, foot, reach, p, out, active, row.kind == "疫种播撒")
		"孢子盛放":
			_blossom(canvas, foot, reach, p, out, active)
		"sunder":
			_splinter(canvas, foot, reach, p, out, active)
		"slow":
			_web(canvas, foot, reach, p, out, active)
		"通缉令", "rally", "damage_boost":
			_command(canvas, a, foot, reach, p, out, active, row.kind)


static func _seed(i: int) -> float:
	return fposmod(sin(i * 158.337 + 43.3) * 9453.17, 1.0)


static func _patch(c: CanvasItem, pos: Vector2, w: float, h: float, ink: Color) -> void:
	var size := Vector2(maxf(1, roundf(w)), maxf(1, roundf(h)))
	c.draw_rect(Rect2((pos - size * .5).round(), size), ink)


static func _pebble(c: CanvasItem, foot: Vector2, lift: float, size: float, alpha: float) -> void:
	_patch(c, foot, size * 1.6, 1.5, Color("4f3640", alpha * .41))
	var at := foot - Vector2(0, lift)
	_patch(c, at, size, size * .68, Color("52343b", alpha))
	_patch(c, at - Vector2(0, size * .13), size * .67, size * .9, Color("673d35", alpha))
	_patch(c, at - Vector2(.3, size * .15), size * .72, size * .54, Color("bd7451", alpha))
	_patch(c, at - Vector2(size * .17, size * .4), size * .48, size * .18, Color("ffdc94", alpha))


static func _quake(c: CanvasItem, center: Vector2, r: float, p: float, out: float, active: bool, kind: String, inner: float) -> void:
	var heat := smoothstep(.07, .97, p)
	var alpha := .5 + .5 * smoothstep(0.0, .13, p)
	var lip := Color("784537").lerp(Color("b44931"), heat)
	if active:
		c.draw_circle(center, r, Color("783b37", .09 + heat * .07))
		if inner > 0.0 and inner < r:
			# Skull king hits the inner area harder. Both radii remain fixed.
			c.draw_circle(center, inner, Color("98332c", .16 + heat * .17))
			c.draw_arc(center, inner, 0.0, TAU, 64, Color("502735", alpha), 4.0)
			c.draw_arc(center, inner, 0.0, TAU * p, 64, Color("ffe1a0", alpha), 2.0)
		else:
			c.draw_circle(center, r * (.29 + .52 * p * p), Color("7a3e35", .1 + heat * .07))
		# The fault stays fixed. Secondary cracks travel *inward* and brighten.
		for i in 11:
			var base := TAU * i / 11.0
			var rim := PackedVector2Array()
			var span := .77 + _seed(i) * .23
			for j in 7:
				var n := Vector2.from_angle(base + TAU / 11.0 * span * j / 6.0)
				rim.append((center + n * (r - 2.6 * _seed(7 * i + j))).round())
			c.draw_polyline(rim, Color("693f36", alpha * .23), 6.0)
			c.draw_polyline(rim, Color("4b2e31", alpha * .93), 2.5 + heat)
			c.draw_polyline(rim, Color(lip, alpha), 1.6)
			var spark := smoothstep(.04 + .34 * _seed(41 + i), .96, p)
			var ember := Color("d36c3b").lerp(Color("ffdb79"), spark)
			c.draw_polyline(rim.slice(1, mini(7, 3 + int(4.5 * spark))), Color(ember, alpha), 1.3)
			var fork := rim[2]
			var branch := PackedVector2Array([fork])
			var length := (13.0 + _seed(i + 63) * 24.0) * (.14 + .86 * spark)
			var dir := fork.direction_to(center)
			for j in 4:
				fork += dir.rotated((1.0 if j % 2 else -1.0) * (.2 + _seed(i * 4 + j))) * length * .29
				branch.append(fork.round())
			c.draw_polyline(branch, Color("5b3834", alpha * .91), 2.7)
			c.draw_polyline(branch.slice(0, 4), Color(ember, alpha), 1.1)
			if spark > .28:
				c.draw_line(branch[2], branch[2] + dir.rotated(1.1) * length * .38, Color("673938", spark), 1.5)
	if kind == "death_burst":
		# Burning fragments converge on the fallen enemy and scatter on detonation.
		for i in 10:
			var dir := Vector2.from_angle(TAU * i / 10.0 + p * .74)
			var pos := center + dir * r * (.84 - .7 * p + 1.08 * out)
			c.draw_line(pos, pos + dir * (10.0 - 22.0 * out), Color("90382b", 1.0 - out), 3.0)
			_patch(c, pos, 4.0, 4.0, Color("ffd878", 1.0 - out))
	if kind in ["骨刺爆发", "王杖重击"] and active:
		var ring := inner if inner > 0.0 and inner < r else r
		for i in 8:
			var dir := Vector2.from_angle(PI / 8.0 + TAU * i / 8.0)
			var point := center + dir * ring
			var barb := dir.orthogonal() * 3.7
			var tip := point - dir * (3.0 + 9.0 * heat)
			c.draw_colored_polygon(PackedVector2Array([point - barb, point + barb, tip]), Color("fff1c8", alpha))
			c.draw_line(point - barb, tip, Color("674435", alpha), 1.5)
	# Pebbles first tremble in place, then fly out on a short ballistic arc.
	for i in 22:
		var n := Vector2.from_angle(TAU * (i + _seed(50 + i) * .74) / 22.0)
		var speed := _seed(i * 3)
		var falloff := 1.0 - smoothstep(.32, 1.0, out)
		var base := center + n * (r - 2.0 - speed * 13.0 + (11.0 + speed * 19.0) * (2.0 - out) * out)
		var lift := (1.0 + 7.0 * heat) * absf(sin(p * 9.0 + float(i))) * (1.0 - out)
		lift += (8 + 12 * speed) * out * (1.0 - out) * 4
		_pebble(c, base, lift, 2.5 + _seed(i + 5) * 4.7, alpha * falloff)
		var spark_h := fposmod(p * 1.58 + _seed(71 + i), 1.0)
		_patch(c, base + n * 3.0 - Vector2(0, lift + spark_h * 15.0), 2, 2,
			Color("ffecad", falloff * heat * (1.0 - spark_h)))


static func _stem(from: Vector2, along: Vector2, side: Vector2, x: float, width: float, phase: float, tight: float) -> Vector2:
	var wave := sin(x * .064 + phase) * 3.25 + sin(x * .115 + phase * 1.35) * 1.8
	return from + along * x + side * (width - 1.5 + wave * (1.0 - tight * .52))


static func _leaf(c: CanvasItem, at: Vector2, direction: Vector2, length: float) -> void:
	var axis := direction.normalized() * length
	var side := axis.orthogonal()
	var mid := at + axis * .46
	var edge := mid - side * .28
	var tip := at + axis
	c.draw_colored_polygon(PackedVector2Array([at, edge, tip, mid + side * .23]), Color("263d34"))
	c.draw_colored_polygon(PackedVector2Array([at + axis * .07, mid - side * .18, tip - axis * .09, mid + side * .14]), Color("729143"))
	c.draw_line(at.lerp(edge, .26), edge, Color("b1bd61"), 1.2)
	c.draw_line(at + axis * .13, tip - axis * .17, Color("d6d983"), 1)


static func _curl(c: CanvasItem, pos: Vector2, axis: Vector2, side: Vector2, length: float) -> void:
	var curl := PackedVector2Array()
	for pt: Vector2 in [Vector2(0, 0), Vector2(4, 5), Vector2(10, 8), Vector2(14, 7),
			Vector2(16, 4), Vector2(15, 2), Vector2(12, 2), Vector2(11, 4)]:
		curl.append((pos + (axis * pt.x + side * pt.y) * length).round())
	c.draw_polyline(curl, Color("304636"), 2.5)
	c.draw_polyline(curl, Color("c4c977"), 1.05)


static func _hook(c: CanvasItem, at: Vector2, axis: Vector2, side: Vector2, size: float) -> void:
	var back := at - axis * 3 * size
	var bow := at + (side * 5.1 - axis * .8) * size
	var tip := at + (side * 7.6 + axis * 10.5) * size
	var inside := at + (side * 3.3 + axis * 4.5) * size
	var base := at + axis * 5.8 * size
	c.draw_colored_polygon(PackedVector2Array([back, bow, tip, inside, base]), Color("542435"))
	c.draw_colored_polygon(PackedVector2Array([back.lerp(at, .58), bow + axis * .8 * size, tip.lerp(bow, .37),
			inside - axis * .9 * size, base - axis * 1.4 * size]), Color("a6373d"))
	c.draw_line(bow, tip, Color("e16b4a"), 1.35)
	c.draw_line(tip.lerp(bow, .32), tip, Color("ffcd84"), 1.2)


static func _briar(c: CanvasItem, start: Vector2, finish: Vector2, r: float, p: float, out: float, active: bool) -> void:
	var along := start.direction_to(finish)
	var dist := start.distance_to(finish)
	if dist < 4.0:
		return
	var tight := smoothstep(.54, .98, p)
	var flow := p * (52.0 + 29.0 * p) + out * 169.0
	var low := 0.0 if active else dist * smoothstep(0.0, .72, out + .13)
	if active:
		c.draw_line(start, finish, Color("4f5533", .09 + .06 * tight), r * 2)
	for sign_side: float in [-1.0, 1.0]:
		var normal: Vector2 = along.orthogonal() * sign_side
		var high := dist * (.09 + .91 * smoothstep(0.0, .31 + .026 * sign_side, p))
		var phase := sign_side * 1.09 - flow * .065
		if high - low > 3:
			var stem := PackedVector2Array()
			var lit := PackedVector2Array()
			var shoot := PackedVector2Array()
			var steps := ceili((high - low) / 4)
			for j in steps + 1:
				var x := lerpf(low, high, float(j) / steps)
				var at := _stem(start, along, normal, x, r, phase, tight)
				stem.append(at.round())
				lit.append((at - Vector2(0, 1)).round())
				shoot.append((at + normal * sin((x - flow) * .124 - sign_side) * 4.2).round())
			c.draw_polyline(shoot, Color("46583c"), 2.1)
			c.draw_polyline(stem, Color("3c3926", .22), 7.0)
			c.draw_polyline(stem, Color("253932"), 4.5)
			c.draw_polyline(stem, Color("577343").lerp(Color("818441"), tight), 2.9)
			c.draw_polyline(lit, Color("bfbe6b"), 1.1)
			c.draw_polyline(shoot, Color("c2c468"), .85)
			_curl(c, stem[0], along, normal, .82 + sign_side * .13)
			_leaf(c, stem[-1], along - normal * .39, 9.0)
			# Staggered pairs of buds and tendrils along the two independent runners.
			var buds := [-72, -21, 18, 99, 153, 233, 268] if sign_side > 0 else [-49, -9, 53, 120, 187, 221, 293]
			for i in buds.size():
				var x := float(buds[i]) + flow
				if x < low or x > high:
					continue
				var at := _stem(start, along, normal, x, r, phase, tight)
				var fullness := smoothstep(0.0, 12.0, high - x) * smoothstep(0, 10, x - low)
				if fullness < .26:
					continue
				var size := (.62 + _seed(i * 7 + int(sign_side)) * .67) * fullness
				_hook(c, at, along, -normal, size)
				if i % 3 == 1:
					_curl(c, at - along * 4, -along, normal, size)
				var petiole := at - along * 4
				var sway := .74 + .42 * sin(7.2 * p + i)
				_leaf(c, petiole, along + normal * sway, 12 * size)
				if i % 2 == 0:
					_leaf(c, petiole, -along * .61 + normal, 8 * fullness)
				else:
					_leaf(c, petiole, -along - normal * sway, 9 * fullness)
		# Loose pollen and soil pulled from the far end into the caster.
		for i in 7:
			var u: float = fposmod(_seed(i + 3) + sign_side * .23 + p * (1.0 + i * .07) + out * .84, 1.0)
			var at := start.lerp(finish, u) + normal * (3.0 + _seed(i) * 8.0 + sin(10 * u + i) * 2.0)
			var opacity := sin(u * PI) * (1.0 - out) * smoothstep(.13, .57, p)
			c.draw_line(at, at - along * (8.0 + i * 1.4), Color("835446", opacity * .51), 2.1)
			c.draw_line(at, at - along * 6, Color("ffdf99", opacity), 1.2)
			_patch(c, at, 3.0, 3.0, Color("924536", opacity))


static func _cap_texture() -> ImageTexture:
	if _cap == null:
		var image := Image.create(CAP[0].length(), CAP.size(), false, Image.FORMAT_RGBA8)
		for y in CAP.size():
			for x in CAP[y].length():
				var shade := int(CAP[y][x])
				if shade != 0:
					image.set_pixel(x, y, Color(HUES[shade]))
		_cap = ImageTexture.create_from_image(image)
	return _cap


static func _mushroom(c: CanvasItem, at: Vector2, size: float, growth: float, lean: float, alpha: float) -> void:
	if size * growth < .09:
		return
	var stem_top := (at + Vector2(lean * 3.0, -9) * size * growth).round()
	_patch(c, at, 15 * size, 3 * size, Color("433348", .48 * alpha))
	c.draw_line(at, stem_top, Color("49304a", alpha), maxf(2, size * 5))
	c.draw_line(at - Vector2.RIGHT, stem_top - Vector2.RIGHT, Color("ffe3b9", alpha), maxf(1, size * 2.5))
	var scale := size * minf(1.1, .38 + growth * .62)
	c.draw_set_transform(stem_top, lean * .19, Vector2.ONE * scale)
	c.draw_texture(_cap_texture(), Vector2(-6.5, -7.0), Color(Color.WHITE, alpha))
	c.draw_set_transform(Vector2.ZERO)


static func _fairy_ring(c: CanvasItem, origin: Vector2, at: Vector2, p: float, out: float, active: bool) -> void:
	var t := p + out * .32
	var alpha := 1.0 - smoothstep(.02, .58, out)
	# A curved trail of spores crosses from the caster before the caps open.
	for i in 19:
		var u := clampf((t - _seed(i) * .48) / .47, 0.0, 1.0)
		if u <= 0.0 or u >= 1.0:
			continue
		var speck := (origin + Vector2(0, 4)).lerp(at, u)
		speck.y -= sin(u * PI) * (6.0 + _seed(i + 22) * 21.0)
		var opacity := sin(PI * u)
		_patch(c, speck, 3, 3, Color("6c366b", opacity * .88))
		_patch(c, speck - Vector2.ONE, 2, 2, Color("ffebd9", opacity))
	if active:
		var fill := .31 + .69 * smoothstep(.0, .43, p)
		var ring := PackedVector2Array()
		for i in 35:
			var dir := Vector2.from_angle(TAU * i / 34)
			ring.append((at + dir * Vector2(31, 11) * (.93 + .07 * _seed(i % 34))).round())
		c.draw_colored_polygon(ring.slice(0, 34), Color("703e76", .17 * fill))
		c.draw_polyline(ring, Color("52305a", .76 * fill), 2.5)
		c.draw_polyline(ring, Color("ebb0ca", fill), 1)
	var roots := [Vector2(24,-6), Vector2(-25,-4), Vector2(30,4), Vector2(-32,3), Vector2(16,9), Vector2(-13,10)]
	var sizes := [.87, 1.07, .67, .6, 1.0, .79]
	for i in roots.size():
		var pos: Vector2 = at + roots[i]
		var age := t - (.09 + .084 * i)
		var growth := smoothstep(.0, .25, age) + .18 * sin(clampf((age - .17) / .24, 0.0, 1.0) * PI)
		growth *= 1.0 - smoothstep(.0, .49, out)
		_mushroom(c, pos, sizes[i], growth, signf(roots[i].x) * (.61 + .3 * sin(i + t * 11.0)), alpha)
		for j in 4:
			var seed := _seed(i * 19 + j * 5)
			var rise := (age - .13 - seed * .36) * 1.54
			if rise <= 0 or rise >= 1.0:
				continue
			var spore := pos + Vector2(sin(rise * 6 + i * 7 + j) * 7, -7.0 - rise * (23 + 21 * seed))
			var opacity := sin(rise * PI) * (1.0 - out)
			_patch(c, spore, 3 + seed * 2, 3 + seed, Color("773e7c", .84 * opacity))
			_patch(c, spore - Vector2.ONE, 2, 2, Color("fff3ca", opacity))


# The dunes flow toward the mouth until release, then blow back along the same fan.
static func _sand(c: CanvasItem, at: Vector2, aim: float, r: float, sweep: float, p: float, out: float, active: bool) -> void:
	if sweep < .02 or r < 4.0:
		return
	var first := aim - sweep * .5
	if active:
		var skin := PackedVector2Array([at])
		for i in 33:
			skin.append(at + Vector2.from_angle(first + sweep * i / 32.0) * r)
		if sweep < TAU - .02:
			c.draw_colored_polygon(skin, Color("a43727", .16 + .09 * p))
		skin.append(at)
		# A dark burnt-umber keyline separates the sunlit rim from pale sand.
		c.draw_polyline(skin, Color("672329"), 5.0)
		c.draw_polyline(skin, Color("ffce75"), 1.7)
		for i in 46:
			var grain := Vector2.from_angle(first + sweep * (.04 + .92 * _seed(i + 7)))
			grain *= r * (.25 + .72 * _seed(79 + i))
			_patch(c, at + grain, 2, 2, Color("81382c", .62))
		for sign_side: float in [-1., 1.]:
			var edge := at + Vector2.from_angle(aim + sign_side * sweep * .5) * r
			c.draw_line(edge, edge.lerp(at, p), Color("ffecb7"), 2.1)
		for i in 3:
			var u := fposmod(p * (1.7 + p * .67) + i / 3.0, 1.0)
			var arc_r := r * (1.0 - .88 * u)
			var ink := sin(u * PI)
			c.draw_arc(at, arc_r, first, first + sweep, 36, Color("88372a", ink * .81), 4.0)
			c.draw_arc(at, arc_r, first, first + sweep, 36, Color("ffd287", ink * .93), 1.6)
	for i in 39:
		var speed := _seed(i * 19)
		var u := fposmod(_seed(i + 41) + p * (1.65 + speed * .88 + .72 * p), 1.)
		var dir := Vector2.from_angle(first + sweep * (i + _seed(i)) / 39.)
		var alpha := sin(PI * u) if active else 1.0 - out * out
		var width := 1.4 + 1.6 * speed
		var distance := r * (1.0 - u * .92) if active else r * (.09 + out * (.45 + speed * .58))
		var head := at + dir * distance
		var tail := head + dir * (8 + 19 * speed) * (1.0 if active else -1.0)
		c.draw_line(tail, head, Color("99562e", .72 * alpha), width)
		c.draw_line(head, head.lerp(tail, .55), Color("ffcb66", alpha), width * .58)
		_patch(c, head, width * 1.5, width, Color("fff3c5", alpha))


static func _spore(c: CanvasItem, point: Vector2, size: float, alpha: float, gold := false) -> void:
	c.draw_circle(point.round(), size, Color("4e3e3b" if gold else "384a33", alpha))
	c.draw_circle(point.round(), size * .69, Color("db9345" if gold else "92ae44", alpha))
	_patch(c, point - Vector2.ONE * (size * .3), 1.7, 1.7, Color("fff2ac", alpha))


# The infected host moves. Always draw the true spread radius around its current center.
static func _spread(c: CanvasItem, center: Vector2, r: float, p: float, out: float, active: bool, first: bool) -> void:
	if active:
		# Outline only. Intersecting hosts keep their own exact boundaries
		# without multiplying a translucent fill under the same allies.
		c.draw_arc(center, r, 0., TAU, 64, Color("46532e"), 2.65)
		c.draw_arc(center, r, -PI * .5, TAU * p - PI * .5, 64,
				Color("f8d266" if first else "daeb86"), 1.35)
	for i in 8:
		var angle := TAU * (i + .17 * sin(i * 13.)) / 8.
		var wave := smoothstep(.14 * _seed(i), 1., p)
		var dir := Vector2.from_angle(angle)
		var size := 2.1 + _seed(i + 4) * 1.6
		var pos := center + dir * (r + (14. + 17. * _seed(i + 5)) * out)
		_spore(c, pos, size * (.57 + .43 * wave), 1. - out, first and i % 3 == 0)


# An infected seed is amber. Ordinary healing reduction curls and withers green leaves.
static func _wilt(c: CanvasItem, source: Vector2, at: Vector2, r: float, p: float, out: float, active: bool, infected: bool) -> void:
	if active:
		for i in 5:
			var x := clampf((p - i * .087) / .64, 0., 1.)
			if x <= .0 or x >= 1.:
				continue
			var pos := source.lerp(at, x) + Vector2.UP * sin(x * PI) * (14. + _seed(i) * 16.)
			_spore(c, pos, 4.5 - .55 * i, sin(x * PI), infected)
		var path := PackedVector2Array()
		for i in 24:
			path.append(at + Vector2.from_angle(TAU * i / 23.) * Vector2(r, r * .34))
		c.draw_polyline(path, Color("364632", .82), 3.)
		c.draw_polyline(path, Color("c5bc64", .92), 1.35)
	for i in 8:
		var angle := TAU * (i + .5) / 8.
		var dir := Vector2.from_angle(angle)
		var q := smoothstep(.11 * (i % 4), 1., p)
		var pos := at + dir * Vector2(r, r * .34) + dir * 11. * out
		pos.y -= 8. * sin(PI * out)
		if infected or i % 2:
			_spore(c, pos, 2.9 + q * 2.3, 1. - out, infected)
		elif out < .79:
			var stalk := dir.rotated(.34 * sin(3. * p + i))
			var tip := pos + stalk * (7. + q * 4.)
			tip.y += q * 9.
			c.draw_line(pos, tip, Color("444036", 1. - out), 1.85)
			_leaf(c, tip, stalk.rotated(.5 + q), (9. + 2. * q) * (1. - out))


static func _blossom(c: CanvasItem, at: Vector2, r: float, p: float, out: float, active: bool) -> void:
	# Each calyx opens on its own part of the maturation clock.
	for i in 7:
		var stage := smoothstep(i / 8., i / 8. + .25, p)
		var dir := Vector2.from_angle(PI * (.02 + .96 * i / 6.))
		var base := at + dir * Vector2(r * .84, r * .32)
		var pos := at + dir * Vector2(r * (1. + .23 * stage + .34 * out), r * (.42 + .14 * stage))
		if active:
			_leaf(c, base, dir.rotated(.56), 9. + stage * 4.)
			_leaf(c, base, dir.rotated(-.56), 7. + stage * 4.)
			if stage > .03:
				for j in 4:
					var petal := pos + Vector2.from_angle(j * PI * .5 + .64) * stage * 3.4
					c.draw_circle(petal.round(), 2.9 * stage, Color("872f42"))
					c.draw_circle(petal.round(), 2.0 * stage, Color("f07566"))
			_spore(c, pos, 2.4 + stage, 1., true)
		var lift := fposmod(4.2 * p + _seed(i), 1.)
		var spore := pos + Vector2(sin(6. * lift) * 5., -lift * 21. - 27. * out)
		_patch(c, spore, 3., 3., Color("7a4641", stage * (1. - out)))
		_patch(c, spore - Vector2.ONE, 2.6, 2.6, Color("ffeb9f", stage * (1. - out)))


# A few small cracked tiles around the feet, never a crack over the unit itself.
static func _splinter(c: CanvasItem, at: Vector2, r: float, p: float, out: float, active: bool) -> void:
	for i in 7:
		var u := (.08 + i * .14) * PI
		var dir := Vector2.from_angle(u)
		var along := dir.orthogonal()
		var stage := smoothstep(.1 * absf(3. - i), .95, p)
		var pos := at + dir * Vector2(r * .94, r * .39) * (1. + out * .53)
		var split := dir * (2.1 + stage * 2.4)
		if active:
			var w := 4.9
			var edge := along * w * Vector2(1., .63)
			var chip := PackedVector2Array([pos - edge - split, pos + edge - split,
				pos + edge + split, pos - edge * .68 + split])
			c.draw_colored_polygon(chip, Color("865041"))
			chip.append(chip[0])
			c.draw_polyline(chip, Color("4f3836"), 1.75)
			c.draw_line(chip[0], chip[1], Color("f6c080"), 1.7)
			if stage > .05:
				var fissure := PackedVector2Array([pos - split, pos + along * 1.4,
						pos - along, pos + (2. * stage - 1.) * split])
				c.draw_polyline(fissure, Color("ffd785", stage), 1.5)
		var lift := stage * (1. + 1.3 * sin(p * 13. + i)) + out * (1. - out) * 39.
		_pebble(c, pos + dir * (5. + _seed(i) * 3.), lift, 3.5 + _seed(i), 1. - out)


static func _web(c: CanvasItem, at: Vector2, r: float, p: float, out: float, active: bool) -> void:
	# Tension pulls the loose threads straight as the final knot is tied.
	var size := Vector2(r, r * .44) * (1.12 - .16 * p)
	for i in 8:
		var tip := at + Vector2.from_angle(TAU * i / 8.) * size
		if active:
			c.draw_line(at, tip, Color("414451", .85), 2.2)
			c.draw_line(at, tip, Color("e2e4cf", .88), 1.05)
		var knot := tip.lerp(at, out)
		_patch(c, knot, 4., 4., Color("473755", 1. - out))
		_patch(c, knot, 2., 2., Color("ffedc9", 1. - out))
	if active:
		for i in 3:
			var loop := PackedVector2Array()
			var reach := 1. - i * .27
			var count := 16 if i == 0 else roundi(smoothstep((i - 1) * .43, .48 * i, p) * 16.)
			if count < 1:
				continue
			for j in count + 1:
				var sag := 1. - (.21 - .1 * p) * (j % 2)
				loop.append(at + Vector2.from_angle(TAU * j / 16.) * size * reach * sag)
			c.draw_polyline(loop, Color("424052", .82), 2.6)
			c.draw_polyline(loop, Color("eee6ce", .95), 1.1)


static func _command(c: CanvasItem, origin: Vector2, at: Vector2, r: float, p: float, out: float, active: bool, kind: String) -> void:
	var hunt := kind == "通缉令"
	var drum := kind == "damage_boost"
	var ink := Color("923232") if hunt else Color("7b4057") if drum else Color("2d6357")
	var trim := Color("ffda8c") if hunt else Color("f9af72") if drum else Color("bfe88c")
	# A running trail of tracks for the hunt, a traveling drum beat for allies.
	var side := origin.direction_to(at).orthogonal()
	for i in 7:
		var u := fposmod(p * 1.16 - i * .146 + out * .26, 1.)
		var pos := origin.lerp(at, u) + side * (4. if i % 2 else -4.)
		var alpha := sin(PI * u) * (1. - out)
		if hunt:
			_patch(c, pos, 5., 4., Color(ink, alpha))
			_patch(c, pos + Vector2(0., -4.), 2., 2., Color(ink, alpha))
			_patch(c, pos + Vector2(-4., -2.), 2., 2., Color(ink, alpha))
		else:
			var wave := side * (2.2 + sin(PI * u) * 4.)
			c.draw_line(pos - wave, pos + wave, Color(ink, alpha), 2.7)
			_patch(c, pos, 2., 3., Color(trim, alpha))
	if not active:
		return
	var pulse := fposmod((2. if drum else 1.) * p * (1. + p), 1.)
	var radius := r * (1.13 - .26 * p) if hunt else r * (.72 + .34 * pulse)
	var path := PackedVector2Array()
	for i in 33:
		path.append(at + Vector2.from_angle(TAU * i / 32.) * Vector2(radius, radius * .38))
	c.draw_polyline(path, Color(ink, .93), 3.4)
	c.draw_polyline(path, Color(trim, .94), 1.5)
	if drum:
		var body := at + Vector2.DOWN * r * .39
		var rise := 3.0 * (1.0 - pulse)
		_patch(c, body, 16., 10., Color("4f2d3e"))
		_patch(c, body, 12., 8., Color("ad5055"))
		for i in 3:
			_patch(c, body + Vector2(4. * (i - 1), 0.), 1.5, 7., trim)
		_patch(c, body + Vector2.UP * 4., 17., 3., Color("ffd295"))
		for s: float in [-1., 1.]:
			var stick := body + Vector2(3. * s, -6. - rise)
			c.draw_line(stick, stick + Vector2(8. * s, -6.), ink, 2.)
			_patch(c, stick, 4., 4., trim)
		return
	for s: float in [-1., 1.]:
		var base := at + Vector2(s * radius, 0.)
		var pole := base + Vector2(s * 3., -9. - p * 9.)
		var hem := pole + Vector2(s * (8. + p * 4.), 5. + 2.5 * sin(15. * p + s))
		c.draw_line(base, pole, Color("5a3c2e"), 2.65)
		c.draw_colored_polygon(PackedVector2Array([pole, hem, pole + Vector2.DOWN * 9.]), ink)
		c.draw_line(pole, hem, trim, 1.6)
		_patch(c, pole, 3., 3., Color("ffdda0"))
