extends Control

signal completed
signal progress_saved
signal encounter_requested
signal portal_requested

const Services = preload("res://custom_nodes/expedition_services.gd")
const Rules = preload("res://custom_nodes/expedition_v03.gd")
const TAVERN = preload("res://scenes/expedition_room/tavern_screen.gd")
const CAMP = preload("res://scenes/expedition_room/camp_screen.gd")
const EVENT = preload("res://scenes/expedition_room/adventure_event_screen.gd")
const INK := Color("292d38")
const PAPER := Color("eee9d4")
const MUTED := Color("a8b7a0")
const COPPER := Color("ac8155")
const SAGE := Color("bfd099")

var room: Room
var _selected_unit := -1
var _left := false
var _title: Label
var _room_icon: TextureRect
var _subtitle: Label
var _wallet: Label
var _body: HBoxContainer
var _status: Label
var _leave: Button
var _footer: Label
var _training_id := ""
var _confirmation: ConfirmationDialog
var scene_screen: Control
var _legacy_nodes: Array[CanvasItem] = []
var _event_busy := false
var _preparing := false


func _ready() -> void:
	theme = MapArt.paper_theme()
	_confirmation = ConfirmationDialog.new()
	_confirmation.title = "确认操作"
	_confirmation.ok_button_text = "确认"
	_confirmation.cancel_button_text = "取消"
	add_child(_confirmation)
	PlayerStats.player_gold_changed.connect(_refresh_wallet)
	PlayerStats.player_hp_changed.connect(_refresh_wallet)
	PlayerStats.recruit_changed.connect(func():
		if _event_busy or _preparing: return
		if room: _refresh()
		progress_saved.emit())
	if room:
		_refresh()


func setup(new_room: Room) -> void:
	room = new_room
	_left = false
	_selected_unit = -1
	# Preparing the room emits recruit_changed even on a restored visit.
	# Refresh only once, after inventory and room offers are both ready.
	_preparing = true
	var changed := Services.prepare_room(room)
	_preparing = false
	if changed:
		progress_saved.emit()
	if is_node_ready():
		_refresh()


func choose_training(choice: int, unit_index := -1) -> bool:
	if _left or not room:
		return false
	if choice == Services.TrainingChoice.UPGRADE and unit_index == -1:
		unit_index = _selected_unit
	var result := Services.choose_training(room, choice, unit_index)
	_show_result(result, &"training")
	return result["ok"]


func buy(product: StringName) -> bool:
	if _left or not room:
		return false
	var result := Services.buy(room, product)
	_show_result(result, &"buy")
	return result["ok"]


func leave_room() -> void:
	if _left or not room:
		return
	if is_instance_valid(scene_screen) and scene_screen.has_method("is_gambler_busy") and scene_screen.is_gambler_busy(): return
	if room.rules_version>=3 and room.blackjack.get("phase","")=="playing":
		_confirm("认输将失去本手赌注，确认离开？",func(): Rules.surrender(room); leave_room())
		return
	_left = true
	if room.type in [Room.Type.TREASURE, Room.Type.CAMPFIRE] and room.expedition_choice == -1:
		room.expedition_choice = Services.TrainingChoice.SKIP
	room.expedition_completed = true
	PlayerStats.gambling_active = false
	progress_saved.emit()
	completed.emit()


func _show_result(result: Dictionary, cue: StringName = &"confirm") -> void:
	UISounds.play(cue if result["ok"] else &"error")
	if result["ok"]:
		progress_saved.emit()
	_refresh()
	if is_instance_valid(_status):
		_status.text = result["message"]
		_status.add_theme_color_override("font_color", Color("3d7254") if result["ok"] else Color("a66045"))
	if is_instance_valid(scene_screen): scene_screen.show_message(result["message"],result["ok"])


func apply_event_choice(choice: String) -> void:
	if _event_busy or _left or not room or room.type != Room.Type.EVENT: return
	_event_busy = true
	var service = load("res://custom_nodes/adventure_event_service.gd")
	var result: Dictionary = service.choose(room,choice)
	_event_busy = false
	_show_result(result)
	if not result.get("ok",false): return
	if choice == "leave":
		leave_room()
		return
	if result.get("portal",false): portal_requested.emit()
	elif result.get("encounter",false): encounter_requested.emit()


func _build_layout() -> void:
	var background := ColorRect.new()
	background.color = Color("dcebdc")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	_legacy_nodes.append(background)
	var forest_path := "res://assets/environments/scenes/roadside_ruins.png"
	if ResourceLoader.exists(forest_path):
		var forest := TextureRect.new()
		forest.texture = load(forest_path)
		forest.material = preload("res://scenes/expedition_room/storybook_still.tres")
		forest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		forest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		forest.modulate = Color.WHITE
		forest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		forest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		forest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(forest)
		_legacy_nodes.append(forest)
	for bounds in [Rect2(32,16,1216,114), Rect2(32,590,1216,114)]:
		var strip := Panel.new()
		strip.position = bounds.position
		strip.size = bounds.size
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(strip)
		_legacy_nodes.append(strip)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)
	_legacy_nodes.append(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 16)
	margin.add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	_room_icon = TextureRect.new()
	_room_icon.material = preload("res://assets/shaders/expedition_icon.tres")
	_room_icon.custom_minimum_size = Vector2(72, 72)
	_room_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_room_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_room_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header.add_child(_room_icon)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 4)
	header.add_child(heading)
	_title = _label(heading, "", 34, PAPER)
	_subtitle = _label(heading, "", 16, MUTED)
	_wallet = _label(header, "", 20, PAPER)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body = HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 20)
	page.add_child(_body)
	_status = _label(page, "", 16, SAGE)
	_status.custom_minimum_size.y = 30
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 24)
	page.add_child(bottom)
	_footer = _label(bottom, "", 14, MUTED)
	_footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_leave = _button(bottom, "继续旅程", leave_room)
	_leave.custom_minimum_size = Vector2(210, 46)


func _refresh_wallet() -> void:
	if is_instance_valid(_wallet):
		_wallet.text = "士气 %d / %d    金币 %d" % [PlayerStats.hp, PlayerStats.max_hp, PlayerStats.gold]
		_wallet.mouse_filter = Control.MOUSE_FILTER_PASS
		_wallet.tooltip_text = preload("res://scenes/ui/morale_display.gd").description(PlayerStats.hp)
	if is_instance_valid(scene_screen): scene_screen.refresh_wallet()


func _refresh() -> void:
	if not room or not is_node_ready() or _event_busy:
		return
	if room.rules_version >= 3 and room.type in [Room.Type.SHOP,Room.Type.CAMPFIRE,Room.Type.TREASURE,Room.Type.EVENT]:
		_refresh_scene_room()
		return
	# Current rooms draw their own full-screen background and controls.
	if not is_instance_valid(_body): _build_layout()
	_refresh_wallet()
	_room_icon.texture = MapArt.icon(room.type)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_status.text = ""
	if room.rules_version>=3:
		_refresh_v03()
		_subtitle.visible = not _subtitle.text.is_empty()
		return
	match room.type:
		Room.Type.SHOP:
			_title.text = "林间酒馆"
			_subtitle.text = "添些补给，再继续穿过森林。"
			_build_tavern()
			_footer.text = "装备背包 %d / %d · 每件商品限购一次。" % [Services.item_count(), preload("res://custom_nodes/combat_loot.gd").saved_storage_capacity(PlayerStats.bench_items_info)]
			_leave.text = "离开酒馆"
		Room.Type.CAMPFIRE:
			_title.text = "篝火营地"
			_subtitle.text = "在温暖的火光旁歇歇脚。"
			_build_rest()
			_footer.text = "每处篝火可休息一次；士气已满时可直接继续旅程。"
			_leave.text = "继续旅程"
		_:
			_title.text = "训练营地"
			_subtitle.text = ""
			_build_training()
			_footer.text = "每处营地只能行动一次"
			_leave.text = "继续旅程" if room.expedition_choice != -1 else "放弃奖励并离开"
	_subtitle.visible = not _subtitle.text.is_empty()
	if room.expedition_completed:
		_status.text = "这处地点已探索完毕。"
	elif room.expedition_choice != -1:
		_status.text = "已领取本次奖励，可以继续旅程。"


func _refresh_scene_room() -> void:
	for node in _legacy_nodes: node.hide()
	if not is_instance_valid(scene_screen):
		match room.type:
			Room.Type.SHOP:
				scene_screen = TAVERN.new()
				scene_screen.name = "TavernScreen"
			Room.Type.EVENT:
				scene_screen = EVENT.new()
				scene_screen.name = "AdventureEventScreen"
			_:
				scene_screen = CAMP.new()
				scene_screen.name = "CampScreen"
		scene_screen.setup(self,room)
		add_child(scene_screen)
		move_child(scene_screen,_confirmation.get_index())
	else:
		scene_screen.refresh()


func _build_training() -> void:
	var card := _card(_body, "UpgradeCard")
	_card_heading(card, "专注训练", "任选一名同伴 · 升一星")
	var candidates := Services.upgrade_candidates()
	if _selected_unit not in candidates:
		_selected_unit = candidates[0] if not candidates.is_empty() else -1
	if not candidates.is_empty():
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 176
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		card.add_child(scroll)
		var options := VBoxContainer.new()
		options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		options.add_theme_constant_override("separation", 8)
		scroll.add_child(options)
		for index in candidates:
			var stats: UnitStats = PlayerStats.current_units_info[index]["state"]
			var button := _button(options, "%s  %s" % [stats.name, "★".repeat(stats.tier)], _select_unit.bind(index))
			button.icon = _unit_texture(stats)
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", 52)
			button.custom_minimum_size.y = 64
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.disabled = room.expedition_choice != -1 or room.expedition_completed
			if index == _selected_unit:
				button.add_theme_stylebox_override("normal", _style(Color("42604a"), SAGE))
		var selected: UnitStats = PlayerStats.current_units_info[_selected_unit]["state"]
		_wrapped(card, "%s：%s → %s\n装备与站位全部保留。" % [selected.name, "★".repeat(selected.tier), "★".repeat(selected.tier + 1)])
	_spacer(card)
	_choice_button(card, "开始训练", Services.TrainingChoice.UPGRADE, _selected_unit)
	card = _card(_body, "HealCard")
	_card_heading(card, "安心休整", "恢复士气")
	_health_emblem(card)
	var healing := mini(2, PlayerStats.max_hp - PlayerStats.hp)
	_label(card, "恢复 %d 格士气" % healing, 23, SAGE)
	_wrapped(card, "休息恢复2格士气，上限7格。训练与休息只能选一项。")
	_spacer(card)
	_choice_button(card, "休整治疗", Services.TrainingChoice.HEAL)


func _build_rest() -> void:
	var left := Control.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(left)
	var card := _card(_body, "RestCard")
	card.get_parent().custom_minimum_size.x = 460
	_card_heading(card, "篝火小憩", "每处营地限一次")
	_health_emblem(card)
	_label(card, "恢复 %d 格士气" % mini(2, PlayerStats.max_hp - PlayerStats.hp), 25, SAGE)
	_wrapped(card, "喝一口热汤，整理行囊。下一段路等你准备好了再出发。")
	_spacer(card)
	_choice_button(card, "在篝火旁休息", Services.TrainingChoice.REST)
	var right := Control.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(right)


func _build_tavern() -> void:
	var card := _card(_body, "EquipmentCard")
	_card_heading(card, "行商货架", "装备 · 放入物品备战区")
	for product in [&"short_sword", &"vital_charm", &"swift_ring"]:
		_product_row(card, product)
	card = _card(_body, "GambleCard")
	_card_heading(card, "幸运硬币", "小赌怡情 · 每房限一次")
	_label(card, "50 / 50", 46, Color("ddc28b"))
	_wrapped(card, "押 5 金币，抛一次硬币。\n\n50%：返还 10 金币（净赚 5）\n50%：返还 0 金币（失去 5）")
	var error := Services.purchase_error(room, &"gamble")
	var gamble := _button(card, "押 5 金币", buy.bind(&"gamble"))
	gamble.disabled = not error.is_empty()
	gamble.tooltip_text = error
	if room.gamble_used:
		_wrapped(card, "本次结果：赢得 10 金币。" if room.gamble_won else "本次结果：没有中奖。")
	elif not error.is_empty():
		_label(card, error, 14, MUTED)
	_spacer(card)


func _product_row(parent: VBoxContainer, product: StringName) -> void:
	var offer: Dictionary = Services.PRODUCTS[product]
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var heading := HBoxContainer.new()
	row.add_child(heading)
	if offer.has("item"):
		var item := load(offer["item"]) as Item
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(30, 30)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.texture = item.sprite_texture
		icon.material = preload("res://assets/shaders/expedition_icon.tres")
		heading.add_child(icon)
		icon.size = Vector2(30, 30)
	_label(heading, offer["name"], 20, PAPER)
	_wrapped(row, offer["description"], 14)
	var error := Services.purchase_error(room, product)
	var sold := String(product) in room.shop_purchases
	var button := _button(row, "已购买" if sold else "购买 · %d 金币" % offer["price"], buy.bind(product))
	button.custom_minimum_size.y = 36
	button.disabled = not error.is_empty()
	button.tooltip_text = error
	if not error.is_empty() and not sold:
		if error == "金币不足。":
			button.text = "金币不足 · %d 金币" % offer["price"]
		elif error == "物品备战区已满，无法购买。":
			button.text = "物品备战区已满"


func _select_unit(index: int) -> void:
	_selected_unit = index
	_refresh()


func _choice_button(parent: VBoxContainer, caption: String, choice: int, index := -1) -> void:
	var error := Services.training_error(room, choice, index)
	var used := room.expedition_choice != -1 or room.expedition_completed
	var button := _button(parent, "已领取奖励" if used else caption, choose_training.bind(choice, index))
	button.disabled = not error.is_empty()
	button.tooltip_text = error if used else ""
	if not error.is_empty() and not used:
		_wrapped(parent, error, 14)


func _card(parent: Control, node_name: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style(INK, COPPER, 18))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	if room and room.rules_version>=3:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_child(scroll)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(column)
	else:
		panel.add_child(column)
	return column


func _card_heading(parent: Control, heading: String, detail: String) -> void:
	_label(parent, heading, 26, PAPER)
	_label(parent, detail, 14, MUTED)


func _label(parent: Node, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("363744") if color==PAPER else Color("658276") if color==MUTED else Color("42815e") if color==SAGE else color)
	parent.add_child(label)
	return label


func _wrapped(parent: Node, text: String, font_size := 16) -> Label:
	var label := _label(parent, text, font_size, MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _spacer(parent: Node) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)


func _style(fill: Color, border: Color, margin := 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("eee9d4") if fill==INK else Color("c4dcc1")
	style.border_color = Color("77998a") if border==COPPER else Color("5e896e")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style


func _unit_texture(stats: UnitStats) -> Texture2D:
	var frames := stats.get_sprite_frames()
	if frames and frames.has_animation(&"idle_down"):
		return frames.get_frame_texture(&"idle_down", 0)
	return stats.skin_texture


func _portrait(parent: Node, stats: UnitStats, height: float) -> void:
	var image := TextureRect.new()
	image.texture = _unit_texture(stats)
	image.material = preload("res://assets/shaders/expedition_icon.tres")
	image.custom_minimum_size.y = height
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(image)


func _health_emblem(parent: Node) -> void:
	var emblem := TextureRect.new()
	emblem.texture = MapArt.icon(Room.Type.CAMPFIRE)
	emblem.material = preload("res://assets/shaders/expedition_icon.tres")
	emblem.custom_minimum_size.y = 96
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(emblem)


func _confirm(message: String, action: Callable) -> void:
	for connection in _confirmation.confirmed.get_connections():
		_confirmation.confirmed.disconnect(connection.callable)
	_confirmation.dialog_text = message
	_confirmation.confirmed.connect(action,CONNECT_ONE_SHOT)
	_confirmation.popup_centered(Vector2i(500,180))

func _refresh_v03() -> void:
	var chapter := preload("res://data/campaign/chapter_data.gd").get_chapter_name(room.chapter_index)
	_room_icon.texture = MapArt.icon(room.type)
	_leave.text = "继续旅程"
	match room.type:
		Room.Type.SHOP:
			_title.text = "%s · 旅人酒馆" % chapter
			_subtitle.text = "装备商人与牌桌都已准备好；商品售出后不补货。"
			_build_v03_tavern()
			_footer.text = "装备背包 %d / %d · 每件商品限购一次。" % [PlayerStats.bench_items_info.size(), preload("res://custom_nodes/combat_loot.gd").saved_storage_capacity(PlayerStats.bench_items_info)]
		_:
			_title.text = "%s · 训练营地" % chapter
			_subtitle.text = "休息或训练一种动物，本次营地只能做一项。"
			_build_v03_training()
			_footer.text = "训练按动物种类记录，送别、重新招募、升星与跨幕均保留，本局每种只训练一次。"
	if room.expedition_choice!=-1:
		_status.text = "本处营地已完成行动，可以继续旅程。"

func _build_v03_training() -> void:
	var rest := _card(_body,"RestCard")
	_card_heading(rest,"安心休整","恢复士气")
	_health_emblem(rest)
	_label(rest,"最多恢复 %d 格士气" % PlayerStats.healing_amount(Rules.rest_amount()),26,SAGE)
	_spacer(rest)
	var rest_button := _button(rest,"休整治疗",func(): _show_result(Rules.rest(room), &"rest"))
	rest_button.disabled = room.expedition_choice!=-1 or PlayerStats.hp>=PlayerStats.max_hp
	var train := _card(_body,"TrainingCard")
	train.get_parent().get_parent().size_flags_stretch_ratio = 1.7
	_card_heading(train,"专注训练","永久属性 · 不改变星级")
	var candidates := Rules.training_candidates()
	if not candidates.has(_training_id): _training_id = String(candidates.keys()[0]) if not candidates.is_empty() else ""
	if candidates.is_empty():
		_wrapped(train,"暂无可训练的动物")
	else:
		var options := OptionButton.new()
		options.custom_minimum_size.y = 48
		train.add_child(options)
		for id in candidates:
			var stats: UnitStats = candidates[id]
			options.add_item("%s · %s" % [stats.name,"★".repeat(stats.tier)])
			options.set_item_metadata(options.item_count-1,id)
			if id==_training_id: options.select(options.item_count-1)
		options.item_selected.connect(func(index): _training_id = options.get_item_metadata(index))
		options.disabled = room.expedition_choice!=-1
		_portrait(train,candidates[_training_id],100)
		for kind in Rules.TRAINING:
			var button := _button(train,Rules.TRAINING[kind],func(): _show_result(Rules.train(room,_training_id,kind), &"training"))
			button.disabled = room.expedition_choice!=-1
		_wrapped(train,"所有当前及后续购买的同名动物都会受益；三种方向只能选一种。")
	_spacer(train)

func _build_v03_tavern() -> void:
	var smith := _card(_body,"BlacksmithCard")
	_card_heading(smith,"拾光 · 装备商人","24种装备 · 每店6件 · 穿戴后生效")
	for index in room.npc_stock.size():
		if room.npc_stock[index].kind=="equipment": _stock_row(smith,index)
	var gambler := _card(_body,"GamblerCard")
	_card_heading(gambler,"洛恩 · 21点","每店最多3手 · 已用 %d / 3" % room.blackjack_hands)
	_wrapped(gambler,"固定下注 %d 金币。赢返2倍、平返本金、输不再扣钱；起手21点也只净赢一份赌注。" % (room.chapter_index+2),14)
	if not room.blackjack.is_empty():
		var playing: bool = room.blackjack.get("phase","")=="playing"
		_label(gambler,"庄家：%s" % _cards_text(room.blackjack.dealer,playing),20,PAPER)
		_label(gambler,"你的牌：%s" % _cards_text(room.blackjack.player,false),20,PAPER)
		_label(gambler,"合计 %d 点" % Rules.hand_value(room.blackjack.player),22,SAGE)
		if not playing: _wrapped(gambler,{"win":"本手获胜","loss":"本手落败","draw":"本手平局"}.get(room.blackjack.outcome,""),18)
	if PlayerStats.gambling_active:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		gambler.add_child(row)
		_button(row,"要牌",func(): _show_result(Rules.hit(room)))
		_button(row,"停牌",func(): _show_result(Rules.stand(room)))
	else:
		var bet := _button(gambler,"下注 %d 金币" % (room.chapter_index+2),func(): _show_result(Rules.start_hand(room)))
		bet.disabled = room.blackjack_hands>=3 or PlayerStats.gold<room.chapter_index+2
	_wrapped(gambler,"A算1或11，庄家17点停牌。中途离桌视为认输。",14)
	_spacer(gambler)

func _stock_row(parent: Control, index: int) -> void:
	var offer := room.npc_stock[index]
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation",2)
	parent.add_child(row)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation",8)
	row.add_child(heading)
	if offer.kind == "equipment":
		var gear := Rules.equipment(offer)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(32,32)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.texture = gear.sprite_texture
		icon.material = preload("res://assets/shaders/expedition_icon.tres")
		heading.add_child(icon)
		icon.size = Vector2(32,32)
		var label := _label(heading,"%s · %s" % [Rules.GEAR.GRADE_NAMES[gear.grade],gear.name],17,Rules.GEAR.GRADE_COLORS[gear.grade])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		_label(heading,Rules.offer_name(offer),18,PAPER)
	_wrapped(row,Rules.offer_description(offer),14)
	var error := Rules.purchase_error(room,index)
	var button := _button(row,"已售出" if offer.sold else "购买 · %d 金币" % offer.price,func(): _show_result(Rules.buy(room,index), &"buy"))
	button.custom_minimum_size.y = 32
	button.add_theme_font_size_override("font_size",15)
	button.disabled = not error.is_empty()
	button.tooltip_text = error

func _cards_text(cards: Array, hide_hole: bool) -> String:
	var names := PackedStringArray()
	for i in cards.size():
		if hide_hole and i==1: names.append("？")
		else: names.append({1:"A",11:"J",12:"Q",13:"K"}.get(cards[i],str(cards[i])))
	return "  ".join(names)
