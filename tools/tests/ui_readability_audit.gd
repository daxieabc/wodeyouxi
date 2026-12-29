extends "res://tools/tests/unifont_ui_audit.gd"
## Production-flow visual regression. Run with isolated APPDATA and Dummy audio.
## Catches invisible clipped lines, undersized body text, and uneven card typography.
var output_dir := "res://artifacts/ui_typography/readability"
var readability_failures: Array[String] = []
var screen_details: Array[Dictionary] = []

func _initialize() -> void:
	if not OS.get_environment("UI_AUDIT_OUTPUT").is_empty():
		output_dir = OS.get_environment("UI_AUDIT_OUTPUT")
	DirAccess.make_dir_recursive_absolute(output_dir)
	audit_dir = output_dir
	super._initialize()

func _capture(screen: String) -> void:
	root.get_node("GameSettings").values.reduce_motion = true
	if screen == "main":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 800) if "--tall" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
		if "--large" in OS.get_cmdline_user_args(): root.size = Vector2i(2560, 1600)
		await _settle()
		current_scene.new_run_confirmation.show_for_profile("林间远征队")
		await _snapshot("new_expedition")
		current_scene.new_run_confirmation.hide()
		current_scene.new_run_confirmation.canceled.emit()
	await super._capture(screen)
	await _snapshot(screen)
	if screen == "bestiary":
		var guide = current_scene.get_node("Bestiary")
		for category in ["enemies", "equipment"]:
			guide.category_buttons[category].pressed.emit()
			await _snapshot("bestiary_" + category)
	if screen == "collection":
		var collection = current_scene.get_node("AnimalCollection")
		collection.draw_button.pressed.emit()
		collection.camp.finish_arrival()
		await _snapshot("collection_visitors")
		collection.tabs[1].pressed.emit()
		await _snapshot("collection_exchange")
	if screen == "character_selector":
		var selector = current_scene
		for character in selector.CHARACTERS:
			selector.set_current_character(character)
			await _snapshot("leader_" + str(character.resource_path.get_file().get_basename()))
		selector.set_current_character(selector.CHARACTERS[0])
	if screen == "first_room":
		var arena = current_scene._current_arena()
		arena.get_node("UI/BattleControls").help_button.pressed.emit()
		await _snapshot("handbook")
		var handbook = arena.get_node("UI/BattleControls").handbook
		for page in handbook.TOPICS.size():
			handbook.show_page(page)
			await _snapshot("handbook_%d" % page)
		arena.get_node("UI/BattleControls")._set_help_expanded(false)
		var card = arena.card_shop.shop_cards.get_child(0)
		var inspection: Control = card._create_inspection_panel()
		arena.get_node("UI").add_child(inspection)
		inspection.position = Vector2(540, 160)
		await _snapshot("shop_details")
		inspection.queue_free()
		card.pressed.emit()
		await _settle()
		if not arena.bench_unit_grid.get_all_units().is_empty():
			arena.get_node("UI/BattleControls")._reposition(arena.bench_unit_grid.get_all_units()[0], true)
		await _snapshot("deployed")
		arena.get_node("UI/StartBattleButton").pressed.emit()
		await create_timer(2.0).timeout
		await _snapshot("battle")
		for tick in 120:
			if arena.battle_reward.is_visible_in_tree(): break
			await create_timer(0.25).timeout
		if arena.battle_reward.is_visible_in_tree():
			await _snapshot("battle_result")
		else:
			readability_failures.append("Formal first battle did not reach its result within 32 seconds")
	if screen == "chapter_blessing":
		var picker = current_scene._blessing_layer.get_child(0)
		var card: Control = picker.cards.values()[0]
		var description: Label = card.get_node("Description")
		var title: Label = card.get_node("Title")
		var saved_text := description.text
		var saved_title := title.text
		for definition in load("res://data/campaign/blessing_service.gd").DEFINITIONS:
			description.text = definition.description
			title.text = definition.name
			await _settle()
			_check_label(description, "blessing_" + definition.id)
			_check_label(title, "blessing_" + definition.id)
			screen_details.append({"blessing": definition.id, "size": description.get_theme_font_size("font_size"), "lines": description.get_line_count(), "visible_lines": description.get_visible_line_count()})
			description.text = saved_text
			title.text = saved_title
		await _settle()
	if screen == "console":
		if "--extended" in OS.get_cmdline_user_args():
			root.get_node("DeveloperConsole").close_console()
			current_scene.pause_menu._unpause()
			await _room_screens()
		for warning in layout_warnings:
			readability_failures.append("Text exceeds its box: %s %s %s" % [warning.screen, warning.path, warning.text])
		var file := FileAccess.open(output_dir + "/audit.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"failures": readability_failures, "details": screen_details}, "\t"))
		failures.append_array(readability_failures)

func _snapshot(screen: String) -> void:
	await _settle()
	_audit_visible(root, screen)
	var counts := {"controls": 0, "faces": 0}
	_inspect(root, screen, counts)
	screen_details.append({"screen": screen, "controls": counts.controls, "faces": counts.faces})
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output_dir + "/" + screen + ".png")
	print("READABILITY ", screen, ": ", readability_failures.size(), " findings")

func _audit_visible(node: Node, screen: String) -> void:
	if node is Window and node != root and not node.visible: return
	if node is Label and node.is_visible_in_tree() and not node.text.is_empty():
		_check_label(node, screen)
	for child in node.get_children(): _audit_visible(child, screen)

func _check_label(label: Label, screen: String) -> void:
	var pixels: int = label.get_theme_font_size("font_size")
	var prefix := "%s %s: " % [screen, label.get_path()]
	if pixels < 16:
		readability_failures.append(prefix + "body text smaller than 16px (%d): %s" % [pixels, label.text])
	if label.get_visible_line_count() < label.get_line_count():
		readability_failures.append(prefix + "hidden lines %d/%d: %s" % [label.get_visible_line_count(), label.get_line_count(), label.text])
	if label.has_meta("localized_text_bounds") and not label.get_parent() is Container:
		var authored: Vector2 = label.get_meta("localized_text_bounds")
		if label.size.x > authored.x + 1 or (authored.y > 0 and label.size.y > authored.y + 1):
			readability_failures.append(prefix + "expanded beyond assigned bounds: %s > %s" % [label.size, authored])

func _room_screens() -> void:
	# Additional production component coverage follows the real playable flow.
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	# Component fixtures represent arrival at a peaceful room after combat.
	load("res://data/game_state/game_state.tres").current_phase = 0
	var rooms = load("res://scenes/expedition_room/expedition_room.tscn")
	var room_script = load("res://data/room/room.gd")
	for chapter in 3:
		for kind in [room_script.Type.CAMPFIRE, room_script.Type.SHOP]:
			var data = room_script.new()
			data.type = kind
			data.rules_version = 5
			data.chapter_index = chapter
			data.room_seed = 100 + chapter
			var view = rooms.instantiate()
			view.setup(data)
			current_scene.add_child(view)
			await _settle()
			var pages := ["home", "training", "rest"] if kind == room_script.Type.CAMPFIRE else ["hall", "blacksmith", "apothecary", "gambler"]
			for page in pages:
				view.scene_screen.show_view(page)
				await _snapshot("room_%d_%s" % [chapter, page])
				if page == "blacksmith":
					view.scene_screen.show_merchant_mode("forge")
					await _snapshot("room_%d_forge" % chapter)
					view.scene_screen.show_merchant_mode("purchase")
			view.queue_free()
			await _settle()
	var catalog = load("res://custom_nodes/adventure_event_catalog.gd")
	for entry in catalog.entries():
		var data = room_script.new()
		data.type = room_script.Type.EVENT
		data.rules_version = 5
		data.chapter_index = catalog.chapters(entry)[0]
		data.room_seed = 100
		data.event_kind = entry.id
		var view = rooms.instantiate()
		view.setup(data)
		current_scene.add_child(view)
		await _settle()
		_audit_visible(view, "event_" + entry.id)
		var counts := {"controls": 0, "faces": 0}
		_inspect(view, "event_" + entry.id, counts)
		screen_details.append({"screen": "event_" + entry.id, "controls": counts.controls})
		if entry.id in ["field_notebook", "orchard_fund", "crystal_nursery"]:
			await _snapshot("event_" + entry.id)
		view.queue_free()
		await _settle()
	print("Checked all ", catalog.entries().size(), " event screens")
