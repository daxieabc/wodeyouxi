extends SceneTree
## Inspect production screens with isolated APPDATA; never creates a playable test mode.
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const TYPOGRAPHY := preload("res://scenes/ui/pixel_typography.gd")
const FONT_PATH := "res://assets/font/unifont/unifont-18.0.01.otf"
var failures: Array[String] = []
var snapshots: Array[Dictionary] = []
var layout_warnings: Array[Dictionary] = []
var missing_glyphs: Dictionary = {}
var audit_dir := "res://artifacts/ui_typography"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(audit_dir)
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://pixel_font_audit_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	slots.create_profile(0, "字体检查")
	slots.select(0)
	load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false)
	root.size = Vector2i(1280, 720)
	if "--capture-font-preview" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
	for character in "桉猕蝾阈颚鹫鼹龛":
		if not PIXELS.FONT.has_char(character.unicode_at(0)):
			failures.append("Missing pixel fallback for " + character)
	_audit_enemy_tags()
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await _capture("main")
	current_scene.saves_button.pressed.emit()
	await _capture("profiles")
	var profiles = current_scene.get_node("SaveSlots")
	profiles.new_button.pressed.emit()
	await _capture("profile_name")
	profiles.name_dialog.hide()
	profiles.name_dialog.canceled.emit()
	await _capture("profiles_canceled")
	profiles.back_button.pressed.emit()
	await _settle()
	current_scene.get_node("MenuContainer/BestiaryButton").pressed.emit()
	await _capture("bestiary")
	current_scene.get_node("Bestiary").queue_free()
	await _settle()
	current_scene.collection_button.pressed.emit()
	await _capture("collection")
	current_scene.get_node("AnimalCollection").queue_free()
	await _settle()
	current_scene.settings_button.pressed.emit()
	await scene_changed
	for tab in current_scene.navigation.size():
		current_scene.navigation[tab].pressed.emit()
		await _capture("settings_%d" % tab)
	current_scene.back_button.pressed.emit()
	await scene_changed
	current_scene.start_button.pressed.emit()
	await scene_changed
	await _capture("character_selector")
	current_scene.start_button.pressed.emit()
	await _capture("roster")
	var roster = current_scene.get_node("RosterSelector")
	roster.start_button.pressed.emit()
	await scene_changed
	await _capture("chapter_blessing")
	var run = current_scene
	if is_instance_valid(run._blessing_layer):
		var picker = run._blessing_layer.get_child(0)
		var heading: Control = picker.get_node("ChoicePanel/ChapterHeading")
		if heading.get_node("Chapter").get_rect().intersects(heading.get_node("Title").get_rect()):
			failures.append("Chapter number overlaps the blessing title")
		picker.select_blessing(str(picker.offers[0].id))
		picker.confirm_button.pressed.emit()
	await _capture("map")
	var available: Array = run.map.rooms.get_children().filter(func(room): return room.available)
	if available.is_empty():
		failures.append("No available room in a fresh expedition")
	else:
		run.map._on_map_room_selected(available[0].room)
		await _capture("first_room")
		run.pause_menu._pause()
		await _capture("pause")
		paused = false
	var console = root.get_node("DeveloperConsole")
	console.open_console()
	await _capture("console")
	if not missing_glyphs.is_empty(): failures.append("Missing glyphs: %s" % str(missing_glyphs.keys()))
	var output := FileAccess.open(audit_dir + "/font_audit.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"screens": snapshots, "failures": failures, "layout_warnings": layout_warnings, "missing_glyphs": missing_glyphs}, "\t"))
	print("PIXEL UI AUDIT: ", "PASS" if failures.is_empty() else "FAIL", "; screens=", snapshots.size(), "; layout warnings=", layout_warnings.size(), "; missing glyphs=", missing_glyphs.size())
	for failure in failures: print("FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)

func _audit_enemy_tags() -> void:
	var unit_script = load("res://scenes/unit/unit.gd")
	var tag_script = load("res://scenes/arena/enemy_preparation_tag.gd")
	var font: Font = tag_script.CHIP_FONT
	var checked := 0
	for filename in DirAccess.get_files_at("res://data/enemies"):
		if not filename.ends_with(".tres"): continue
		var stats = load("res://data/enemies/" + filename)
		if not stats.get("footprint") is Vector2i: continue
		var unit = unit_script.new()
		unit.stats = stats
		var tag = tag_script.new()
		tag.setup(unit)
		for caption: String in tag.tag_titles:
			var measured := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, tag._font_size)
			if measured.x > tag._chip_size.x:
				failures.append("%s clips mechanic %s" % [filename, caption])
		if tag.size.x > stats.footprint.x * 64:
			failures.append("%s has labels wider than its deployment cells" % filename)
		checked += 1
		tag.free()
		unit.free()
	print("Checked mechanic labels for ", checked, " enemies")

func _settle() -> void:
	for index in range(12): await process_frame

func _capture(screen: String) -> void:
	await _settle()
	if "--capture-font-preview" in OS.get_cmdline_user_args() and screen in ["main", "profiles", "profiles_canceled", "bestiary", "settings_0", "first_room"]:
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(audit_dir + "/%s.png" % screen)
	var counts := {"controls": 0, "faces": 0}
	_inspect(root, screen, counts)
	snapshots.append({"screen": screen, "controls": counts.controls, "faces": counts.faces})
	print("Checked ", screen, ": ", counts.controls, " text controls")

func _inspect(node: Node, screen: String, counts: Dictionary) -> void:
	if node is Label or node is BaseButton or node is RichTextLabel or node is LineEdit or node is TextEdit or node is PopupMenu:
		counts.controls += 1
		var roles := ["normal", "bold", "italics", "bold_italics", "mono"] if node is RichTextLabel else [""]
		for role: String in roles:
			var key := role + "_font" if not role.is_empty() else "font"
			var size_key := role + "_font_size" if not role.is_empty() else "font_size"
			var face: Font = node.get_theme_font(key)
			var pixels: int = node.get_theme_font_size(size_key)
			if node is Label and node.label_settings:
				if node.label_settings.font: face = node.label_settings.font
				pixels = node.label_settings.font_size
			counts.faces += 1
			if node is Label and node.name == &"LeaderStory" and node.get_parent().name == &"LeaderStoryPanel":
				if pixels != TYPOGRAPHY.PROPORTIONAL_BODY_SIZE or not TYPOGRAPHY.is_proportional_font(face, pixels):
					failures.append("%s %s must use the 20px proportional story font" % [screen, node.get_path()])
				continue
			if TYPOGRAPHY.uses_native_override(face, pixels):
				continue
			var base := face
			while base is FontVariation: base = base.base_font
			if base.resource_path != FONT_PATH:
				failures.append("%s %s %s uses %s" % [screen, node.get_path(), key, base.resource_path])
			if pixels < PIXELS.FONT_GRID or pixels % PIXELS.FONT_GRID != 0:
				failures.append("%s %s has resampled %dpx text" % [screen, node.get_path(), pixels])
		if node is Label or node is Button or node is RichTextLabel:
			_inspect_text(node, screen)
	for child in node.get_children(): _inspect(child, screen, counts)

func _inspect_text(node: Control, screen: String) -> void:
	if not node.is_visible_in_tree(): return
	var rich := node is RichTextLabel
	var text: String = node.get_parsed_text() if rich else node.text
	if node.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
		text = root.get_node("GameLocale").text(text)
	var face := node.get_theme_font("normal_font" if rich else "font")
	var pixels := node.get_theme_font_size("normal_font_size" if rich else "font_size")
	if node is Label and node.label_settings:
		if node.label_settings.font: face = node.label_settings.font
		pixels = node.label_settings.font_size
	for character in text:
		if character.strip_edges().is_empty(): continue
		if not face.has_char(character.unicode_at(0)): missing_glyphs[character] = str(node.get_path())
	if rich or text.is_empty(): return
	var available := node.size
	if node is Button:
		available -= node.get_theme_stylebox("normal").get_minimum_size()
		if node.icon:
			# Expanded item icons render at the button's height/max-width, not at
			# the source texture's full resolution.
			var icon_size: Vector2 = node.icon.get_size()
			var icon_width: float = icon_size.x
			var maximum: int = node.get_theme_constant("icon_max_width")
			if maximum > 0: icon_width = minf(icon_width, maximum)
			if node.expand_icon and icon_size.y > 0:
				icon_width = minf(icon_width, available.y * icon_size.x / icon_size.y)
			available.x -= icon_width + node.get_theme_constant("h_separation")
	var wrapped: bool = node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF
	var measured := face.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, available.x if wrapped else -1, pixels)
	if node is Label:
		# Label's smart wrapping can differ from Font's default break flags.
		# Inspect the rendered lines, including every wrapped line's spacing.
		var lines: int = node.get_line_count()
		measured.y = lines * face.get_height(pixels) + maxi(0, lines - 1) * node.get_theme_constant("line_spacing")
	if ceilf(measured.y) > available.y + 1 or (not wrapped and measured.x > available.x + 1):
		layout_warnings.append({"screen": screen, "path": str(node.get_path()), "text": text, "font_size": pixels, "available": str(available), "measured": str(measured), "clips": node.clip_text})
