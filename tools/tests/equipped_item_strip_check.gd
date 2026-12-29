extends SceneTree
## Exercise preparation, combat hover and live item transfer in the real arena.
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok: failures += 1

func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func _mouse(at: Vector2, held := false, click := false) -> void:
	var event: InputEventMouse
	if click:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = held
	else:
		event = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)
	await process_frame
	await process_frame

func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or not OS.get_user_data_dir().replace("\\", "/").contains("/equipment_strip/"):
		push_error("Run with --audio-driver Dummy and isolated user data under equipment_strip/")
		quit(90)
		return
	var player = root.get_node("PlayerStats")
	player.start_new_run(load("res://data/character/warrior.tres"), [] as Array[String], 0, false)
	var gear = load("res://custom_nodes/equipment_catalog.gd")
	var layout = load("res://scenes/arena/battlefield_layout.gd")
	var equipped := [gear.create("iron_fang"), gear.create("reed_vest"), gear.create("hunter_knife")]
	var cat = load("res://data/units/orange_cat.tres").duplicate()
	cat.tier = 3
	cat.stationary = true
	var duck = load("res://data/units/duck.tres").duplicate()
	duck.tier = 2
	var slot := Vector2i(7, 5)
	player.current_units_info.append({"state":cat, "items":equipped, "pos":layout.SAVED_BOARD_ORIGIN + Vector2(slot) * 64, "party_id":"cat"})
	player.current_units_info.append({"state":duck, "items":[gear.create("bark_shield")], "pos":layout.SAVED_BENCH_ORIGIN, "party_id":"duck"})
	var chapters = load("res://data/campaign/chapter_data.gd")
	var room = load("res://data/room/room.gd").new()
	room.type = room.Type.MONSTER
	room.rules_version = 5
	room.room_seed = 311
	chapters.prepare_room_encounter(room)
	var arena = load("res://scenes/arena/arena.tscn").instantiate()
	root.add_child(arena)
	arena.loot_room = room
	arena.battle_stats = chapters.create_encounter(room.battle_stats, 0, room)
	arena.prepare_arena()
	await process_frame
	await process_frame
	var source = arena.arena_unit_grid.get_unit_at_cell(slot)
	var reserve = arena.bench_unit_grid.get_unit_at_cell(Vector2i.ZERO)
	var prep = source.get_node("EquippedItems")
	_check(prep.chips.size() == 3 and prep.chips.all(func(chip): return chip.is_visible_in_tree()), "preparation displays all equipment")
	arena.get_node("UI/StartBattleButton").pressed.emit()
	await process_frame
	await process_frame
	var actor = arena.battle_grid.get_unit_at_cell(slot)
	var strip = actor.get_node("EquippedItems")
	var first: Control = strip.chips[0]
	var badge := first.get_node_or_null("Count") as Label
	_check(badge != null and badge.visible and badge.text == "3" and strip.size == first.size and not strip.chips[1].visible, "single counted combat icon")
	_check(first.get_global_rect().encloses(badge.get_global_rect()), "count stays inside the equipment hitbox")
	var overlay = arena.find_child("EnemySkillMarks", true, false)
	var edge := first.get_global_rect().get_center() - Vector2(40, 0)
	overlay.marks.append(overlay.make_mark("吞沙引潮", "cone", edge, edge + Vector2(100, 100), 200, PI / 2))
	overlay._check_cone_edges()
	_check(strip.modulate.a < 0.25, "cone warnings dim the collapsed strip")
	overlay.marks.pop_back()
	overlay._check_cone_edges()
	_check(is_equal_approx(strip.modulate.a, 1), "warning clearance restores the strip")
	var origin := _center(first)
	await _mouse(origin)
	_check(strip.chips.all(func(chip): return chip.visible) and _center(first).is_equal_approx(origin), "stable anchor expands on hover")
	_check(strip._combat_area().encloses(Rect2(strip.position, strip.size)), "expanded gear stays on the board")
	await _mouse(origin.lerp(_center(strip.chips[1]), 0.5))
	_check(strip.chips[1].visible, "crossing the gap keeps the strip open")
	var second := _center(strip.chips[1])
	await _mouse(second)
	var hover = root.get_node("TooltipHandler").equipment_hover
	_check(hover != null and hover.selected_item == equipped[1], "expanded icons inspect the correct item")
	await _mouse(Vector2(3, 3))
	_check(not strip.chips[1].visible and strip.size == first.size, "leaving folds the equipment")
	# Force the horizontal fallback used when both vertical sides are busy.
	strip._combat_position_index = 6
	strip._refresh_position()
	origin = _center(first)
	second = _center(strip.chips[1])
	await _mouse(origin)
	await _mouse(second)
	var bounds: Rect2 = strip.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, strip.size)
	_check(hover.panel != null and not bounds.intersects(hover.panel.get_global_rect()), "description clears adjacent horizontal equipment")
	await _mouse(second, true, true)
	var drop: Vector2 = reserve.get_node("CollisionShape2D").get_global_transform_with_canvas().origin
	await _mouse(second.lerp(drop, 0.5), true)
	await _mouse(drop, true)
	await _mouse(drop, false, true)
	_check(reserve.item_handler.equipped_items.has(equipped[1]) and not source.item_handler.equipped_items.has(equipped[1]), "live transfer preserves item ownership")
	_check(strip.chips.size() == 2 and strip.chips[0].get_node("Count").text == "2", "counter refreshes after a transfer")
	_check(reserve.get_node("EquippedItems").chips.all(func(chip): return chip.is_visible_in_tree()), "reserves keep full equipment")
	actor.freeze_after_battle()
	await process_frame
	_check(strip.chips[1].visible and not strip.chips[0].get_node("Count").visible, "review restores the full strip")
	arena.queue_free()
	for voice in root.find_children("*", "AudioStreamPlayer", true, false): voice.stop()
	for frame in 15: await process_frame
	quit(failures)
