extends SceneTree
## Run headlessly with an isolated APPDATA directory; exercises real profiles and scenes.
var SLOTS: Script
var HERO: Script
var COURSE: Script
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	SLOTS = load("res://custom_nodes/save_slots.gd")
	HERO = load("res://custom_nodes/hero_progression.gd")
	COURSE = load("res://custom_nodes/tutorial_course_progress.gd")
	SLOTS.directory = "user://tutorial_choice_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(SLOTS.directory)
	_check(SLOTS.create_profile(0, "Experienced") == OK, "create experienced profile")
	_check(SLOTS.select(0) == OK, "select experienced profile")
	_check(HERO.choose_journey_guide(false) == OK, "persist skip decision")
	_check(COURSE.state().get("choice") == "skipped", "skip survives a fresh disk read")
	_check(not COURSE.needs_course(), "skipped profile must not be forced into teaching")
	_check(COURSE.begin() == ERR_UNAUTHORIZED, "course cannot overwrite a skip decision")
	_check(COURSE.state().get("choice") == "skipped", "skip remains saved after rejected start")
	_check(SLOTS.create_profile(1, "Beginner") == OK, "create independent beginner profile")
	_check(SLOTS.select(1) == OK, "select beginner profile")
	_check(COURSE.state().get("choice") == "pending", "another profile has its own choice")
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	var menu := current_scene
	menu.get_node("MenuContainer/StartButton").pressed.emit()
	var dialog := menu.get_node_or_null("TutorialChoice")
	_check(is_instance_valid(dialog) and dialog.visible, "Start must ask before launching tutorial")
	_check(COURSE.state().get("choice") == "pending", "showing the question must not choose")
	if not is_instance_valid(dialog):
		await _finish()
		return
	dialog.hide()
	dialog.canceled.emit()
	_check(COURSE.state().get("choice") == "pending", "dismissal does not skip or start")
	menu.get_node("MenuContainer/StartButton").pressed.emit()
	_check(dialog.visible, "dismissed question can be reopened")
	_check(SLOTS.select(0) == OK, "change selected profile while question is open")
	dialog.skip_button.pressed.emit()
	_check(not dialog.visible and current_scene == menu, "stale question cannot launch another profile")
	_check(COURSE.state().get("choice") == "skipped", "stale question cannot change the selected profile")
	menu.get_node("MenuContainer/StartButton").pressed.emit()
	await scene_changed
	_check(current_scene.scene_file_path == "res://scenes/character_selector/character_selector.tscn", "skipped profile starts at leader selection")
	_check(not has_meta("tutorial_course_entry"), "skip does not leave a tutorial launch flag")
	_check(SLOTS.select(1) == OK, "return to unanswered profile")
	await _main_menu()
	menu = current_scene
	menu.get_node("MenuContainer/StartButton").pressed.emit()
	dialog = menu.get_node("TutorialChoice")
	_check(HERO._save(HERO._read()) == OK, "checkpoint pending choice for write failure check")
	var pending_path: String = HERO.profile_path + ".pending"
	_check(DirAccess.make_dir_absolute(pending_path) == OK, "block only the isolated profile write")
	dialog.skip_button.pressed.emit()
	_check(dialog.visible and dialog.error_label.visible, "failed save keeps question open with a retry message")
	_check(current_scene == menu and COURSE.state().get("choice") == "pending", "failed save neither starts a game nor loses the choice")
	_check(DirAccess.remove_absolute(pending_path) == OK, "remove isolated write failure fixture")
	dialog.skip_button.pressed.emit()
	_check(menu.is_inside_tree(), "dialog input must finish before its viewport is removed")
	await scene_changed
	_check(current_scene.scene_file_path == "res://scenes/character_selector/character_selector.tscn", "successful skip retry opens leader selection")
	_check(COURSE.state().get("choice") == "skipped", "successful retry persists choice")
	_check(SLOTS.select(2) == OK, "select an empty profile")
	await _main_menu()
	menu = current_scene
	menu.get_node("MenuContainer/StartButton").pressed.emit()
	var shelf := menu.get_node("SaveSlots")
	shelf.name_input.text = "FirstJourney"
	shelf.name_dialog.confirmed.emit()
	await _settle()
	dialog = menu.get_node("TutorialChoice")
	_check(dialog.visible and COURSE.state().get("choice") == "pending", "creating a profile from Start immediately asks the question")
	dialog.enable_button.pressed.emit()
	await scene_changed
	await _settle()
	_check(current_scene.scene_file_path == "res://scenes/run/run.tscn" and current_scene.get("_tutorial_active") == true, "first-time choice enters the real tutorial course")
	_check(COURSE.state().get("choice") == "started", "tutorial choice survives reload")
	await _main_menu()
	current_scene.get_node("MenuContainer/StartButton").pressed.emit()
	await scene_changed
	await _settle()
	_check(current_scene.get("_tutorial_active") == true, "unfinished course resumes without asking again")
	for stage in range(3):
		_check(COURSE.complete_stage(stage) == OK, "complete tutorial stage %d" % stage)
	await _main_menu()
	current_scene.get_node("MenuContainer/StartButton").pressed.emit()
	await scene_changed
	_check(current_scene.scene_file_path == "res://scenes/character_selector/character_selector.tscn", "completed profile starts a new journey without teaching")
	await _finish()

func _main_menu() -> void:
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await _settle()

func _settle() -> void:
	for index in range(4):
		await process_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("FAIL: ", message)

func _finish() -> void:
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await _settle()
	print("TUTORIAL CHOICE: ", "PASS" if failures.is_empty() else "%d failure(s)" % failures.size())
	quit(0 if failures.is_empty() else 1)
