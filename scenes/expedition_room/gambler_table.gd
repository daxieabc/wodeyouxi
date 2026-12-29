extends Control
signal busy_changed(value: bool)
const Service := preload("res://custom_nodes/gambler_service.gd")
const Rules := preload("res://custom_nodes/expedition_v03.gd")
const Card := preload("res://scenes/expedition_room/playing_card.gd")
const Prop := preload("res://scenes/expedition_room/gambler_prop.gd")
const ForestStyle := preload("res://scenes/expedition_room/forest_tavern_style.gd")
const Art := preload("res://scenes/expedition_room/tavern_enamel_art.gd")
const CARD_SOUND := preload("res://assets/sfx/interface/card_slide.wav")
const DICE_SOUND := preload("res://assets/sfx/soundscape_v1/table_dice_01.wav")
const INK := Color("45352c")
const PAPER := Color("ecdfc6")
const CARD_LIGHTS := [Color("f5f6dc"), Color("fff0dd"), Color("f3dfff")]
var room: Room
var host: Control
var busy := false
var wallet_preview := -1
var selection := 0
var selected_bet := 5
var show_previous := true
var wager_input: SpinBox
var wager_slider: HSlider
var deal_button: Button
var hit_button: Button
var stand_button: Button
var rules_overlay: Control
var stage: Control
var controls: Control
var status: Label
var counter: Label
var cards := {}
var wheel: Control
var dice: Array[Control] = []
var _motion: Tween
var _title_board: Control
var _forest := false
var _table_sound := AudioStreamPlayer.new()

func _ready() -> void:
	name = "GamblerTable"
	_table_sound.name = "TableSound"
	_table_sound.bus = &"SFX"
	_table_sound.volume_db = -12.0
	add_child(_table_sound)
	_forest = room.chapter_index == 0
	selection = int(room.gambler_result.get("choice",0))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _forest:
		_title_board = ForestStyle.panel(self, Rect2(132, 146, 383, 113), Color("38392aef"), Color("8a784d"))
		ForestStyle.caption(_title_board, Service.title(room), Rect2(10, 7, 363, 57), 32)
		counter = ForestStyle.caption(_title_board, "", Rect2(8, 65, 367, 37), 20, ForestStyle.HINT)
	else:
		var board := TextureRect.new()
		board.texture = Art.texture("title")
		board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		board.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board.size = Vector2(488, 158)
		add_child(board)
		_title_board = board
		ForestStyle.caption(board, Service.title(room), Rect2(42, 55, 404, 42), 32, INK)
		counter = ForestStyle.caption(board, "", Rect2(42, 100, 404, 30), 20, INK)
	stage = Control.new()
	stage.name = "Tabletop"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	controls = Control.new()
	controls.name = "TableActions"
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(controls)
	if _forest:
		status = ForestStyle.caption(self, "", Rect2(219, 361, 842, 29), 20)
		_button(self, "HowToPlay", "玩法说明", Rect2(245, 660, 154, 42), _open_rules)
	else:
		status = _label(self,"",Rect2(250,299,780,35),20,Color("f9efd7"))
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status.add_theme_color_override("font_outline_color",Color("4b5149"))
		status.add_theme_constant_override("outline_size",4)
		_button(self,"HowToPlay","玩法说明",Rect2(245,650,154,54),_open_rules)
	_build_rules()
	resized.connect(fit_screen)
	refresh()
	fit_screen()

func fit_screen() -> void:
	if stage == null or not is_instance_valid(rules_overlay): return
	rules_overlay.get_node("Panel").position = (size-Vector2(664,544))*0.5
	if _forest: return
	var extra := size-Vector2(1280,720)
	_title_board.position = Vector2(size.x-583,114+extra.y*0.15)
	stage.position = Vector2(extra.x*0.5,extra.y*0.5)
	controls.position = Vector2(extra.x*0.5,extra.y)
	status.position = Vector2(250+extra.x*0.5,299+extra.y*0.35)
	get_node("HowToPlay").position = Vector2(245,size.y-70)

func refresh() -> void:
	if busy or not is_node_ready(): return
	counter.text = Service.summary(room)
	_clear(stage)
	_clear(controls)
	cards.clear()
	dice.clear()
	wager_input = null
	wager_slider = null
	deal_button = null
	hit_button = null
	stand_button = null
	match room.gambler_game:
		"blackjack": _blackjack()
		"wheel": _wheel()
		"dice": _dice()
		"lottery": _lottery()
	if room.gambler_game != "blackjack":
		status.text = Service.outcome_text(room) if show_previous else ""
		var reason := Service.error(room)
		deal_button = _button(controls,"Play","支付 %d 金币 · %s" % [Service.fee(room),{"wheel":"转动","dice":"掷骰","lottery":"翻签"}[room.gambler_game]],Rect2(494,573,292,49),_perform.bind("play"))
		deal_button.disabled = not reason.is_empty()
		if Service.used(room) >= Service.limit(room): deal_button.text = "本处次数已用完"
		elif PlayerStats.gold < Service.fee(room): deal_button.text = "金币不足 · 需 %d" % Service.fee(room)
		deal_button.tooltip_text = reason

func _blackjack() -> void:
	_draw_blackjack()
	var playing: bool = room.blackjack.get("phase","") == "playing"
	if playing:
		hit_button = _button(controls,"Hit","要牌",Rect2(390,568,220,52),_perform.bind("hit"))
		stand_button = _button(controls,"Stand","停牌 · 开牌",Rect2(638,568,252,52),_perform.bind("stand"))
		status.text = "已押 %d 金币" % room.blackjack.bet
	else:
		var board := ForestStyle.panel(controls, Rect2(258, 558, 764, 63), Color("403329"), ForestStyle.EDGE) if _forest else _panel(controls,Rect2(258,563,764,64),PAPER)
		var board_ink := ForestStyle.INK if _forest else INK
		_label(board,"赌注",Rect2(14,14,52,36),18,board_ink)
		wager_input = SpinBox.new()
		wager_input.name = "Wager"
		wager_input.position = Vector2(68,12)
		wager_input.size = Vector2(112,40)
		wager_input.min_value = 1
		wager_input.max_value = maxi(1,mini(Rules.max_bet(room),PlayerStats.gold))
		wager_input.step = 1
		selected_bet = clampi(selected_bet,1,int(wager_input.max_value))
		wager_input.value = selected_bet
		board.add_child(wager_input)
		_style_wager_buttons()
		wager_slider = HSlider.new()
		wager_slider.position = Vector2(193,20)
		wager_slider.size = Vector2(210,26)
		wager_slider.min_value = 1
		wager_slider.max_value = wager_input.max_value
		wager_slider.step = 1
		wager_slider.value = selected_bet
		board.add_child(wager_slider)
		if _forest:
			var amount_field := wager_input.get_line_edit()
			amount_field.add_theme_stylebox_override("normal", ForestStyle.surface(Color("69513b"), ForestStyle.EDGE))
			amount_field.add_theme_stylebox_override("read_only", ForestStyle.surface(Color("594a3b"), ForestStyle.EDGE))
			amount_field.add_theme_color_override("font_color", ForestStyle.INK)
			wager_slider.add_theme_stylebox_override("grabber_area", ForestStyle.surface(ForestStyle.GOLD, ForestStyle.EDGE))
			wager_slider.add_theme_stylebox_override("grabber_area_highlight", ForestStyle.surface(ForestStyle.GOLD.lightened(0.12), ForestStyle.EDGE))
		wager_input.value_changed.connect(func(value): selected_bet = int(value); wager_slider.set_value_no_signal(value))
		wager_slider.value_changed.connect(func(value): selected_bet = int(value); wager_input.set_value_no_signal(value))
		wager_slider.value_changed.connect(_update_wager_limits)
		_button(board,"MaximumBet","上限",Rect2(414,12,78,40),func(): wager_input.value = wager_input.max_value)
		deal_button = _button(board,"Deal","下注 · 发牌",Rect2(510,9,238,46),_perform.bind("deal"))
		deal_button.disabled = PlayerStats.gold < 1 or room.blackjack_hands >= 2 or room.expedition_completed
		wager_input.editable = not deal_button.disabled
		wager_slider.editable = not deal_button.disabled
		if room.blackjack_hands >= 2: deal_button.text = "本处两手已结束"
		elif PlayerStats.gold < 1: deal_button.text = "金币不足"
		status.text = "" if room.blackjack.is_empty() else {"win":"本手获胜 · 净赢 %d 金币" % room.blackjack.bet,"loss":"本手失去 %d 金币" % room.blackjack.bet,"draw":"平局 · 本金已返还"}.get(room.blackjack.outcome,"")

func _style_wager_buttons() -> void:
	# Retain native keyboard, wheel, press-and-hold and typed amount handling.
	wager_input.add_theme_constant_override("buttons_width", 28)
	wager_input.add_theme_constant_override("buttons_vertical_separation", 2)
	wager_input.add_theme_constant_override("field_and_buttons_separation", 3)
	for side in ["up", "down"]:
		for state in ["", "_hovered", "_pressed", "_disabled"]:
			var tint: Color = {"": ForestStyle.WOOD, "_hovered": ForestStyle.TEAL, "_pressed": Color("33261e"), "_disabled": Color("766a5b")}[state]
			var face := ForestStyle.surface(tint, ForestStyle.EDGE)
			face.set_content_margin_all(0)
			face.border_width_bottom = 1
			wager_input.add_theme_stylebox_override(side + "_background" + state, face)
		wager_input.add_theme_color_override(side + "_disabled_icon_modulate", Color("b8afa1"))
	wager_input.value_changed.connect(_update_wager_limits)
	_update_wager_limits(wager_input.value)

func _update_wager_limits(amount: float) -> void:
	for side in ["up", "down"]:
		var limited := amount >= wager_input.max_value if side == "up" else amount <= wager_input.min_value
		for state in ["", "_hover", "_pressed"]:
			wager_input.add_theme_color_override(side + state + "_icon_modulate", Color("91867c") if limited else Color("fff1cf"))

func _draw_blackjack() -> void:
	var playing: bool = room.blackjack.get("phase","") == "playing"
	for side in ["Player","Dealer"]:
		var x := 165.0 if side == "Player" else 694.0
		if not _forest: x = 190.0 if side == "Player" else 746.0
		var hand: Array = room.blackjack.get("player" if side == "Player" else "dealer",[])
		var caption := "你的牌" if side == "Player" else "洛恩的牌"
		if not hand.is_empty() and (side == "Player" or not playing): caption += " · %d 点" % Rules.hand_value(hand)
		var tag := ForestStyle.panel(stage, Rect2(x, 395, 340, 27), Color("344432"), Color("69764b")) if _forest else _panel(stage,Rect2(x,340,340,34),Color("e9dfc6"))
		tag.name = side+"Score"
		if _forest:
			ForestStyle.caption(tag, caption, Rect2(5, 0, 330, 26), 20)
		else:
			_label(tag,caption,Rect2(12,1,316,30),18)
		var space := minf(100,246.0/maxi(1,hand.size()-1))
		var card_top := 428.0 if _forest else 387.0
		var hand_start := x
		if _forest and not hand.is_empty():
			hand_start += (tag.size.x - 86 - space * (hand.size() - 1)) * 0.5
		for index in hand.size():
			var hidden: bool = playing and side == "Dealer" and index > 0
			var card := _card(side+str(index),Vector2(hand_start+index*space,card_top),0 if hidden else int(hand[index]),hidden)
			card.suit_index = index+(1 if side == "Dealer" else 0)
			cards[side+str(index)] = card
		if hand.is_empty():
			if _forest:
				var blank := ForestStyle.panel(stage, Rect2(x + 128, card_top, 84, 120), Color("b6ba861c"), Color("8e986a"))
				ForestStyle.caption(blank, "待发牌", Rect2(4, 42, 76, 33), 16, ForestStyle.HINT)
			else:
				var blank := _panel(stage,Rect2(x+122,394,94,133),Color(0.85,0.86,0.77,0.13))
				_label(blank,"待发牌",Rect2(6,40,82,45),16,Color("f3ead2"))
	var deck := _deck_position()
	_card("Deck", deck, 0, true).size = Vector2(72, 104)
	if _forest:
		ForestStyle.caption(stage, "牌堆", Rect2(deck + Vector2(-1, 105), Vector2(72, 24)), 16)
	else:
		_label(stage,"牌堆",Rect2(1140,490,90,30),14,Color("f5eddc"))

func _deck_position() -> Vector2:
	return Vector2(1136, 428) if _forest else Vector2(1147, 382)

func _wheel() -> void:
	wheel = Prop.new()
	wheel.name = "PrizeWheel"
	wheel.size = Vector2(176,176) if _forest else Vector2(222,222)
	wheel.position = Vector2(514,391) if _forest else Vector2(529,337)
	if show_previous and not room.gambler_result.is_empty(): wheel.angle = -int(room.gambler_result.slot)*TAU/8
	stage.add_child(wheel)
	if _forest:
		var board := ForestStyle.panel(stage, Rect2(748, 410, 258, 115), Color("344432"), Color("69764b"))
		ForestStyle.caption(board, "返还倍率", Rect2(6, 7, 246, 29), 20)
		ForestStyle.caption(board, "0倍   1倍   2倍   4倍\n返还金额包含本金", Rect2(6, 36, 246, 67), 16, ForestStyle.HINT)
	else:
		var board := _panel(stage,Rect2(804,382,232,132),PAPER)
		_label(board,"返还倍率",Rect2(14,12,206,30),18)
		_label(board,"0倍   1倍   2倍   4倍\n返还金额包含本金",Rect2(14,48,206,68),16)

func _dice() -> void:
	for index in 2:
		var die := Prop.new()
		die.kind = "die"
		die.name = "Die%d" % index
		die.position = Vector2(533+index*130,393) if _forest else Vector2(525+index*134,367)
		die.size = Vector2(84,84) if _forest else Vector2(92,92)
		die.pivot_offset = die.size*0.5
		if show_previous and not room.gambler_result.is_empty(): die.value = room.gambler_result.dice[index]
		stage.add_child(die)
		dice.append(die)
	for index in 2:
		var button := _button(controls,"Guess%d" % index,["小 · 2～6","大 · 8～12"][index],Rect2(395+index*255,509 if _forest else 493,235,48),_choose.bind(index))
		_select_style(button,index == selection)
	var caption := "7点庄家赢"
	if show_previous and not room.gambler_result.is_empty(): caption = "合计 %d 点 · %s" % [room.gambler_result.dice[0]+room.gambler_result.dice[1],caption]
	_label(stage,caption,Rect2(442,477 if _forest else 462,398,29),17,Color("f9efd7")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _lottery() -> void:
	for index in 3:
		var ticket := Rect2(403 + index * 190, 392, 104, 139) if _forest else Rect2(403+index*190,358,110,154)
		var button := _button(stage,"Ticket%d" % index,"",ticket,_choose.bind(index))
		_select_style(button,index == selection)
		var card := Card.new()
		card.name = "TicketFace%d" % index
		card.position = button.position+Vector2(5,5)
		card.size = ticket.size - Vector2(6,8)
		card.back_light = CARD_LIGHTS[clampi(room.chapter_index, 0, 2)]
		card.face_down = not show_previous or room.gambler_result.is_empty()
		card.reward_multiplier = -1 if card.face_down else int(room.gambler_result.tickets[index])
		stage.add_child(card)
		cards[str(index)] = card
		if index == selection:
			_label(stage,"已选",Rect2(ticket.position.x,ticket.end.y+4,ticket.size.x,30 if _forest else 32),18,Color("f9efd7")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _choose(index: int) -> void:
	if busy or rules_overlay.visible: return
	selection = index
	show_previous = false
	refresh()

func _perform(action: String) -> void:
	if busy or rules_overlay.visible: return
	if action == "deal":
		wager_input.apply()
		selected_bet = int(wager_input.value)
	# Keep the reward visually hidden until the props reveal it. The save always
	# uses the committed wallet, so interrupting a reveal cannot replay a payout.
	wallet_preview = PlayerStats.gold
	if action == "deal": wallet_preview -= selected_bet
	elif action == "play": wallet_preview -= Service.fee(room)
	_set_busy(true)
	var result: Dictionary
	match action:
		"deal":
			result = Rules.start_hand(room,selected_bet)
		"hit": result = Rules.hit(room)
		"stand": result = Rules.stand(room)
		_: result = Service.play(room,selection)
	if not result.ok:
		_set_busy(false)
		refresh()
		status.text = result.message
		return
	# Save the receipt before any visual wait. Interrupting animation never re-rolls.
	host.progress_saved.emit()
	counter.text = Service.summary(room)
	if room.gambler_game not in ["blackjack", "dice"]:
		UISounds.play(&"confirm")
	status.text = "下注中……" if action in ["deal","play"] else "开牌中……" if action == "stand" else "发牌中……"
	if action in ["deal","play"]: await _animate_stake()
	if room.gambler_game == "blackjack":
		status.text = "开牌中……" if action == "stand" else "发牌中……"
		await _animate_cards(action)
	else:
		await _animate_game()
	if not is_inside_tree(): return
	show_previous = true
	_set_busy(false)
	refresh()

func _set_busy(value: bool) -> void:
	busy = value
	if not value: wallet_preview = -1
	if is_instance_valid(wager_input): wager_input.editable = not value
	if is_instance_valid(wager_slider): wager_slider.editable = not value
	for button in find_children("*","Button",true,false):
		if button.name != "HowToPlay" and button.name != "CloseRules":
			button.disabled = value
	busy_changed.emit(value)

func _duration(seconds: float) -> float:
	return 0.015 if bool(GameSettings.values.get("reduce_motion",false)) else seconds

func _animate_stake() -> void:
	var coin := Prop.new()
	coin.kind = "coin"
	coin.name = "StakeCoin"
	coin.size = Vector2(38,38)
	coin.position = controls.position+Vector2(628,588)
	add_child(coin)
	_motion = create_tween()
	_motion.tween_property(coin,"position",stage.position+Vector2(628,420),_duration(.3)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(coin,"modulate:a",0.0,_duration(.12))
	await _motion.finished
	coin.queue_free()

func _animate_cards(action: String) -> void:
	_clear(stage)
	cards.clear()
	_draw_blackjack()
	for side in ["Player","Dealer"]: stage.get_node(side+"Score").hide()
	var order: Array[String] = []
	if action == "deal": order.assign(["Player0","Dealer0","Player1","Dealer1"])
	elif action == "hit":
		order.append("Player%d" % (room.blackjack.player.size()-1))
		if room.blackjack.phase != "playing":
			for index in range(1,room.blackjack.dealer.size()): order.append("Dealer%d" % index)
	else:
		for index in range(1,room.blackjack.dealer.size()): order.append("Dealer%d" % index)
	if not order.is_empty():
		_table_sound.stream = CARD_SOUND
		_table_sound.play()
	for key: String in order:
		var card: Control = cards[key]
		card.face_down = true
		card.rank = 0
		card.queue_redraw()
		var existing_hole := key == "Dealer1" and action != "deal"
		if not existing_hole: card.hide()
	for key: String in order:
		var card: Control = cards[key]
		var dealer := key.begins_with("Dealer")
		var index := int(key.trim_prefix("Dealer" if dealer else "Player"))
		var rank: int = room.blackjack.dealer[index] if dealer else room.blackjack.player[index]
		var target := card.position
		if not card.visible:
			card.show()
			card.position = _deck_position()
			_motion = create_tween()
			_motion.tween_property(card,"position",target,_duration(.19)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			await _motion.finished
		if not (dealer and index > 0 and room.blackjack.phase == "playing"):
			await _flip(card,rank)

func _flip(card: Control, rank: int, multiplier := -1) -> void:
	card.pivot_offset = card.size*0.5
	_motion = create_tween()
	_motion.tween_property(card,"scale:x",0.03,_duration(.10))
	await _motion.finished
	card.face_down = false
	card.rank = rank
	card.reward_multiplier = multiplier
	card.queue_redraw()
	_motion = create_tween()
	_motion.tween_property(card,"scale:x",1.0,_duration(.12)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _motion.finished

func _animate_game() -> void:
	match room.gambler_game:
		"wheel":
			status.text = "转盘旋转中……"
			_motion = create_tween()
			_motion.tween_property(wheel,"angle",wheel.angle+TAU*5-fposmod(wheel.angle,TAU)-int(room.gambler_result.slot)*TAU/8,_duration(2.1)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			await _motion.finished
		"dice":
			status.text = "掷骰中……"
			for step in 8:
				for index in 2:
					dice[index].value = (step*3+index*2)%6+1
					dice[index].rotation = sin(step*2+index)*.20
				await get_tree().create_timer(_duration(.075+step*.012)).timeout
			for index in 2:
				dice[index].value = room.gambler_result.dice[index]
				dice[index].rotation = 0
			_table_sound.stream = DICE_SOUND
			_table_sound.play()
		"lottery":
			status.text = "翻签中……"
			for index in [selection,(selection+1)%3,(selection+2)%3]:
				var card: Control = cards[str(index)]
				card.face_down = true
				card.reward_multiplier = -1
				card.queue_redraw()
			for index in [selection,(selection+1)%3,(selection+2)%3]:
				await _flip(cards[str(index)],1,int(room.gambler_result.tickets[index]))

func _build_rules() -> void:
	rules_overlay = Control.new()
	rules_overlay.name = "RulesOverlay"
	rules_overlay.z_index = 100
	add_child(rules_overlay)
	rules_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.12,0.15,0.16,.65)
	rules_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var paper := ForestStyle.panel(rules_overlay, Rect2(308, 88, 664, 544), ForestStyle.PARCHMENT) if _forest else _panel(rules_overlay,Rect2(308,88,664,544),PAPER)
	paper.name = "Panel"
	_label(paper,"玩法说明 · "+Service.title(room),Rect2(30,18,604,52),28)
	var body := _label(paper,Service.rules_text(room),Rect2(30,88,604,362),18)
	body.name = "RulesText"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.size = Vector2(604,362)
	_button(paper,"CloseRules","明白了",Rect2(218,474,228,48),_close_rules)
	rules_overlay.hide()

func _close_rules() -> void:
	# Keep the modal in the input tree until this release has finished dispatching.
	get_viewport().set_input_as_handled()
	rules_overlay.hide.call_deferred()

func _open_rules() -> void:
	rules_overlay.get_node("Panel/RulesText").text = Service.rules_text(room)
	rules_overlay.show()
	rules_overlay.find_child("CloseRules",true,false).grab_focus()

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _card(key: String, at: Vector2, rank: int, hidden: bool) -> Control:
	var card := Card.new()
	card.name = key
	card.position = at
	card.size = Vector2(86,124) if _forest else Vector2(96,140)
	card.back_light = CARD_LIGHTS[clampi(room.chapter_index, 0, 2)]
	card.rank = rank
	card.face_down = hidden
	stage.add_child(card)
	return card

func _panel(parent: Control, rect: Rect2, color: Color) -> Panel:
	return ForestStyle.panel(parent, rect, color)

func _label(parent: Node, caption: String, rect: Rect2, font_size: int, color := INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func _button(parent: Node, key: String, caption: String, rect: Rect2, action: Callable) -> Button:
	var primary := key in ["Deal", "Play", "Stand", "CloseRules"]
	return ForestStyle.button(parent, key, caption, rect, action, primary)

func _select_style(button: Button, selected: bool) -> void:
	ForestStyle.style_button(button, selected)
