extends SceneTree
## Exercises the real menu and bestiary, using isolated player data.
const REPORT_DIR := "res://artifacts/bestiary_motion_20261101"
const DIRECTIONS := ["right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"]
var failures: Array[String] = []
var checked_directions := 0
var guide: Control

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(OS.get_user_data_dir().contains("bestiary_motion_20261101"), "test must use isolated player data")
	if not failures.is_empty():
		_finish()
		return
	DirAccess.make_dir_recursive_absolute(REPORT_DIR)
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://motion_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	_check(slots.create_profile(0, "图鉴动作检查") == OK, "create isolated profile")
	_check(slots.select(0) == OK, "select isolated profile")
	root.size = Vector2i(1280, 720)
	if "--capture-motion" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_WINDOWED
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	current_scene.get_node("MenuContainer/BestiaryButton").pressed.emit()
	guide = current_scene.get_node("Bestiary")
	await _settle()
	for name in ["PreviewIdle", "PreviewWalk", "PreviewAttack"]:
		_check(guide.find_child(name, true, false) != null, "player can choose " + name)
	if not failures.is_empty():
		_finish()
		return
	guide.select_entry("rhino")
	_check(not guide.find_child("PreviewAttack", true, false).is_visible_in_tree(), "locked animals do not expose animation previews")
	var catalog = load("res://data/roster/animal_catalog.gd").get_animals()
	var progression = load("res://custom_nodes/hero_progression.gd")
	var profile: ConfigFile = progression._read()
	var ids: Array[String] = []
	var copies := {}
	for entry in catalog:
		ids.append(entry.id)
		copies[entry.id] = 1
	profile.set_value("collection", "unlocked_ids", ids)
	profile.set_value("collection", "copies", copies)
	_check(progression._save(profile) == OK, "unlock only the isolated test collection")
	guide._refresh_list()
	for entry in catalog:
		guide.select_entry(entry.id)
		for tier in range(1, 4):
			guide.set_tier(tier)
			var original: SpriteFrames = guide.displayed_stats.get_sprite_frames()
			var original_loop := original.get_animation_loop(&"attack_right")
			var original_duration := original.get_frame_duration(&"attack_right", original.get_frame_count(&"attack_right") - 1)
			guide.find_child("PreviewWalk", true, false).pressed.emit()
			for direction in DIRECTIONS:
				guide.rotation_index = DIRECTIONS.find(direction)
				guide.rotate_preview(0)
				var sprite: AnimatedSprite2D = guide.previews[1]
				_check(sprite.animation == StringName("walk_" + direction), "%s tier %d walk facing %s" % [entry.id, tier, direction])
				var walk_frames := sprite.sprite_frames.get_frame_count(sprite.animation)
				_check(walk_frames == 8 and walk_frames == original.get_frame_count(sprite.animation), "%s tier %d previews all eight production walk frames" % [entry.id, tier])
				_check(is_equal_approx(sprite.sprite_frames.get_animation_speed(sprite.animation), 10.0), "%s tier %d previews the 10 FPS walk" % [entry.id, tier])
				for preview in guide.previews:
					_check(preview.current_action == &"walk", "all preview views keep the selected action")
			guide.find_child("PreviewAttack", true, false).pressed.emit()
			for direction in DIRECTIONS:
				guide.rotation_index = DIRECTIONS.find(direction)
				guide.rotate_preview(0)
				var sprite: AnimatedSprite2D = guide.previews[1]
				var clip := StringName("attack_" + direction)
				_check(sprite.animation == clip, "%s tier %d attack facing %s" % [entry.id, tier, direction])
				var expected_count := 1 if entry.id == "pig" else original.get_frame_count(clip)
				_check(sprite.sprite_frames.get_frame_count(clip) == expected_count, "%s tier %d correct attack or standing fallback" % [entry.id, tier])
				var texture: AtlasTexture = sprite.sprite_frames.get_frame_texture(clip, 0)
				if expected_count == 1:
					_check(not sprite.is_playing() and sprite.frame == 0, "missing attack remains a still direction image")
					_check(texture == original.get_frame_texture(StringName("idle_" + direction), 0), "fallback uses the actual directional standing frame")
				else:
					_check(texture == original.get_frame_texture(clip, 0), "preview uses the production attack artwork")
				checked_directions += 1
			_check(original.get_animation_loop(&"attack_right") == original_loop, "guide does not change combat animation looping")
			_check(is_equal_approx(original.get_frame_duration(&"attack_right", original.get_frame_count(&"attack_right") - 1), original_duration), "guide does not change combat frame timing")
		if failures.size() > 20: break
	guide.select_entry("panda")
	guide.set_tier(1)
	guide.find_child("PreviewWalk", true, false).pressed.emit()
	var seen := {}
	for i in 50:
		seen[guide.previews[1].frame] = true
		await create_timer(0.02).timeout
	_check(seen.size() == 8, "walking advances through all eight frames")
	guide.find_child("PreviewAttack", true, false).pressed.emit()
	var loops := [0]
	guide.previews[1].animation_looped.connect(func(): loops[0] += 1)
	await create_timer(2.5).timeout
	_check(loops[0] >= 2 and guide.previews[1].current_action == &"attack", "attack preview repeats instead of returning permanently to idle")
	await _capture("panda_attack")
	guide.select_entry("orange_cat")
	guide.rotation_index = 1
	guide.rotate_preview(0)
	await _capture("orange_cat_attack")
	guide.select_entry("pig")
	guide.rotation_index = 6
	guide.rotate_preview(0)
	await create_timer(0.3).timeout
	_check(not guide.previews[1].is_playing() and guide.previews[1].frame == 0, "rear fallback does not play a breathing animation")
	await _capture("pig_attack_fallback")
	guide.find_child("PreviewWalk", true, false).pressed.emit()
	await _capture("pig_walk")
	guide.set_category("equipment")
	_check(not guide.find_child("PreviewWalk", true, false).is_visible_in_tree(), "equipment hides animal animation controls")
	guide.set_category("animals")
	guide.set_search("no-such-animal-000")
	_check(not guide.find_child("PreviewAttack", true, false).is_visible_in_tree(), "empty search clears animation controls")
	guide.set_search("")
	root.get_node("GameLocale").set_language("en")
	await _settle()
	for name in ["PreviewIdle", "PreviewWalk", "PreviewAttack"]:
		var button: Button = guide.find_child(name, true, false)
		_check(guide.get_global_rect().encloses(button.get_global_rect()), "translated action button stays on screen")
	await _capture("english_controls")
	guide._close()
	await _settle()
	_finish()

func _settle() -> void:
	for i in 8: await process_frame

func _capture(name: String) -> void:
	if "--capture-motion" not in OS.get_cmdline_user_args(): return
	await _settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(REPORT_DIR.path_join(name + ".png"))

func _check(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func _finish() -> void:
	var report := {"passed": failures.is_empty(), "animal_tier_directions": checked_directions, "failures": failures}
	FileAccess.open(REPORT_DIR.path_join("regression.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print("BESTIARY MOTION: ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
