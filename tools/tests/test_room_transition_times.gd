extends "res://tools/tests/test_transition_times.gd"
## Enter the real campaign via the menu. Pick one generated room of each kind
## in every chapter and feed a victory to BattleHandler to time settlement
## separately from combat. No save or progression data outside the test profile.

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/transition_perf_20261214/room/") or not tag.is_valid_identifier():
		quit(2)
		return
	report = "res://artifacts/transition_perf_20261214/room/" + tag + ".json"
	rendered = DisplayServer.get_name() != "headless"
	root.size = Vector2i(1280, 720)
	root.get_node("GameLocale").set_language("zh_CN")
	seed(21736)
	var profiles = load("res://custom_nodes/save_slots.gd")
	profiles.directory = "user://rooms_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(profiles.directory)
	if profiles.create_profile(0, "房间测试") != OK or profiles.select(0) != OK:
		return _fail("test profile")
	if load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false) != OK:
		return _fail("journey guide")
	await _step("main", func(): change_scene_to_file("res://scenes/main/main.tscn"), true)
	await _step("leaders", func(): current_scene.start_button.pressed.emit(), true)
	await _step("roster", func(): current_scene.start_button.pressed.emit())
	var roster = current_scene.get_node("RosterSelector")
	await _step("recommend", func(): roster.get_node("DefaultButton").pressed.emit())
	await _step("use_recommend", func(): roster.library_overlay.action.pressed.emit())
	await _step("depart", func(): roster.start_button.pressed.emit(), true, 12)
	var run = current_scene
	var kinds = load("res://data/room/room.gd").Type
	if "--room-fast-quit" in OS.get_cmdline_user_args():
		await _step("early.menu", func(): run._save_and_quit(), true)
		if current_scene.continue_button.disabled: return _fail("early.save")
		await _step("early.resume", func(): current_scene.continue_button.pressed.emit(), true)
		run = current_scene
		if not run.map.visible: return _fail("early.resume")
	if "--room-exit" in OS.get_cmdline_user_args():
		print("ROOM TEST FINISHED ", tag, " ", rows.size())
		quit(0)
		return
	var branches := "--room-branches" in OS.get_cmdline_user_args()
	for chapter in 3:
		var act := "act%d." % (chapter + 1)
		if run.chapter_index != chapter or not is_instance_valid(run._blessing_layer):
			return _fail(act + "start")
		var picker = run._blessing_layer.get_child(0)
		await _step(act + "blessing", func(): picker.cards.values()[0].pressed.emit())
		await _step(act + "map", func(): picker.confirm_button.pressed.emit())
		if "--room-fast-quit" in OS.get_cmdline_user_args() or "--room-fast-enter" in OS.get_cmdline_user_args():
			await _check_tavern_resume(run, kinds.SHOP)
			return
		await _step(act + "save", func(): run._save_run(true))
		for kind in [kinds.MONSTER, kinds.SHOP, kinds.TREASURE, kinds.EVENT, kinds.ELITE, kinds.BOSS]:
			var key: String = act + kinds.find_key(kind).to_lower()
			var target = null
			for spot in run.map.rooms.get_children():
				if spot.room.type == kind:
					target = spot
					break
			if not target or not run.map.can_enter_rooms:
				return _fail(key + ".missing")
			if branches:
				# Expose a generated floor to sample paths that cannot all be
				# selected in a single play-through. Click the real MapRoom.
				if not target.available:
					await _step(key + ".options", func(): run.map.unlock_floor(target.room.row), false, 12)
				var click := InputEventAction.new()
				click.action = &"select"
				click.pressed = true
				await _step(key, func(): target._on_input_event(root, click, 0), false, 10)
			else:
				target.room.selected = true
				await _step(key, func(): run.map._on_map_room_selected(target.room), false, 10)
			if run.current_view.get_child_count() != 1 or run.map.visible:
				return _fail(key + ".enter")
			if kind in [kinds.MONSTER, kinds.ELITE, kinds.BOSS]:
				var arena = run._current_arena()
				if not is_instance_valid(arena):
					return _fail(key + ".arena")
				await _step(key + ".preview", func(): run._on_battle_map_requested())
				if not run._map_preview_active:
					return _fail(key + ".preview")
				await _step(key + ".back", func(): run._return_to_battle())
				if not arena.visible:
					return _fail(key + ".back")
				var handler = arena.get_node("BattleHandler")
				handler._pending_result = {"won":true, "grade":"perfect", "enemy_damage":0, "reason":"test"}
				await _step(key + ".reward", func(): handler._commit_result(), false, 8)
				if not arena.battle_reward.visible:
					return _fail(key + ".reward")
				await _step(key + ".dismiss", func(): arena.battle_reward.get_node("RewardCard/ContinueButton").pressed.emit())
				if not arena.battle_reward.can_continue_forward():
					return _fail(key + ".dismiss")
				await _step(key + ".continue", func(): arena.battle_reward.continue_forward(), false, 10)
			else:
				var location = run.current_view.get_child(0)
				if not is_instance_valid(location.scene_screen):
					return _fail(key + ".screen")
				if branches and kind in [kinds.SHOP, kinds.TREASURE]:
					var screen = location.scene_screen
					var views := ["blacksmith", "hall", "apothecary", "hall", "gambler", "hall"] if kind == kinds.SHOP else ["training", "home", "rest", "home"]
					for view in views:
						await _step(key + "." + view, func(): screen.show_view(view))
						if screen.current_view != view:
							return _fail(key + "." + view)
				await _step(key + ".leave", func(): location.leave_room())
			if not run._finished and (not run.map.visible or run.last_save_error != OK):
				return _fail(key + ".exit")
	if not run._finished or not run.has_node("RunEnd") or not run.get_node("RunEnd").visible:
		return _fail("complete")
	await _step("end.menu", func(): run.get_node("RunEnd").get_child(0).menu_requested.emit(), true, 15)
	if not current_scene.has_node("MenuContainer"):
		return _fail("end.menu")
	await _done()


func _check_tavern_resume(run, shop_type: int) -> void:
	for spot in run.map.rooms.get_children():
		if spot.room.type != shop_type: continue
		spot.room.selected = true
		await _step("early.shop", func(): run.map._on_map_room_selected(spot.room))
		var location = run.current_view.get_child(0)
		if location.scene_screen.name != "TavernScreen": return _fail("early.shop")
		var screen = location.scene_screen
		var player = root.get_node("PlayerStats")
		var offer = spot.room.npc_stock[0]
		player.gold = maxi(player.gold, int(offer.price))
		await _step("early.blacksmith", func(): screen.show_view("blacksmith"))
		await _step("early.buy", func(): screen._buy_equipment(0))
		if not offer.sold or player.bench_items_info.is_empty(): return _fail("early.buy")
		var item_id: String = player.bench_items_info.back().item.id
		await _step("shop.save", func(): run._save_and_quit(), true)
		if current_scene.continue_button.disabled: return _fail("shop.save")
		await _step("shop.resume", func(): current_scene.continue_button.pressed.emit(), true)
		var resumed = current_scene.current_view.get_child(0)
		if resumed.scene_screen.name != "TavernScreen" or not resumed.room.npc_stock[0].sold:
			return _fail("shop.resume")
		var item = player.bench_items_info.back().item
		if item.id != item_id or not item.sprite_texture.resource_path.begins_with("res://assets/equipment/icons/"):
			return _fail("shop.item")
		await _step("shop.leave", func(): resumed.leave_room())
		if not current_scene.map.visible: return _fail("shop.leave")
		await _done()
		return
	_fail("early.shop missing")


func _done() -> void:
	# Let the silent driver release the short-lived playback streams.
	for player in root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	for frame in 25: await process_frame
	print("ROOM TEST FINISHED ", tag, " ", rows.size())
	quit(0)
