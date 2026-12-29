extends SceneTree
## Use isolated APPDATA and --audio-driver Dummy. Exercises preferences and the real settings scene.
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var settings := root.get_node("GameSettings")
	var locale := root.get_node("GameLocale")
	settings.settings_path = "user://settings_refresh_%d.cfg" % Time.get_ticks_usec()
	var fresh: Dictionary = settings.defaults()
	_check(fresh.window_mode == 1, "first launch defaults to fullscreen")
	_check(fresh.max_fps == 0 and not fresh.vsync, "default rendering has neither an FPS cap nor VSync cap")
	_check(not fresh.has("muted") and not fresh.has("mute_unfocused"), "obsolete audio switches are no longer settings")
	settings.preview_audio({"master_volume": 37, "muted": true})
	_check(not AudioServer.is_bus_mute(0), "old mute values no longer override the master volume slider")
	settings.preview_audio({"master_volume": 37, "mute_unfocused": true})
	settings.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not AudioServer.is_bus_mute(0), "losing focus no longer mutes audio")
	settings.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var customized := fresh.duplicate(true)
	customized.master_volume = 0
	customized.window_mode = 0
	customized.max_fps = 120
	customized.quick_sell_key = KEY_G
	_check(settings.save_values(customized) == OK, "save explicit player preferences")
	settings.reload_settings(false)
	_check(settings.values.master_volume == 0 and settings.values.quick_sell_key == KEY_G, "loading preserves muted audio and custom keys")
	_check(AudioServer.is_bus_mute(0), "the zero master volume still silences audio")
	_check(settings.values.window_mode == 0 and settings.values.max_fps == 120, "new defaults do not overwrite explicit player display choices")
	change_scene_to_file("res://scenes/settings/settings.tscn")
	await scene_changed
	await _settle()
	var screen := current_scene
	_check(screen.navigation.size() == 3 and not screen.get_node("SettingsNavigation").has_node("LanguageTab"),
		"language has no separate settings tab")
	screen.controls.music_volume.value = 37
	screen.navigation[1].pressed.emit()
	await _settle()
	_check(not screen.body.find_children("*", "Label", true, false).any(func(label): return label.text == "显示变更需在15秒内确认。"),
		"display page omits the inline confirmation note")
	var pending_language: String = screen.draft.language
	var language_picker := screen.controls.get("language") as OptionButton
	_check(language_picker != null, "language is available on the display page")
	if language_picker:
		_check(language_picker.item_count == locale.LANGUAGES.size(), "all languages are selectable")
		_check(language_picker.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED and language_picker.get_popup().auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED, "language names stay in their native script")
		for index in language_picker.item_count:
			var code: String = language_picker.get_item_metadata(index)
			_check(code == locale.LANGUAGES[index] and language_picker.get_item_text(index) == locale.language_name(code), "correct language label and code for " + code)
		var choice := (language_picker.selected + 1) % language_picker.item_count
		language_picker.select(choice)
		language_picker.item_selected.emit(choice)
		pending_language = language_picker.get_item_metadata(choice)
		_check(root.get_node("GameLocale").get_language() == pending_language and settings.values.language != pending_language,
			"changing language previews immediately before saving")
	screen.navigation[0].pressed.emit()
	await _settle()
	_check(screen.controls.music_volume.value == 37, "switching pages keeps pending edits")
	_check(screen.controls.size() == 6 and screen.controls.values().all(func(control): return control is HSlider),
		"audio settings contain only the six volume sliders")
	_check(not screen.body.has_node("AudioExtras") and not screen.has_method("_play_sample") and not screen.has_method("_show_audio_credits"),
		"audio extras and their actions are gone")
	screen.save_button.pressed.emit()
	_check(settings.values.music_volume == 37 and settings.values.master_volume == 0, "save keeps the edited sound value without unmuting master")
	settings.reload_settings(false)
	_check(settings.values.language == pending_language and not screen.confirmation.visible,
		"chosen language is saved without triggering the display confirmation")
	screen.reset_button.pressed.emit()
	screen.navigation[1].pressed.emit()
	await _settle()
	_check(screen.draft.window_mode == 1 and screen.draft.max_fps == 0 and not screen.draft.vsync, "restore defaults previews fullscreen and uncapped rendering")
	_check(settings.values.master_volume == 0, "restore preview does not overwrite saved mute preference")
	screen.save_button.pressed.emit()
	_check(screen.confirmation.visible, "changed display settings still require confirmation")
	screen.revert_button.pressed.emit()
	_check(not screen.confirmation.visible and settings.values.window_mode == 0, "display rollback restores the previous window mode")
	_check(settings.values.master_volume == 0, "display rollback restores audio too")
	for code: String in locale.LANGUAGES:
		var previous: String = settings.values.language
		var picker := screen.controls.language as OptionButton
		var index: int = locale.LANGUAGES.find(code)
		picker.select(index)
		picker.item_selected.emit(index)
		await _settle()
		_check(locale.get_language() == code and settings.values.language == previous, "preview without saving " + code)
		_check(picker.text == locale.language_name(code), "language button shows native name for " + code)
		_check_text_fit(picker)
		screen.save_button.pressed.emit()
		settings.reload_settings(false)
		_check(settings.values.language == code and locale.get_language() == code and not screen.confirmation.visible,
			"saved language survives a reload without display confirmation for " + code)
		_check(settings.values.master_volume == 0 and settings.values.quick_sell_key == KEY_G, "language choice preserves volume and bindings for " + code)
	_check(settings.sanitize({"language": "invalid"}).language == fresh.language, "reject unknown language codes")
	for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1720, 720)]:
		root.size = dimensions
		await _settle()
		var viewport := Rect2(Vector2.ZERO, screen.size)
		for button in screen.navigation + [screen.save_button, screen.reset_button, screen.back_button]:
			_check(viewport.encloses(button.get_global_rect()), "settings actions remain in view at %s" % dimensions)
		var scroll: Control = screen.get_node("SettingsScroll")
		_check(not scroll.get_global_rect().intersects(screen.get_node("SettingsActions").get_global_rect()), "scroll content does not overlap footer actions")
		var nav: Control = screen.get_node("SettingsNavigation")
		_check(nav.get_global_rect().end.y < scroll.get_global_rect().position.y, "settings navigation is above the content")
		for language: String in locale.LANGUAGES:
			locale.set_language(language)
			var audio_paper := Rect2()
			for tab in screen.navigation.size():
				screen.navigation[tab].pressed.emit()
				await _settle()
				for control: Control in screen.controls.values():
					_check(scroll.get_global_rect().encloses(control.get_global_rect()), "%s tab %d controls fit the scroll at %s" % [language, tab, dimensions])
				_check(not scroll.get_v_scroll_bar().visible, "ordinary settings pages fit without scrolling at %s (%s tab %d)" % [dimensions, language, tab])
				if tab == 0:
					audio_paper = _check_audio_layout(screen.body)
				else:
					var paper: Rect2 = screen.get_node("SettingsPaper").get_global_rect()
					_check(is_equal_approx(paper.position.y, audio_paper.position.y) and is_equal_approx(paper.size.y, audio_paper.size.y),
						"audio and tab %d share top and height at %s (%s)" % [tab, dimensions, language])
				if tab == 2:
					_check(screen.body.get_child_count() == 4 and screen.controls.has("fast_mode"), "controls show speed, map scrolling, motion and key bindings")
					_check(absf(scroll.get_global_rect().get_center().x - viewport.get_center().x) <= 1.0, "controls remain horizontally centered")
					for key: String in screen.controls:
						if not key.ends_with("_key"): continue
						var binding := screen.controls[key] as Button
						var action := binding.get_parent().get_child(0) as Label
						_check(mini(action.get_theme_font_size("font_size"), binding.get_theme_font_size("font_size")) >= 32, "binding text uses the readable size: %s" % key)
				_check_text_fit(screen.body)
				for button in screen.navigation + [screen.save_button, screen.reset_button, screen.back_button]: _check_text_fit(button)
			_check(is_equal_approx(screen.navigation[0].global_position.y, screen.navigation[-1].global_position.y), "tabs share a horizontal row")
	root.get_node("GameLocale").set_language("zh_CN")
	screen.queue_free()
	await _settle()
	print("SETTINGS REFRESH: ", "PASS" if failures.is_empty() else "%d failure(s)" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _settle() -> void:
	for index in range(4): await process_frame

func _check_audio_layout(body: Control) -> Rect2:
	var cards := body.get_node_or_null("AudioCards") as HBoxContainer
	_check(cards != null and cards.get_child_count() == 2 and body.get_child_count() == 1, "audio has two notes without a tools strip")
	if cards == null or cards.get_child_count() != 2: return Rect2()
	var left: Rect2 = cards.get_child(0).get_global_rect()
	var right: Rect2 = cards.get_child(1).get_global_rect()
	_check(is_equal_approx(left.position.y, right.position.y) and left.end.x < right.position.x, "audio notes sit side by side")
	_check(is_equal_approx(left.size.y, right.size.y), "audio notes have equal height")
	return left

func _check_text_fit(node: Node) -> void:
	if (node is Label or node is Button) and node.is_visible_in_tree():
		var caption: String = node.text
		if node.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
			caption = root.get_node("GameLocale").text(caption)
		var space: Vector2 = node.size
		if node is Button:
			space -= node.get_theme_stylebox("normal").get_minimum_size()
			if node.icon: space.x -= node.icon.get_width() + node.get_theme_constant("h_separation")
		var wrapped: bool = node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF
		var measured: Vector2 = node.get_theme_font("font").get_multiline_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, space.x if wrapped else -1, node.get_theme_font_size("font_size"))
		_check(measured.x <= space.x + 1 and measured.y <= space.y + 1, "caption fits its control: %s (%s within %s)" % [caption, measured, space])
	for child in node.get_children(): _check_text_fit(child)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("FAIL: ", message)
