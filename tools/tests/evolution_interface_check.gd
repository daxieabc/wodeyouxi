extends SceneTree
## Starts a formal expedition and exercises field guide, choice cards and board / reserve markers.

var failures: Array[String] = []
var full_guide := "--all-evolutions" in OS.get_cmdline_user_args()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var qa_path := OS.get_user_data_dir().replace("\\", "/")
	if not qa_path.contains("/evolution_ui_1215/") or AudioServer.get_driver_name() != "Dummy":
		push_error("Run only with isolated QA data and Dummy audio")
		quit(90)
		return
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
	create_timer(180.0 if full_guide else 45.0, true, false, true).timeout.connect(func():
		_check(false, "formal evolution audit timed out")
		_finish())
	root.get_node("GameSettings").values.reduce_motion = true
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://evolution_arena_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	_check(slots.create_profile(0, "进化验收") == OK, "fresh isolated profile")
	slots.select(0)
	load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false)
	change_scene_to_file("res://scenes/main/main.tscn")
	await _settle()
	await _guide()
	current_scene.start_button.pressed.emit()
	await scene_changed
	current_scene.start_button.pressed.emit()
	await _settle()
	current_scene.get_node("RosterSelector").start_button.pressed.emit()
	await scene_changed
	var run = current_scene
	if is_instance_valid(run._blessing_layer):
		var picker = run._blessing_layer.get_child(0)
		picker.select_blessing(str(picker.offers[0].id))
		picker.confirm_button.pressed.emit()
	await _settle(12)
	var room_script = load("res://data/room/room.gd")
	var available: Array = run.map.rooms.get_children().filter(func(node):
		return node.available and node.room.type == room_script.Type.MONSTER)
	if available.is_empty():
		available = run.map.rooms.get_children().filter(func(node): return node.available)
	_check(not available.is_empty(), "formal map has an available room")
	if available.is_empty():
		_finish()
		return
	run.map._on_map_room_selected(available[0].room)
	await _settle(35)
	var arena = run.get_node_or_null("Arena")
	if not is_instance_valid(arena):
		arena = run.find_child("Arena", true, false)
	_check(is_instance_valid(arena), "formal map opens a combat room")
	if not is_instance_valid(arena):
		_finish()
		return

	var panel = arena.evolution_panel
	var service = load("res://custom_nodes/evolution_service.gd")
	var battle_unit = _spawn(arena, arena.game_area, "orange_cat", 3, arena.arena_unit_grid.get_first_empty_tile())
	var reserve = arena.unit_spawner.bench
	var second = _spawn(arena, reserve, "orange_cat", 3, reserve.unit_grid.get_first_empty_tile())
	var other = _spawn(arena, reserve, "rabbit", 2, reserve.unit_grid.get_first_empty_tile())
	arena.capture_party()
	await _settle()
	_check(panel.marker_for(other) == null, "below three stars cannot evolve")
	_check(panel.marker_for(second) != null and panel.marker_for(battle_unit) != null, "both markers available")
	await _capture("markers")
	await _click(panel.marker_for(battle_unit))
	_check(paused and panel.visible and panel._confirm.disabled, "board marker opens a paused pending choice")
	await _capture("branch_pair")
	var player := root.get_node("PlayerStats")
	var gold: int = player.gold
	var phase: int = arena.unit_spawner.game_state.current_phase
	for shortcut in ["refresh_shop", "buy_xp", "start_battle"]:
		await _shortcut(shortcut)
		_check(paused and panel.visible and player.gold == gold and arena.unit_spawner.game_state.current_phase == phase,
				shortcut + " cannot reach the underlying board")
	await _click(panel._branches[0])
	_check(paused and panel._selected_branch == 0 and not panel._confirm.disabled, "branch selected while paused")
	await _click(panel._branches[1])
	_check(paused and panel._selected_branch == 1 and battle_unit.stats.evolution_branch == -1, "switching branch stays paused and does not commit")
	await _click(panel._close_button)
	_check(not paused and not panel.visible and panel.marker_for(battle_unit) != null, "later button resumes the board")
	var inspect := InputEventMouseButton.new()
	inspect.button_index = MOUSE_BUTTON_RIGHT
	inspect.pressed = true
	battle_unit.get_node("UnitTooltipHandler")._on_input_event(root, inspect)
	await _settle()
	var popup = root.get_node("TooltipHandler").popup
	await _capture("inspect")
	await _click(popup.find_child("EvolveButton", true, false))
	_check(paused and panel.visible and not popup.visible and panel._selected_unit == battle_unit, "inspection opens the same paused choice")
	await _shortcut("pause")
	_check(not paused and not run.pause_menu.visible and not panel.visible and battle_unit.stats.evolution_branch == -1, "Esc resumes without opening the pause menu")
	await _click(panel.marker_for(second))
	_check(paused and panel.visible and panel._selected_unit == second and panel._selected_branch == -1, "same species on bench has an independent paused choice")
	await _click(panel._branches[0])
	await _capture("selected")
	await _click(panel._confirm)
	_check(not paused and not panel.visible and second.stats.evolution_branch == 0 and battle_unit.stats.evolution_branch == -1, "commit restores the board and only intended reserve evolves")
	_check(panel.marker_for(second) == null and service.is_discovered("orange_cat", 0), "consumed marker and recorded discovery")
	await _click(panel.marker_for(battle_unit))
	var locale := root.get_node("GameLocale")
	for code in ["en", "ru", "de", "pt_BR", "es", "zh_TW", "zh_CN"]:
		locale.set_language(code)
		await _settle()
		_check(paused and panel.visible, "relocalizing preserves pause and choice")
		_check(panel._close_button.get_combined_minimum_size().x <= 232 and panel._confirm.get_combined_minimum_size().x <= 232, "footer buttons fit " + code)
		_check(panel._title.get_combined_minimum_size().x <= 764 and panel._hint.get_combined_minimum_size().x <= 784, "heading and hint fit " + code)
		var font: Font = panel._branches[0]._summary.get_theme_font("font")
		var max_height := 0.0
		for id in service.CATALOG.ROUTES:
			for path in service.CATALOG.branches(id):
				_check(font.get_string_size(path.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= 352, code + " " + id + " name fits")
				var lines := font.get_multiline_string_size(path.description, HORIZONTAL_ALIGNMENT_CENTER, 348.0, 16, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
				max_height = maxf(max_height, lines.y)
				_check(lines.y <= 118, code + " " + id + " description fits with spacing")
		print("UI ", code, " max lines height ", max_height)
		if code in ["de", "ru"]: await _capture(code)
	await _click(panel._branches[1])
	await _click(panel._confirm)
	_check(not paused and battle_unit.stats.evolution_branch == 1 and second.stats.evolution_branch == 0, "independent permanent choices and normal resume")
	_check(not service.choose(battle_unit.stats, 0), "second commit denied")
	_check(panel.marker_for(battle_unit) == null and service.is_discovered("orange_cat", 1), "second discovery recorded")
	await _settle(40)
	_check(battle_unit.skin.has_node("EvolutionAura") and second.skin.has_node("EvolutionAura"), "cosmetics stay with both actors")
	await _capture("evolved")
	var last = _spawn(arena, reserve, "black_bear", 3, reserve.unit_grid.get_first_empty_tile())
	arena.capture_party()
	await _settle()
	await _click(panel.marker_for(last))
	_check(paused and panel.visible, "final panel opened before scene teardown")
	unload_current_scene()
	await _settle()
	_check(not paused and not is_instance_valid(panel), "scene teardown restores tree pause")
	# The dummy mixer still releases the click and three-star jingle in real time.
	await create_timer(1.5, true, false, true).timeout
	_finish()

func _guide() -> void:
	current_scene.get_node("MenuContainer/BestiaryButton").pressed.emit()
	var guide = current_scene.get_node("Bestiary")
	var service = load("res://custom_nodes/evolution_service.gd")
	guide.select_entry("orange_cat")
	await _settle()
	_check(guide.evolution_buttons[0].disabled and guide.evolution_progress.text.contains("0 / 130"), "catalog starts undiscovered")
	guide.set_search(service.CATALOG.branches("orange_cat")[1].name)
	_check(guide.entry_buttons.is_empty(), "search does not leak undiscovered paths")
	var profile: ConfigFile = service.HERO._read()
	profile.set_value("collection", "evolutions", {"orange_cat": 2})
	_check(service.HERO._save(profile) == OK, "isolated discovery fixture")
	guide._refresh_list()
	_check(guide.entry_buttons.has("orange_cat") and guide.evolution_progress.text.contains("1 / 130"), "search and count include discovered branch")
	guide.set_search("")
	guide.select_entry("orange_cat")
	await _settle()
	await _click(guide.evolution_buttons[1])
	_check(guide.selected_tier == 3 and guide.displayed_stats.evolution_branch == 1, "field guide previews discovered path at three stars")
	_check(not guide.detail_text.text.contains(service.CATALOG.branches("orange_cat")[0].name), "alternative undiscovered name hidden")
	await _capture("guide")
	guide.set_tier(1)
	_check(guide.displayed_stats.evolution_branch == -1 and not guide.previews[1]._aura, "leaving evolution restores the regular sprite")
	if full_guide: await _all_previews(guide, service)
	guide._close()
	profile.set_value("collection", "evolutions", {})
	_check(service.HERO._save(profile) == OK, "profile reset for the isolated board test")
	await _settle()

func _all_previews(guide, service) -> void:
	var copies := {}
	var flags := {}
	var ids: Array[String] = []
	for id in service.CATALOG.ROUTES:
		ids.append(id)
		copies[id] = 1
		flags[id] = 3
	var fixture: ConfigFile = service.HERO._read()
	fixture.set_value("collection", "unlocked_ids", ids)
	fixture.set_value("collection", "copies", copies)
	fixture.set_value("collection", "evolutions", flags)
	_check(service.HERO._save(fixture) == OK, "all animal guide fixture")
	guide._refresh_list()
	_check(guide.evolution_progress.text.contains("130 / 130"), "two choices per species")
	var poses := 0
	for id in ids:
		guide.select_entry(id)
		for branch in 2:
			guide.preview_evolution(branch)
			var path: Dictionary = service.CATALOG.branches(id)[branch]
			var label := "%s / %d" % [id, branch]
			_check(guide.displayed_stats.evolution_branch == branch and guide.detail_text.text.contains(path.name), label + " guide selection")
			for action in [&"idle", &"walk", &"attack"]:
				guide.set_preview_action(action)
				for direction in 8:
					guide.rotate_preview(1)
					var preview = guide.previews[1]
					_check(is_instance_valid(preview._aura) and preview._aura.element == path.element and preview.sprite_frames.has_animation(preview.animation), label + " animated appearance")
					poses += 1
			await process_frame
	print("EVOLUTION GUIDE: ", ids.size(), " animals, ", poses, " action/direction checks")

func _spawn(arena, area, id: String, tier: int, tile: Vector2i):
	var stats = load("res://data/units/%s.tres" % id).duplicate(true)
	stats.tier = tier
	stats.reset_health()
	stats.reset_mana()
	return arena.unit_spawner.spawn_player_unit(stats, area.get_global_from_tile(tile) - Vector2(32, 32))

func _shortcut(action: String) -> void:
	var code: int = root.get_node("GameSettings").values[action + "_key"]
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		if pressed: _check(key.is_action_pressed(action), "binding is active: " + action)
		root.push_input(key)
		await process_frame
	await _settle(3)

func _click(button: Button) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		_check(false, "expected clickable button exists and is visible")
		return
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
		var movement := InputEventMouseMotion.new()
		movement.position = point
		movement.global_position = point
		Input.parse_input_event(movement)
		await process_frame
		for down: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.global_position = point
			event.pressed = down
			Input.parse_input_event(event)
			await process_frame
			await process_frame
	await _settle()

func _settle(frames := 6) -> void:
	for _step in frames:
		await process_frame

func _capture(file: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("APPDATA")
	if not folder.is_empty():
		_check(root.get_texture().get_image().save_png(folder.path_join(file + ".png")) == OK, "capture " + file)

func _check(ok: bool, description: String) -> void:
	if not ok:
		failures.append(description)
		print("FAIL: ", description)

func _finish() -> void:
	print("EVOLUTION INTERFACE: ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
