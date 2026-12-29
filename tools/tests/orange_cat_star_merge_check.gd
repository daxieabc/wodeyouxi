extends SceneTree
## Drives the formal shop with a deterministic isolated party and records its viewport in Movie Maker mode.

const CAT := "orange_cat"
var failures: Array[String] = []
var recording := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var qa_path := OS.get_user_data_dir().replace("\\", "/")
	if not qa_path.contains("/star_merge_preview_20261128/") or AudioServer.get_driver_name() != "Dummy":
		push_error("Use isolated star merge QA data and Dummy audio")
		quit(90)
		return
	recording = DisplayServer.get_name() != "headless"
	if recording:
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
	create_timer(38.0, true, false, true).timeout.connect(func():
		_check(false, "formal merge capture timed out")
		_finish())
	root.get_node("GameSettings").values.reduce_motion = false
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://merge_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	if not _check(slots.create_profile(0, "升星验收") == OK, "isolated profile created"):
		_finish()
		return
	slots.select(0)
	load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false)
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	current_scene.start_button.pressed.emit()
	await scene_changed
	current_scene.start_button.pressed.emit()
	await _frames()
	current_scene.get_node("RosterSelector").start_button.pressed.emit()
	await scene_changed
	var run = current_scene
	if is_instance_valid(run._blessing_layer):
		var picker = run._blessing_layer.get_child(0)
		var choices: Array = picker.offers.filter(func(offer): return offer.id not in ["traveling_garden", "warm_nest"])
		picker.select_blessing(str((choices[0] if not choices.is_empty() else picker.offers[0]).id))
		picker.confirm_button.pressed.emit()
	await _frames(18)
	var room = run.map.rooms.get_children().filter(func(node): return node.available)[0].room
	run.map._on_map_room_selected(room)
	await _frames(38)
	var arena := run.find_child("Arena", true, false) as Node
	if not _check(is_instance_valid(arena), "entered actual battle preparation from the map"):
		_finish()
		return

	var player := root.get_node("PlayerStats")
	var reserve = arena.unit_spawner.bench
	var board_tile := Vector2i(4, 4)
	if not arena.arena_unit_grid.can_place_unit(board_tile):
		board_tile = arena.arena_unit_grid.get_first_empty_tile()
	var result = _spawn(arena, arena.game_area, 1, board_tile)
	var consumed = _spawn(arena, reserve, 1, Vector2i(3, 0))
	var reserve_cat = _spawn(arena, reserve, 2, Vector2i(6, 0))
	_check(result.tier_icon.size == Vector2(15, 14), "one-star label is compact on the board")
	_check(reserve_cat.tier_icon.size == Vector2(27, 14), "two stars fit the compact reserve label")
	_check(result.tier_icon.get("texture") == null, "one-star uses the same custom star drawing as two and three stars")
	var from: Vector2 = consumed.skin.global_position
	arena.capture_party()
	player.gold = 20
	player.recruit_state.capacity[CAT] = 9
	player.recruit_state.owned_copies[CAT] = 5
	player.recruit_state.offers = [CAT, CAT, CAT, CAT, ""]
	player.recruit_state.bought = [false, false, false, false, false]
	arena.card_shop.refresh_from_state()
	if not arena.card_shop.visible:
		await _click(arena.get_node("UI/ShopDrawer"))
	await _frames(22)
	_mark("start")
	await _frames(48 if recording else 2)

	await _click(arena.card_shop.shop_cards.get_child(0))
	_mark("two")
	_check(result.stats.tier == 2, "third copy genuinely upgrades the deployed cat")
	_check(result.tier_icon.size == Vector2(27, 14), "two stars fit the compact board label after a merge")
	var effect = result.animations.upgrade_flash
	_check(is_instance_valid(effect) and is_equal_approx(effect.duration, 0.25), "two-star shop merge has a quarter-second effect")
	_check(is_instance_valid(effect) and effect.get("origins") is PackedVector2Array and from in effect.get("origins"),
		"two-star effect starts a particle cluster at the consumed bench cat")
	await _frames(112 if recording else 24)

	await _click(arena.card_shop.shop_cards.get_child(1))
	await _frames(34 if recording else 4)
	await _click(arena.card_shop.shop_cards.get_child(2))
	await _frames(34 if recording else 4)
	await _click(arena.card_shop.shop_cards.get_child(3))
	_mark("three")
	_check(result.stats.tier == 3 and arena.bench_unit_grid.get_all_units().is_empty(), "ninth purchase completes the cascade at the original board cell")
	_check(result.tier_icon.size == Vector2(39, 14), "three stars fit the compact board label after a merge")
	effect = result.animations.upgrade_flash
	_check(is_instance_valid(effect) and is_equal_approx(effect.duration, 0.55), "cascading shop merge plays the three-star effect")
	var picker = arena.evolution_panel
	await _frames(40)
	_check(result.stats.evolution_branch == -1 and not picker.visible, "the picker waits until explicitly requested")
	await _click(picker.marker_for(result))
	_check(picker.visible and picker._branches.size() == 2, "the animal has two paths")
	await _click(picker._close_button)
	_check(result.stats.evolution_branch == -1, "later preserves both choices")
	await _click(picker.marker_for(result))
	await _click(picker._branches[0])
	await _frames(5)
	_mark("evolution")
	await _click(picker._confirm)
	await _frames(6)
	_check(result.stats.evolution_branch == 0 and not picker.visible, "commit the first path")
	if not recording:
		await _check_automatic_merge(arena, reserve, player)
		_check(result.stats.evolution_branch == 0 and load("res://custom_nodes/evolution_service.gd").discovered().get(CAT) == 3, "same species, two independent discoveries")
		unload_current_scene()
		# Fixed simulation frames can finish before the Dummy mixer has
		# released the victory sound. Stop those test voices explicitly.
		await _frames(3)
		for voice in root.get_node("UISounds").get_children():
			if voice is AudioStreamPlayer: voice.stop()
		# Dummy audio runs on the wall clock, even with --fixed-fps.
		OS.delay_msec(150)
		await _frames(12)
	_finish()

func _check_automatic_merge(arena, reserve, player: Node) -> void:
	# A separate 3-star merge in the same expedition can still show its stars.
	var first = _spawn(arena, reserve, 2, Vector2i(1, 0))
	_spawn(arena, reserve, 2, Vector2i(4, 0))
	_spawn(arena, reserve, 2, Vector2i(6, 0))
	await _frames(6)
	_check(first.stats.tier == 3 and first.animations.upgrade_flash.duration == 0.55,
		"automatic reserve merge uses the same three-star effect")
	var picker = arena.evolution_panel
	await _frames(40)
	var farewell = arena.farewell_button
	var before_gold: int = player.gold
	var before_position: Vector2 = first.global_position
	var drag = first.drag_and_drop
	drag._start_dragging()
	drag._pointer = farewell.get_global_transform_with_canvas() * (farewell.size / 2)
	drag._drop()
	_check(farewell.pending == first and first.global_position == before_position and player.gold == before_gold, "dragging three stars asks before removing")
	var cancel := InputEventMouseButton.new()
	cancel.button_index = MOUSE_BUTTON_RIGHT
	cancel.pressed = true
	root.push_input(cancel)
	await _frames(3)
	_check(farewell.pending == null and first.is_in_group("units") and player.gold == before_gold, "right click leaves unit and wallet intact")
	drag._start_dragging()
	drag._pointer = farewell.get_global_transform_with_canvas() * (farewell.size / 2)
	root.focus_exited.emit()
	_check(not drag.dragging and first.global_position == before_position and not farewell.pending, "focus loss cancels dragging")
	await _check_farewell_transaction(arena, reserve, player)
	var start = arena.get_node("UI/StartBattleButton")
	await _click(start)
	await _frames(10)
	var handler = arena.get_node("BattleHandler")
	if not _check(handler.elapsed > 0 and arena.unit_spawner.game_state.is_battling(), "formal battle started"): return
	_check(farewell.disabled, "farewell locked during combat")
	var clock: float = handler.elapsed
	var snapshot := _battle_snapshot(handler)
	await _click(picker.marker_for(first))
	if not _check(paused and picker.visible, "reserve evolution pauses active combat"): return
	await _click(picker._branches[0])
	await _frames(60)
	await _click(picker._branches[1])
	await _frames(60)
	_check(_battle_snapshot(handler) == snapshot and clock == handler.elapsed, "clock, stats, HP, movement and attack timers frozen for 120 frames")
	await _click(picker._close_button)
	await _frames(4)
	_check(not paused and handler.elapsed > clock and first.stats.evolution_branch == -1, "later resumes without choosing")
	for frame in 240:
		if get_nodes_in_group("player_units").any(func(actor): return actor.attack_timer.time_left > 0.0): break
		await process_frame
	_check(get_nodes_in_group("player_units").any(func(actor): return actor.attack_timer.time_left > 0.0), "an attack is on cooldown")
	snapshot = _battle_snapshot(handler)
	await _click(picker.marker_for(first))
	await _click(picker._branches[1])
	await _frames(60)
	_check(paused and snapshot == _battle_snapshot(handler), "attacks and damage remain frozen at melee range")
	clock = handler.elapsed
	await _click(picker._confirm)
	await _frames(5)
	_check(not paused and handler.elapsed > clock, "confirmation resumes the same fight")
	_check(first.stats.evolution_branch == 1 and player.current_units_info.size() == 2, "second cat can choose a different path")
	print("LIVE COMBAT PAUSE: ", snapshot.size() - 1, " actors, 180 frames, resumed at ", handler.elapsed)
	for step in 900:
		if not arena.unit_spawner.game_state.is_battling(): break
		await process_frame
	_check(not arena.unit_spawner.game_state.is_battling(), "combat completes after both resumes")

func _check_farewell_transaction(arena, reserve, player: Node) -> void:
	var spare = _spawn(arena, reserve, 3, Vector2i(7, 0))
	var gear = load("res://custom_nodes/equipment_catalog.gd").create("iron_fang")
	_check(spare.item_handler.add_item(gear), "equip a three-star reserve")
	player.recruit_state.capacity[CAT] = 27
	player.recruit_state.owned_copies[CAT] = 27
	arena.capture_party()
	await _frames(5)
	var wallet: int = player.gold
	var amount: int = spare.stats.get_gold_value()
	var button = arena.farewell_button
	_check(button.request_farewell(spare) and button.pending == spare and player.gold == wallet, "other inputs also request three-star confirmation")
	await _click(button)
	await _frames(4)
	_check(not is_instance_valid(spare) and player.gold == wallet + amount and player.current_units_info.size() == 2, "farewell returns exactly the quoted gold and retires only the chosen unit")
	_check(player.recruit_state.owned_copies[CAT] == 18, "three stars return nine copies to stock")
	_check(player.bench_items_info.filter(func(entry): return entry.item == gear).size() == 1, "the same equipment returns once")
	print("FAREWELL: ", amount, " gold, nine copies, one equipped item checked")

func _battle_snapshot(handler) -> Array:
	var state := [handler.combat_statistics.elapsed]
	for actor in get_nodes_in_group("player_units") + get_nodes_in_group("enemy_units"):
		state.append([actor.get_instance_id(), actor.global_position, actor.stats.health, actor.attack_timer.time_left])
	return state

func _spawn(arena, area, tier: int, tile: Vector2i):
	var stats = load("res://data/units/%s.tres" % CAT).duplicate(true)
	stats.tier = tier
	stats.reset_health()
	stats.reset_mana()
	return arena.unit_spawner.spawn_player_unit(stats, area.get_global_from_tile(tile) - Vector2(32, 32))

func _click(button: Button) -> void:
	if not _check(is_instance_valid(button) and button.is_visible_in_tree(), "the intended control is visible"): return
	if not recording:
		button.pressed.emit()
	else:
		var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
		var movement := InputEventMouseMotion.new()
		movement.position = point
		movement.global_position = point
		Input.parse_input_event(movement)
		await process_frame
		for pressed: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = pressed
			event.position = point
			event.global_position = point
			Input.parse_input_event(event)
			await process_frame
		movement = InputEventMouseMotion.new()
		movement.position = Vector2(8, root.size.y - 60)
		movement.global_position = movement.position
		Input.parse_input_event(movement)
	await process_frame

func _frames(count := 6) -> void:
	for _frame in count: await process_frame

func _mark(label: String) -> void:
	if recording: print("CAPTURE ", label, " ", Engine.get_frames_drawn())

func _check(ok: bool, description: String) -> bool:
	if not ok:
		failures.append(description)
		print("FAIL: ", description)
	return ok

func _finish() -> void:
	print("ORANGE CAT STAR MERGE: ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
