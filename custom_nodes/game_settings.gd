extends Node

signal settings_changed

const WINDOW_SIZES := [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1600, 900), Vector2i(1600, 1000), Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(2560, 1440), Vector2i(2560, 1600), Vector2i(3840, 2160), Vector2i(3840, 2400)]
const FRAME_LIMITS := [30, 60, 120, 144, 240, 0]
const BASE_BATTLE_PACE := 1.5
const QUICK_BATTLE_SPEED := 1.5
const DISPLAY_KEYS := ["window_mode", "window_size"]
const BINDING_ACTIONS := ["pause", "quick_sell", "quick_deploy", "quick_recall", "refresh_shop", "buy_xp", "start_battle", "quick_unequip"]
const BINDING_TITLES := ["暂停 / 返回", "送别指向的伙伴", "快捷上阵", "撤回备战", "刷新商店", "购买经验", "开始战斗", "指向动物卸下装备"]
var settings_path := "user://settings.cfg"
var values: Dictionary = defaults()
var battle_speed_locked := false
var _background := false

func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT and what != NOTIFICATION_APPLICATION_FOCUS_IN:
		return
	if DisplayServer.get_name() == "headless": return
	_background = what == NOTIFICATION_APPLICATION_FOCUS_OUT
	_apply_frame_limit()

func _apply_frame_limit() -> void:
	var requested := int(values.max_fps)
	# Leave simulation clocks and the saved foreground preference untouched.
	Engine.max_fps = 30 if _background and (requested == 0 or requested > 30) else requested

static func first_launch_language(locale: String) -> String:
	var tag := locale.to_lower().replace("-", "_")
	match tag.get_slice("_", 0):
		"zh":
			for part in tag.split("_"):
				if part in ["tw", "hk", "mo", "hant"]: return "zh_TW"
			return "zh_CN"
		"de", "es", "ru": return tag.get_slice("_", 0)
		"pt": return "pt_BR"
	return "en"

static func defaults() -> Dictionary:
	return {
		"language": "zh_CN",
		"master_volume": 80, "music_volume": 50, "sfx_volume": 80,
		"combat_volume": 100, "interface_volume": 100, "ambience_volume": 30,
		"window_mode": 1, "window_size": Vector2i(1280, 720), "vsync": false,
		"max_fps": 0,
		"reduce_motion": false, "map_scroll_speed": 1.0,
		"battle_speed": 1.0,
		"bindings_version": 2,
		"pause_key": KEY_ESCAPE, "quick_sell_key": KEY_E,
		"quick_deploy_key": KEY_Q, "quick_recall_key": KEY_W,
		"refresh_shop_key": KEY_D, "buy_xp_key": KEY_F, "start_battle_key": KEY_SPACE,
		"quick_unequip_key": KEY_R,
	}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reload_settings()
	# Bind newly-created buttons once; no per-frame tree scan.
	var observe_ui := preload("res://scenes/ui/ui_motion.gd").observe
	if not get_tree().node_added.is_connected(observe_ui):
		get_tree().node_added.connect(observe_ui)
	var observe_text := preload("res://scenes/ui/pixel_typography.gd").observe
	if not get_tree().node_added.is_connected(observe_text):
		get_tree().node_added.connect(observe_text)

func sanitize(raw: Dictionary) -> Dictionary:
	var result := defaults()
	for key: String in result:
		if not raw.has(key):
			continue
		if typeof(raw[key]) in [TYPE_INT, TYPE_FLOAT] and not is_finite(float(raw[key])):
			continue
		if typeof(raw[key]) == typeof(result[key]):
			result[key] = raw[key]
		elif typeof(raw[key]) in [TYPE_INT, TYPE_FLOAT] and typeof(result[key]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw[key])):
			result[key] = raw[key]
	for key in ["master_volume", "music_volume", "sfx_volume", "combat_volume", "interface_volume", "ambience_volume"]:
		result[key] = clampi(int(result[key]), 0, 100)
	if result.language not in GameLocale.LANGUAGES:
		result.language = "zh_CN"
	if result.window_mode not in [0, 1, 2]:
		result.window_mode = defaults().window_mode
	if result.window_size not in WINDOW_SIZES:
		result.window_size = Vector2i(1280, 720)
	if result.max_fps not in FRAME_LIMITS:
		result.max_fps = defaults().max_fps
	result.map_scroll_speed = clampf(float(result.map_scroll_speed), 0.5, 2.0)
	if battle_speed_locked:
		# Includes display previews, restoring defaults and saving other options.
		result.battle_speed = values.battle_speed
	elif float(result.battle_speed) not in [1.0, QUICK_BATTLE_SPEED, 2.0]:
		result.battle_speed = 1.0
	var used: Array[int] = []
	var conflicting: Array[String] = []
	for action: String in BINDING_ACTIONS:
		var key := action + "_key"
		if not valid_binding(int(result[key])):
			result[key] = defaults()[key]
		if int(result[key]) in used:
			conflicting.append(key)
		else:
			used.append(int(result[key]))
	for key: String in conflicting:
		for replacement: int in [defaults()[key], KEY_G, KEY_R, KEY_T, KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P]:
			if replacement not in used:
				result[key] = replacement
				used.append(replacement)
				break
	result.bindings_version = 2
	return result

func key_text(action: String) -> String:
	var code := int(values[action + "_key"])
	if code == KEY_SPACE:
		return "空格"
	if code == KEY_ESCAPE:
		return "Esc"
	return OS.get_keycode_string(code)


func get_battle_speed() -> float:
	return float(values.battle_speed)


func get_battle_time_scale() -> float:
	return BASE_BATTLE_PACE * get_battle_speed()


func apply_battle_timing(in_battle: bool, time_scale_override := 0.0) -> void:
	# All combat durations/rates remain in simulation seconds: scale the one
	# clock, never shorten data cooldowns again or mana/effects would diverge.
	battle_speed_locked = in_battle
	var scale := 1.0
	if in_battle:
		scale = time_scale_override if time_scale_override > 0.0 else get_battle_time_scale()
	Engine.time_scale = scale
	# Preserve the collision/navigation step and catch-up budget at higher pace.
	Engine.physics_ticks_per_second = roundi(float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second",60))*scale)
	Engine.max_physics_steps_per_frame = ceili(float(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame",8))*scale)


func set_battle_speed(speed: float) -> Error:
	if battle_speed_locked:
		return ERR_BUSY
	var changed := values.duplicate(true)
	changed.battle_speed = speed
	return save_values(changed)

static func valid_binding(key: int) -> bool:
	return key in [KEY_ESCAPE, KEY_TAB, KEY_SPACE] or (key >= KEY_A and key <= KEY_Z) or (key >= KEY_0 and key <= KEY_9) or (key >= KEY_F1 and key <= KEY_F12)

func reload_settings(apply_display := true) -> void:
	var config := ConfigFile.new()
	var loaded := defaults()
	var status := config.load(settings_path)
	if status == ERR_FILE_NOT_FOUND and OS.has_feature("release"):
		loaded.language = first_launch_language(OS.get_locale())
	if status == OK:
		for key: String in loaded:
			loaded[key] = config.get_value("settings", key, loaded[key])
		# Migrate the previous default sale key, preserving other custom bindings.
		if int(config.get_value("settings", "bindings_version", 1)) < 2 and loaded.quick_sell_key == KEY_S:
			loaded.quick_sell_key = KEY_E
	apply_values(loaded, apply_display)

func save_values(settings: Dictionary) -> Error:
	var clean := sanitize(settings)
	var config := ConfigFile.new()
	for key: String in clean:
		config.set_value("settings", key, clean[key])
	# Write a complete temporary file first, so interruption cannot truncate the saved preferences.
	var temporary := settings_path + ".tmp"
	var error := config.save(temporary)
	if error != OK:
		return error
	error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(settings_path))
	if error == OK:
		apply_values(clean, false)
	return error

func apply_values(settings: Dictionary, apply_display := true) -> void:
	values = sanitize(settings)
	GameLocale.set_language(values.language)
	preview_audio(values)
	_apply_frame_limit()
	for action in BINDING_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var key := InputEventKey.new()
		key.physical_keycode = int(values[action + "_key"])
		InputMap.action_add_event(action, key)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
		if apply_display:
			_apply_display()
	settings_changed.emit()

func preview_audio(settings: Dictionary) -> void:
	var audio := sanitize(settings)
	for pair in [["Master", "master_volume"], ["Music", "music_volume"], ["SFX", "sfx_volume"], ["Combat", "combat_volume"], ["Interface", "interface_volume"], ["Ambience", "ambience_volume"]]:
		var bus := AudioServer.get_bus_index(pair[0])
		if bus < 0:
			continue
		var volume := float(audio[pair[1]]) / 100.0
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(bus, volume <= 0.0)

func supported_window_sizes() -> Array[Vector2i]:
	var available: Array[Vector2i] = []
	var maximum := Vector2i(3840, 2160)
	if DisplayServer.get_name() != "headless":
		maximum = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size - Vector2i(16, 48)
	for size: Vector2i in WINDOW_SIZES:
		if size.x <= maximum.x and size.y <= maximum.y:
			available.append(size)
	if available.is_empty():
		available.append(Vector2i(960, 540))
	return available

func _apply_display() -> void:
	# Render 2D at physical resolution; extend the logical canvas for other aspect ratios.
	var window := get_window()
	window.content_scale_size = Vector2i(1280, 720)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.min_size = Vector2i(960, 540)
	if values.window_mode == 0:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		var sizes := supported_window_sizes()
		var desired: Vector2i = values.window_size
		if desired not in sizes:
			desired = sizes.back()
		values.window_size = desired
		DisplayServer.window_set_size(desired)
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		DisplayServer.window_set_position(screen.position + (screen.size - desired) / 2)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.window_mode == 1 else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

func display_changed(first: Dictionary, second: Dictionary) -> bool:
	for key: String in DISPLAY_KEYS:
		if first[key] != second[key]:
			return true
	return false
