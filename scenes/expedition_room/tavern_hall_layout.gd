extends RefCounted
## Only lettering and input live on top of the painted boards.

const ART := preload("res://scenes/expedition_room/tavern_hall_art.gd")
const HOTSPOT := preload("res://scenes/expedition_room/tavern_doorway_button.gd")
const MORALE := preload("res://scenes/ui/morale_display.gd")
const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const PAINT := preload("res://scenes/ui/waypoint_art.gd")
const RULES := preload("res://custom_nodes/expedition_v03.gd")
const SERVICES := {"blacksmith": "装备铺", "apothecary": "药剂坊", "gambler": "洛恩的游乐桌"}


static func build(tavern: Control, canvas: Control, chapter: int, game: String) -> Label:
	var art := ART.mounts(chapter)
	var body := FontVariation.new()
	body.base_font = preload(TYPOGRAPHY.PROPORTIONAL_FONT_PATH)
	var details := {
		"blacksmith": "购买与合成",
		"apothecary": "恢复士气 · 强化队伍",
		"gambler": game,
	}
	_stamp(canvas, "EmbeddedInnTitle", ART.TITLES[ART.chapter(chapter)], art.title, 48, art.ink)
	var gold := build_wallet(canvas, art, body)
	for entrance: Dictionary in art.counters:
		var key: String = entrance.view
		var counter := HOTSPOT.new()
		counter.name = key
		counter.mount(entrance.hit, entrance.surface, art.accent)
		counter.accessibility_name = SERVICES[key]
		counter.pressed.connect(tavern.show_view.bind(key))
		canvas.add_child(counter)
		var words: Rect2 = entrance.caption
		words.position -= counter.position
		# Center glyphs on each inscription line with enough room for font ascenders.
		var heading := Rect2(words.position.x, words.position.y + words.size.y * 0.25 - 20, words.size.x, 40)
		var hint := Rect2(words.position.x, words.position.y + words.size.y * 0.75 - 14, words.size.x, 28)
		_stamp(counter, "ServiceName", SERVICES[key], heading,
			24, art.ink, TYPOGRAPHY.NATIVE_COMPACT_FONT)
		_stamp(counter, "ServiceHint", details[key], hint, 16, art.hint)
		tavern.npc_buttons[key] = counter

	_build_tactics(tavern, canvas, art, body)
	var exit := HOTSPOT.new()
	exit.name = "HallLeaveRoom"
	exit.mount(art.exit, art.exit.grow(-4), art.accent)
	exit.accessibility_name = "继续旅程"
	exit.pressed.connect(tavern.host.leave_room)
	canvas.add_child(exit)
	var caption := _stamp(exit, "Caption", "继续旅程 →", Rect2(Vector2(13, 0), exit.size - Vector2(26, 0)),
		24, art.exit_ink, TYPOGRAPHY.NATIVE_COMPACT_FONT)
	caption.add_theme_color_override("font_shadow_color", Color("f3cf91aa"))
	return gold


static func _build_tactics(tavern: Control, canvas: Control, art: Dictionary, body: Font) -> void:
	var board := Panel.new()
	board.name = "Tactics"
	board.position = Vector2(130, 546)
	board.size = Vector2(1020, 86)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_theme_stylebox_override("panel", PAINT.frame(Color(art.surround, 0.91), Color(art.accent, 0.5)))
	canvas.add_child(board)
	_stamp(board, "Heading", "临时战术", Rect2(8, 7, 218, 38), 24, art.ink, TYPOGRAPHY.NATIVE_COMPACT_FONT)
	_stamp(board, "Terms", "", Rect2(8, 45, 218, 30), 18, art.hint, body)
	for i in RULES.TAVERN_ORDERS.size():
		var id: String = RULES.TAVERN_ORDERS[i]
		var order: Array = RULES.TACTICS.ORDERS[id]
		var button := Button.new()
		button.name = id
		button.accessibility_name = "%s · %s" % [order[0], order[1]]
		button.position = Vector2(236 + 392 * i, 7)
		button.size = Vector2(382, 72)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal", PAINT.frame(Color(art.accent, 0.09), Color(art.accent, 0.46)))
		button.add_theme_stylebox_override("hover", PAINT.frame(Color(art.accent, 0.19), art.accent))
		button.add_theme_stylebox_override("pressed", PAINT.frame(Color(art.surround, 0.8), art.accent))
		button.add_theme_stylebox_override("focus", PAINT.frame(Color.TRANSPARENT, art.ink))
		button.add_theme_stylebox_override("disabled", PAINT.frame(Color.TRANSPARENT, Color(art.accent, 0.25)))
		button.pressed.connect(_buy_tactic.bind(tavern, id))
		board.add_child(button)
		_stamp(button, "Name", order[0], Rect2(8, 0, 366, 40), 24, art.ink, TYPOGRAPHY.NATIVE_COMPACT_FONT)
		_stamp(button, "Effect", order[1], Rect2(8, 38, 366, 29), 18, art.hint, body)


static func refresh_tactics(room: Room, canvas: Control) -> void:
	var board := canvas.get_node_or_null("Tactics")
	if not board: return
	var chosen := str(room.event_state.get("tavern_order", ""))
	board.get_node("Terms").text = "接下来%d战生效" % RULES.TACTICS.ORDER_BATTLES if not chosen.is_empty() else "%d金选1项 · 持续%d战" % [RULES.TACTIC_COST, RULES.TACTICS.ORDER_BATTLES]
	for id: String in RULES.TAVERN_ORDERS:
		var button: Button = board.get_node(id)
		var error := RULES.tactic_error(room, id, true)
		button.disabled = not error.is_empty()
		button.modulate = Color(1,1,1,0.54) if button.disabled and chosen != id else Color.WHITE
		button.tooltip_text = error if button.disabled else str(RULES.TACTICS.order(id).description)
		var title: String = RULES.TACTICS.ORDERS[id][0]
		if chosen == id: title = "已选 · %s" % title
		elif chosen.is_empty() and RULES.TACTICS.has_order(id): title = "生效中 · %s" % title
		button.get_node("Name").text = title


static func _buy_tactic(tavern: Control, id: String) -> void:
	if tavern.host._left or tavern.current_view != "hall": return
	var result := RULES.buy_tactic(tavern.room, id)
	# The receipt stays on the sign. Keep the bottom exit plaque unobstructed.
	if result.ok: result.message = ""
	tavern.host._show_result(result, &"buy")


static func build_wallet(canvas: Control, art: Dictionary, body: Font, node_name := "HallWallet") -> Label:
	var wallet := Control.new()
	wallet.name = node_name
	var bounds: Rect2 = art.wallet
	wallet.position = bounds.position
	wallet.size = bounds.size
	wallet.pivot_offset = bounds.size * 0.5
	wallet.rotation_degrees = art.wallet_angle
	wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(wallet)

	var division := floorf(bounds.size.x * 0.60)
	var morale := MORALE.attach(wallet, Rect2(2, 5, division - 11, bounds.size.y - 10), true, true)
	morale.text_font = body
	morale.text_size = 20
	morale.caption_color = art.ink
	morale.compact_slots = true
	morale.filled_color = art.accent
	morale.empty_fill = Color("82705e")
	var rule := ColorRect.new()
	rule.position = Vector2(division, 6)
	rule.size = Vector2(1, bounds.size.y - 12)
	rule.color = Color(art.accent, 0.38)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet.add_child(rule)
	return _stamp(wallet, "Gold", "金币 %d" % PlayerStats.gold, Rect2(division + 6, 0, bounds.size.x - division - 6, bounds.size.y),
		20, art.ink, body)


static func _stamp(parent: Control, node_name: String, text: String, bounds: Rect2, pixels: int, ink: Color, face: Font = null) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = bounds.position
	label.size = bounds.size
	label.clip_text = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_shadow_color", Color("2b1f18bf"))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	if face:
		label.add_theme_font_override("font", face)
	parent.add_child(label)
	FIT.bind(label, bounds.size, pixels, 16)
	return label
