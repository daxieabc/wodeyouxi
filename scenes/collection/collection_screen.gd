extends Control
## Shared production screen, opened from the main menu and expedition settlement.
signal closed
const COLLECTION = preload("res://custom_nodes/animal_collection.gd")
const HERO = preload("res://custom_nodes/hero_progression.gd")
const CATALOG = preload("res://data/roster/animal_catalog.gd")
const SPECIES = preload("res://data/roster/animal_species.gd")
const PASSIVES = preload("res://data/roster/animal_passive_rules.gd")
const EVOLUTION_TEXT = preload("res://scenes/traits/link_text.gd")
const OBS := preload("res://scenes/collection/observation_style.gd")
const CAMP := preload("res://scenes/collection/camp_visitors.gd")
const LAYOUT := preload("res://scenes/ui/localized_layout.gd")
const DETAIL_SIZE := Vector2(960, 160)
const WALLET_SIZE := Vector2(270, 52)
const TAB_SIZE := Vector2(270, 46)
const TAB_GAP := 16.0
const PAPERS := [Color("e5e8df"), Color("dbe9cf"), Color("dce8ee"), Color("e8deeb"), Color("eee4c9")]
var mode := "search"
var species := ""
var selected_id := ""
var preview_id := ""
var wallet: Label
var summary: Label
var hint: Label
var status_label: Label
var draw_button: Button
var species_picker: OptionButton
var content: Control
var tabs: Array[Button] = []
var offers: Array[Button] = []
var exchange_button: Button
var _exchange_scroll := 0
var camp: Control
var invite_button: Button
var _consume_skip_click := false
var details: Panel
var detail_title: Label
var detail_meta: Label
var detail_body: RichTextLabel
var detail_tag: Label
var detail_species: Label
var detail_portrait: TextureRect
var skill_heading: Label
var _pending: Dictionary = {}
var _celebrating := false
var _last_message := ""
var _exchange_paper: Panel
var bell_button: Button
var _search_results: Array[String] = []
var _new_arrivals: Array[String] = []
var _detail_rects: Dictionary = {}
var _layout_ready := false

func _ready() -> void:
	name = "AnimalCollection"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var background := preload("res://scenes/ui/outdoor_backdrop.gd").new()
	background.name = "CampBackground"
	add_child(background)
	camp = CAMP.new()
	add_child(camp)
	camp.focused.connect(_focus_animal)
	camp.picked.connect(_select_animal)
	camp.arrived.connect(_on_arrived)
	camp.departed.connect(_on_departed)
	bell_button = _button(self, "CampBell", "", CAMP.BELL.position, CAMP.BELL.size, _request_visitors)
	bell_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		bell_button.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	var title_panel := OBS.panel(self, "CampTitle", Rect2(36, 20, 244, 60))
	var paw := OBS.PIXELS.icon("paw", OBS.INK, 3)
	OBS.JOURNAL.artwork(title_panel, "Paw", paw, Vector2(19, 14), paw.get_size())
	_label(title_panel, "营地迎客", Vector2(63, 5), Vector2(163, 50), 32)
	var wallet_panel := OBS.panel(self, "CollectionWallet", Rect2(Vector2.ZERO, WALLET_SIZE))
	OBS.JOURNAL.coin(wallet_panel, Vector2(19, 15))
	wallet = _label(wallet_panel, "", Vector2(53, 5), Vector2(198, 42), 16)
	var summary_panel := OBS.panel(self, "CollectionSummary", Rect2(36, 88, 504, 36), "note")
	summary = _label(summary_panel, "", Vector2(16, 3), Vector2(457, 30), 16)
	var titles := ["搜寻动物", "兑换动物"]
	for index in 2:
		var button := _button(self, "Mode%d" % index, titles[index], Vector2.ZERO, TAB_SIZE,
			_switch_mode.bind(["search", "exchange"][index]), 32)
		tabs.append(button)
		button.toggle_mode = true
	details = OBS.panel(self, "VisitorDetails", Rect2(Vector2.ZERO, DETAIL_SIZE), "note")
	OBS.divider(details, 340, DETAIL_SIZE.y)
	detail_portrait = OBS.JOURNAL.artwork(details, "VisitorPortrait", null, Vector2(28, 30), Vector2(88, 100))
	detail_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_tag = _label(details, "来访伙伴", Vector2(126, 18), Vector2(204, 24), 16)
	detail_tag.add_theme_color_override("font_color", OBS.MUTED)
	detail_title = _label(details, "林间的脚步声", Vector2(132, 43), Vector2(184, 38), 32)
	detail_meta = _label(details, "", Vector2(132, 87), Vector2(184, 24), 16)
	detail_species = _label(details, "", Vector2(132, 115), Vector2(184, 24), 16)
	skill_heading = _label(details, "伙伴技能", Vector2(370, 20), Vector2(280, 26), 16)
	detail_body = _description(details, "VisitorAbilities", Rect2(370, 48, 540, 96))
	hint = _label(details, "", Vector2(370, 38), Vector2(534, 84), 16)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_constant_override("line_spacing", 6)
	invite_button = _button(details, "InviteButton", "邀请加入", Vector2(720, 12), Vector2(176, 38), _invite)
	_primary(invite_button)
	species_picker = OptionButton.new()
	species_picker.name = "SpeciesFilter"
	species_picker.position = Vector2(1042,542)
	species_picker.size = Vector2(180,42)
	species_picker.add_item("全部族群")
	species_picker.set_item_metadata(0, "")
	for entry: Dictionary in SPECIES.get_species():
		species_picker.add_item(entry.name)
		species_picker.set_item_metadata(species_picker.item_count - 1, entry.id)
	species_picker.item_selected.connect(func(index): species = str(species_picker.get_item_metadata(index)); selected_id = ""; _exchange_scroll = 0; _refresh())
	add_child(species_picker)
	OBS.dropdown(species_picker)
	LAYOUT.bind(species_picker, Vector2(180, 42), 16, 16)
	draw_button = _button(self, "DrawButton", "", Vector2.ZERO, Vector2(286, 48), _request_visitors, 32)
	_primary(draw_button)
	status_label = _label(self, "", Vector2.ZERO, Vector2(264, 48), 16)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_exchange_paper = OBS.panel(self, "ExchangeSurface", Rect2(24,152,1232,480))
	content = Control.new()
	content.name = "Content"
	content.position = Vector2(352,174)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	_button(self, "BackButton", "返回", Vector2.ZERO, Vector2(156, 48), _close, 32)
	GameLocale.language_changed.connect(func(_language):
		if mode == "exchange":
			_refresh()
		elif camp.state in ["choosing", "departing"] and not preview_id.is_empty():
			_visitor_description(preview_id))
	Events.profile_changed.connect(_on_profile_changed)
	for child in details.get_children():
		if child is Control: _detail_rects[child] = child.get_rect()
	_layout_ready = true
	resized.connect(_layout_screen)
	_refresh()

func _layout_screen() -> void:
	if not _layout_ready: return
	var bounds := size.max(CAMP.STAGE_SIZE)
	var footer_y := bounds.y - 86.0
	var detail_width := clampf(bounds.x * 0.75, DETAIL_SIZE.x, 1200.0)
	var detail_left := (bounds.x - detail_width) * 0.5
	_place(get_node("CollectionWallet"), Rect2(Vector2(bounds.x - WALLET_SIZE.x - 36, 24), WALLET_SIZE))
	var tab_left := (bounds.x - TAB_SIZE.x * 2 - TAB_GAP) * 0.5
	for index in tabs.size():
		_place(tabs[index], Rect2(Vector2(tab_left + index * (TAB_SIZE.x + TAB_GAP), 28), TAB_SIZE))
	_place(get_node("BackButton"), Rect2(detail_left, footer_y, 156, 48))
	_place(draw_button, Rect2(detail_left + 178, footer_y, 286, 48))
	_place(status_label, Rect2(detail_left + 486, footer_y, detail_width - 688, 48))
	_place(details, Rect2(detail_left, footer_y - 196, detail_width, DETAIL_SIZE.y))
	_layout_detail_contents()
	if mode == "exchange":
		_place(hint, Rect2(48, 190, 232, 112))
	_place(species_picker, Rect2(48, 314, 215, 42))
	_place(_exchange_paper, Rect2(24, 152, bounds.x - 48, footer_y - 168))
	content.position = Vector2(288, 174)
	content.size = Vector2(bounds.x - 344, footer_y - 210)
	_layout_exchange()
	# Match the covered background, including its crop, so the bell remains clickable.
	var art_scale := maxf(bounds.x / CAMP.STAGE_SIZE.x, bounds.y / CAMP.STAGE_SIZE.y)
	var art_offset := (bounds - CAMP.STAGE_SIZE * art_scale) * 0.5
	_place(bell_button, Rect2(art_offset + CAMP.BELL.position * art_scale, CAMP.BELL.size * art_scale))
	var actor_offset := art_offset
	actor_offset.y = minf(actor_offset.y, details.position.y - 18 - CAMP.VISITOR_ROW_BOTTOM * art_scale)
	camp.set_stage_transform(art_scale, actor_offset, art_offset)

func _layout_detail_contents() -> void:
	var horizontal_scale := Vector2(details.size.x / DETAIL_SIZE.x, 1)
	for control: Control in _detail_rects:
		if control.get_parent() != details: continue
		var rect: Rect2 = _detail_rects[control]
		if detail_portrait.texture == null and control in [detail_tag, detail_title, detail_meta, detail_species]:
			rect.size.x += rect.position.x - 32
			rect.position.x = 32
		_place(control, Rect2(rect.position * horizontal_scale, rect.size * horizontal_scale))

func _layout_exchange() -> void:
	var scroll := content.get_node_or_null("ExchangeScroll") as ScrollContainer
	if scroll == null: return
	var card_width := clampf(size.x * 0.26, 332, 384)
	var list_width := content.size.x - card_width - 24
	scroll.size = Vector2(list_width, content.size.y)
	var grid := scroll.get_child(0) as GridContainer
	# Reserve the rail even before the scrollbar appears, including after a filter change.
	var gap := grid.get_theme_constant("h_separation")
	var usable := list_width - scroll.get_v_scroll_bar().get_combined_minimum_size().x - 6.0
	grid.columns = maxi(3, floori((usable + gap) / (172 + gap)))
	grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var tile_width := floorf((usable + gap) / grid.columns) - gap
	for button: Control in grid.get_children(): button.custom_minimum_size.x = tile_width
	if exchange_button == null: return
	var card := exchange_button.get_parent() as Panel
	card.position = Vector2(list_width + 24, 0)
	card.size = Vector2(card_width, content.size.y)
	for child in card.get_children():
		if child is Label: _place(child, Rect2(child.position, Vector2(card_width - 32, child.size.y)))
	var portrait := card.get_node("Portrait") as TextureRect
	portrait.position.x = card_width * 0.5 - 52
	_place(card.get_node("AbilityText"), Rect2(16, 194, card_width - 32, content.size.y - 264))
	_place(exchange_button, Rect2(16, content.size.y - 58, card_width - 32, 40))

func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size
	# Translation fitting must use the live allocation rather than restoring 720p bounds.
	var localized := control.get_node_or_null("LocalizedLayout")
	if localized != null:
		localized.bounds = rect.size
		control.set_meta("localized_text_bounds", rect.size)
		localized._queue_fit()

func _on_profile_changed() -> void:
	# Profile edits must not restart an arrival or discard a legacy selection.
	if _celebrating or camp.state == "arriving" or not COLLECTION.status().pending.is_empty():
		wallet.text = "远征币 %d" % HERO.get_coins()
	else:
		_refresh()

func _refresh(animate := false) -> void:
	if _celebrating: return
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	offers.clear()
	exchange_button = null
	var state := COLLECTION.status()
	_pending = state.pending.duplicate(true)
	if not _pending.is_empty(): mode = "search"
	wallet.text = "远征币 %d" % state.coins
	summary.text = "档案 %d · 已解锁 %d / %d" % [preload("res://custom_nodes/save_slots.gd").selected() + 1, state.unlocked_count, HERO.total_animals()]
	for index in tabs.size():
		var active: bool = ["search", "exchange"][index] == mode
		tabs[index].set_pressed_no_signal(active)
		tabs[index].disabled = not _pending.is_empty() or state.error != OK
		tabs[index].modulate = Color.WHITE
		tabs[index].add_theme_stylebox_override("disabled", OBS.surface("gold" if active else "neutral", Color("e4e2db") if active else Color("c8cecf")))
	var ledger := mode == "exchange"
	var showing_animals := not _pending.is_empty() or not _search_results.is_empty()
	_exchange_paper.visible = ledger
	content.visible = ledger
	details.visible = not ledger
	camp.visible = not ledger
	bell_button.visible = not ledger
	species_picker.visible = ledger
	species_picker.position = Vector2(52, 362)
	draw_button.visible = not ledger
	invite_button.visible = not _pending.is_empty()
	invite_button.disabled = true
	detail_portrait.texture = null
	detail_body.visible = showing_animals
	skill_heading.visible = showing_animals
	detail_species.text = ""
	hint.visible = not showing_animals or ledger
	if hint.get_parent() != (self if ledger else details): hint.reparent(self if ledger else details)
	status_label.text = ""
	for control in [hint, species_picker, status_label]:
		if control.get_parent() == self: move_child(control, get_child_count() - 1)
	if mode == "exchange":
		camp.clear()
		hint.text = "仅可兑换已拥有的动物。\n每张60币，每种最多收藏3张。"
		_build_exchange(state)
		if state.error != OK: status_label.text = "档案读取失败，请重试。"
		_layout_screen()
		return
	hint.text = "若有未解锁动物，至少解锁1种。" if int(state.get("free_searches", 0)) > 0 else "已集齐3张的动物不会出现。\n不足5只时，每只60币。"
	detail_tag.text = "营地搜寻"
	detail_title.text = "林间的脚步声"
	detail_title.add_theme_color_override("font_color", OBS.INK)
	detail_meta.text = "搜寻结果自动收藏"
	var ids: Array = _pending.get("offers", []) if not _pending.is_empty() else _search_results
	if not ids.is_empty():
		selected_id = ""
		var quick := not animate or bool(GameSettings.values.reduce_motion)
		camp.present(ids, quick, "search", _new_arrivals)
		if camp.state == "arriving":
			status_label.text = "已获得%d只动物" % ids.size()
			detail_title.text = "伙伴正在赶来"
			detail_meta.text = "已保存到当前档案。"
			detail_body.text = ""
	else:
		camp.clear()
	_update_search_button(state)
	if state.error != OK: status_label.text = "档案读取失败，请重试。"
	_layout_screen()

func _update_search_button(state: Dictionary = COLLECTION.status()) -> void:
	var quote := COLLECTION.search_quote()
	var count := int(quote.count)
	var price := int(quote.price)
	if count == 0:
		draw_button.text = "全部动物已收藏满"
	elif quote.free:
		draw_button.text = "免费搜寻%d只 · 剩余%d次" % [count, int(state.get("free_searches", 0))]
	else:
		draw_button.text = "搜寻%d只 · %d币" % [count, price]
	draw_button.disabled = state.error != OK or not state.pending.is_empty() or state.coins < price or count == 0 or camp.state in ["arriving", "departing"]
	bell_button.disabled = draw_button.disabled
	bell_button.tooltip_text = draw_button.text
	if count > 0 and state.coins < price and _search_results.is_empty(): status_label.text = "远征币不足。"

func _on_arrived() -> void:
	for visitor in camp.visitors.values(): offers.append(visitor.button)
	selected_id = ""
	if not _pending.is_empty():
		invite_button.text = "领取旧版奖励"
		invite_button.disabled = true
		status_label.text = "限领1只，无需付费。"
		_focus_animal(str(_pending.offers[0]))
	else:
		status_label.text = "已获得%d只动物" % _search_results.size()
		if not _search_results.is_empty(): _select_animal(_search_results[0])
	_update_search_button()

func _focus_animal(id: String) -> void:
	if camp.state != "choosing" or _celebrating or not camp.visitors.has(id): return
	preview_id = id
	var stats := UnitStats.get_template(id)
	detail_tag.text = ("已选伙伴" if id == selected_id else "来访伙伴") if not _pending.is_empty() else "已加入远征队"
	detail_title.text = stats.name
	detail_meta.text = "收藏 %d / 3 · %d费" % [HERO.get_copy_count(id), stats.gold_cost]
	var had_portrait := detail_portrait.texture != null
	detail_portrait.texture = stats.get_portrait(1)
	detail_portrait.material = preload("res://assets/shaders/expedition_icon.tres")
	if not had_portrait: _layout_detail_contents()
	_visitor_description(id)
	detail_body.scroll_to_line(0)
	detail_title.add_theme_color_override("font_color", [Color("495a58"),Color("526851"),Color("4b6678"),Color("77657e"),Color("876d42")][clampi(stats.gold_cost-1,0,4)])

func _select_animal(id: String) -> void:
	if camp.state != "choosing" or _celebrating or not camp.visitors.has(id): return
	selected_id = id
	camp.focus_animal(id)
	_focus_animal(id)
	if not _pending.is_empty():
		invite_button.text = "领取%s" % UnitStats.get_template(id).name
		invite_button.disabled = false

func _visitor_description(id: String) -> void:
	detail_species.text = str(SPECIES.get_species_for(id).get("name", ""))
	detail_body.text = _ability_text(id)

func _ability_text(id: String) -> String:
	var skill := GameLocale.text(PASSIVES.description_for(id, 1))
	var evolution := EVOLUTION_TEXT.evolution_source(id)
	return skill if evolution.is_empty() else "%s\n\n%s" % [skill, evolution]

func _invite() -> void:
	if _celebrating or camp.state != "choosing" or selected_id.is_empty() or _pending.is_empty(): return
	_focus_animal(selected_id)
	_claim(str(_pending.token), selected_id)

func _on_departed() -> void:
	_celebrating = false
	_refresh()

func _animal_card(id: String, owned: int, at: Vector2, bounds: Vector2) -> Panel:
	var stats = UnitStats.get_template(id)
	var card := Panel.new()
	card.position = at
	card.size = bounds
	var style := theme.get_stylebox("panel", "Panel").duplicate() as StyleBoxFlat
	style.bg_color = PAPERS[clampi(stats.gold_cost - 1, 0, 4)].lerp(Color("f0e6d0"), 0.54)
	style.border_color = Color("aca389")
	style.border_width_bottom = 2
	card.add_theme_stylebox_override("panel", style)
	content.add_child(card)
	var title := _label(card, stats.name, Vector2(16, 12), Vector2(bounds.x - 32, 34), 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = stats.get_portrait(1)
	portrait.material = preload("res://assets/shaders/expedition_icon.tres")
	portrait.position = Vector2(bounds.x / 2.0 - 52, 50)
	portrait.size = Vector2(104, 104)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(portrait)
	var species_name := str(SPECIES.get_species_for(id).get("name", ""))
	var meta := _label(card, GameLocale.text("收藏 %d / 3 · %d费" % [owned, stats.gold_cost]) + " · " + GameLocale.text(species_name), Vector2(16, 158), Vector2(bounds.x - 32, 28), 16)
	meta.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var description := _description(card, "AbilityText", Rect2(16, 224, bounds.x - 32, 110))
	description.text = _ability_text(id)
	return card

func _build_exchange(state: Dictionary) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "ExchangeScroll"
	scroll.size = Vector2(552, 408)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	OBS.JOURNAL.archive_scrollbar(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	var entries: Array[Dictionary] = []
	for entry: Dictionary in CATALOG.get_animals():
		if int(state.copies.get(entry.id, 0)) > 0 and (species.is_empty() or SPECIES.get_species_for(entry.id).get("id", "") == species): entries.append(entry)
	if entries.is_empty():
		_label(content, "没有符合条件的伙伴。", Vector2(12,12), Vector2(520,40), 20)
		return
	if not entries.any(func(entry): return entry.id == selected_id): selected_id = entries[0].id
	for entry: Dictionary in entries:
		var button := Button.new()
		button.name = entry.id
		button.custom_minimum_size = Vector2(172, 74)
		button.pressed.connect(_select_exchange.bind(button, state))
		OBS.button(button, entry.id == selected_id)
		grid.add_child(button)
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture = UnitStats.PORTRAITS.get_preview(entry.id, false)
		portrait.material = preload("res://assets/shaders/expedition_icon.tres")
		if not portrait.texture: portrait.texture = UnitStats.get_template(entry.id).get_portrait(1)
		portrait.position = Vector2(8, 12)
		portrait.size = Vector2(44, 50)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(portrait)
		# Long localized species names have two lines above the copy count.
		var animal_name := _label(button, entry.name, Vector2(56, 5), Vector2(108, 35), 16)
		animal_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		animal_name.add_theme_constant_override("line_spacing", 1)
		_label(button, "收藏 %d / 3" % int(state.copies.get(entry.id, 0)), Vector2(56, 40), Vector2(108, 24), 14)
	scroll.set_deferred("scroll_vertical", _exchange_scroll)
	_exchange_details(state)

func _select_exchange(button: Button, state: Dictionary) -> void:
	# Keep the scroll position, keyboard focus and existing grid when only the
	# selection changes. A wallet or profile change needs a full refresh.
	var grid := button.get_parent()
	var scroll := grid.get_parent() as ScrollContainer
	_exchange_scroll = scroll.scroll_vertical
	var previous := grid.get_node_or_null(NodePath(selected_id)) as Button
	selected_id = str(button.name)
	if previous == null or state != COLLECTION.status():
		_refresh()
		return
	OBS.button(previous, false)
	OBS.button(button, true)
	status_label.text = "" if state.error == OK else "档案读取失败，请重试。"
	var old_card := exchange_button.get_parent()
	content.remove_child(old_card)
	old_card.queue_free()
	_exchange_details(state)
	_layout_exchange()

func _exchange_details(state: Dictionary) -> void:
	var count := int(state.copies.get(selected_id, 0))
	var selected := _animal_card(selected_id, count, Vector2(580, 0), Vector2(276, 408))
	var price := COLLECTION.exchange_price(selected_id)
	exchange_button = _button(selected, "ExchangeButton", "收藏已满" if count >= 3 else "兑换 · %d币" % price, Vector2(16, 350), Vector2(244, 40), _exchange)
	exchange_button.disabled = count >= 3 or state.coins < price or state.error != OK

func _switch_mode(value: String) -> void:
	if value not in ["search", "exchange"] or _celebrating or not COLLECTION.status().pending.is_empty(): return
	_search_results.clear()
	_new_arrivals.clear()
	mode = value
	selected_id = ""
	_exchange_scroll = 0
	_last_message = ""
	_refresh()

func _request_visitors() -> void:
	if mode != "search" or _celebrating or not _pending.is_empty() or camp.state in ["arriving", "departing"]: return
	var result := COLLECTION.begin_draw("search")
	if not result.ok:
		status_label.text = result.error
		UISounds.play(&"error")
		return
	_search_results.assign(result.animals)
	_new_arrivals.assign(result.new_animals)
	_last_message = ""
	_refresh(true)

func _claim(token: String, id: String) -> void:
	if _celebrating or camp.state != "choosing": return
	var result := COLLECTION.claim(token, id)
	if not result.ok:
		status_label.text = result.error
		return
	_celebrating = true
	_pending.clear()
	_last_message = "已收藏：%s · %d / 3张" % [UnitStats.get_template(id).name, HERO.get_copy_count(id)]
	status_label.text = _last_message
	detail_tag.text = "已加入远征队"
	detail_meta.text = "收藏 %d / 3 · %d费" % [HERO.get_copy_count(id), UnitStats.get_template(id).gold_cost]
	invite_button.disabled = true
	var reduce_motion: bool = GameSettings.values.reduce_motion
	UISounds.play_stream(preload("res://assets/sfx/interface/buy.wav"))
	camp.send_off(id, reduce_motion)

func _exchange() -> void:
	if mode != "exchange" or selected_id.is_empty(): return
	var id := selected_id
	var result := COLLECTION.exchange(id)
	UISounds.play(&"reward" if result.ok else &"error")
	_refresh()
	status_label.text = "已收藏：%s · %d / 3张" % [UnitStats.get_template(id).name, HERO.get_copy_count(id)] if result.ok else result.error

func _close() -> void:
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_consume_skip_click = is_visible_in_tree() and camp.state in ["arriving", "departing"]
	if not _consume_skip_click: return
	# Reserve both events for the skip, even when finishing reveals a button.
	get_viewport().set_input_as_handled()
	if not event.pressed:
		_consume_skip_click = false
	elif camp.state == "arriving":
		camp.finish_arrival()
	else:
		camp.finish_departure()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_close()

func _label(parent: Node, value: String, at: Vector2, bounds: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.clip_text = true
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", OBS.INK)
	label.position = at
	label.size = bounds
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	LAYOUT.bind(label, bounds, font_size, 16)
	return label

func _button(parent: Node, id: String, value: String, at: Vector2, bounds: Vector2, action: Callable, font_size := 16) -> Button:
	var button := Button.new()
	button.name = id
	button.text = value
	button.position = at
	button.size = bounds
	button.pressed.connect(action)
	OBS.button(button)
	button.add_theme_font_size_override("font_size", font_size)
	parent.add_child(button)
	LAYOUT.bind(button, bounds, font_size, 16)
	return button

func _primary(button: Button) -> void:
	OBS.button(button, true)

func _description(parent: Node, id: String, rect: Rect2) -> RichTextLabel:
	var text := RichTextLabel.new()
	text.name = id
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.position = rect.position
	text.size = rect.size
	text.add_theme_color_override("default_color", OBS.INK)
	text.add_theme_font_override("normal_font", OBS.heading_font())
	text.add_theme_font_size_override("normal_font_size", 16)
	text.add_theme_constant_override("line_separation", 4)
	parent.add_child(text)
	return text
