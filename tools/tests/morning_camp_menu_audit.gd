extends SceneTree
## Drives only production scenes. Requires isolated APPDATA and Dummy audio.
var output := "res://artifacts/main_menu_reference_art_20261115/qa"
var failures: Array[String] = []
var checks: Array[String] = []
var screens: Array[Dictionary] = []
var slots: Script

func _initialize() -> void:
	var output_override := OS.get_environment("CAMP_MENU_AUDIT_OUTPUT")
	if not output_override.is_empty(): output = output_override
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("main_menu_reference_art_20261115/qa_appdata"):
		push_error("Refusing to run outside isolated menu QA data")
		quit(90)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	root.get_node("GameSettings").values.reduce_motion = true
	slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://camp_audit_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	_check(slots.create_profile(0, "营地验收") == OK, "isolated profile created")
	slots.select(0)
	load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false)
	await _main()
	_check(current_scene.continue_button.disabled, "continue disabled without expedition")
	if DisplayServer.get_name() != "headless":
		await _hover_states()
		if "--hover-only" in OS.get_cmdline_user_args():
			_finish()
			return
	for dimensions in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 820)]:
		root.size = dimensions
		await _settle()
		_inspect_menu(str(dimensions))
		await _capture("main_%dx%d" % [dimensions.x, dimensions.y])
		if dimensions == Vector2i(1280, 800) and DisplayServer.get_name() != "headless":
			await _move(current_scene.start_button.get_global_rect().get_center())
			await _capture("reference_layout_hover")
			await _move(current_scene.continue_button.get_global_rect().get_center())
			await _capture("reference_layout_continue_hover")
			await _move(Vector2(1230, 100))
	root.size = Vector2i(1280, 720)
	var locale := root.get_node("GameLocale")
	for code: String in locale.LANGUAGES:
		if code == "zh_CN": continue
		locale.set_language(code)
		await _settle()
		_inspect_menu(code)
		await _capture("main_english" if code == "en" else "main_" + code)
	locale.set_language("zh_CN")
	_check(slots.rename_profile(0, "晨光远征伙伴共同向山出发") == OK, "maximum length profile name saved")
	current_scene._refresh_save_state()
	await _settle()
	_inspect_menu("long profile")
	await _capture("main_long_profile")
	slots.rename_profile(0, "营地验收")
	current_scene._refresh_save_state()
	var first: Button = current_scene.start_button
	var first_rect := first.get_global_rect()
	var border_probe := Vector2i(first_rect.get_center().x, first_rect.position.y - 2.0)
	var idle: Image
	if DisplayServer.get_name() != "headless": idle = await _frame()
	first.grab_focus()
	if idle != null:
		var focused: Image = await _frame()
		_check(_color_delta(idle.get_pixelv(border_probe), focused.get_pixelv(border_probe)) < 0.03, "programmatic focus draws no journey outline")
	await _action("ui_focus_next")
	_check(root.gui_get_focus_owner() == current_scene.collection_button, "Tab skips disabled Continue")
	_check_paw()
	await _action("ui_up")
	_check(root.gui_get_focus_owner() == first, "up from footer skips disabled Continue")
	await _capture("main_keyboard_focus")
	if "--layout-only" in OS.get_cmdline_user_args():
		_finish()
		return
	# The profile emblem still owns the established double-click rename gesture.
	var emblem: Control = current_scene.saves_button.get_node("BookArtwork")
	var emblem_point := emblem.get_global_rect().get_center()
	await _click_at(emblem_point)
	_check(current_scene.has_node("SaveSlots"), "profile click opens shelf")
	await _click_at(emblem_point, true)
	var shelf = current_scene.get_node("SaveSlots")
	_check(shelf.name_dialog.visible, "emblem double click opens rename")
	shelf.name_dialog.hide()
	shelf.name_dialog.canceled.emit()
	shelf.back_button.pressed.emit()
	await _settle()
	var profile: Button = current_scene.saves_button
	_check(not current_scene.has_node("SaveSlots"), "return closes save slots")
	_check(root.gui_get_focus_owner() == profile, "return restores profile keyboard focus")
	_check(profile.get_theme_stylebox("focus") is StyleBoxEmpty, "profile focus draws no outline on return")
	_check(profile.get_theme_color("font_focus_color") != profile.get_theme_color("font_color"), "profile focus changes the caption color")
	_check(profile.get_theme_color("icon_focus_color") != profile.get_theme_color("icon_normal_color"), "profile focus changes the paw color")
	await _click(current_scene.collection_button)
	_check(current_scene.has_node("AnimalCollection"), "recruitment opens formal collection")
	await _capture("recruitment")
	current_scene.get_node("AnimalCollection")._close()
	await _settle()
	await _click(current_scene.get_node("MenuContainer/BestiaryButton"))
	_check(current_scene.has_node("Bestiary"), "bestiary opens")
	await _capture("bestiary")
	current_scene.get_node("Bestiary")._close()
	await _settle()
	await _click(current_scene.settings_button)
	_check(current_scene.scene_file_path == "res://scenes/settings/settings.tscn", "settings opens")
	current_scene.back_button.pressed.emit()
	await _settle()
	_check(current_scene.scene_file_path == "res://scenes/main/main.tscn", "settings returns to the main menu")
	await _click(current_scene.start_button)
	_check(current_scene.scene_file_path == "res://scenes/character_selector/character_selector.tscn", "new journey reaches character selector")
	await _capture("character_selector")
	current_scene.start_button.pressed.emit()
	await _settle()
	current_scene.get_node("RosterSelector").start_button.pressed.emit()
	await _settle()
	_check(current_scene.scene_file_path == "res://scenes/run/run.tscn", "formal roster starts expedition")
	var run = current_scene
	if is_instance_valid(run._blessing_layer):
		var picker = run._blessing_layer.get_child(0)
		picker.select_blessing(str(picker.offers[0].id))
		picker.confirm_button.pressed.emit()
	await _settle()
	await _capture("map")
	var ink = run.map.route_ink
	for x in [360, 410]:
		ink._add_point(Vector2(x, 250))
		ink._add_point(Vector2(x, 335))
		ink._finish_stroke()
	_check(run.map.export_annotations().get("local", []).size() == 2, "map records both strokes")
	run.map.hud.ink_undo_button.pressed.emit()
	var marks: Dictionary = run.map.export_annotations()
	_check(marks.get("local", []).size() == 1, "undo keeps the first stroke")
	run.map.hud.ink_clear_button.pressed.emit()
	_check(run.map.export_annotations().is_empty(), "clear removes the remaining stroke")
	run.map.import_annotations(marks)
	var available: Array = run.map.rooms.get_children().filter(func(room): return room.available)
	_check(not available.is_empty(), "map offers a room")
	if not available.is_empty():
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		available[0]._on_input_event(root, click, 0)
		await _settle()
		_check(run.map.last_room == available[0].room and not run.map.visible, "a single click enters the chosen room")
		await _capture("first_room")
	run.pause_menu._pause()
	run.pause_menu.save_and_quit_button.pressed.emit()
	await _settle()
	_check(current_scene.scene_file_path == "res://scenes/main/main.tscn", "save and quit returns to new main menu")
	_check(not current_scene.continue_button.disabled, "saved expedition enables continue")
	current_scene.collection_button.grab_focus()
	await _action("ui_up")
	_check(root.gui_get_focus_owner() == current_scene.continue_button, "up from footer reaches available Continue")
	current_scene.continue_button.release_focus()
	await _capture("main_with_save")
	await _check_new_expedition_return()
	if DisplayServer.get_name() != "headless": await _check_hover(current_scene.continue_button, "continue_enabled")
	await _click(current_scene.continue_button)
	_check(current_scene.scene_file_path == "res://scenes/run/run.tscn", "continue loads saved expedition")
	await _settle()
	_check(current_scene.map.export_annotations() == marks, "continue restores the route drawing")
	current_scene.pause_menu._pause()
	current_scene.pause_menu.save_and_quit_button.pressed.emit()
	await _settle()
	_check(current_scene.exit_button.pressed.is_connected(current_scene._on_exit_button_pressed), "exit retains quit action")
	_finish()

func _check_new_expedition_return() -> void:
	var path: String = slots.current_path()
	var saved_hash := FileAccess.get_sha256(path)
	var start: Button = current_scene.start_button
	var dialog: AcceptDialog = current_scene.new_run_confirmation
	await _click(start)
	_check(dialog.visible, "new journey asks before replacing an unfinished expedition")
	if not dialog.visible: return
	await _capture("new_expedition")
	_check(dialog.return_button.has_focus(), "return is the default action in the confirmation")
	var left: Rect2 = dialog.return_button.get_global_rect()
	var right: Rect2 = dialog.new_game_button.get_global_rect()
	_check(left.end.x < right.position.x and absf((left.position.x + right.end.x) * 0.5 - dialog.size.x * 0.5) <= 1.0, "confirmation actions are centered and separated")
	var profile: Label = dialog.profile_name
	var display_name := profile.text
	profile.text = "晨光远征伙伴共同向山出发"
	root.get_node("GameLocale").set_language("en")
	await _capture("new_expedition_english")
	for label: Label in [profile, dialog.content.get_node("Heading"), dialog.content.get_node("ReplacementNotice/WarningText")]:
		_check(label.get_line_count() > 0 and label.get_visible_line_count() == label.get_line_count(), "confirmation text fits its paper area")
	profile.text = display_name
	root.get_node("GameLocale").set_language("zh_CN")
	await _settle()
	dialog.return_button.pressed.emit()
	await _settle()
	_check(not dialog.visible and not current_scene.get_node("NewExpeditionShade").visible, "return dismisses both the dialog and its shade")
	_check(start.has_focus() and not start.disabled, "return restores keyboard access to New Journey")
	_check(FileAccess.get_sha256(path) == saved_hash, "cancel leaves the unfinished expedition intact")
	if DisplayServer.get_name() != "headless":
		await _move(Vector2(1230, 100))
		var artwork := start.get_node("ReferenceArtwork") as TextureRect
		_check((artwork.material as ShaderMaterial).get_shader_parameter("ink") == Color("2f3b3d"), "New Journey returns to its resting ink after cancel")
		await _capture("new_expedition_return")

	await _click(start)
	if not dialog.visible:
		_check(false, "the confirmation can be reopened")
		return
	dialog.new_game_button.pressed.emit()
	await _settle()
	var reached_selector := current_scene.scene_file_path == "res://scenes/character_selector/character_selector.tscn"
	_check(reached_selector, "confirm goes to the character selector")
	_check(FileAccess.get_sha256(path) == saved_hash, "opening the selector does not replace the save")
	if not reached_selector: return
	current_scene.back_button.pressed.emit()
	await _settle()
	_check(current_scene.scene_file_path == "res://scenes/main/main.tscn", "return from the character selector reaches the main menu")
	_check(not current_scene.start_button.disabled and FileAccess.get_sha256(path) == saved_hash, "return from the selector leaves New Journey available and the save intact")

func _main() -> void:
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await _settle()

func _settle() -> void:
	for index in 16: await process_frame

func _inspect_menu(label: String) -> void:
	var menu = current_scene
	_check(not menu.has_node("HangingRopes") and not menu.has_node("ExpeditionCrest"), label + ": old decoration absent")
	_check(not menu.collection_button.has_node("CoinBadge"), label + ": recruitment cost badge absent")
	var bounds := Rect2(Vector2.ZERO, menu.size)
	var backdrop: TextureRect = menu.get_node("Background")
	_check(backdrop.texture.resource_path.ends_with("pixel_gouache_trail_background.png"), label + ": pixel and gouache trail background bound")
	_check(backdrop.get_global_rect().encloses(bounds), label + ": background covers the window")
	var controls: Array[Control] = [menu.saves_button, menu.get_node("Title"), menu.start_button, menu.continue_button, menu.collection_button, menu.get_node("MenuContainer/BestiaryButton"), menu.settings_button, menu.exit_button]
	_check(menu.get_node("MenuContainer").find_children("*", "Button", false, false).size() == 6, label + ": two journey actions and four footer buttons")
	for control in controls:
		_check(bounds.encloses(control.get_global_rect()), label + ": visible bounds " + str(control.name))
		var pixels := control.get_theme_font_size("font_size")
		_check(pixels >= 16 and pixels % 16 == 0, label + ": native font " + str(control.name))
		var available := control.size
		if control is Button:
			available -= control.get_theme_stylebox("normal").get_minimum_size()
			if control.icon: available.x -= control.icon.get_width() + control.get_theme_constant("h_separation")
		var caption: String = control.text if control.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED else root.get_node("GameLocale").text(control.text)
		var face := control.get_theme_font("font")
		var artwork := control.get_node_or_null("ReferenceArtwork")
		var native_caption := control.get_node_or_null("ReferenceArtwork/TranslatedCaption") as Label
		if native_caption != null and native_caption.is_visible_in_tree():
			_check(control.get_global_rect().encloses(native_caption.get_global_rect()), label + ": translated text fits its journey row")
			_check(control.get_theme_color("font_color").a == 0, label + ": translated journey text draws once")
		elif artwork != null and artwork.visible:
			_check(bounds.encloses(artwork.get_global_rect()), label + ": reference art on screen " + str(control.name))
			_check(control.get_global_rect().encloses(artwork.get_global_rect()), label + ": reference art fits control " + str(control.name))
			_check(not control.text.is_empty(), label + ": logical caption retained " + str(control.name))
			_check(control.get_theme_color("font_color").a == 0, label + ": native glyphs do not double draw " + str(control.name))
		elif control != menu.saves_button:
			_check(face.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x <= available.x + 1, label + ": caption width " + str(control.name))
		if artwork == null or not artwork.visible:
			_check(face.get_height(pixels) <= available.y + 1, label + ": caption height " + str(control.name))
	var rows: Array[Button] = [menu.start_button, menu.continue_button]
	var first_row := rows[0]
	var first_art: TextureRect = first_row.get_node("ReferenceArtwork")
	for row in rows:
		_check(row.position.x == first_row.position.x and row.size == first_row.size, label + ": journey rows have a common left edge and size")
		var artwork: TextureRect = row.get_node("ReferenceArtwork")
		_check(absf(artwork.get_global_rect().get_center().x - bounds.get_center().x) <= 1.0, label + ": journey caption centered on the screen")
		if root.get_node("GameLocale").get_language() == "zh_CN":
			_check(artwork.get_rect() == first_art.get_rect(), label + ": journey artwork aligns at the same size")
		else:
			_check(row.get_theme_font_size("font_size") == first_row.get_theme_font_size("font_size"), label + ": translated journey captions share font size")
	_check(first_row.get_global_rect().end.y < rows[1].get_global_rect().position.y, label + ": journey click targets are separated")
	var title: Control = menu.get_node("Title")
	var title_art: TextureRect = title.get_node("ReferenceArtwork")
	var title_caption: Control = title_art if title_art.visible else title
	_check(absf(title_caption.get_global_rect().get_center().x - bounds.get_center().x) <= 1.0, label + ": title centered on the screen")
	var footer: Array = [menu.collection_button, menu.get_node("MenuContainer/BestiaryButton"), menu.settings_button, menu.exit_button]
	if root.get_node("GameLocale").get_language() != "zh_CN":
		var footer_size: int = footer[0].get_theme_font_size("font_size")
		for entry in footer:
			_check(entry.get_theme_font_size("font_size") == footer_size, label + ": sibling footer type size " + str(entry.name))
	for index in footer.size() - 1:
		_check(not footer[index].get_global_rect().intersects(footer[index + 1].get_global_rect()), label + ": footer targets separated")

func _hover_states() -> void:
	await _move(Vector2(1230, 100))
	_check_paw()
	await _capture("rest")
	var entries: Array = [current_scene.start_button, current_scene.collection_button, current_scene.get_node("MenuContainer/BestiaryButton"), current_scene.settings_button, current_scene.exit_button, current_scene.saves_button]
	for entry: Button in entries:
		await _check_hover(entry, str(entry.name))
	var disabled: Button = current_scene.continue_button
	var rest: Image = await _frame()
	_check_caption_ink(disabled, rest, Color("2f3b3d"))
	var paw := current_scene.get_node_or_null("MenuContainer/MenuPaw") as TextureRect
	await _move(current_scene.start_button.get_global_rect().get_center())
	var start_paw_probe := Vector2i.ZERO
	if paw != null:
		var rect := paw.get_global_rect()
		start_paw_probe = Vector2i(rect.position + rect.size * Vector2(0.5, 0.7))
	var paw_column := paw.position.x if paw != null else 0.0
	var disabled_caption: Control = disabled.get_node("ReferenceArtwork")
	var disabled_rest := disabled_caption.get_global_rect()
	await _move(disabled.get_global_rect().get_center())
	_check_paw(disabled)
	_check_caption_growth(disabled, disabled_rest)
	var hovered: Image = await _frame()
	_check_caption_ink(disabled, hovered, Color("b23f1f"))
	var probe := disabled.get_global_rect().position + Vector2(12, 10)
	_check(_color_delta(rest.get_pixelv(probe), hovered.get_pixelv(probe)) < 0.03, "disabled Continue has no hover fill")
	if paw != null:
		_check(paw.position.x == paw_column, "Continue paw aligns with New Journey paw")
		_check(_color_delta(rest.get_pixelv(start_paw_probe), hovered.get_pixelv(start_paw_probe)) < 0.03, "moving to Continue clears the previous row's paw")
	await _capture("hover_continue_disabled")
	await _move(current_scene.settings_button.get_global_rect().get_center())
	_check_paw()
	await _move(Vector2(1230, 100))
	_check_paw()

func _check_paw(entry: Button = null) -> void:
	var paw := current_scene.get_node_or_null("MenuContainer/MenuPaw") as TextureRect
	_check(paw != null, "movable paw exists")
	if paw == null: return
	if entry == null:
		_check(not paw.visible, "movable paw is hidden outside the journey choices")
		return
	var label := str(entry.name)
	var entry_rect := entry.get_global_rect()
	var artwork := entry.get_node("ReferenceArtwork") as TextureRect
	var caption_left := artwork.get_global_rect().position.x if artwork.visible else entry_rect.position.x + entry.get_theme_stylebox("normal").get_content_margin(SIDE_LEFT)
	var paw_rect := paw.get_global_rect()
	var gap := caption_left - paw_rect.end.x
	_check(paw.visible and gap >= 0.0 and entry_rect.encloses(paw_rect) and absf(paw_rect.get_center().y - entry_rect.get_center().y) <= 4.0, label + ": paw appears beside the hovered caption")

func _check_caption_growth(entry: Button, rest: Rect2) -> void:
	var caption: Control = entry.get_node("ReferenceArtwork")
	var hovered := caption.get_global_rect()
	_check(hovered.size.x > rest.size.x and hovered.size.y > rest.size.y, str(entry.name) + ": hover enlarges the caption")
	_check(hovered.get_center().distance_to(rest.get_center()) < 0.5, str(entry.name) + ": enlarged caption stays centered")
	_check(entry.get_global_rect().encloses(hovered), str(entry.name) + ": enlarged caption fits the click target")

func _check_caption_ink(entry: Button, frame: Image, ink: Color) -> void:
	var caption: Control = entry.get_node("ReferenceArtwork")
	var area := Rect2i(caption.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
	var label := "%s: rendered caption uses #%s" % [entry.name, ink.to_html(false)]
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if _color_delta(frame.get_pixel(x, y), ink) < 0.03:
				_check(true, label)
				return
	_check(false, label)

func _check_hover(entry: Button, label: String) -> void:
	await _move(Vector2(1230, 100))
	entry.release_focus()
	var probe := entry.get_global_rect().position + Vector2(12, 10)
	var journey_row: bool = entry in [current_scene.start_button, current_scene.continue_button]
	var caption := entry.get_node_or_null("ReferenceArtwork") as Control
	var rest_caption := caption.get_global_rect() if journey_row else Rect2()
	var rest: Image = await _frame()
	if journey_row: _check_caption_ink(entry, rest, Color("2f3b3d"))
	entry.hide()
	var plate: Image = await _frame()
	entry.show()
	await _settle()
	_check(_color_delta(rest.get_pixelv(probe), plate.get_pixelv(probe)) < 0.03, label + ": resting background transparent")
	await _move(entry.get_global_rect().get_center())
	var hover: Image = await _frame()
	_check(entry.get_draw_mode() == BaseButton.DRAW_HOVER, label + ": actual pointer enters button")
	_check_paw(entry if journey_row else null)
	var hover_delta := _color_delta(rest.get_pixelv(probe), hover.get_pixelv(probe))
	if journey_row:
		_check_caption_growth(entry, rest_caption)
		_check_caption_ink(entry, hover, Color("b23f1f"))
		_check(hover_delta < 0.03, label + ": hover background stays transparent")
	else:
		# Sample the top of the plate across its width. A single bright grain in
		# the scenery can happen to match the hover fill even when it is visible.
		var fill_delta := 0.0
		for index in 5:
			var sample := probe + Vector2(roundf((entry.size.x - 24.0) * index / 4.0), -4.0)
			fill_delta += _color_delta(rest.get_pixelv(sample), hover.get_pixelv(sample))
		_check(fill_delta / 5.0 > 0.25, label + ": visible hover fill")
	await _capture("hover_" + label)
	var press := InputEventMouseButton.new()
	press.position = entry.get_global_rect().get_center()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	root.push_input(press, true)
	var held: Image = await _frame()
	_check(entry.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED], label + ": actual pointer press")
	var press_delta := _color_delta(hover.get_pixelv(probe), held.get_pixelv(probe))
	if journey_row:
		_check(press_delta < 0.03, label + ": pressing uses no background fill")
	else:
		_check(press_delta > 0.05, label + ": press feedback differs from hover")
	if label in ["StartButton", "CollectionButton"]: await _capture("pressed_" + label)
	await _move(Vector2(1230, 100))
	var release := InputEventMouseButton.new()
	release.position = Vector2(1230, 100)
	release.button_index = MOUSE_BUTTON_LEFT
	root.push_input(release, true)
	entry.release_focus()
	var left: Image = await _frame()
	_check(_color_delta(rest.get_pixelv(probe), left.get_pixelv(probe)) < 0.03, label + ": leave clears hover fill")
	if journey_row:
		_check(caption.get_global_rect() == rest_caption, label + ": leaving restores the resting caption size")
		_check_caption_ink(entry, left, Color("2f3b3d"))
	_check_paw()

func _frame() -> Image:
	await _settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)
	await _settle()

func _color_delta(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

func _action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event, true)
	event = InputEventAction.new()
	event.action = action
	root.push_input(event, true)
	await _settle()

func _click(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())

func _click_at(point: Vector2, double_click := false) -> void:
	var move := InputEventMouseMotion.new()
	move.position = point
	root.push_input(move, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.double_click = double_click and pressed
		root.push_input(event, true)
	await _settle()

func _capture(label: String) -> void:
	await _settle()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output + "/" + label + ".png")
	screens.append({"name": label, "window_size": str(root.size), "scene": current_scene.scene_file_path})
	print("Captured ", label)

func _check(condition: bool, description: String) -> void:
	if condition:
		checks.append(description)
	else:
		failures.append(description)
		print("FAIL: ", description)

func _finish() -> void:
	var result := {"result": "PASS" if failures.is_empty() else "FAIL", "checks_passed": checks.size(), "checks": checks, "failures": failures, "screens": screens, "user_data_dir": OS.get_user_data_dir(), "audio_driver": AudioServer.get_driver_name()}
	var file := FileAccess.open(output + "/result.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	print("MORNING CAMP MENU: ", result.result, "; checks=", checks.size(), "; failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
