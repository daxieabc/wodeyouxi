class_name MapHUD
extends CanvasLayer

signal menu_requested
signal type_filter_requested(type: int)
signal event_rewards_requested
signal return_to_battle_requested

const STYLE := preload("res://scenes/map/map_cartographer_style.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const TYPE := preload("res://scenes/ui/pixel_typography.gd")
const JOURNEY := preload("res://custom_nodes/adventure_event_runtime.gd")
const HEADER_WASH := preload("res://scenes/map/map_header_wash.gdshader")
const HEADER_RECT := Rect2(40, 18, 1200, 86)
const CHAPTER_RECT := Rect2(88, 36, 234, 48)
const DIFFICULTY_RECT := Rect2(465, 43, 58, 34)
const WALLET_RECT := Rect2(716, 38, 91, 44)
const COIN_SIZE := 30.0
const WALLET_GAP := 7.0
const INK_STRIP := preload("res://scenes/map/map_ink_strip.gd")
const LEGEND_ORDER := [
	Room.Type.MONSTER, Room.Type.ELITE, Room.Type.TREASURE,
	Room.Type.SHOP, Room.Type.EVENT, Room.Type.BOSS,
]
var morale_display: Control
var gold_label: Label
var progress_label: Label
var chapter_label: Label
var difficulty_label: Label
var boss_portrait: TextureRect
var boss_name: Label
var menu_button: Button
var header_art: TextureRect
var footer_art: TextureRect
var header_details: Control
var canvas: Control
var chapter_index := 0
var map_room_count := 16
var opening_floor_count := 1
var room_info: PanelContainer
var room_info_label: Label
var elite_notice: Label
var filter_buttons: Dictionary = {}
var event_rewards_button: Button
var _journey_note: Label
var return_to_battle_button: Button
var battle_preview := false:
	set(active):
		battle_preview = active
		if is_instance_valid(return_to_battle_button):
			return_to_battle_button.visible = active
			_layout_boss()
var ink_swatch: TextureRect
var ink_pen: Button
var ink_count: Label
var ink_arrow: TextureRect
var ink_undo_button: Button
var ink_clear_button: Button
var ink_note: INK_STRIP
var ink_note_body: Control
var ink_toggle_button: Button

func set_map_shape(data: Array[Array]) -> void:
	map_room_count = data.size()
	opening_floor_count = 0
	if not data.is_empty() and not data[0].is_empty():
		opening_floor_count = 1 if data[0][0].rules_version >= 5 else 0
	if not boss_portrait: return
	boss_portrait.texture = null
	boss_portrait.tooltip_text = ""
	boss_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_name.text = ""
	boss_name.tooltip_text = ""
	boss_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for floor_rooms in data:
		for room: Room in floor_rooms:
			if room.type != Room.Type.BOSS or not room.battle_stats: continue
			for enemy: UnitStats in room.battle_stats.enemies:
				if not enemy.is_boss: continue
				var source := enemy.get_portrait(1)
				if not source: continue
				var rules := preload("res://data/enemies/enemy_counter_rules.gd")
				boss_name.text = enemy.name
				boss_portrait.mouse_filter = Control.MOUSE_FILTER_PASS
				boss_portrait.tooltip_text = "本幕首领：%s\n%s\n%s" % [enemy.name," / ".join(rules.mechanism_names(rules.for_stats(enemy)).slice(0,3)),rules.description(enemy)]
				boss_name.mouse_filter = Control.MOUSE_FILTER_PASS
				boss_name.tooltip_text = boss_portrait.tooltip_text
				if source is AtlasTexture:
					var portrait := AtlasTexture.new()
					portrait.atlas = source.atlas
					portrait.region = source.region
					portrait.region.size.y = floorf(source.region.size.y * 0.64)
					portrait.filter_clip = true
					boss_portrait.texture = portrait
				else:
					boss_portrait.texture = source
				_center_boss_portrait()
				_layout_boss()
				return

func _layout_boss() -> void:
	if not boss_portrait.texture: return
	# The return button exists only on a preview from the battlefield.
	var right := return_to_battle_button.position.x if battle_preview else menu_button.position.x
	var left := WALLET_RECT.end.x + 6.0
	var text_width := MapArt.map_font().get_string_size(GameLocale.text(boss_name.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var width := minf(ceilf(text_width) + 2.0, right - left - boss_portrait.size.x - 6.0)
	boss_portrait.position.x = roundf((left + right - boss_portrait.size.x - width) * 0.5)
	boss_name.position.x = boss_portrait.get_rect().end.x
	var fit := boss_name.get_node("LocalizedLayout")
	fit.bounds = Vector2(width, 47)
	boss_name.size = fit.bounds
	fit._queue_fit()

func _center_boss_portrait() -> void:
	boss_portrait.position.y = HEADER_RECT.get_center().y - boss_portrait.size.y * 0.5
	var texture := boss_portrait.texture
	var image := texture.get_image()
	if not image: return
	var visible_bounds := Rect2(image.get_used_rect())
	if not visible_bounds.has_area(): return
	# Align the visible sprite even when the portrait has uneven transparent padding.
	var texture_size := texture.get_size()
	var fit := boss_portrait.size / texture_size
	var offset_y := visible_bounds.get_center().y - texture_size.y * 0.5
	boss_portrait.position.y -= roundf(offset_y * minf(fit.x, fit.y))

func set_chapter(index: int) -> void:
	chapter_index = clampi(index, 0, 2)
	if not chapter_label: return
	var colors := STYLE.palette(chapter_index)
	chapter_label.text = "第%d幕 · %s" % [chapter_index + 1, preload("res://data/campaign/chapter_data.gd").get_chapter_name(chapter_index)]
	header_art.texture = STYLE.strip(chapter_index)
	(header_art.material as ShaderMaterial).set_shader_parameter("paper_tone", colors.paper)
	footer_art.texture = STYLE.strip(chapter_index, true)
	for label: Label in canvas.find_children("*", "Label", true, false):
		label.add_theme_color_override("font_color", colors.ink)
	morale_display.caption_color = colors.ink
	morale_display.filled_color = colors.dark.lightened(0.24)
	morale_display.empty_fill = colors.paper.darkened(0.12)
	morale_display.queue_redraw()
	for button: Button in [menu_button, return_to_battle_button]:
		STYLE.header_button(button, chapter_index)
	STYLE.wood_button(event_rewards_button, chapter_index)
	_journey_note.add_theme_stylebox_override("normal", STYLE.PIXELS.surface(colors.paper, colors.accent))
	elite_notice.add_theme_stylebox_override("normal", STYLE.PIXELS.surface(colors.paper, colors.accent))
	for button: Button in filter_buttons.values():
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, colors.ink)
		button.queue_redraw()
	_style_ink_note()
	header_details.queue_redraw()

func _ready() -> void:
	layer = 4
	canvas = Control.new()
	canvas.name = "CartographerHUD"
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.theme = MapArt.paper_theme()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	header_art = _art("Header", HEADER_RECT)
	var paper_wash := ShaderMaterial.new()
	paper_wash.shader = HEADER_WASH
	var title_origin := CHAPTER_RECT.position - HEADER_RECT.position
	var title_end := title_origin + CHAPTER_RECT.size
	paper_wash.set_shader_parameter("title_bounds", Vector4(title_origin.x, title_origin.y, title_end.x, title_end.y))
	header_art.material = paper_wash
	footer_art = _art("Footer", Rect2(40, 624, 1200, 88))
	header_details = Control.new()
	header_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(header_details)
	header_details.draw.connect(_draw_header_details)
	chapter_label = _text(canvas, "Chapter", "", CHAPTER_RECT, 29, 16)
	chapter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text(canvas, "JourneyCaption", "行程", Rect2(338, 32, 122, 23), 16)
	var journey_font := FontVariation.new()
	journey_font.base_font = preload(TYPE.PROPORTIONAL_FONT_PATH)
	progress_label = _text(canvas, "JourneyValue", "", Rect2(338, 53, 122, 33), TYPE.PROPORTIONAL_BODY_SIZE, 16)
	progress_label.add_theme_font_override("font", journey_font)
	difficulty_label = _text(canvas, "Difficulty", "", DIFFICULTY_RECT, 24)
	difficulty_label.add_theme_font_override("font", TYPE.NATIVE_COMPACT_FONT)
	morale_display = preload("res://scenes/ui/morale_display.gd").attach(canvas, Rect2(552, 42, 146, 35), true, true)
	morale_display.compact_slots = true
	_build_wallet()
	boss_portrait = TextureRect.new()
	boss_portrait.material = preload("res://assets/shaders/expedition_icon.tres")
	boss_portrait.name = "BossPortrait"
	boss_portrait.position.x = 816.0
	boss_portrait.size = Vector2(54, 54)
	boss_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boss_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	boss_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(boss_portrait)
	boss_name = _text(canvas, "BossName", "", Rect2(870, 37, 104, 47), 16)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	boss_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boss_name.max_lines_visible = 2
	boss_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	menu_button = _button(canvas, "Menu", "菜单", Rect2(1086, 42, 70, 38), false)
	menu_button.pressed.connect(func(): menu_requested.emit())
	event_rewards_button = _button(canvas, "PendingEventRewards", "领取旅途约定", Rect2(menu_button.get_rect().end.x - 198, 112, 198, 36))
	event_rewards_button.pressed.connect(func(): event_rewards_requested.emit())
	_journey_note = Label.new()
	_journey_note.name = "JourneyStatus"
	_journey_note.position = event_rewards_button.position
	_journey_note.size = event_rewards_button.size
	_journey_note.mouse_filter = Control.MOUSE_FILTER_PASS
	_journey_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_journey_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_journey_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_journey_note.clip_text = true
	_journey_note.add_theme_font_size_override("font_size", 15)
	canvas.add_child(_journey_note)
	# Explain the little shield above the elite legend, outside the paths and ink tools.
	elite_notice = _text(canvas, "EliteNotice", "过此处后，下一战必遇精英", Rect2(165, 596, 400, 31), 16)
	elite_notice.hide()
	return_to_battle_button = _button(canvas, "ReturnToBattle", "返回战场", Rect2(976, 42, 104, 38), false)
	return_to_battle_button.pressed.connect(func(): return_to_battle_requested.emit())
	return_to_battle_button.hide()
	_style_header_captions(GameLocale.get_language())
	GameLocale.language_changed.connect(_style_header_captions)
	_build_ink_note()
	for type: Room.Type in LEGEND_ORDER:
		var index := filter_buttons.size()
		var entry := Button.new()
		entry.name = "RoomFilter%d" % type
		entry.text = MapArt.room_name(type)
		entry.position = Vector2(94 + index * 182, 633)
		entry.size = Vector2(178, 70)
		entry.toggle_mode = true
		entry.set_meta("pixel_ui", true)
		entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		entry.add_theme_font_size_override("font_size", 18)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var blank := StyleBoxEmpty.new()
			blank.content_margin_top = 38
			entry.add_theme_stylebox_override(state, blank)
		canvas.add_child(entry)
		FIT.bind(entry, Vector2(178, 70), 18, 14)
		# Grade only the illustration, leaving the caption and focus mark intact.
		var art := TextureRect.new()
		art.name = "LegendArt"
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.material = preload("res://assets/shaders/expedition_icon.tres")
		entry.add_child(art)
		entry.draw.connect(_draw_legend.bind(entry, type, art))
		entry.pressed.connect(func(): type_filter_requested.emit(type))
		entry.mouse_entered.connect(entry.queue_redraw)
		entry.mouse_exited.connect(entry.queue_redraw)
		filter_buttons[type] = entry
	set_chapter(chapter_index)
	set_type_filter(-1)
	PlayerStats.player_hp_changed.connect(update_stats)
	PlayerStats.player_gold_changed.connect(update_stats)
	PlayerStats.recruit_changed.connect(update_stats)
	room_info = _panel(canvas, Vector2.ZERO, Vector2(400, 180))
	room_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_info_label = Label.new()
	room_info_label.add_theme_color_override("font_color", STYLE.palette(chapter_index).ink)
	room_info_label.add_theme_font_size_override("font_size", 18)
	room_info.add_child(room_info_label)
	room_info_label.custom_minimum_size.x = 368
	room_info_label.size.x = 368
	room_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_info_label.add_theme_constant_override("line_spacing", 4)
	room_info.hide()
	update_stats()
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()

func _fit_screen() -> void:
	var view_size := get_viewport().get_visible_rect().size
	canvas.position.x = (view_size.x-1280.0)*0.5
	var extra_height := view_size.y - 720.0
	footer_art.position.y = 624.0 + extra_height
	for button: Button in filter_buttons.values():
		button.position.y = 633.0 + extra_height
	_layout_ink_note()

func _build_ink_note() -> void:
	ink_note = INK_STRIP.new()
	ink_note.name = "InkNote"
	ink_note.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(ink_note)
	ink_pen = _button(ink_note, "InkPen", "", Rect2(17, 4, 46, 39), false)
	ink_pen.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ink_pen.focus_mode = Control.FOCUS_NONE
	ink_pen.toggle_mode = true
	ink_swatch = _art("InkColor", Rect2(43, 27, 34, 12))
	ink_swatch.reparent(ink_note, false)
	ink_swatch.texture = INK_STRIP.STROKE
	ink_note_body = Control.new()
	ink_note_body.name = "InkNoteBody"
	ink_note_body.size = Vector2(342, INK_STRIP.HEIGHT)
	ink_note_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink_note.add_child(ink_note_body)
	ink_count = _text(ink_note_body, "InkCount", "", Rect2(77, 5, 70, 38), 16)
	ink_undo_button = _button(ink_note_body, "InkUndo", "撤销", Rect2(156, 5, 96, 38))
	ink_undo_button.disabled = true
	ink_clear_button = _button(ink_note_body, "InkClear", "清空", Rect2(252, 5, 90, 38))
	ink_clear_button.disabled = true
	ink_toggle_button = _button(ink_note, "InkToggle", "", Rect2(0, 5, 40, 38), false)
	ink_toggle_button.pressed.connect(_toggle_ink_note)
	ink_arrow = TextureRect.new()
	ink_arrow.name = "FoldArrow"
	ink_arrow.position = Vector2(14, 13)
	ink_arrow.size = Vector2(12, 12)
	ink_arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ink_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink_toggle_button.add_child(ink_arrow)
	GameLocale.language_changed.connect(_layout_ink_note.unbind(1))

func _toggle_ink_note() -> void:
	ink_note_body.visible = not ink_note_body.visible
	_layout_ink_note()

func _layout_ink_note() -> void:
	var expanded := ink_note_body.visible
	ink_note.fit(footer_art, expanded)
	ink_toggle_button.position.x = ink_note.size.x - 45
	ink_toggle_button.accessibility_name = GameLocale.text("收起路线笔记" if expanded else "展开路线笔记")
	ink_pen.accessibility_name = GameLocale.text("自由画线")
	ink_arrow.flip_v = not expanded
	ink_swatch.visible = expanded

func _style_ink_note() -> void:
	var colors := STYLE.palette(chapter_index)
	ink_note.chapter = chapter_index
	ink_note.style_button(ink_pen, INK_STRIP.QUILL, INK_STRIP.FEATHER_TINT[chapter_index])
	ink_note.style_button(ink_toggle_button, null, colors.ink)
	ink_note.style_button(ink_undo_button, INK_STRIP.UNDO, colors.ink)
	ink_note.style_button(ink_clear_button, INK_STRIP.ERASER, Color.WHITE)
	ink_arrow.texture = STYLE.PIXELS.icon("down", colors.ink, 1)
	ink_note.queue_redraw()

func _build_wallet() -> void:
	var wallet := HBoxContainer.new()
	wallet.name = "Wallet"
	wallet.position = WALLET_RECT.position
	wallet.size = WALLET_RECT.size
	wallet.alignment = BoxContainer.ALIGNMENT_CENTER
	wallet.add_theme_constant_override("separation", int(WALLET_GAP))
	wallet.mouse_filter = Control.MOUSE_FILTER_PASS
	canvas.add_child(wallet)
	var coin := TextureRect.new()
	coin.name = "Coin"
	coin.texture = STYLE.PIXELS.icon("coin", Color("8d7955"), 3)
	coin.custom_minimum_size = Vector2.ONE * COIN_SIZE
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet.add_child(coin)
	gold_label = Label.new()
	gold_label.name = "Gold"
	gold_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold_label.clip_text = true
	gold_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet.add_child(gold_label)

func _style_header_captions(_language: String) -> void:
	_layout_boss()
	var compact := GameLocale.uses_wide_layout()
	for button: Button in [menu_button, return_to_battle_button]:
		button.add_theme_font_override("font", TYPE.NATIVE_COMPACT_FONT if compact else MapArt.map_font())
		button.add_theme_font_size_override("font_size", 12 if compact else 16)

func _button(parent: Control, node_name: String, caption: String, rect: Rect2, fit_caption := true) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.position = rect.position
	button.size = rect.size
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.set_meta("pixel_ui", true)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(button)
	if fit_caption:
		FIT.bind(button, rect.size, 16)
	return button

func _art(node_name: String, rect: Rect2) -> TextureRect:
	var art := TextureRect.new()
	art.name = node_name
	art.position = rect.position
	art.size = rect.size
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(art)
	return art

func _text(parent: Control, node_name: String, caption: String, rect: Rect2, font_size: int, minimum := 14) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = caption
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	FIT.bind(label, rect.size, font_size, minimum)
	return label

func _draw_header_details() -> void:
	var colors := STYLE.palette(chapter_index)
	for x in [326, 534, 710, 813]:
		header_details.draw_rect(Rect2(x, 41, 1, 39), Color(colors.muted, 0.58))

func _draw_legend(button: Button, type: int, art: TextureRect) -> void:
	var colors := STYLE.palette(chapter_index)
	var landmark := MapArt.landmark(type, chapter_index)
	art.texture = landmark
	if landmark:
		var dimensions := MapArt.landmark_draw_size(landmark, Vector2(66, 36))
		var position := Vector2(89.0 - dimensions.x * 0.5, 36.0 - dimensions.y)
		art.position = position.round()
		art.size = dimensions.round()
		art.self_modulate = Color(1.08, 1.06, 1.02) if button.button_pressed or button.is_hovered() else Color.WHITE
	if button.button_pressed or button.has_focus():
		button.draw_rect(Rect2(61, 67, 56, 2), colors.ink)

func set_type_filter(type: int) -> void:
	for key: int in filter_buttons:
		var button: Button = filter_buttons[key]
		button.set_pressed_no_signal(key == type)
		button.queue_redraw()

func show_room_info(room: Room, origin: Vector2, elite_ahead := false) -> void:
	if not room_info or ink_pen.button_pressed: return
	# Only completed battles have a map card. Preloaded encounters stay private.
	hide_room_info()
	elite_notice.visible = elite_ahead and not battle_preview
	if not room or not room.selected or room.battle_history.is_empty(): return
	var history := preload("res://custom_nodes/map_battle_history.gd").description(room)
	if history.is_empty(): return
	origin -= canvas.position
	room_info_label.text = "第%d层 · %s\n%s" % [preload("res://data/campaign/chapter_data.gd").display_floor(room), MapArt.room_name(room.type), history]
	room_info.size = Vector2(400,180)
	var gap := 76.0 if room.type == Room.Type.BOSS else 45.0
	var panel_x := origin.x + gap
	if panel_x + 400.0 > 1232.0:
		panel_x = origin.x - gap - 400.0
	room_info.position = Vector2(clampf(panel_x,48,832),clampf(origin.y-85,122,410))
	room_info.show()
	_fit_room_info.call_deferred()

func _fit_room_info() -> void:
	# Multiple completed attempts can make the record taller than one card.
	if room_info and room_info.visible:
		room_info.size.y = maxf(180, room_info.get_combined_minimum_size().y)
		room_info.position.y = clampf(room_info.position.y, 114, maxf(114, 628-room_info.size.y))

func hide_room_info() -> void:
	if room_info: room_info.hide()
	if elite_notice: elite_notice.hide()

func update_stats() -> void:
	if event_rewards_button:
		var details := JOURNEY.status_summary()
		event_rewards_button.visible = not battle_preview and not JOURNEY.pending_options().is_empty()
		event_rewards_button.tooltip_text = "\n".join(details)
		_journey_note.visible = not battle_preview and not event_rewards_button.visible and not details.is_empty()
		if _journey_note.visible:
			_journey_note.tooltip_text = event_rewards_button.tooltip_text
			_journey_note.text = GameLocale.text("灯钥 · 去首个见闻") if details[0].begins_with("灯钥") else " · ".join(details[0].split(" · ").slice(0, 2))
			if details.size() > 1: _journey_note.text += " +%d" % (details.size() - 1)
	if gold_label:
		_update_wallet()

func _update_wallet() -> void:
	gold_label.text = str(PlayerStats.gold)
	var font: Font = TYPE.NATIVE_COMPACT_FONT
	var text_size := 24
	var limit := WALLET_RECT.size.x - COIN_SIZE - WALLET_GAP
	var width := font.get_string_size(gold_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	if width > limit:
		font = MapArt.map_font()
		text_size = 16
		width = font.get_string_size(gold_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	gold_label.add_theme_font_override("font", font)
	gold_label.add_theme_font_size_override("font_size", text_size)
	gold_label.custom_minimum_size.x = minf(ceilf(width), limit)
	var hint := preload("res://custom_nodes/expedition_economy.gd").wallet_hint()
	if width > limit:
		hint = "金币 %d\n%s" % [PlayerStats.gold, hint]
	(gold_label.get_parent() as Control).tooltip_text = hint

func update_progress(floors: int) -> void:
	progress_label.text = "%02d / %02d" % [floors + opening_floor_count, map_room_count + opening_floor_count]
	difficulty_label.text = "N%d" % PlayerStats.difficulty_level
	difficulty_label.mouse_filter = Control.MOUSE_FILTER_PASS
	difficulty_label.tooltip_text = preload("res://custom_nodes/difficulty_rules.gd").description(PlayerStats.difficulty_level)

func _panel(parent: Node, at: Vector2, dimensions: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = at
	panel.size = dimensions
	parent.add_child(panel)
	return panel
