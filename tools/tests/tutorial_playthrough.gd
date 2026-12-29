extends SceneTree
## Exercise the real main menu, three lesson battles and leader selection.
## Run with run_tutorial_playthrough.ps1. The wrapper isolates the profile and
## forces Dummy audio. Some production pieces poll the OS cursor during a drag.

var arena
var tutorial
var popup
var out: String
var screenshot_index := 0
var edge := false
var player
var errors := 0

func _initialize() -> void:
	_run.call_deferred()
	create_timer(180, true, false, true).timeout.connect(func():
		printerr("TUTORIAL FAIL timeout")
		quit(2))

func frames(count := 8) -> void:
	for _i in count: await process_frame

func mid(c) -> Vector2:
	if c is Control: return c.get_global_transform_with_canvas() * (c.size / 2)
	if c is Vector2: return c
	return c.get_node("CollisionShape2D").get_global_transform_with_canvas().origin

func mouse(pt: Vector2, held := false) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pt
	ev.global_position = pt
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(ev)
	await frames(3)

func press(pt: Vector2, down: bool, button := 1) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	ev.position = pt
	ev.global_position = pt
	ev.button_mask = (1 << (button - 1)) if down else 0
	Input.parse_input_event(ev)
	await frames(4)

func click(c, button := 1) -> void:
	var p := mid(c)
	await mouse(p, false)
	await press(p, true, button)
	await press(p, false, button)
	await frames(11)

func drag(c, goal: Vector2) -> void:
	var p := mid(c)
	var old := root.get_mouse_position()
	var needs_cursor: bool = c is Area2D and not c.get_node("DragAndDrop").use_pointer_events
	if needs_cursor: root.warp_mouse(p)
	await mouse(p)
	await press(p, true)

	for k in range(1, 7):
		if needs_cursor: root.warp_mouse(p.lerp(goal, k / 6.0))
		await mouse(p.lerp(goal, k / 6.0), true)
		if k == 3: await shot("drag")
	await press(goal, false)
	if needs_cursor: root.warp_mouse(old)
	await frames(13)

func tile(x: int, y: int) -> Vector2:
	return arena.game_area.get_global_transform_with_canvas() * Vector2(x * 64 + 32, y * 64 + 32)

func shot(label: String) -> void:
	if not is_instance_valid(tutorial): return
	await RenderingServer.frame_post_draw
	var fname := "%02d_%s_%s" % [screenshot_index, tutorial.step_key(), label]
	screenshot_index += 1
	if label != "drag" and tutorial.spotlight.visible:
		var card: Rect2 = tutorial.panel.get_global_rect()
		if not root.get_visible_rect().encloses(card): verify(false, "offscreen lesson " + fname)
		for rect in tutorial.spotlight.target_rects:
			if rect.intersects(card): verify(false, "lesson overlaps target " + fname)
	if root.get_texture().get_image().save_png(out + fname + ".png") != OK: verify(false, "cannot write " + fname)
	print("SCREEN ", fname, " ", tutorial.task_label.text, " focus ", tutorial.spotlight.target_rects, " panel ", tutorial.panel.get_global_rect())

func buy(id: String) -> bool:
	for c in arena.card_shop.shop_cards.get_children():
		if c.unit_stats and not c.bought and c.unit_stats.get_unit_id() == id:
			await click(c)
			return true
	return false

func verify(ok: bool, msg: String) -> void:
	if not ok:
		errors += 1
		printerr("TUTORIAL FAIL ", msg)
	else:
		print("OK ", msg)

func unit(id: String):
	for c in arena.arena_unit_grid.get_all_units() + arena.bench_unit_grid.get_all_units():
		if c.stats.get_unit_id() == id and c.is_in_group("units"): return c
	return null

func look(c) -> void:
	var key: String = tutorial.step_key()
	if edge:
		var other = unit("orange_cat") if key == "scout" else arena.unit_spawner.enemy_grid.get_all_units()[0]
		await click(other, 2)
		await shot("wrong")
		verify(tutorial._hint == "wrong", "wrong unit gives guidance")
		await click(tile(0, 0))
		verify(key == tutorial.step_key(), "dismissing a different unit does not advance")
	await click(c, 2)
	await frames(24)
	if edge:
		await click(mid(popup))
		await mouse(mid(arena.card_shop.shop_cards.get_child(1)))
		await frames(20)
	await shot("read")
	verify(key == tutorial.step_key() and popup.visible and tutorial._hint == key, "details stay open: " + key)
	verify(popup.get_global_rect() in tutorial.spotlight.target_rects, "details are lit")
	await click(tile(0, 0))
	await frames(8)
	verify(key != tutorial.step_key(), "deliberate dismissal proceeds")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_identifier() or DisplayServer.get_name() == "headless":
		printerr("Use the isolated windowed tutorial runner")
		quit(3)
		return
	var tag := args[0]
	edge = tag.begins_with("edge")
	out = "res://.tutorial_qa/" + tag + "/"
	if not OS.get_user_data_dir().replace("\\", "/").contains("/.tutorial_qa/") or AudioServer.get_driver_name() != "Dummy" or root.get_node("GameSettings").values.master_volume != 0:
		quit(3)
		return
	var slots = load("res://custom_nodes/save_slots.gd")
	var course = load("res://custom_nodes/tutorial_course_progress.gd")
	player = root.get_node("PlayerStats")
	popup = root.get_node("TooltipHandler").popup
	slots.directory = "user://newcomer_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	verify(slots.create_profile(0, "Robin") == OK and slots.select(0) == OK, "fresh isolated profile")
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await frames(35)
	await click(current_scene.get_node("MenuContainer/StartButton"))
	var dialog = current_scene.get_node("TutorialChoice")
	verify(dialog.visible, "newcomer choice")
	await click(mid(dialog.enable_button) + Vector2(dialog.position))
	if is_instance_valid(dialog) and dialog.visible:
		verify(false, "open from real tutorial choice")
		quit(1)
		return
	await frames(26)

	if not current_scene or not current_scene.has_method("_current_arena"):
		quit(4)
		return
	var seen := {}
	for _index in 90:
		await frames(9)
		if not current_scene or not current_scene.has_method("_current_arena"): break
		arena = current_scene._current_arena()
		if not arena: continue
		tutorial = arena.get_node("UI/BattleTutorial")
		var key: String = tutorial.step_key()
		var code: String = str(tutorial.stage_index) + key
		seen[code] = seen.get(code, 0) + 1
		if seen[code] > 4:
			printerr("TUTORIAL FAIL stuck on ", code)
			quit(5)
			return
		await shot("begin")
		var cat = unit("orange_cat")
		match key:
			"buy", "merge":
				if key == "buy":
					var offer = arena.card_shop.shop_cards.get_child(1)
					await mouse(mid(offer))
					await frames(14)
					await shot("preview")
					verify(popup.visible and popup.get_global_rect() in tutorial.spotlight.target_rects and tutorial.spotlight.target_rects[0].has_point(mid(offer)), "preview and offer both lit")
				await buy("orange_cat")
				await mouse(tile(0, 2))
				await frames(14)
			"deploy": await drag(cat, tile(3, 3))
			"inspect": await look(cat)
			"range":
				var old := root.get_mouse_position()
				root.warp_mouse(mid(cat))
				await click(cat)
				root.warp_mouse(old)
				await shot("show")
				if tutorial.next_button.visible: await click(tutorial.next_button)
			"scout": await look(arena.unit_spawner.enemy_grid.get_all_units()[0])
			"start": await click(arena.get_node("UI/StartBattleButton"))
			"battle":
				for _tick in 2000:
					if tutorial.step_key() != "battle": break
					await process_frame
			"result": await click(tutorial.next_button)
			"refresh": await click(arena.card_shop.get_node("VBoxContainer/Actions/RerollButton"))
			"lock", "unlock": await click(arena.card_shop.lock_button)
			"level": await click(arena.card_shop.get_node("VBoxContainer/Actions/XPButton"))
			"team", "formation":
				if edge and not unit("crow"): await buy("crow")
				elif not unit("duck"): await buy("duck")
				elif not unit("crow"): await buy("crow")
				elif unit("duck") in arena.bench_unit_grid.get_all_units():
					if edge:
						await drag(unit("duck"), tile(1, 3))
						await shot("misplaced")
						verify(tutorial._hint == "back_duck", "misplaced duck still needs to go behind cat")
					await drag(unit("duck"), tile(2, 5))
				else: await drag(unit("crow"), tile(4, 5))
			"traits":
				for data in arena.traits.current_traits:
					if data.name == "鸟族": await mouse(mid(arena.traits.current_traits[data]))
				await create_timer(0.6).timeout
				await shot("hover")
				if tutorial.next_button.visible: await click(tutorial.next_button)
			"evolution":
				var picker = arena.evolution_panel
				var marker = picker.marker_for(cat)
				verify(cat.stats.tier == 3 and is_instance_valid(marker), "three-star choice on the practice cat")
				if not is_instance_valid(marker): break
				if edge:
					await click(marker)
					await click(picker._close_button)
					verify(tutorial.step_key() == "evolution" and not picker.visible, "postponing keeps the lesson active")
				await click(picker.marker_for(cat))
				await shot("open")
				if picker.visible:
					await click(picker._branches[int(edge)])
					await shot("confirm")
					await click(picker._confirm)
					await shot("receipt")
					verify(cat.stats.evolution_branch == int(edge), "evolution chosen via real picker")
			"equip", "reequip":
				var store = arena.item_bench.unit_grid
				var item = store.units[store.get_all_occupied_tiles()[0]]
				verify(tutorial.spotlight.target_rects[0].has_point(mid(item)), "points to actual storage slot")
				if edge and key == "equip":
					var duck = unit("duck")
					await drag(item, mid(duck))
					await shot("wrong")
					verify(tutorial._hint == "transfer", "wrong equipment recipient has recovery hint")
					await drag(duck.get_node("EquippedItems").chips[0], mid(cat))
				else:
					await drag(item, mid(cat))
			"unequip":
				var point: Vector2 = arena.item_bench.get_global_transform_with_canvas()*Vector2(53, 268 if edge else 76)
				await drag(cat.get_node("EquippedItems").chips[0], point)
			"spare": await buy("turtle")
			"sell":
				if edge:
					await click(unit("turtle"), 2)
					await click(tile(0, 0))
					verify(tutorial.step_key() == "sell", "closing sale panel is not a sale")
					await click(arena.farewell_button)
					await click(unit("turtle"))
					await shot("farewell")
					verify(is_instance_valid(arena.farewell_button.pending), "mouse chooses the bench turtle")
					await click(tile(0, 0), 2)
					verify(not arena.farewell_button.pending and unit("turtle") != null, "right click cancels farewell")
					await click(arena.farewell_button)
					await click(unit("turtle"))
					await click(arena.farewell_button)
				else:
					await drag(unit("turtle"), mid(arena.farewell_button))
			_:
				if tutorial.next_button.visible: await click(tutorial.next_button)
		await frames(9)
	await frames(12)
	verify(seen.size() == 30, "all 30 lessons observed")
	verify(current_scene.scene_file_path == "res://scenes/main/main.tscn" and course.state().get("choice") == "completed", "finished all three floors, returned to menu")
	verify(load("res://custom_nodes/evolution_service.gd").discovered().is_empty(), "practice does not unlock the field guide")
	await click(current_scene.get_node("MenuContainer/StartButton"))
	await frames(20)
	verify(current_scene.scene_file_path == "res://scenes/character_selector/character_selector.tscn", "ready to choose leader")
	current_scene.queue_free()
	await frames(20)
	print("TUTORIAL PASS" if errors == 0 else "TUTORIAL FAIL %d" % errors)
	quit(errors)
