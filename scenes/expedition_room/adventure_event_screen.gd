extends Control
## The formal roadside-event view. All game decisions live in the service.
const Service = preload("res://custom_nodes/adventure_event_service.gd")
const Frame = preload("res://scenes/expedition_room/adventure_event_frame.gd")
const CampButtons = preload("res://scenes/roster_selector/roster_style.gd")
const Art = preload("res://scenes/expedition_room/tavern_enamel_art.gd")
const Choice = preload("res://scenes/expedition_room/adventure_event_choice.gd")
const RecipePreview = preload("res://scenes/expedition_room/event_recipe_preview.gd")
const SURFACES := preload("res://assets/ui/pixel/storybook_surfaces.png")
const INK := Color("343d43")
const MUTED := Color("667071")
const PALETTES := [Color("9baea7"),Color("c0a784"),Color("aaa5b9")]

var host: Control
var room: Room
var background: TextureRect
var _illustration := Control.new()
var _mount: Panel
var option_panel: Panel
var option_buttons: Dictionary = {}
var continue_button: Button
var _title: Label
var _chapter: Label
var _wallet: Label
var _story: RichTextLabel
var _result: RichTextLabel
var _recipes: RecipePreview
var _choices: GridContainer
var _scroll: ScrollContainer
var _navigation: HBoxContainer
var _choice_heading: Label
var _stage_key := ""
var _primary_count := 0
var _status: Label
var _status_frame: Panel
var _effects: Label
var _frames: Array[Panel] = []
var _loaded_art := ""
var _refreshing := false
var _message := ""
var _message_ok := true

func setup(new_host: Control, data: Room) -> void:
	if room != data:
		_message = ""
		_message_ok = true
	host = new_host
	room = data
	if is_node_ready(): refresh()

func _ready() -> void:
	name = "AdventureEventScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var oak := AtlasTexture.new()
	oak.atlas = SURFACES
	var tile := SURFACES.get_size() * 0.5
	oak.region = Rect2(tile, tile).grow(-3)
	oak.filter_clip = true
	var desk := TextureRect.new()
	desk.texture = oak
	desk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	desk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	desk.self_modulate = Color("c7b6ab")
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mount = _frame("EventIllustrationFrame", Rect2())
	_illustration.name = "Illustration"
	_illustration.clip_contents = true
	_illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_illustration)
	background = TextureRect.new()
	background.name = "EventBackground"
	background.material = preload("res://scenes/expedition_room/storybook_still.tres")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_illustration.add_child(background)
	_build()
	resized.connect(_fit_screen)
	GameLocale.language_changed.connect(func(_language): refresh())
	_fit_screen()
	refresh()

func _fit_screen() -> void:
	var extra := size - Vector2(1280, 720)
	get_node("WalletFrame").position.x = 924.0 + extra.x
	_wallet.position.x = 1142.0 + extra.x
	_effects.size.x = 334.0 + extra.x
	_fit_panels()
	continue_button.position.x = 980.0 + extra.x
	_status_frame.size.x = 510.0 + extra.x
	_status.size.x = _status_frame.size.x - 36.0
	for frame in _frames: frame.queue_redraw()
	# Option cards measure wrapped text from the current scroll width.
	if room: refresh()

func _build() -> void:
	var title_frame := _frame("EventTitleFrame",Rect2(24,7,544,60))
	_chapter = _label(title_frame,"Chapter","",Rect2(19,18,150,24),14,MUTED)
	_title = _label(self,"EventTitle","",Rect2(200,18,340,36),28,INK)
	_title.add_theme_font_override("font",Art.heading_font())
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.mouse_filter = Control.MOUSE_FILTER_PASS
	var wallet_frame := _frame("WalletFrame",Rect2(924,7,332,60))
	_wallet = _label(self,"EventWallet","",Rect2(1142,18,96,34),18,INK)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preload("res://scenes/ui/morale_display.gd").attach(wallet_frame, Rect2(14,10,192,38), true, true)
	_effects = _label(self,"JourneyEffects","",Rect2(578,13,334,48),14,Color("f2efdf"))
	_effects.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effects.max_lines_visible = 2
	_effects.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_effects.add_theme_color_override("font_outline_color",Color("39414b"))
	_effects.add_theme_constant_override("outline_size",4)
	_effects.mouse_filter = Control.MOUSE_FILTER_PASS
	var story_frame := _frame("EventStoryFrame",Rect2(24,404,418,292))
	var chapter_tag := _label(story_frame,"StoryTag","路途见闻",Rect2(24,16,350,24),18,MUTED)
	chapter_tag.add_theme_font_override("font",Art.heading_font())
	_story = RichTextLabel.new()
	_story.name = "EventStory"
	_story.position = Vector2(24,50)
	_story.size = Vector2(370,136)
	_story.add_theme_color_override("default_color",INK)
	_story.add_theme_font_size_override("normal_font_size",18)
	_story.add_theme_constant_override("line_separation",6)
	_story.bbcode_enabled = false
	_story.scroll_active = true
	_story.selection_enabled = true
	story_frame.add_child(_story)
	_result = RichTextLabel.new()
	_result.name = "EventResult"
	_result.position = Vector2(24,190)
	_result.size = Vector2(370,76)
	_result.add_theme_font_size_override("normal_font_size",15)
	_result.add_theme_color_override("default_color",MUTED)
	_result.scroll_active = true
	story_frame.add_child(_result)
	_recipes = RecipePreview.new()
	story_frame.add_child(_recipes)
	option_panel = _frame("EventOptionsFrame",Rect2(454,404,802,292))
	_choice_heading = _label(option_panel,"ChoiceHeading","你的选择",Rect2(20,14,740,28),19,INK)
	_choice_heading.add_theme_font_override("font",Art.heading_font())
	_scroll = ScrollContainer.new()
	_scroll.name = "EventOptionsScroll"
	_scroll.position = Vector2(20,52)
	_scroll.size = Vector2(762,172)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	option_panel.add_child(_scroll)
	_choices = GridContainer.new()
	_choices.name = "EventChoices"
	_choices.columns = 1
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.add_theme_constant_override("h_separation",12)
	_choices.add_theme_constant_override("v_separation",12)
	_scroll.add_child(_choices)
	_navigation = HBoxContainer.new()
	_navigation.name = "ChoiceNavigation"
	_navigation.alignment = BoxContainer.ALIGNMENT_END
	_navigation.add_theme_constant_override("separation",10)
	option_panel.add_child(_navigation)
	continue_button = Button.new()
	continue_button.name = "ContinueJourney"
	continue_button.text = "继续旅程  →"
	continue_button.position = Vector2(980,326)
	continue_button.size = Vector2(276,60)
	continue_button.add_theme_font_override("font",Art.heading_font())
	continue_button.add_theme_font_size_override("font_size",24)
	continue_button.pressed.connect(func(): host.leave_room())
	add_child(continue_button)
	_status_frame = _frame("EventMessageFrame",Rect2(454,326,510,64))
	_status = _label(_status_frame,"EventMessage","",Rect2(18,10,474,40),16,INK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_frame.hide()

func refresh_wallet() -> void:
	if not is_instance_valid(_wallet): return
	_wallet.text = "金币 %d" % PlayerStats.gold

func refresh() -> void:
	if not room or not is_instance_valid(_choices) or _refreshing: return
	_refreshing = true
	var view: Dictionary = Service.view(room)
	var focused := get_viewport().gui_get_focus_owner()
	var focused_id := str(focused.get_meta("choice_id", "")) if is_instance_valid(focused) else ""
	var stage := "%s/%s/%s/%s" % [room.get_instance_id(), room.event_state.get("stage", ""), room.event_state.get("branch", ""), room.event_resolved]
	var same_stage := stage == _stage_key
	_stage_key = stage
	var chapter_index := clampi(room.chapter_index,0,2)
	for panel in _frames: panel.chapter = chapter_index
	CampButtons.button(continue_button, true)
	_title.text = str(view.get("title","路边奇遇"))
	_title.tooltip_text = _title.text
	_chapter.text = "第%d幕 · %s" % [chapter_index+1,["森林","沙漠","墓地"][chapter_index]]
	_story.text = str(view.get("story",""))
	_recipes.reset()
	# The receipt already lists the final result on the right.
	_result.text = "" if room.event_resolved else str(view.get("body",""))
	_result.visible = not _result.text.is_empty()
	var path := str(view.get("art_path","res://assets/environments/events/%s.png" % str(view.get("id",room.event_kind))))
	if path != _loaded_art:
		var texture: Texture2D
		if ResourceLoader.exists(path): texture = load(path)
		elif FileAccess.file_exists(path):
			var decoded := Image.load_from_file(ProjectSettings.globalize_path(path))
			if decoded: texture = ImageTexture.create_from_image(decoded)
		if texture:
			background.texture = texture
			_loaded_art = path
		else:
			background.texture = load("res://assets/environments/scenes/roadside_ruins.png")
	refresh_wallet()
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	option_buttons.clear()
	for child in _navigation.get_children():
		_navigation.remove_child(child)
		child.queue_free()
	var options: Array = view.get("options",[])
	var primary_count := 0
	for option: Dictionary in options:
		if str(option.id) not in ["leave", "cancel"]: primary_count += 1
	_choices.columns = 2 if primary_count >= 2 and option_panel.size.x >= 720 else 1
	_primary_count = primary_count
	for option: Dictionary in options: _add_option(option)
	_navigation.visible = _navigation.get_child_count() > 0
	_choice_heading.text = "本次收获" if room.event_resolved else str(view.heading)
	_fit_panels()
	if options.is_empty() and room.event_resolved: _add_receipt()
	if not same_stage: _scroll.scroll_vertical = 0
	elif option_buttons.has(focused_id) and not option_buttons[focused_id].disabled:
		option_buttons[focused_id].grab_focus.call_deferred()
	continue_button.visible = room.event_resolved
	var effects: Array = []
	if ResourceLoader.exists("res://custom_nodes/adventure_event_runtime.gd"):
		var runtime = load("res://custom_nodes/adventure_event_runtime.gd")
		if runtime.has_method("status_summary"): effects = runtime.status_summary()
	var summaries: Array[String] = []
	for line: String in effects.slice(0,2):
		var parts := line.split(" · ")
		summaries.append(" · ".join(parts.slice(0,2)) if parts.size() > 2 else line)
	_effects.text = "\n".join(summaries)
	_effects.tooltip_text = "\n".join(PackedStringArray(effects))
	show_message(_message,_message_ok)
	_refreshing = false

func _fit_illustration(top: float) -> void:
	if not background.texture: return
	# The three print formats have different amounts of empty foreground.
	# Preserve the reflection, sketches, trainer's paws and the map's destination.
	var aspect := background.texture.get_size().aspect()
	var visible_fraction := 0.83 if aspect > 2.4 else (0.70 if aspect > 1.9 else 0.64)
	match _loaded_art.get_file().get_basename():
		"sts1_duplicator": visible_fraction = 1.0
		"AMALGAMATOR": visible_fraction = 0.68
		"SELF_HELP_BOOK": visible_fraction = 0.78
		"WAR_HISTORIAN_REPY", "UNREST_SITE", "THE_LEGENDS_WERE_TRUE": visible_fraction = 0.90
	var height := roundf(top - 88.0)
	var width := roundf(minf(size.x - 68.0, height * aspect / visible_fraction))
	_illustration.position = Vector2(roundf((size.x - width) * 0.5), 84)
	_illustration.size = Vector2(width, height)
	_mount.position = _illustration.position - Vector2(13, 12)
	_mount.size = _illustration.size + Vector2(26, 24)
	var print_width := maxf(width, height * aspect)
	background.size = Vector2(print_width, print_width / aspect).round()
	background.position = Vector2(roundf((width - background.size.x) * 0.5), 0)

func _fit_panels() -> void:
	# Give larger target lists room for two complete rows while retaining the art.
	var top := (332.0 if _primary_count > 2 else 404.0) + (size.y - 720.0) * 0.55
	_fit_illustration(top)
	option_panel.position.y = top
	option_panel.size = Vector2(size.x - 478, size.y - top - 24)
	var story_frame: Panel = get_node("EventStoryFrame")
	story_frame.position.y = top
	story_frame.size.y = option_panel.size.y
	_story.size.y = story_frame.size.y - (156 if _result.visible else 76)
	_result.position.y = story_frame.size.y - 102
	continue_button.position.y = top - 78
	_status_frame.position.y = top - 78
	for frame in _frames: frame.queue_redraw()
	if not is_instance_valid(_scroll): return
	_choice_heading.size.x = option_panel.size.x - 40
	_scroll.size = Vector2(option_panel.size.x - 40, option_panel.size.y - (116 if _navigation.visible else 72))
	_navigation.position = Vector2(20, option_panel.size.y - 56)
	_navigation.size = Vector2(option_panel.size.x - 40, 38)

func _add_option(option: Dictionary) -> void:
	var id := str(option.get("id", ""))
	var button: Button
	if id in ["leave", "cancel"]:
		button = Button.new()
		button.text = str(option.get("label", id))
		button.custom_minimum_size = Vector2(148, 38)
		button.add_theme_font_size_override("font_size", 16)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.disabled = not bool(option.get("enabled", true))
		CampButtons.button(button)
		_navigation.add_child(button)
	else:
		button = Choice.new()
		button.option = option
		button.chapter = room.chapter_index
		button.accent = PALETTES[clampi(room.chapter_index, 0, 2)]
		button.portrait = option.get("icon") as Texture2D
		_choices.add_child(button)
		button.focus_entered.connect(func(): _scroll.ensure_control_visible(button))
		if option.has("recipes"):
			button.mouse_entered.connect(_preview_materials.bind(button, true))
			button.mouse_exited.connect(_preview_materials.bind(button, false))
			button.focus_entered.connect(_preview_materials.bind(button, true))
			button.focus_exited.connect(_preview_materials.bind(button, false))
	button.name = "Choice_" + id.validate_node_name()
	button.set_meta("choice_id", id)
	button.pressed.connect(func(): host.apply_event_choice(id))
	option_buttons[id] = button

func _preview_materials(button: Button, entering: bool) -> void:
	if _refreshing or not button.is_inside_tree(): return
	if entering:
		_recipes.present(button)
	elif _recipes.active_button == button and not button.has_focus() and not button.is_hovered():
		_recipes.reset()
	else:
		return
	var h: float = _story.get_parent_control().size.y
	_result.visible = not _result.text.is_empty() and (not _recipes.visible or h >= 340)
	_story.size.y = h - (156 if _result.visible else 76)
	if _recipes.visible:
		_recipes.position = Vector2(24, h - _recipes.size.y - (110 if _result.visible else 22))
		_story.size.y = _recipes.position.y - _story.position.y - 4

func _add_receipt() -> void:
	var column := VBoxContainer.new()
	column.name = "EventReceipt"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",14)
	_choices.add_child(column)
	var heading := Label.new()
	heading.text = str(room.event_state.get("receipt_label","这段见闻已记下"))
	heading.add_theme_font_override("font",Art.heading_font())
	heading.add_theme_font_size_override("font_size",24)
	heading.add_theme_color_override("font_color",INK)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(heading)
	var detail := Label.new()
	detail.text = str(room.event_state.get("receipt_detail",room.event_state.get("message","队伍收拾行囊，准备继续前行。")))
	if detail.text.is_empty(): detail.text = "队伍收拾行囊，准备继续前行。"
	detail.add_theme_font_size_override("font_size",18)
	detail.add_theme_color_override("font_color",MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(detail)

func show_message(message: String, ok := true) -> void:
	_message = message
	_message_ok = ok
	if not is_instance_valid(_status): return
	_status.text = message
	_status.add_theme_color_override("font_color",INK if ok else Color("925d4d"))
	_status_frame.visible = not ok and not message.is_empty()
	# Keep the party and interest summary visible while browsing choices.
	if ok and not message.is_empty() and room and room.event_state.get("battle_pending", false):
		_result.text = message

func _frame(node_name: String, bounds: Rect2) -> Panel:
	var panel := Frame.new()
	panel.name = node_name
	panel.position = bounds.position
	panel.size = bounds.size
	add_child(panel)
	_frames.append(panel)
	return panel

func _label(parent: Node,node_name: String,text: String,bounds: Rect2,font_size: int,color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = bounds.position
	label.size = bounds.size
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
