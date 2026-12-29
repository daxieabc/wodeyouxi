extends CanvasLayer
## Read-only reference shared by the formal battle and pause-menu entries.
signal closed

const NOTEBOOK := preload("res://scenes/bestiary/field_guide_style.gd")
const WOOD := preload("res://scenes/collection/observation_style.gd")
const TYPE := preload("res://scenes/ui/pixel_typography.gd")
const SPRIG := preload("res://assets/ui/bestiary/field_guide_sprig.png")
const TOPICS := ["出发与路线", "招募与布阵", "战斗与士气", "成长与装备", "营地与旅途", "操作与键位"]
const TOPIC_ICONS := ["mountain", "paw", "sword", "relic", "leaf", "gear"]
const TOPIC_COLORS := [NOTEBOOK.OCHRE, NOTEBOOK.CLAY, NOTEBOOK.SLATE, NOTEBOOK.OCHRE, NOTEBOOK.SAGE, NOTEBOOK.SLATE]
const PAGES := [
	[
		["领队与招募池", "领队决定队伍特色。选入招募池的动物会在商店出现，需用金币购买。点击已选卡牌可退回。"],
		["地图与路线笔记", "左键进入亮起的地点。点图例筛选，再点取消。点羽毛笔后按住左键自由画线，再点羽毛笔或按 Esc 退出。也可直接按住右键画线。保留最近24笔。"],
		["先处理当前房间", "途中可查看地图。完成当前房间的行动或战斗结算后，才能继续前进。"],
		["士气与金币", "初始士气3格，上限7格，归零时远征结束。金币可用于招募、购买经验和旅途服务。"],
	],
	[
		["在战斗商店招募", "悬停查看详情，点击购买。备战和战斗中都能招募、刷新。战斗中买入的动物只进备战席，满席时须能在席上合成。"],
		["刷新与库存", "同费用动物按开局选入张数加权，库存归零才移出。某费用售罄后，概率分给其他费用。升级只影响下次刷新。"],
		["从备战席拖到棋盘", "备战时将动物拖到己方棋盘，数量不能超过人口上限。留在备战席的动物不参战。"],
		["先看射程，再安排位置", "前排保护后排。左键查看射程，右键查看棋子属性、技能和装备。结算时也能右键查看。"],
		["凑齐相同动物会自动升星", "三只同种同星的动物自动合成。二星相当于3只一星，三星相当于9只。"],
		["三星进化", "点击三星伙伴头顶的标记，免费选择一种进化。可以稍后再选，确认后本次远征无法更改。"],
		["送别伙伴", "把伙伴拖到左下角即可送别，三星需确认。也可点按钮再选伙伴。装备退回，金币和库存返还。"],
		["族群加成由上阵动物激活", "悬停族群查看效果和所需伙伴，点击族群可追踪或取消，最多追踪两组。"],
	],
	[
		["自动战斗", "领队技能自动触发。战报可切换统计项目。"],
		["士气加成", "从第4格起，每格使全队生命、攻击、法强、攻速、护甲和魔抗 +3%。"],
		["胜负与士气", "全员存活获胜 +1。战败 -1，敌方全员存活则 -2。首领战败固定 -3。"],
		["重打首领", "士气未归零可免费重打，金币与经验减半。仅首次沿用初战士气。"],
	],
	[
		["经验提升等级与人口", "单击购买一次，双击或连按两次经验键买到下一级。多余经验保留。"],
		["升星与训练作用不同", "营地训练可强化一只已购伙伴，合成升星后保留训练加成。"],
		["从装备席拖给伙伴", "备战和战斗中，可拖给存活伙伴穿戴。拖动装备图标可卸下或转交，右键管理装备。每星可穿1件。"],
		["穿戴与叠加", "基础属性可叠加，同名特效不叠加。全队效果需穿戴者上阵。穿脱不重置冷却、每战次数，也不恢复生命。"],
		["在酒馆合成装备", "两件基础装备加2金合成进阶，两件进阶加4金合成核心。只消耗闲置装备，成品放回材料位置。图鉴可查配方。"],
	],
	[
		["每处营地只能行动一次", "可训练一只已购伙伴，或在篝火旁休息恢复2格士气。士气已满时，篝火改为整备，可获得本幕2次免费刷新。"],
		["酒馆提供旅途服务", "酒馆出售装备和药剂，也可合成装备。花5金选择一项前排或后排战术，持续3战。同一战术不叠加。"],
		["按阵容选择旅途补给", "同名增援可直接合成，同族招募优先补新成员。先看目标和费用，返回重选不扣资源。免费刷新只在本幕有效。"],
		["开战时检查站位", "约定和挑战都有2战机会。开战时满足约定可领7金，挑战还需赢下该战，可领10金。战后在地图或备战时领取，训练桩不计次数。"],
	],
]
const SHORTCUTS := [
	["quick_deploy", "指向棋子上阵"], ["quick_recall", "指向棋子撤回备战席"],
	["quick_sell", "送别指向的伙伴"], ["quick_unequip", "卸下指向动物的全部装备"],
	["refresh_shop", "刷新招募"], ["buy_xp", "购买经验"],
	["start_battle", "开始战斗 / 结算后继续"], ["pause", "暂停 / 返回当前战斗"],
]

var is_open := false
var current_page := 0
var tab_buttons: Array[Button] = []
var key_labels: Dictionary = {}
var panel: PanelContainer
var page_title: Label
var scroll: ScrollContainer
var close_button: Button
var previous_button: Button
var next_button: Button
var title: Label
var backdrop: ColorRect
var _was_paused := false
var _return_focus: Control
var _paper_font: FontVariation

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("journey_handbook")
	_paper_font = FontVariation.new()
	_paper_font.base_font = preload(TYPE.PROPORTIONAL_FONT_PATH)
	_paper_font.spacing_top = -1
	_paper_font.spacing_bottom = -1
	_build()
	get_viewport().size_changed.connect(_resize)
	panel.minimum_size_changed.connect(_resize.call_deferred)
	GameLocale.language_changed.connect(_refresh.unbind(1))
	GameSettings.settings_changed.connect(_refresh)
	_refresh()
	_resize()
	hide()

func open(page := -1, return_focus: Control = null) -> void:
	if not is_open:
		_was_paused = get_tree().paused
		_return_focus = return_focus if is_instance_valid(return_focus) else get_viewport().gui_get_focus_owner()
		is_open = true
		get_tree().paused = true
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()
	show()
	show_page(current_page if page < 0 else page)
	close_button.grab_focus(true)

func close() -> void:
	if not is_open: return
	is_open = false
	hide()
	get_tree().paused = _was_paused
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree() and _return_focus.focus_mode != Control.FOCUS_NONE:
		_return_focus.grab_focus(true)
	closed.emit()

func _exit_tree() -> void:
	if is_open and get_tree():
		get_tree().paused = _was_paused

func _input(event: InputEvent) -> void:
	if not is_open: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			close()

func _build() -> void:
	backdrop = ColorRect.new()
	backdrop.name = "HandbookBackdrop"
	backdrop.color = Color("202a31a8")
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	panel = PanelContainer.new()
	panel.name = "HandbookPaper"
	panel.theme = NOTEBOOK.notebook_theme()
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := NOTEBOOK.sheet(Vector2(5, 14))
	paper.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", paper)
	add_child(panel)
	var folio := HBoxContainer.new()
	folio.add_theme_constant_override("separation", 36)
	panel.add_child(folio)
	var index_page := VBoxContainer.new()
	index_page.name = "HandbookIndex"
	index_page.custom_minimum_size.x = 190
	index_page.add_theme_constant_override("separation", 8)
	folio.add_child(index_page)
	index_page.add_child(_image(NOTEBOOK.icon("book", NOTEBOOK.CLAY, 3), Vector2(44, 38)))
	title = _label("", TYPE.PROPORTIONAL_TITLE_SIZE, true)
	title.custom_minimum_size.y = 53
	index_page.add_child(title)
	index_page.add_child(_divider())
	for index in TOPICS.size():
		var button := _button(TOPICS[index])
		button.icon = NOTEBOOK.icon(TOPIC_ICONS[index], TOPIC_COLORS[index], 2)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("h_separation", 12)
		button.toggle_mode = true
		button.set_meta("ui_sound", &"")
		button.pressed.connect(show_page.bind(index, true))
		index_page.add_child(button)
		tab_buttons.append(button)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	index_page.add_child(spacer)
	index_page.add_child(_image(SPRIG, Vector2(104, 54)))

	var reading_page := VBoxContainer.new()
	reading_page.name = "HandbookPage"
	reading_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reading_page.add_theme_constant_override("separation", 8)
	folio.add_child(reading_page)
	page_title = _label("", TYPE.PROPORTIONAL_TITLE_SIZE)
	page_title.custom_minimum_size.y = 42
	reading_page.add_child(page_title)
	reading_page.add_child(_divider())
	scroll = ScrollContainer.new()
	scroll.name = "PageScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	NOTEBOOK.scrollbar(scroll)
	reading_page.add_child(scroll)
	reading_page.add_child(_divider())
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	reading_page.add_child(actions)
	previous_button = _button("上一页")
	previous_button.icon = NOTEBOOK.icon("back", NOTEBOOK.INK, 1)
	previous_button.set_meta("ui_sound", &"")
	previous_button.pressed.connect(func(): show_page(current_page - 1, true))
	actions.add_child(previous_button)
	close_button = _button("关闭手册")
	close_button.custom_minimum_size.x = 150
	close_button.pressed.connect(close)
	actions.add_child(close_button)
	next_button = _button("下一页")
	next_button.icon = NOTEBOOK.icon("journey_arrow", NOTEBOOK.INK, 1)
	next_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	next_button.set_meta("ui_sound", &"")
	next_button.pressed.connect(func(): show_page(current_page + 1, true))
	actions.add_child(next_button)
	var focus_order: Array[Button] = tab_buttons.duplicate()
	focus_order.append_array([previous_button, close_button, next_button])
	for index in focus_order.size():
		var button := focus_order[index]
		button.focus_next = button.get_path_to(focus_order[(index + 1) % focus_order.size()])
		button.focus_previous = button.get_path_to(focus_order[(index + focus_order.size() - 1) % focus_order.size()])
		button.focus_neighbor_right = button.focus_next
		button.focus_neighbor_bottom = button.focus_next
		button.focus_neighbor_left = button.focus_previous
		button.focus_neighbor_top = button.focus_previous

func _image(texture: Texture2D, dimensions: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = dimensions
	image.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image

func _divider() -> HSeparator:
	var divider := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color("baac90")
	line.thickness = 1
	divider.add_theme_stylebox_override("separator", line)
	return divider

func _label(text: String, font_size := TYPE.PROPORTIONAL_BODY_SIZE, centered := false) -> Label:
	var label := Label.new()
	label.text = GameLocale.text(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _paper_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", NOTEBOOK.INK)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.add_theme_constant_override("line_spacing", 5)
	return label

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = GameLocale.text(text)
	button.custom_minimum_size = Vector2(128, 43)
	WOOD.button(button)
	button.add_theme_font_override("font", _paper_font)
	button.add_theme_font_size_override("font_size", TYPE.PROPORTIONAL_BODY_SIZE)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, NOTEBOOK.INK)
	button.add_theme_constant_override("outline_size", 0)
	return button

func show_page(index: int, user_initiated := false) -> void:
	var page := posmod(index, TOPICS.size())
	if user_initiated and is_open and page != current_page:
		UISounds.play(&"page_turn")
	current_page = page
	page_title.text = GameLocale.text(TOPICS[current_page])
	for i in tab_buttons.size():
		tab_buttons[i].set_pressed_no_signal(i == current_page)
	for child in scroll.get_children():
		scroll.remove_child(child)
		child.queue_free()
	key_labels.clear()
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Five headings on the growth page need one extra line of room at 720p.
	content.add_theme_constant_override("separation", 7 if current_page == 3 else 14)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(margin)
	margin.add_child(content)
	if current_page < PAGES.size():
		for entry: Array in PAGES[current_page]:
			_add_section(content, entry[0], entry[1])
	else:
		_add_shortcuts(content)
	scroll.scroll_vertical = 0
	_resize.call_deferred()

func _add_section(content: VBoxContainer, heading: String, copy: String) -> void:
	var block := HBoxContainer.new()
	block.add_theme_constant_override("separation", 12)
	content.add_child(block)
	var marker := ColorRect.new()
	marker.color = Color("c3a47d")
	marker.custom_minimum_size.x = 2
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(marker)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 3)
	block.add_child(words)
	words.add_child(_label(heading))
	var body := _label(copy)
	body.add_theme_color_override("font_color", NOTEBOOK.MUTED)
	words.add_child(body)

func _add_shortcuts(content: VBoxContainer) -> void:
	var note := _label("双击档案徽章改名，左键可跳过迎客动画。战斗快捷键作用于鼠标指向的动物。")
	note.add_theme_color_override("font_color", NOTEBOOK.MUTED)
	content.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for entry: Array in SHORTCUTS:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.custom_minimum_size.y = 50
		row.add_theme_constant_override("separation", 12)
		grid.add_child(row)
		var keycap := PanelContainer.new()
		keycap.custom_minimum_size.x = 104
		keycap.add_theme_stylebox_override("panel", NOTEBOOK.attribute_card())
		row.add_child(keycap)
		var key := _label(GameSettings.key_text(entry[0]), TYPE.PROPORTIONAL_TITLE_SIZE, true)
		key.autowrap_mode = TextServer.AUTOWRAP_OFF
		keycap.add_child(key)
		key_labels[entry[0]] = key
		row.add_child(_label(entry[1]))

func _refresh() -> void:
	title.text = GameLocale.text("远征手册")
	previous_button.text = GameLocale.text("上一页")
	close_button.text = GameLocale.text("关闭手册")
	next_button.text = GameLocale.text("下一页")
	for index in tab_buttons.size():
		tab_buttons[index].text = GameLocale.text(TOPICS[index])
	show_page(current_page)

func _resize() -> void:
	var available := get_viewport().get_visible_rect().size
	panel.size = Vector2(minf(1048, available.x - 48), minf(620, available.y - 48))
	panel.position = ((available - panel.size) / 2.0).round()
