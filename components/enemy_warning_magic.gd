extends RefCounted
## Celestial warnings. Trajectories and sigils share the skill's simulation clock.

# Dark keyline, matte wash and illuminated edge.
const MOON := [Color("423459"), Color("745294"), Color("cbabed")]
const SUN := [Color("622e42"), Color("c45d35"), Color("ffdc82")]
const MINT := [Color("264b45"), Color("569974"), Color("b9f4b1")]
const ICE := [Color("27455e"), Color("4185a1"), Color("a6edee")]
const ROSE := [Color("602f41"), Color("b44858"), Color("ffabaa")]
const SAND := [Color("624134"), Color("b38042"), Color("ffdc82")]
const PLAGUE := [Color("3e492e"), Color("84943a"), Color("e3ed8e")]
const GOLD := Color("ffdc82")
const LIGHT := Color("fff5c6")
const FLAT := Vector2(1.0, .39)


static func _palette(kind: String, angle: float) -> Array:
	match kind:
		"王陵裁决":
			return SUN if angle < .5 else MOON
		"mend", "soul_link", "summon":
			return MINT
		"ward", "slow", "siphon", "余音回荡":
			return ICE
		"drain":
			return ROSE
		"疫冕汲取":
			return PLAGUE
		"沙棺封葬", "黄沙归葬":
			return SAND
	return MOON


static func paint(canvas: CanvasItem, row: Dictionary, release_age: float) -> void:
	var a: Vector2 = row.a
	var b: Vector2 = row.b
	var kind: String = row.kind
	var p := clampf(row.progress, 0., 1.)
	var alpha := .38 + .62 * smoothstep(0., .13, p)
	var t := .5 * (p + smoothstep(0., 1., p))
	var colors := _palette(kind, row.get("angle", 0.))
	var r := clampf(row.radius, 6., 58.)
	# Movement destinations and fallen guards are ground positions, not standing actors.
	var center := b
	if row.shape == "target" and kind != "黄沙归葬":
		center.y += minf(r * .58, 26.)
	if kind in ["镇魂钟鸣", "余音回荡"]:
		# The two-cell bell hides a normal, capped single-unit sigil.
		r = clampf(row.radius + 8., r, 84.)
		center.y += 6.
	if release_age >= 0.:
		_afterglow(canvas, row.shape, a, center, r, release_age, colors)
		return
	if row.shape == "lane":
		_judgment(canvas, a, b, r, t, alpha, colors, row.angle >= .5)
		return
	if a.distance_squared_to(b) > 144.:
		var rim := center + (a - center).normalized() * FLAT * (r * .9)
		if kind in ["drain", "siphon"]:
			_thread(canvas, rim, a, t, alpha, colors, 2)
		else:
			_thread(canvas, a, rim, t, alpha, colors, 1)
	match kind:
		"blink", "summon":
			if kind == "blink":
				_ring(canvas, a + Vector2.DOWN * r * .43, r * (1.0 - .54 * t), t, alpha, colors)
			_portal(canvas, center, r, t, alpha, colors, kind == "summon")
		"镇魂钟鸣", "余音回荡":
			_chime(canvas, center, r, t, alpha, colors, kind == "余音回荡")
		"drain", "siphon", "疫冕汲取":
			_siphon(canvas, center, r, t, alpha, colors, kind == "疫冕汲取")
		"ward", "mend", "soul_link":
			_blessing(canvas, center, r, t, alpha, colors, kind)
		_:
			_eclipse(canvas, center, r, t, alpha, colors, kind)


# Make the path a single bowed line, with a comet travelling in the direction
# of the spell. Stolen health or mana always travels toward the caster.
static func _thread(c: CanvasItem, a: Vector2, b: Vector2, t: float, alpha: float, colors: Array, count: int) -> void:
	var bend := (b - a).normalized().orthogonal() * minf(13., a.distance_to(b) * .12)
	var path := PackedVector2Array()
	const STEPS := 18
	for i in STEPS + 1:
		var f := float(i) / STEPS
		path.append(a.lerp(b, f) + bend * sin(f * PI))
	c.draw_polyline(path, Color(colors[0], .58 * alpha), 1.65)
	if t > .06:
		c.draw_polyline(path.slice(0, 1 + floori(t * STEPS)), Color(colors[2], .9 * alpha), 1.1)
	for i in count:
		var u := t if i == 0 else maxf(0., 1.2 * t - .22)
		var at := a.lerp(b, u) + bend * sin(u * PI)
		_star(c, at, 5.2 if i == 0 else 3.1, alpha, colors)


# The two lights below the feet meet at the top on the release frame.
static func _ring(c: CanvasItem, at: Vector2, r: float, t: float, alpha: float, colors: Array) -> void:
	c.draw_set_transform(at, 0., FLAT)
	c.draw_circle(Vector2.ZERO, r, Color(colors[1], (.16 + .1 * t) * alpha))
	c.draw_set_transform(Vector2.ZERO)
	var rim := _arc(at, r, 0., TAU)
	c.draw_polyline(rim, Color(colors[0], .93 * alpha), 3.4)
	c.draw_polyline(rim, Color(colors[2], .86 * alpha), 1.35)
	if t > .003:
		var angle := PI * t
		c.draw_polyline(_arc(at, r, PI * .5 - angle, PI * .5 + angle), Color(GOLD, alpha), 1.5)
	for side: float in [-1., 1.]:
		var phase := PI * .5 + side * PI * t
		_star(c, at + Vector2.from_angle(phase) * FLAT * r, 4.7, alpha, colors)


static func _eclipse(c: CanvasItem, at: Vector2, r: float, t: float, alpha: float, colors: Array, kind: String) -> void:
	var radius := r * (1.12 - .22 * t)
	_ring(c, at, radius, t, alpha, colors)
	for side: float in [-1., 1.]:
		var moon := at + Vector2(side * radius, 0.)
		var axis := Vector2(side, 0.)
		match kind:
			"slow":
				# Frost gathers on each side, with crystal arms that slow to a stop.
				_sun(c, moon, 6., (1. - t) * (1. - t), alpha, colors)
			"沙棺封葬", "黄沙归葬":
				# Sand rises from a grave or closes around a living target.
				var rise := t if kind == "黄沙归葬" else 1. - t
				for j in 4:
					var gem := moon + axis * (j * 2. - 2.) - Vector2.UP * (3. - rise * (5. + j * 4.))
					_star(c, gem, 2.5 + (j % 2), alpha * (.95 - j * .1), colors)
				_moon(c, moon, axis, 7., alpha, colors)
			"禁狱复写":
				# A mirrored pair folds in upon itself as the copy takes shape.
				_moon(c, moon, axis, 9., alpha, colors)
				_moon(c, moon - axis * (7. - 6. * t), -axis, 8., alpha * .8, colors)
			_:
				_moon(c, moon, axis, 10.5, alpha, colors)
				_star(c, moon + Vector2(side * 5., -9. - 5. * sin(t * PI)), 3.7, alpha, colors)
	_star(c, at + Vector2.DOWN * radius * FLAT.y, 5.2 + t * 1.5, alpha, colors)


static func _blessing(c: CanvasItem, at: Vector2, r: float, t: float, alpha: float, colors: Array, kind: String) -> void:
	_ring(c, at, r, t, alpha, colors)
	for side: float in [-1., 1.]:
		var flank := at + Vector2.RIGHT * (side * r)
		match kind:
			"ward":
				# Small shield-shaped star facets grow outward from the edge.
				var w := 5. + 2. * t
				var top := flank - Vector2.UP * (3. - 11. * t)
				var shield := PackedVector2Array([top + Vector2(-w, -3.), top + Vector2(0., -6.),
					top + Vector2(w, -3.), top + Vector2(w * .8, 3.), top + Vector2(0., 8.), top + Vector2(-w * .8, 3.)])
				c.draw_colored_polygon(shield, Color(colors[2], alpha))
				shield.append(shield[0])
				c.draw_polyline(shield, Color(colors[0], alpha), 1.55)
				_star(c, top, 4.2, alpha, SUN)
			"mend":
				for j in 3:
					var f := fposmod(t + j * .33, 1.)
					var mote := flank + Vector2(side * 5. * sin(PI * f), 6. - f * 24.)
					_star(c, mote, 3. + 2. * sin(PI * f), alpha * sin(PI * f), colors)
			"soul_link":
				_moon(c, flank, Vector2.RIGHT * side, 8., alpha, colors)
				_star(c, flank - Vector2.UP * (5. * cos(TAU * t)), 5., alpha, colors)


static func _siphon(c: CanvasItem, at: Vector2, r: float, t: float, alpha: float, colors: Array, crown: bool) -> void:
	_ring(c, at, r * (1. - .16 * t), t, alpha, colors)
	for i in (6 if crown else 4):
		var arm := Vector2.from_angle(t * PI * .73 + TAU * i / (6. if crown else 4.))
		var pos := at + arm * Vector2(1., .51) * r * (1.45 - .57 * t)
		_moon(c, pos, -arm, 6.5, alpha, colors)
		_star(c, pos - arm * 8., 3.5, alpha, colors)


static func _chime(c: CanvasItem, at: Vector2, r: float, t: float, alpha: float, colors: Array, echo: bool) -> void:
	_ring(c, at, r, t, alpha, colors)
	# A broken light rim stays legible against both the bell's shadow and the
	# pale tomb tiles. The travelling wave is separate from this fixed rim.
	for i in 16:
		var angle := i * TAU / 16.
		var rim := _arc(at, r + 3., angle - .125, angle + .125)
		c.draw_polyline(rim, Color(colors[0], .94 * alpha), 4.)
		c.draw_polyline(rim, Color(LIGHT, alpha), 2.)
	# A bell swings to strike the rim. The echo has only one wave.
	for i in (1 if echo else 2):
		var phase := fposmod(t + i * .5, 1.)
		var wave := _arc(at, r * (1. + .55 * phase), 0., TAU)
		var amt := .83 * sin(PI * phase) * alpha
		c.draw_polyline(wave, Color(colors[0], amt), 3.)
		c.draw_polyline(wave, Color(colors[2].lerp(LIGHT, .58), amt), 1.5)
	var clapper := at + Vector2.from_angle(PI * .5 + sin(t * TAU) * .85) * FLAT * r
	_moon(c, clapper, Vector2.DOWN, 9., alpha, colors)
	_star(c, clapper, 5., alpha, SUN)


static func _portal(c: CanvasItem, at: Vector2, r: float, t: float, alpha: float, colors: Array, summon: bool) -> void:
	var span := r * (.66 + t * .34)
	_ring(c, at, span, t, alpha, colors)
	for side: float in [-1., 1.]:
		var point := at + Vector2.RIGHT * (side * span * .68)
		_moon(c, point, Vector2.RIGHT * side, 5. + t * 5., alpha, colors)
		if summon:
			_star(c, point + Vector2.UP * 16. * t, 3.5, alpha, colors)
	_star(c, at, 4. + 5. * t, alpha, SUN)


# The judgment ray can be longer than the board. Repeated wavefronts keep
# its direction legible even when the leading one has travelled offscreen.
static func _judgment(c: CanvasItem, a: Vector2, b: Vector2, r: float, t: float, alpha: float, colors: Array, lunar: bool) -> void:
	var length := a.distance_to(b)
	if length < 4.:
		return
	var axis := a.direction_to(b)
	var span := axis.orthogonal() * r
	c.draw_colored_polygon(PackedVector2Array([a + span, b + span, b - span, a - span]), Color(colors[1], (.13 + .11 * t) * alpha))
	for side: float in [-1., 1.]:
		var offset := span * side
		c.draw_line(a + offset * .89, b + offset * .89, Color(colors[1], .33 * alpha), 4.)
		c.draw_line(a + offset, b + offset, Color(colors[0], .9 * alpha), 2.65)
		c.draw_line(a + offset, b + offset, Color(colors[2], .68 * alpha), 1.1)
		c.draw_line(a + offset, a.lerp(b, t) + offset, Color(LIGHT, alpha), 1.3)
	var count := clampi(ceili(length / 158.), 1, 8)
	for i in count:
		var pos := fposmod(t * 1.72 + i + .16, count) / count
		var head := a.lerp(b, pos)
		var opacity := alpha * smoothstep(0., .035, pos) * (1. - smoothstep(.95, 1., pos))
		var trail := axis * minf(length * pos, 56.)
		for side: float in [-1., 1.]:
			var offset := span * side
			var edge := head + offset * .25
			var back := head - trail + offset * .82
			c.draw_line(edge, back, Color(colors[1], opacity * .76), 2.1)
			c.draw_line(edge, edge.lerp(back, .78), Color(colors[2], opacity), 1.4)
			_star(c, head + offset, 4.1, opacity, colors)
			_star(c, edge.lerp(back, .5), 3.2, opacity, colors)
		if lunar:
			_moon(c, head, axis, r * .66, opacity, colors)
			_star(c, head + axis * 1.5, 5., opacity, colors)
		else:
			_sun(c, head, r * .49, PI * t, opacity, colors)


static func _afterglow(c: CanvasItem, shape: String, a: Vector2, at: Vector2, r: float, age: float, colors: Array) -> void:
	var t := clampf(age / .32, 0., 1.)
	var drift := 1. - pow(1. - t, 2.6)
	var alpha := 1. - smoothstep(.02, .98, t)
	if alpha < .01:
		return
	var axis := a.direction_to(at)
	var count := 18 if shape == "lane" else 9
	for i in count:
		var speed := (8. + 7. * sin(2. * i)) * drift
		var angle := TAU * i / count + .09 * sin(i * 5.2)
		var point := at + Vector2.from_angle(angle) * Vector2(r - speed * .7, r * .36)
		if shape == "lane":
			point = a.lerp(at, (i + 1.) / (count + 1.)) + axis.orthogonal() * r * (.72 if i % 2 else -.72)
			point += axis * speed * 2.
		point.y -= drift * (4. + i % 4 * 3.)
		_star(c, point, (5.3 - i % 3) * (1. - .63 * t), alpha, colors)


static func _arc(at: Vector2, r: float, start: float, finish: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	var count := clampi(ceili(absf(finish - start) * r * .23), 3, 58)
	for i in count + 1:
		line.append(at + Vector2.from_angle(lerpf(start, finish, float(i) / count)) * FLAT * r)
	return line


static func _sun(c: CanvasItem, at: Vector2, r: float, angle: float, alpha: float, colors: Array) -> void:
	for i in 8:
		var ray := Vector2.from_angle(angle + i * PI * .25) * r
		c.draw_line(at + ray * .64, at + ray * 1.27, Color(colors[0], alpha), 2.5)
		c.draw_line(at + ray * .64, at + ray * 1.23, Color(colors[2], alpha), 1.25)
	c.draw_circle(at, r * .81, Color(colors[0], alpha))
	c.draw_circle(at, r * .65, Color(colors[2], alpha))
	_star(c, at, r * .54, alpha, colors)


static func _moon(c: CanvasItem, at: Vector2, axis: Vector2, radius: float, alpha: float, colors: Array) -> void:
	var path := PackedVector2Array()
	for i in 13:
		path.append(at + axis.rotated(lerpf(-1.57, 1.57, i / 12.)) * radius)
	for i in range(11, 0, -1):
		var angle := lerpf(-1.57, 1.57, i / 12.)
		path.append(at + axis.rotated(angle) * radius - axis * (radius * .41 * cos(angle)))
	c.draw_colored_polygon(path, Color(GOLD, alpha))
	path.append(path[0])
	c.draw_polyline(path, Color(colors[0], alpha), 1.45)
	var rim := at + axis * (radius * .82)
	c.draw_line(rim - axis.orthogonal() * 2.5, rim + axis.orthogonal() * 2.5, Color(LIGHT, alpha), 1.35)


static func _star(c: CanvasItem, point: Vector2, radius: float, alpha: float, colors: Array) -> void:
	var at := point.round()
	if radius >= 2.5:
		var path := PackedVector2Array()
		for i in 8:
			var size := (.35 if i % 2 else 1.) * radius
			path.append(at + Vector2.from_angle(i * PI * .25) * Vector2(.78, 1.) * size)
		c.draw_colored_polygon(path, Color(colors[2], alpha))
		path.append(path[0])
		c.draw_polyline(path, Color(colors[0], .9 * alpha), 1.25)
	else:
		c.draw_rect(Rect2(at - Vector2.ONE, Vector2(3, 3)), Color(colors[0], .71 * alpha))
	var w := 1 if radius < 2.5 else 2
	c.draw_rect(Rect2(at - Vector2.ONE * (w - 1), Vector2(w, w)), Color(LIGHT, alpha))
