extends SceneTree
## Exercise the real profile shelf using an isolated APPDATA directory.
var slots: Script
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://profile_creation_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	_check(slots.COUNT == 10, "storage supports ten profiles")
	var last_slot: int = slots.COUNT - 1
	_check(slots.create_profile(0, "First") == OK, "create first occupied profile")
	for slot in range(2, last_slot):
		_check(slots.create_profile(slot, "Profile %d" % (slot + 1)) == OK, "fill another position")
	_check(slots.create_profile(last_slot, "Last") == OK, "create last occupied profile")
	_check(slots.select(last_slot) == OK, "start browsing at last occupied position")
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	current_scene.saves_button.pressed.emit()
	await _settle()
	var shelf = current_scene.get_node("SaveSlots")
	var journal: TextureRect = shelf.panel.get_node("JournalArtwork")
	var spread := journal.get_global_rect()
	var spine_x := spread.get_center().x
	var list := shelf.panel.get_node_or_null("ProfileList") as ScrollContainer
	_check(list != null and shelf.cards.size() == 10, "left page lists all ten profiles")
	if list != null:
		var bounds := list.get_global_rect()
		_check(spread.encloses(bounds) and bounds.end.x < spine_x, "scrollable profiles fit on the left page")
		_check(list.scroll_vertical > 0 and bounds.encloses(shelf.cards[last_slot].get_global_rect()), "opening the archive reveals the active last profile")
	for value: Label in shelf.detail_values.values():
		var row := value.get_global_rect()
		_check(spread.encloses(row) and row.position.x > spine_x, "progress value fits on the right page")
	_check(shelf.detail_values["Coins"].text == str(slots.profile_summary(last_slot).coins), "right page shows the selected profile's coins")
	_check(not shelf.new_button.disabled, "new profile is clickable while an occupied profile is selected")
	shelf.new_button.pressed.emit()
	_check(shelf.selected_slot == 1 and shelf.pending_create_slot == 1, "search wraps past occupied positions to the available middle position")
	for index in shelf.cards.size():
		_check(shelf.cards[index].button_pressed == (index == 1), "only the selected empty position is highlighted")
	_check(shelf.detail_values["Coins"].text == "—", "empty position clears the previous profile's coins")
	_check(shelf.name_dialog.visible, "new profile opens the name dialog for the empty position")
	if not shelf.name_dialog.visible:
		await _finish()
		return
	shelf.name_dialog.hide()
	shelf.name_dialog.canceled.emit()
	_check(not slots.profile_summary(1).occupied, "cancel leaves the available position empty")
	_check(slots.selected() == last_slot, "browsing and cancel do not switch the active profile")
	if list != null:
		await _settle()
		_check(list.get_global_rect().encloses(shelf.cards[1].get_global_rect()), "programmatic selection reveals the empty position")
	shelf.new_button.pressed.emit()
	_check(shelf.pending_create_slot == 1, "an already selected empty position can be used immediately")
	shelf.name_input.text = "Middle"
	shelf.name_dialog.confirmed.emit()
	await _settle()
	_check(slots.profile_summary(1).name == "Middle" and slots.selected() == 1, "confirmation creates and activates the empty profile")
	_check(slots.profile_summary(0).name == "First" and slots.profile_summary(last_slot).name == "Last", "existing profile names remain unchanged")
	_check(not current_scene.has_node("SaveSlots"), "successful creation returns to the main menu")
	current_scene.saves_button.pressed.emit()
	await _settle()
	shelf = current_scene.get_node("SaveSlots")
	var before := _profile_files()
	_check(not shelf.new_button.disabled, "the button remains clickable when every position is occupied")
	shelf.new_button.pressed.emit()
	_check(not shelf.name_dialog.visible and shelf.pending_create_slot == -1, "full shelf does not open a creation dialog")
	_check(not shelf.status.text.is_empty() and shelf.status.text != "双击档案可改名", "full shelf explains why no profile can be created")
	_check(before == _profile_files(), "clicking new on a full shelf does not modify any profile file")
	_check(slots.create_profile(slots.COUNT, "Over capacity") == ERR_INVALID_PARAMETER, "creation rejects a position beyond capacity")
	_check(slots.delete_profile(slots.COUNT) == ERR_INVALID_PARAMETER, "deletion rejects a position beyond capacity")
	_check(before == _profile_files(), "invalid positions do not modify the last profile")
	await _finish()

func _profile_files() -> Dictionary:
	var result := {}
	for filename in DirAccess.get_files_at(slots.directory):
		result[filename] = FileAccess.get_sha256(slots.directory.path_join(filename))
	return result

func _settle() -> void:
	for index in range(6): await process_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("FAIL: ", message)

func _finish() -> void:
	if is_instance_valid(current_scene): current_scene.queue_free()
	await _settle()
	print("PROFILE CREATION: ", "PASS" if failures.is_empty() else "%d failure(s)" % failures.size())
	quit(0 if failures.is_empty() else 1)
