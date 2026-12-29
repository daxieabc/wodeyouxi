extends Control

const Rules := preload("res://custom_nodes/expedition_v03.gd")
const Apothecary := preload("res://custom_nodes/apothecary_service.gd")
const ApothecaryArt := preload("res://scenes/expedition_room/apothecary_shelf_art.gd")
const PotionOffer := preload("res://scenes/expedition_room/apothecary_offer.gd")
const Gear := preload("res://custom_nodes/equipment_catalog.gd")
const Forge := preload("res://custom_nodes/equipment_forge.gd")
const ForgePanel := preload("res://scenes/expedition_room/equipment_forge_panel.gd")
const EnamelArt := preload("res://scenes/expedition_room/tavern_enamel_art.gd")
const EnamelButton := preload("res://scenes/expedition_room/tavern_enamel_button.gd")
const MerchantWall := preload("res://scenes/expedition_room/merchant_wall_art.gd")
const HallArt := preload("res://scenes/expedition_room/tavern_hall_art.gd")
const WARMUP := preload("res://scenes/ui/transition_assets.gd")
const TavernIllustration := preload("res://scenes/expedition_room/tavern_illustration.gd")
const HallLayout := preload("res://scenes/expedition_room/tavern_hall_layout.gd")
const ForestStyle := preload("res://scenes/expedition_room/forest_tavern_style.gd")
const ShopDisplay := preload("res://scenes/expedition_room/forest_shop_display.gd")
const GamblerService := preload("res://custom_nodes/gambler_service.gd")
const GamblerTable := preload("res://scenes/expedition_room/gambler_table.gd")
const Responsive := preload("res://scenes/expedition_room/service_responsive_layout.gd")
const INK := Color("45352c")
const CREAM := Color("eee9d4")
const LIGHT := Color("e7e6c8")
const SAGE := Color("c6d0ad")
const TITLES := {"hall":"旅人酒馆", "blacksmith":"拾光的装备铺", "apothecary":"艾琳的草药桌", "gambler":"洛恩的牌桌"}

var host: Control
var room: Room
var current_view := "hall"
var _canvas: Control
var _background: TavernIllustration
var _surround: ColorRect
var _wallet: Label
var _hall_gold: Label
var _health: Label
var _message_panel: Panel
var _message: Label
var _title: Label
var _back: Button
var _forest_back: Button
var _forest_exit: Button
var _forest_message: Label
var _status_text := ""
var _status_ok := true
var npc_buttons: Dictionary = {}
var stock_buttons: Array[Button] = []
var potion_buttons: Array[Button] = []
var wager_input: SpinBox
var wager_slider: HSlider
var hit_button: Button
var stand_button: Button
var deal_button: Button
var gambler_table: Control
var merchant_mode := "purchase"
var forge_recipe_id := ""
var forge_panel: Control
var merchant_tabs: HBoxContainer

func setup(owner_room: Control, data: Room) -> void:
	host = owner_room
	room = data
	GamblerService.prepare(room)
	if room.blackjack.get("phase", "") == "playing": current_view = "gambler"
	if is_node_ready(): refresh()

func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surround = ColorRect.new()
	_surround.color = Color("718d75")
	_surround.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surround)
	_surround.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background = TavernIllustration.new()
	_background.name = "SceneIllustration"
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas = Control.new()
	_canvas.name = "SceneContent"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var header := _enamel_texture(self, "title", Rect2(24,0,330,148))
	header.name = "TavernTitle"
	_title = _label(header, "", Rect2(22,54,286,67), 30)
	_title.add_theme_font_override("font", EnamelArt.heading_font())
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var health_panel := _enamel_texture(self, "status", Rect2(850,34,232,56))
	health_panel.name = "HealthPlaque"
	_health = _label(health_panel, "", Rect2(48,10,166,36), 18)
	_health.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health.hide()
	var morale := preload("res://scenes/ui/morale_display.gd").attach(health_panel, Rect2(20,10,192,34), true, true)
	morale.text_font = ForestStyle.body_font()
	morale.text_size = 18
	morale.caption_color = INK
	morale.compact_slots = true
	morale.filled_color = Color("b4824b")
	morale.empty_fill = Color("d7cab2")
	var wallet_panel := _enamel_texture(self, "status", Rect2(1094,34,158,56))
	wallet_panel.name = "GoldPlaque"
	_texture(wallet_panel, EnamelArt.prop("coin"), Rect2(18,17,24,24))
	_wallet = _label(wallet_panel, "", Rect2(46,10,92,36), 18)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wallet.add_theme_font_override("font", ForestStyle.body_font())
	_back = _enamel_button(self, "BackToHall", "← 酒馆大厅", Rect2(32,650,196,54), func(): show_view("hall"))
	_message_panel = _panel(self, Rect2(252,650,736,54), ForestStyle.PARCHMENT)
	_message_panel.name = "ServiceMessage"
	_message_panel.add_theme_stylebox_override("panel", ForestStyle.surface(ForestStyle.PARCHMENT, ForestStyle.EDGE))
	_message = _label(_message_panel, "", Rect2(18,4,700,46), 16)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enamel_button(self, "LeaveRoom", "继续旅程 →", Rect2(1016,650,236,54), func(): host.leave_room())
	resized.connect(_fit_screen)
	GameLocale.language_changed.connect(func(_language: String):
		if current_view == "apothecary" or (current_view == "blacksmith" and merchant_mode == "purchase"):
			refresh())
	refresh()
	_fit_screen()

func _fit_screen() -> void:
	if not is_instance_valid(_canvas): return
	# Every hall uses the same safe 16:9 painted canvas and timber extension.
	var fitted := current_view != "gambler" or _uses_forest_service()
	var bars := ceilf((size.y - size.x * 9.0 / 16.0) * 0.5) if fitted else 0.0
	ShopDisplay.fit_beams(_surround, bars)
	if current_view == "hall" or _uses_forest_service():
		ForestStyle.fit(_background, _canvas, size)
		return
	if current_view == "gambler":
		_canvas.scale = Vector2.ONE
		_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		# Keep the painted mounts and all their plaques together at any window ratio.
		ForestStyle.fit(_background, _canvas, size)
	get_node("HealthPlaque").position.x = size.x-430
	get_node("GoldPlaque").position.x = size.x-186
	Responsive.place(_back,Rect2(32,size.y-70,196,54))
	Responsive.place(get_node("LeaveRoom"),Rect2(size.x-264,size.y-70,236,54))
	Responsive.place(_message_panel,Rect2(252,size.y-70,size.x-544,54))
	Responsive.place(_message,Rect2(18,4,_message_panel.size.x-36,46))
	if is_instance_valid(merchant_tabs):
		Responsive.place(merchant_tabs,Rect2((size.x-300)/2,38,300,48))
	if is_instance_valid(forge_panel):
		Responsive.place(forge_panel,Rect2(32,130,maxf(640,size.x-64),maxf(360,size.y-222)))
	if current_view == "gambler" and is_instance_valid(gambler_table): gambler_table.fit_screen()

func refresh_wallet() -> void:
	if not is_instance_valid(_wallet): return
	_health.text = "士气 %d / %d" % [PlayerStats.hp, PlayerStats.max_hp]
	var displayed_gold := PlayerStats.gold
	if is_gambler_busy() and gambler_table.wallet_preview >= 0: displayed_gold = gambler_table.wallet_preview
	_wallet.text = "金币 %d" % displayed_gold
	if is_instance_valid(_hall_gold):
		_hall_gold.text = "金币 %d" % displayed_gold
		if current_view == "hall": HallLayout.refresh_tactics(room, _canvas)

func refresh() -> void:
	if not room or not is_instance_valid(_canvas): return
	TooltipHandler.hide_equipment()
	refresh_wallet()
	if current_view == "gambler" and is_instance_valid(gambler_table) and gambler_table.is_inside_tree() and not gambler_table.is_queued_for_deletion():
		gambler_table.refresh()
		_sync_gambler_controls()
		return
	_title.text = TITLES[current_view]
	get_node("TavernTitle").hide()
	var in_hall := current_view == "hall"
	var forest := _uses_forest_service()
	for node_name in ["HealthPlaque", "GoldPlaque", "LeaveRoom"]:
		get_node(node_name).visible = not in_hall and not forest
	if not in_hall:
		_surround.color = Color("718d75")
		_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var chapter := HallArt.chapter(room.chapter_index)
	if in_hall:
		_title.text = HallArt.TITLES[chapter]
		_surround.color = HallArt.mounts(chapter).surround
	elif current_view == "blacksmith":
		_title.text = MerchantWall.TITLES[chapter]
	elif current_view == "apothecary":
		_title.text = ApothecaryArt.TITLES[chapter]
	if forest:
		_surround.color = ForestStyle.SURROUND
		if current_view == "gambler": _title.text = "洛恩的游乐桌"
	elif current_view == "blacksmith" or current_view == "apothecary":
		_surround.color = HallArt.mounts(chapter).surround
	_background.texture = WARMUP.take(HallArt.background(chapter, current_view))
	if in_hall:
		for service in ["blacksmith", "apothecary", "gambler"]:
			WARMUP.request(HallArt.background(chapter, service))
		WARMUP.request(ShopDisplay.DISPLAY)
		WARMUP.request(ApothecaryArt.BOTTLES)
	else:
		WARMUP.request(HallArt.background(chapter))
	_background.select_painting(chapter, current_view)
	for child in _canvas.get_children():
		_canvas.remove_child(child)
		child.queue_free()
	_hall_gold = null
	_forest_back = null
	_forest_exit = null
	_forest_message = null
	for workspace in [forge_panel, merchant_tabs]:
		if is_instance_valid(workspace) and workspace.get_parent() == self:
			remove_child(workspace)
			workspace.queue_free()
	forge_panel = null
	merchant_tabs = null
	npc_buttons.clear()
	stock_buttons.clear()
	potion_buttons.clear()
	_back.visible = not in_hall and not forest
	move_child(_canvas,get_child_count()-1 if current_view == "gambler" else 2)
	if forest: _build_forest_chrome()
	match current_view:
		"hall": _build_hall()
		"blacksmith": _build_blacksmith()
		"apothecary": _build_apothecary()
		"gambler": _build_gambler()
	refresh_wallet()
	show_message(_status_text, _status_ok)
	_fit_screen()

func show_view(view: String) -> void:
	if not TITLES.has(view): return
	if is_gambler_busy(): return
	if room.blackjack.get("phase", "") == "playing" and view != "gambler":
		show_message("牌局未结束，离开酒馆将认输。", false)
		return
	current_view = view
	_status_text = ""
	refresh()

func show_message(message: String, ok := true) -> void:
	_status_text = message
	_status_ok = ok
	if not is_instance_valid(_message): return
	if current_view == "gambler":
		_message_panel.hide()
		if not message.is_empty() and is_instance_valid(gambler_table): gambler_table.status.text = message
		return
	if is_instance_valid(_forest_message):
		_message_panel.hide()
		_forest_message.text = message
		_forest_message.add_theme_color_override("font_color", ForestStyle.INK if ok else Color("f3bda2"))
		_forest_message.get_parent().visible = not message.is_empty()
		return
	_message.text = message
	_message.add_theme_color_override("font_color", INK if ok else Color("8f493b"))
	_message_panel.visible = not _message.text.is_empty()

func _build_hall() -> void:
	_hall_gold = HallLayout.build(self, _canvas, room.chapter_index, GamblerService.title(room))

func _uses_forest_service() -> bool:
	return room != null and room.chapter_index == 0 and current_view != "hall"

func _build_forest_chrome() -> void:
	var title := ForestStyle.caption(_canvas, _title.text, ForestStyle.TITLES[current_view], 32)
	title.name = "ForestServiceTitle"
	_hall_gold = HallLayout.build_wallet(_canvas, {
		"wallet": ForestStyle.WALLETS[current_view], "wallet_angle": 0.0,
		"ink": ForestStyle.INK, "accent": ForestStyle.GOLD,
	}, ForestStyle.body_font(), "ForestServiceWallet")
	_forest_back = _enamel_button(_canvas, "ForestBackToHall", "← 酒馆大厅", ForestStyle.BACK, show_view.bind("hall"))
	_forest_exit = _enamel_button(_canvas, "ForestLeaveRoom", "继续旅程 →", ForestStyle.EXIT, host.leave_room)
	if current_view != "gambler":
		var notice := ForestStyle.panel(_canvas, Rect2(252, 655, 740, 49), ForestStyle.WOOD)
		_forest_message = ForestStyle.caption(notice, "", Rect2(12, 3, 716, 43), 20)
		_forest_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.hide()

func _enamel_texture(parent: Node, key: String, rect: Rect2) -> TextureRect:
	var art := _texture(parent, EnamelArt.texture(key), rect)
	art.stretch_mode = TextureRect.STRETCH_SCALE
	return art

func _shop_title(node_name: String, caption: String, rect: Rect2) -> void:
	var plaque := _enamel_texture(_canvas, "status", rect)
	plaque.name = node_name
	ForestStyle.caption(plaque, caption, Rect2(18, 2, rect.size.x - 36, rect.size.y - 4), 30, INK)

func _enamel_button(parent: Node, node_name: String, caption: String, rect: Rect2, action: Callable) -> Button:
	var button := EnamelButton.new()
	button.name = node_name
	button.accessibility_name = GameLocale.text(caption)
	button.position = rect.position
	button.size = rect.size
	button.pressed.connect(action)
	parent.add_child(button)
	ForestStyle.caption(button.content, caption, Rect2(20, 5, rect.size.x - 40, rect.size.y - 10), 20, INK)
	return button

func _build_blacksmith() -> void:
	var forest := _uses_forest_service()
	var workspace_parent := _canvas if forest else self
	merchant_tabs = HBoxContainer.new()
	merchant_tabs.name = "MerchantTabs"
	merchant_tabs.add_theme_constant_override("separation", 8)
	workspace_parent.add_child(merchant_tabs)
	if forest: Responsive.place(merchant_tabs, ForestStyle.MERCHANT_TABS)
	for mode in ["purchase", "forge"]:
		var tab := Button.new()
		tab.name = "PurchaseTab" if mode == "purchase" else "ForgeTab"
		tab.text = "购买" if mode == "purchase" else "合成"
		tab.toggle_mode = true
		tab.button_pressed = merchant_mode == mode
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = ForestStyle.MERCHANT_TABS.size.y if forest else 48.0
		tab.add_theme_font_size_override("font_size", 22)
		ForestStyle.style_button(tab, merchant_mode == mode)
		tab.pressed.connect(show_merchant_mode.bind(mode))
		merchant_tabs.add_child(tab)
	if merchant_mode == "forge":
		forge_panel = ForgePanel.new()
		forge_panel.setup(room, forge_recipe_id)
		forge_panel.craft_requested.connect(_craft_equipment)
		forge_panel.unequip_requested.connect(_unequip_forge_material)
		forge_panel.recipe_selected.connect(func(recipe_id: String): forge_recipe_id = recipe_id)
		workspace_parent.add_child(forge_panel)
		if forest: Responsive.place(forge_panel, ForestStyle.FORGE)
		else: get_node("TavernTitle").show()
		return
	var chapter := MerchantWall.chapter(room.chapter_index)
	if not forest:
		_shop_title("EmbeddedMerchantTitle", MerchantWall.TITLES[chapter], MerchantWall.TITLE_RECTS[chapter])
	var equipment_index := 0
	for index in room.npc_stock.size():
		var offer: Dictionary = room.npc_stock[index]
		if offer.get("kind") != "equipment": continue
		if equipment_index >= 6: break
		# Hover data is transient. Rules.buy creates the real, saveable Item.
		var item: Item = Gear.from_offer(offer, true)
		if item == null: continue
		var hit := ForestStyle.stock_slot(equipment_index) if forest else MerchantWall.mount(chapter, equipment_index)
		var icon_size := 70.0 if forest else (44.0 if chapter == 1 else 50.0)
		var button := _button(_canvas, "Equipment%d" % index, "", hit, _buy_equipment.bind(index))
		for state in ["normal", "disabled", "hover", "focus", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var purchase_error := Rules.purchase_error(room, index)
		var shadow_texture: Texture2D = item.sprite_texture
		var description: String = Gear.CATALOG[String(item.id)].description
		var summary := ForestStyle.stock_summary(description) if forest else ShopDisplay.short_effect(String(item.id), description)
		var sign_bounds := ShopDisplay.sign_bounds(hit.size, summary, false, not forest)
		var center := hit.size.x * 0.5
		var deck: float
		if forest:
			deck = ShopDisplay.platform(button, sign_bounds, hit.size.y, 147.0) - 9.0
			# Leave room above taller descriptions within the painted shelf.
			var support := Vector2(126, 65) * minf(1.0, (deck - 2.0) / 64.0)
			ShopDisplay.backrest(button, Rect2(center - support.x * 0.5, deck - support.y + 1.0, support.x, support.y))
		else:
			# Keep lettering on its native pixel grid. Only the icon may shrink.
			deck = minf(icon_size + 4.0, sign_bounds.position.y - 3.0)
		icon_size = minf(icon_size, deck - 4.0)
		var icon_rect := Rect2(center - icon_size * 0.5, deck - icon_size, icon_size, icon_size)
		var shadow_rect := Rect2(icon_rect.position + Vector2(3, 3), icon_rect.size)
		if forest:
			shadow_texture = ApothecaryArt.contact_shadow()
			shadow_rect = Rect2(center - 34, deck - 4, 68, 11)
		var shadow := _texture(button, shadow_texture, shadow_rect)
		shadow.name = "RelicShadow"
		if forest: shadow.stretch_mode = TextureRect.STRETCH_SCALE
		else: shadow.modulate = Color(0.12,0.10,0.12,0.28)
		shadow.visible = not offer.sold
		var icon := _texture(button, item.sprite_texture, icon_rect)
		icon.name = "HangingRelic"
		icon.visible = not offer.sold
		button.disabled = not purchase_error.is_empty()
		if button.disabled:
			icon.modulate = Color(0.66,0.66,0.66)
			button.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_decorate_stock(button, item, offer, sign_bounds, summary, not forest)
		if offer.sold:
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.focus_mode = Control.FOCUS_NONE
		# The shared hover owns both the full effect and purchase status; a native
		# tooltip would otherwise compete with it on disabled offers.
		button.tooltip_text = ""
		button.set_meta("equipment_hover_item", item)
		button.set_meta("equipment_hover_price", int(offer.price))
		button.set_meta("equipment_sold", bool(offer.sold))
		button.set_meta("relic_purchase_error", purchase_error)
		button.mouse_entered.connect(_compare_relic.bind(item, button))
		button.mouse_exited.connect(TooltipHandler.hide_equipment.bind(button))
		button.focus_entered.connect(_compare_relic.bind(item, button))
		button.focus_exited.connect(func():
			if not button.is_hovered(): TooltipHandler.hide_equipment(button))
		stock_buttons.append(button)
		equipment_index += 1

func _decorate_stock(button: Button, item: Item, offer: Dictionary, bounds: Rect2, summary: String, compact: bool) -> void:
	button.accessibility_name = item.name
	button.set_meta("custom_hover_motion", true)
	var sign := ShopDisplay.nameplate(button, bounds, item.grade)
	if offer.sold:
		ForestStyle.caption(sign, "已售出", Rect2(6, 4, sign.size.x - 12, sign.size.y - 13), 20, ShopDisplay.MUTED_INK).name = "SoldOut"
		return
	ShopDisplay.offer_text(sign, item.name, int(offer.price), summary, false, button.disabled, compact)
	button.accessibility_description = GameLocale.text(item.description)
	var update_sign := func():
		var active := not button.disabled and (button.is_hovered() or button.has_focus())
		sign.modulate = ShopDisplay.HOVER_TINT if active else Color.WHITE
	for signal_name in ["mouse_entered", "mouse_exited", "focus_entered", "focus_exited"]:
		button.connect(signal_name, update_sign)

func show_merchant_mode(mode: String) -> void:
	if current_view != "blacksmith" or mode not in ["purchase", "forge"]: return
	merchant_mode = mode
	refresh()

func _craft_equipment(recipe_id: String, token: Array) -> void:
	if current_view != "blacksmith" or merchant_mode != "forge" or host._left: return
	var result := Forge.craft(room, recipe_id, token)
	host._show_result(result, &"buy")
	if result.ok and result.item.grade >= 2: UISounds.loot(result.item)

func _unequip_forge_material(unit_index: int, item_token: String) -> void:
	if current_view != "blacksmith" or merchant_mode != "forge" or host._left: return
	# The normal result path saves/checkpoints ownership before rebuilding this
	# same selected recipe, exactly as an explicit craft does.
	var result := Forge.unequip_material(room, unit_index, item_token)
	host._show_result(result, &"confirm")

func _compare_relic(offered: Item, origin: Control = null) -> void:
	if current_view != "blacksmith": return
	if not is_instance_valid(origin):
		for button in stock_buttons:
			var candidate: Item = button.get_meta("equipment_hover_item", null)
			if candidate and candidate.id == offered.id:
				origin = button
				break
	if not is_instance_valid(origin) or origin.get_meta("equipment_sold", false): return
	var lines := PackedStringArray()
	var error := str(origin.get_meta("relic_purchase_error", ""))
	if not error.is_empty(): lines.append(error)
	origin.set_meta("equipment_hover_context", lines)
	TooltipHandler.show_equipment(origin, offered, origin.get_global_rect())

func _build_apothecary() -> void:
	var chapter := ApothecaryArt.chapter(room.chapter_index)
	if not _uses_forest_service():
		_shop_title("EmbeddedApothecaryTitle", ApothecaryArt.TITLES[chapter], ApothecaryArt.TITLE_RECTS[chapter])
	var offers := Apothecary.offers(room)
	for index in offers.size():
		var cell := ApothecaryArt.mount(chapter,index)
		var button := PotionOffer.new()
		button.name = "Remedy%d" % index
		button.position = cell.position
		button.size = cell.size
		button.chapter = chapter
		button.offer = offers[index]
		button.purchase_error = Apothecary.purchase_error(room,index)
		button.pressed.connect(_buy_remedy.bind(index))
		_canvas.add_child(button)
		potion_buttons.append(button)

func _build_gambler() -> void:
	gambler_table = GamblerTable.new()
	gambler_table.room = room
	gambler_table.host = host
	gambler_table.busy_changed.connect(_gambler_busy_changed)
	_canvas.add_child(gambler_table)
	_sync_gambler_controls()

func _sync_gambler_controls() -> void:
	if not is_instance_valid(gambler_table) or gambler_table.is_queued_for_deletion(): return
	wager_input = gambler_table.wager_input
	wager_slider = gambler_table.wager_slider
	hit_button = gambler_table.hit_button
	stand_button = gambler_table.stand_button
	deal_button = gambler_table.deal_button

func _gambler_busy_changed(value: bool) -> void:
	_back.disabled = value
	get_node("LeaveRoom").disabled = value
	if is_instance_valid(_forest_back):
		_forest_back.disabled = value
		_forest_exit.disabled = value
	refresh_wallet()
	_sync_gambler_controls.call_deferred()

func is_gambler_busy() -> bool:
	return current_view == "gambler" and is_instance_valid(gambler_table) and gambler_table.busy

func _buy_equipment(index: int) -> void:
	var item: Item = Gear.from_offer(room.npc_stock[index], true) if index >= 0 and index < room.npc_stock.size() else null
	var result := Rules.buy(room,index)
	host._show_result(result, &"buy")
	if result.ok and item and item.grade >= 2: UISounds.loot(item)

func _buy_remedy(index: int) -> void:
	var result := Apothecary.buy(room,index)
	host._show_result(result, &"rest")

func _texture(parent: Node, texture: Texture2D, rect: Rect2) -> TextureRect:
	var image := TextureRect.new()
	# Ignore source minimum size before assigning the atlas: otherwise setting
	# size is clamped to its 400px source and changing expand_mode never shrinks it.
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ZERO
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = texture
	image.material = preload("res://assets/shaders/expedition_icon.tres")
	parent.add_child(image)
	image.position = rect.position
	image.size = rect.size
	return image

func _label(parent: Node, text: String, rect: Rect2, font_size: int, color := INK) -> Label:
	var label := Label.new()
	# Prevent initial single-line minimum widths from expanding placed labels.
	label.clip_text = true
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label, rect.size, font_size)
	return label

func _panel(parent: Node, rect: Rect2, color: Color) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",_style(color,Color("809b7d"),2))
	parent.add_child(panel)
	return panel

func _button(parent: Node, node_name: String, caption: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",18)
	button.add_theme_color_override("font_color",INK)
	button.add_theme_color_override("font_hover_color",INK)
	button.add_theme_color_override("font_pressed_color",INK)
	button.add_theme_stylebox_override("normal",_style(CREAM,Color("718d75"),2))
	button.add_theme_stylebox_override("hover",_style(Color("dce8cc"),Color("a4b787"),3))
	button.add_theme_stylebox_override("pressed",_style(Color("b8ceb1"),Color("63896e"),2))
	button.add_theme_stylebox_override("disabled",_style(Color("c2cbb8"),Color("81937c"),2))
	button.pressed.connect(action)
	parent.add_child(button)
	preload("res://scenes/ui/localized_layout.gd").bind(button, rect.size, 18)
	return button

func _style(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.border_width_bottom = width * 2
	style.set_corner_radius_all(3)
	style.anti_aliasing = false
	return style
