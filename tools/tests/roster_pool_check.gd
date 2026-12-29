extends SceneTree
## Run with APPDATA and LOCALAPPDATA set to artifacts/roster_pool_1215/profile
## and --audio-driver Dummy. Add --headless for logic checks without captures.
## Append -- --starter to use the unmodified starter collection and save starter.png only.
const REPORT := "res://artifacts/roster_pool_1215"
var failures: Array[String] = []
var rendered: bool
var starter := "--starter" in OS.get_cmdline_user_args()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var profile_dir := ProjectSettings.globalize_path(REPORT + "/profile/").replace("\\", "/")
	var user_path := OS.get_user_data_dir().replace("\\", "/")
	if not user_path.to_lower().begins_with(profile_dir.to_lower()) or AudioServer.get_driver_name() != "Dummy":
		push_error("Set the isolated roster_pool_1215/profile as APPDATA and use --audio-driver Dummy")
		quit(90)
		return
	rendered = DisplayServer.get_name() != "headless"
	create_timer(70.0, true, false, true).timeout.connect(func():
		_check(false, "opening roster timed out")
		_finish())
	if rendered:
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
	root.get_node("GameSettings").values.reduce_motion = true
	var slots = load("res://custom_nodes/save_slots.gd")
	var hero = load("res://custom_nodes/hero_progression.gd")
	slots.directory = "user://pool_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	if not _check(slots.create_profile(0, "招募池验证") == OK and slots.select(0) == OK, "isolated profile created"):
		_finish()
		return
	hero.choose_journey_guide(false)
	var profile: ConfigFile = hero._read()
	var copies: Dictionary = profile.get_value("collection", "copies", {}).duplicate()
	if starter:
		_check(_same_cards(copies.keys(), hero.get_starter_ids()) and copies.values().all(func(n): return n == 1), "original one-copy starter profile")
	else:
		var ids: Array[String] = []
		for entry in load("res://data/roster/animal_catalog.gd").get_animals():
			ids.append(entry.id)
			copies[entry.id] = hero.MAX_COPIES
		profile.set_value("collection", "unlocked_ids", ids)
		profile.set_value("collection", "copies", copies)
		if not _check(hero._save(profile) == OK, "complete collection saved in isolated profile"):
			_finish()
			return
	print("ROSTER COLLECTION ", copies.size(), " starter=", starter)
	var locale = root.get_node("GameLocale")
	locale.set_language("zh_CN")
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await _settle()
	await _click(current_scene.start_button)
	if not _check(is_instance_valid(current_scene) and current_scene.scene_file_path.contains("character_selector"), "title opens leader selection"):
		_finish()
		return
	await _click(current_scene.start_button)
	var view = current_scene.get_node_or_null("RosterSelector")
	if not _check(is_instance_valid(view) and view.is_visible_in_tree(), "leader selected and roster visible"):
		_finish()
		return
	await _capture("starter" if starter else "default")
	var rules = load("res://scenes/roster_selector/roster_rules.gd")
	if not _check(view.tabs.size() == 5 and view.column_lists.size() == 5, "five recruitment costs"):
		_finish()
		return
	var selected: Array = view.selected_ids.duplicate()
	_check(rules.counts(view.selected_ids) == rules.QUOTAS and not view.start_button.disabled, "default pool valid")
	var visible_ids := []
	var locked := 0
	for index in [1, 2, 3, 4, 0]:
		await _click(view.tabs[index])
		_check(view.current_cost == index + 1 and not view.animal_buttons.is_empty(), "tab selects cost %d" % (index + 1))
		_check(view.selected_ids == selected, "tabs preserve pool")
		_check(view.column_lists[index] is HBoxContainer and view.column_lists[index].get_child_count() == rules.QUOTAS[index], "cost row has fixed quota")
		_check_row(view, index)
		for id in view.animal_buttons:
			_check(rules._costs()[id] == index + 1, "only matching candidates shown")
			visible_ids.append(id)
			_check(view.animal_buttons[id].disabled == (selected.count(id) >= int(copies.get(id, 0))), "availability respects owned copies for " + id)
		var stack = view.grid.get_node_or_null("LockedStack")
		if stack: locked += int(stack.get_meta("locked_count"))
	_check(_same_cards(visible_ids, copies.keys()), "candidate pages list only owned animals")
	_check(visible_ids.size() + locked == hero.total_animals(), "hidden companions represented in locked stacks")
	var first = view.column_lists[0].get_child(0)
	var outgoing := str(first.get_meta("animal_id", ""))
	if not _check(not outgoing.is_empty() and first in view.pool_cards_for(outgoing), "first occupied slot has an animal"):
		_finish()
		return
	await _click(first)
	await _capture("empty")
	_check(view.start_button.disabled and view.selected_ids.size() == selected.size() - 1, "vacancy prevents departure")
	_check(view.column_lists[0].get_child_count() == rules.QUOTAS[0] and view.column_lists[0].get_children().any(func(slot): return str(slot.name).begins_with("Empty")), "slot preserved as placeholder")
	await _click(view.tabs[2])
	await _click(view.column_lists[0].find_child("Empty*", false, false))
	_check(view.current_cost == 1 and view.start_button.disabled, "vacancy links to the matching cost")
	await _candidate(view, outgoing)
	_check(_same_cards(view.selected_ids, selected) and not view.start_button.disabled and view.swap_id == "", "empty slot refilled directly")
	selected = view.selected_ids.duplicate()
	var incoming := ""
	for id in view.animal_buttons:
		if not selected.has(id) and not view.animal_buttons[id].disabled:
			incoming = id
			break
	if not _check(not incoming.is_empty(), "unused same-cost candidate available"):
		_finish()
		return
	await _candidate(view, incoming)
	await _capture("swap")
	_check(view.swap_id == incoming and view.selected_ids == selected, "full cost stages an explicit replacement")
	_check(view.start_button.disabled, "pending replacement blocks accidental departure")
	for idx in 5:
		for card in view.column_lists[idx].get_children():
			_check(card.disabled == (idx != 0), "replacement limited to the matching cost")
	if not _check(not view.pool_cards_for(outgoing).is_empty(), "outgoing card still available"):
		_finish()
		return
	await _click(view.pool_cards_for(outgoing)[0])
	await _capture("filled")
	var expected := selected.duplicate()
	expected.erase(outgoing)
	expected.append(incoming)
	_check(view.swap_id == "" and _same_cards(view.selected_ids, expected), "exactly one same-cost card swapped")
	if starter:
		_check(view.animal_buttons[incoming].disabled and not view.animal_buttons[outgoing].disabled, "starter stock follows the exchange")
	_check(not view.start_button.disabled and rules.counts(view.selected_ids) == rules.QUOTAS, "swapped pool valid")
	var committed: Array = view.selected_ids.duplicate()
	await _candidate(view, outgoing)
	_check(view.swap_id == outgoing and view.selected_ids == committed, "second candidate staged")
	await _pointer(Vector2(12, 12), MOUSE_BUTTON_RIGHT)
	_check(view.swap_id == "" and view.selected_ids == committed, "right-click cancels without editing")
	await _candidate(view, outgoing)
	await _candidate(view, outgoing)
	_check(view.swap_id == "" and view.selected_ids == committed, "second click on candidate cancels")
	await _candidate(view, outgoing)
	await _click(view.tabs[3])
	_check(view.swap_id == "" and view.selected_ids == committed, "changing costs clears pending swap")
	locale.set_language("de")
	await _settle()
	await _click(view.tabs[1])
	_check(view.current_cost == 2 and view.selected_ids == committed, "German cost tab is clickable")
	for i in 5: _check_row(view, i)
	await _capture("de")
	locale.set_language("zh_CN")
	await _settle()
	await _click(view.start_button)
	if not _check(is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("run.tscn"), "departure enters expedition"):
		_finish()
		return
	var run = current_scene
	_check(root.get_node("PlayerStats").candidate_ids == committed, "expedition inherits edited pool")
	if not _check(is_instance_valid(run._blessing_layer), "first blessing shown"):
		_finish()
		return
	var picker = run._blessing_layer.get_child(0)
	await _click(picker.cards[picker.offers[0].id])
	await _click(picker.confirm_button)
	await _settle(12)
	var room_type = load("res://data/room/room.gd").Type.MONSTER
	var available: Array = run.map.rooms.get_children().filter(func(node): return node.available and node.room.type == room_type)
	if not _check(run.map.can_enter_rooms and not available.is_empty(), "map offers first combat room"):
		_finish()
		return
	var room = available[0]
	if rendered:
		await _pointer(room.get_global_transform_with_canvas().origin)
	else:
		run.map._on_map_room_selected(room.room)
	await _settle(35)
	_check(is_instance_valid(run.find_child("Arena", true, false)), "entered first combat room")
	_check(root.get_node("PlayerStats").candidate_ids == committed, "room retains edited roster")
	unload_current_scene()
	await create_timer(1.6, true, false, true).timeout
	_finish()

func _check_row(view, index: int) -> void:
	var previous := Rect2()
	var screen: Rect2 = view.get_viewport_rect()
	for slot in view.column_lists[index].get_children():
		var bounds: Rect2 = slot.get_global_rect()
		_check(slot.is_visible_in_tree() and screen.encloses(bounds), "entire cost %d row visible" % (index + 1))
		_check(not previous.intersects(bounds), "cards do not overlap")
		previous = bounds

func _same_cards(a: Array, b: Array) -> bool:
	var lhs := a.duplicate()
	var rhs := b.duplicate()
	lhs.sort()
	rhs.sort()
	return lhs == rhs

func _candidate(view, id: String) -> void:
	if not _check(view.animal_buttons.has(id), "candidate " + id + " available"): return
	var button: Button = view.animal_buttons[id]
	var node := button.get_parent()
	while node and node != view:
		if node is ScrollContainer: node.ensure_control_visible(button)
		node = node.get_parent()
	await _settle(3)
	await _click(button)

func _click(button: Button) -> void:
	if not _check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, "enabled visible control"): return
	if rendered:
		await _pointer(button.get_global_transform_with_canvas() * (button.size * .5))
	else:
		button.pressed.emit()
		await _settle()

func _pointer(point: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	_move(point)
	await _settle(3)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = which
		event.pressed = down
		event.button_mask = (1 << (which - 1)) if down else 0
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)
		await _settle(3)
	await _settle()

func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	Input.parse_input_event(event)

func _capture(stem: String) -> void:
	if not rendered or (starter and stem != "starter"): return
	_move(Vector2(2, 2))
	await create_timer(.52, true, false, true).timeout
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(REPORT.path_join(stem + ".png")) == OK, "saved " + stem)

func _settle(n := 8) -> void:
	for _frame in n: await process_frame

func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
		print("FAIL ", message)
	return condition

func _finish() -> void:
	print("ROSTER POOL ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
