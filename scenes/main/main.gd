extends Control

const RUN_SCENE = preload("res://scenes/run/run.tscn")
const CHARACTER_SELECTOR = preload("res://scenes/character_selector/character_selector.tscn")
const SETTINGS = preload("res://scenes/settings/settings.tscn")
const SLOTS = preload("res://custom_nodes/save_slots.gd")
const EXPEDITION_CONFIRMATION = preload("res://scenes/main/new_expedition_dialog.gd")
const TUTORIAL_CHOICE = preload("res://scenes/main/tutorial_choice_dialog.gd")
const COURSE = preload("res://custom_nodes/tutorial_course_progress.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")
const COLLECTION = preload("res://custom_nodes/animal_collection.gd")
const CAMP = preload("res://scenes/main/camp_menu_style.gd")
const WARMUP := preload("res://scenes/ui/transition_assets.gd")
var footer_separators: Array[ColorRect] = []
var collection_button: Button
var new_run_confirmation: EXPEDITION_CONFIRMATION
var tutorial_choice: TUTORIAL_CHOICE
var pending_tutorial_profile := ""
var pending_start_slot := -1
var course_error: AcceptDialog
var profile_book_press_at := -1
var _menu_paw: TextureRect
var _menu_art_scale := 1.0

@onready var saves_button: Button = $SaveSlotsButton
@onready var start_button = $MenuContainer/StartButton
@onready var continue_button: Button = $MenuContainer/ContinueButton
@onready var settings_button = $MenuContainer/SettingsButton
@onready var exit_button = $MenuContainer/ExitButton



func _ready() -> void:
	get_tree().paused = false
	theme = MapArt.paper_theme()
	var bestiary := Button.new()
	bestiary.name = "BestiaryButton"
	bestiary.text = "棋子图鉴"
	bestiary.pressed.connect(func():
		if not has_node("Bestiary"):
			_add_menu_overlay(preload("res://scenes/bestiary/bestiary.tscn").instantiate()))
	$MenuContainer.add_child(bestiary)
	saves_button.pressed.connect(_open_slots)
	saves_button.gui_input.connect(_profile_entry_input)
	GameLocale.language_changed.connect(func(_language: String): _refresh_save_state())
	Events.profile_changed.connect(_refresh_save_state)
	collection_button = Button.new()
	collection_button.name = "CollectionButton"
	collection_button.text = "伙伴招募"
	collection_button.pressed.connect(func():
		if has_node("AnimalCollection"): return
		var screen := preload("res://scenes/collection/collection_screen.gd").new()
		screen.closed.connect(_refresh_save_state)
		_add_menu_overlay(screen))
	$MenuContainer.add_child(collection_button)
	_style_menu()
	resized.connect(_layout_menu)
	_layout_menu()
	_build_start_confirmation()
	_refresh_save_state()
	WARMUP.request($Background.texture.resource_path)
	UnitStats.PORTRAITS.warm_animals()
	# The first animal is the default field-guide specimen.
	WARMUP.request(UnitStats.get_template("orange_cat").sprite_frames_path)
	preload("res://scenes/character_selector/character_selector.gd").prepare_art()

func _refresh_save_state() -> void:
	var info := SLOTS.summary(SLOTS.selected())
	saves_button.text = info.name if info.occupied else GameLocale.text("空白档案")
	var has_free_search: bool = info.occupied and info.error == OK and int(COLLECTION.status().get("free_searches", 0)) > 0
	collection_button.tooltip_text = GameLocale.text("新档案免费搜寻1次，结果全部加入收藏。\n若有未解锁动物，至少解锁1种。") if has_free_search else ""
	_style_language()
	collection_button.disabled = info.error != OK
	continue_button.disabled = info.saved == null or info.error != OK
	start_button.disabled = info.error != OK
	start_button.text = "新的旅程"
	continue_button.text = "继续旅程"
	start_button.tooltip_text = "继续未完成的新手教学。" if info.occupied and COURSE.needs_course() and not COURSE.needs_choice() else ""
	saves_button.tooltip_text = GameLocale.text("档案读取失败，请重试。") if info.error != OK else ""
	continue_button.tooltip_text = saves_button.tooltip_text if info.error != OK else "暂无进行中的旅程" if continue_button.disabled else ""
	_configure_focus()

func _open_slots() -> void:
	if has_node("SaveSlots") or new_run_confirmation.visible or tutorial_choice.visible or (is_instance_valid(course_error) and course_error.visible): return
	var selector := preload("res://scenes/main/save_slots_panel.gd").new()
	selector.closed.connect(func():
		profile_book_press_at = -1
		_refresh_save_state()
		saves_button.grab_focus()
	)
	selector.profile_renamed.connect(_refresh_save_state)
	_add_menu_overlay(selector)

func _add_menu_overlay(overlay: Node) -> void:
	add_child(overlay)
	$Background.watch_cover(overlay)

func _profile_entry_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var book: Control = saves_button.get_node("BookArtwork")
		profile_book_press_at = Time.get_ticks_msec() if book.get_rect().has_point(event.position) else -1

func _input(event: InputEvent) -> void:
	# The first click opens the shelf immediately. Complete the same emblem's
	# double-click before the shelf's outside-click handler can close it.
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed or not event.double_click: return
	if profile_book_press_at < 0 or Time.get_ticks_msec() - profile_book_press_at > 1000 or not has_node("SaveSlots"): return
	var book: Control = saves_button.get_node("BookArtwork")
	if not book.get_global_rect().has_point(event.position): return
	profile_book_press_at = -1
	get_viewport().set_input_as_handled()
	get_node("SaveSlots")._rename_profile(SLOTS.selected())

func _style_menu() -> void:
	var title: Label = $Title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_override("font", CAMP.font("title"))
	title.add_theme_color_override("font_color", CAMP.INK)
	title.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	title.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
	title.add_theme_constant_override("outline_size", 0)
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 0)
	title.add_child(CAMP.ART.new("title"))
	CAMP.button(start_button, "journey", "", "start")
	CAMP.button(continue_button, "journey", "", "continue")
	CAMP.button(collection_button, "footer", "paw", "recruit")
	CAMP.button($MenuContainer/BestiaryButton, "footer", "book", "bestiary")
	CAMP.button(settings_button, "footer", "gear", "settings")
	CAMP.button(exit_button, "footer", "exit", "exit")
	for index in 3:
		var separator := ColorRect.new()
		separator.name = "FooterSeparator%d" % index
		separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		separator.color = CAMP.INK
		$MenuContainer.add_child(separator)
		footer_separators.append(separator)
	_style_profile_entry()
	_menu_paw = CAMP.ART.new("menu_paw")
	_menu_paw.name = "MenuPaw"
	$MenuContainer.add_child(_menu_paw)
	for entry in [start_button, continue_button]:
		entry.mouse_entered.connect(_point_menu_paw.bind(entry))
		entry.mouse_exited.connect(_leave_menu_option.bind(entry))

func _layout_menu() -> void:
	if not is_instance_valid(_menu_paw): return
	var background: TextureRect = $Background
	var texture_size := background.texture.get_size()
	var cover := maxf(size.x / texture_size.x, size.y / texture_size.y)
	# On tall windows leave space for both animals and extend the open sky.
	var painted_size := (texture_size * cover).ceil()
	painted_size.x = minf(painted_size.x, ceilf(texture_size.x * size.x / 1536.0))
	background.size = painted_size
	# On ultrawide screens the ground occupies more of the viewport. Keep
	# enough sky above the ridge (y=600) for the title and both journey rows.
	var cropped_height := background.size.y - size.y
	var ground_crop := minf(cropped_height * 0.14, background.size.y * 0.035)
	var below_ridge := (texture_size.y - 600.0) * background.size.x / texture_size.x
	ground_crop = maxf(ground_crop, below_ridge - size.y * 0.55)
	background.position = Vector2((size.x - background.size.x) * 0.5, ground_crop - cropped_height).round()
	var unit := minf(size.y / 720.0, size.x / 1280.0)
	var art_scale := minf(size.x / 1586.0, size.y / 900.0)
	_menu_art_scale = art_scale
	var sky_height := background.get_rect().end.y - below_ridge
	$MenuContainer.position = Vector2.ZERO
	$MenuContainer.size = size
	$MenuContainer.scale = Vector2.ONE
	var title: Label = $Title
	var use_art := GameLocale.get_language() == "zh_CN"
	var title_size := Vector2(minf(size.x - 64, 800 * unit), 120 * unit).round()
	var title_pixels := CAMP.PIXELS.native_font_size(roundi((64 if GameLocale.uses_wide_layout() else 96) * unit))
	var title_text := GameLocale.text(title.text)
	while title_pixels > CAMP.PIXELS.FONT_GRID and CAMP.font("title").get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_pixels).x > title_size.x:
		title_pixels = CAMP.PIXELS.smaller_font_size(title_pixels)
	title.add_theme_font_size_override("font_size", title_pixels)
	title.size = title_size
	var center_x := size.x * 0.5
	title.position = Vector2(center_x - title.size.x * 0.5, sky_height * 0.28 - title.size.y * 0.5).round()
	var title_art: TextureRect = title.get_node("ReferenceArtwork")
	title_art.visible = use_art
	title.add_theme_color_override("font_color", Color.TRANSPARENT if use_art else CAMP.INK)
	title_art.place(art_scale, title.size * 0.5)
	var journeys: Array[Button] = [start_button, continue_button]
	var journey_font_size := CAMP.PIXELS.native_font_size(roundi(32 * unit))
	var art_caption_width := roundf(CAMP.ART.JOURNEY_CAPTION_SIZE.x * art_scale)
	var caption_width := art_caption_width
	if not use_art:
		for entry in journeys:
			var width := CAMP.font("journey").get_string_size(GameLocale.text(entry.text), HORIZONTAL_ALIGNMENT_LEFT, -1, journey_font_size).x
			caption_width = maxf(caption_width, ceilf(width))
	var side_gutter := roundf(CAMP.JOURNEY_SIDE_GUTTER * art_scale)
	var hover_caption_width := 2.0 * ceilf(caption_width * CAMP.ART.JOURNEY_HOVER_SCALE * 0.5)
	var row_size := Vector2(hover_caption_width + 2.0 * side_gutter, roundf(72.0 * art_scale))
	var row_x := roundf(center_x - row_size.x * 0.5)
	var title_bottom := title.position.y + (title.size.y + title_art.size.y) * 0.5
	var center_y := (sky_height + title_bottom) * 0.5
	var row_step := roundf(clampf((sky_height - title_bottom) * 0.28, row_size.y + 6.0 * art_scale, 120.0 * art_scale))
	var row_top := roundf(center_y - (row_step + row_size.y) * 0.5)
	for index in journeys.size():
		var row := Rect2(Vector2(row_x, row_top + row_step * index), row_size)
		CAMP.reference_layout(journeys[index], row, journey_font_size, art_scale)
	_layout_footer(unit, art_scale, use_art)
	# When the ultrawide crop brings the hedge into the top left, the
	# nearest clear sky starts just beyond the flag at x=360 in the art.
	var painting_scale := background.size.x / texture_size.x
	var hedge_top := background.position.y + 380.0 * painting_scale
	var profile_x := 24.0 * unit if hedge_top >= 72.0 * unit else background.position.x + 372.0 * painting_scale
	_layout_profile_entry(unit, profile_x)
	_layout_menu_paw()

func _layout_footer(unit: float, art_scale: float, use_art: bool) -> void:
	var footer: Array[Button] = [collection_button, $MenuContainer/BestiaryButton, settings_button, exit_button]
	var footer_font_size := CAMP.PIXELS.native_font_size(roundi(32 * unit))
	var widths: Array[float] = []
	var gap := roundf(80.0 * art_scale if use_art else 40.0 * unit)
	var total := 0.0
	while true:
		widths.clear()
		total = gap * (footer.size() - 1)
		for entry in footer:
			var width: float
			if use_art:
				var artwork: TextureRect = entry.get_node("ReferenceArtwork")
				width = roundf((artwork.texture.get_width() + 56.0) * art_scale)
			else:
				width = ceilf(CAMP.font("footer").get_string_size(GameLocale.text(entry.text), HORIZONTAL_ALIGNMENT_LEFT, -1, footer_font_size).x) + 80
			widths.append(width)
			total += width
		if use_art or total <= size.x - 48 or footer_font_size <= CAMP.PIXELS.FONT_GRID: break
		footer_font_size = CAMP.PIXELS.smaller_font_size(footer_font_size)
	var cursor := (size.x - total) * 0.5
	var center_y := size.y - 50.0 * art_scale
	var height := roundf(72.0 * art_scale)
	for index in footer.size():
		var rect := Rect2(cursor, center_y - height * 0.5, widths[index], height)
		CAMP.reference_layout(footer[index], rect, footer_font_size, art_scale)
		cursor += widths[index]
		if index < footer_separators.size():
			var separator := footer_separators[index]
			separator.size = Vector2(maxf(2, roundf(4 * art_scale)), roundf(40 * art_scale))
			separator.position = (Vector2(cursor + gap * 0.5, center_y) - separator.size * 0.5).round()
			cursor += gap

func _point_menu_paw(entry: Button) -> void:
	_menu_paw.set_button(entry)
	_layout_menu_paw()

func _leave_menu_option(entry: Button) -> void:
	if _menu_paw.button == entry: _point_menu_paw(null)

func _layout_menu_paw() -> void:
	var entry: Button = _menu_paw.button
	if entry == null or entry.disabled:
		_menu_paw.hide()
		return
	var scale_factor := _menu_art_scale
	var left := entry.position.x + roundf(CAMP.JOURNEY_SIDE_GUTTER * scale_factor)
	var center_y := entry.get_rect().get_center().y
	var gap := CAMP.JOURNEY_PAW_GAP * scale_factor
	var half_width := roundf(CAMP.ART.REGIONS["menu_paw"].size.x * scale_factor) * 0.5
	_menu_paw.place(scale_factor, Vector2(left - gap - half_width, center_y))
	_menu_paw.show()

func _style_language() -> void:
	# Compact navigation caption; full recruitment copy remains in its panel.
	collection_button.text = "招募" if GameLocale.uses_wide_layout() else "伙伴招募"
	_layout_menu()

func _style_profile_entry() -> void:
	CAMP.button(saves_button, "profile", "paw")
	saves_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	saves_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Existing profile double-click handling targets this emblem hitbox.
	var emblem := Control.new()
	emblem.name = "BookArtwork"
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	saves_button.add_child(emblem)
	emblem.add_child(CAMP.ART.new("profile", saves_button))
	saves_button.icon = null

func _layout_profile_entry(unit: float, profile_x: float) -> void:
	if not saves_button.has_node("BookArtwork"): return
	var pixels := CAMP.PIXELS.native_font_size(roundi(32 * unit))
	var art_scale := _menu_art_scale
	var profile_inset := 12 + roundf(55 * art_scale) + 12 * unit
	var width := CAMP.font("profile").get_string_size(saves_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + profile_inset + 16
	while width > 320 * unit and pixels > CAMP.PIXELS.FONT_GRID:
		pixels = CAMP.PIXELS.smaller_font_size(pixels)
		width = CAMP.font("profile").get_string_size(saves_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + profile_inset + 16
	width = clampf(width, 96, 320 * unit)
	CAMP.layout(saves_button, Rect2(profile_x, 16 * unit, width, 50 * unit), pixels)
	var emblem: Control = saves_button.get_node("BookArtwork")
	emblem.size = (Vector2(55, 49) * art_scale).round()
	emblem.position = Vector2(12, (saves_button.size.y - emblem.size.y) * 0.5).round()
	emblem.get_node("ReferenceArtwork").place(art_scale, emblem.size * 0.5)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		saves_button.get_theme_stylebox(state).content_margin_left = profile_inset

func _configure_focus() -> void:
	var order: Array[Button] = [saves_button, start_button, continue_button, collection_button, $MenuContainer/BestiaryButton, settings_button, exit_button]
	var enabled: Array[Button] = []
	for button in order:
		if not button.disabled: enabled.append(button)
	for index in enabled.size():
		var button := enabled[index]
		button.focus_next = button.get_path_to(enabled[(index + 1) % enabled.size()])
		button.focus_previous = button.get_path_to(enabled[posmod(index - 1, enabled.size())])
		button.focus_neighbor_top = button.focus_previous
		button.focus_neighbor_bottom = button.focus_next
	var footer: Array[Button] = [collection_button, $MenuContainer/BestiaryButton, settings_button, exit_button]
	var first_journey: Button = saves_button if start_button.disabled else start_button
	var last_journey := first_journey
	if not continue_button.disabled: last_journey = continue_button
	for index in footer.size():
		footer[index].focus_neighbor_left = footer[index].get_path_to(footer[posmod(index - 1, footer.size())])
		footer[index].focus_neighbor_right = footer[index].get_path_to(footer[(index + 1) % footer.size()])
		footer[index].focus_neighbor_top = footer[index].get_path_to(last_journey)
		footer[index].focus_neighbor_bottom = footer[index].get_path_to(first_journey)

func _on_start_button_pressed():
	if new_run_confirmation.visible or tutorial_choice.visible or (is_instance_valid(course_error) and course_error.visible): return
	var info := SLOTS.summary(SLOTS.selected())
	if info.error != OK:
		_refresh_save_state()
		return
	if not info.occupied or COURSE.needs_course():
		_start_selected_slot(info)
	elif info.pending_settlement:
		_on_continue_button_pressed()
	elif info.has_run:
		pending_start_slot = SLOTS.selected()
		new_run_confirmation.show_for_profile(info.name)
	else:
		_start_selected_slot(info)

func _build_start_confirmation() -> void:
	var shade := ColorRect.new()
	shade.name = "NewExpeditionShade"
	shade.color = Color("20362bb3")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.hide()
	_add_menu_overlay(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	new_run_confirmation = EXPEDITION_CONFIRMATION.new()
	new_run_confirmation.name = "ConfirmNewExpedition"
	new_run_confirmation.confirmed.connect(_confirm_new_run)
	new_run_confirmation.canceled.connect(func():
		pending_start_slot = -1
		start_button.grab_focus(true)
	)
	add_child(new_run_confirmation)
	tutorial_choice = TUTORIAL_CHOICE.new()
	tutorial_choice.name = "TutorialChoice"
	tutorial_choice.choice_selected.connect(_on_tutorial_choice_selected)
	tutorial_choice.canceled.connect(func():
		pending_tutorial_profile = ""
		start_button.grab_focus(true)
	)
	add_child(tutorial_choice)
	var update_shade := func():
		shade.color = Color("243b3096") if new_run_confirmation.visible else Color("20362bb3")
		shade.visible = new_run_confirmation.visible or tutorial_choice.visible
	new_run_confirmation.visibility_changed.connect(update_shade)
	tutorial_choice.visibility_changed.connect(update_shade)

func _on_tutorial_choice_selected(enabled: bool) -> void:
	if not tutorial_choice.visible: return
	if pending_tutorial_profile != PROGRESSION.profile_path:
		tutorial_choice.hide()
		pending_tutorial_profile = ""
		_refresh_save_state()
		return
	if PROGRESSION.choose_journey_guide(enabled) != OK:
		tutorial_choice.show_save_error()
		return
	tutorial_choice.hide()
	pending_tutorial_profile = ""
	# Finish the popup's input dispatch before removing its viewport with the scene.
	_start_selected_slot.call_deferred()

func _confirm_new_run() -> void:
	var confirmed_slot := pending_start_slot
	pending_start_slot = -1
	new_run_confirmation.hide()
	if confirmed_slot != SLOTS.selected(): return
	_start_selected_slot()

func _start_selected_slot(info: Dictionary = {}) -> void:
	if info.is_empty(): info = SLOTS.summary(SLOTS.selected())
	if info.error != OK:
		_refresh_save_state()
		return
	if not info.occupied:
		_open_slots()
		var selector := get_node("SaveSlots")
		selector.profile_created.connect(_start_selected_slot, CONNECT_ONE_SHOT)
		selector.creation_canceled.connect(func():
			if selector.profile_created.is_connected(_start_selected_slot):
				selector.profile_created.disconnect(_start_selected_slot)
		, CONNECT_ONE_SHOT)
		selector._create_profile()
		return
	if SLOTS.create_profile(SLOTS.selected()) != OK:
		_open_slots()
		get_node("SaveSlots").status.text = "档案创建失败，请重试。"
		return
	if COURSE.needs_choice():
		pending_tutorial_profile = PROGRESSION.profile_path
		tutorial_choice.show_choice()
		return
	if COURSE.needs_course():
		if COURSE.begin() != OK:
			_show_course_error()
			return
		get_tree().set_meta("tutorial_course_entry", true)
		get_tree().change_scene_to_packed(RUN_SCENE)
		return
	if info.pending_settlement:
		_on_continue_button_pressed()
		return
	get_tree().remove_meta("tutorial_course_entry")
	get_tree().change_scene_to_packed(CHARACTER_SELECTOR)

func _show_course_error() -> void:
	if not is_instance_valid(course_error):
		course_error = AcceptDialog.new()
		course_error.name = "CourseSaveError"
		course_error.title = "保存失败"
		course_error.dialog_text = "引导进度保存失败，请重试。"
		course_error.confirmed.connect(func(): start_button.grab_focus(true))
		_add_menu_overlay(course_error)
	course_error.popup_centered(Vector2i(440, 160))

func _on_settings_button_pressed():
	get_tree().change_scene_to_packed(SETTINGS)

func _on_exit_button_pressed():
	get_tree().quit()

func _on_continue_button_pressed() -> void:
	var info := SLOTS.summary(SLOTS.selected())
	if info.saved == null or info.error != OK:
		_refresh_save_state()
		return
	PlayerStats.current_type = PlayerStats.Type.CONTINUED_RUN
	get_tree().remove_meta("tutorial_course_entry")
	get_tree().change_scene_to_packed(RUN_SCENE)
