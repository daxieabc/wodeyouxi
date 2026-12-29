extends SceneTree
var issues := 0

func _initialize() -> void:
	_check.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if not ok:
		issues += 1
		push_error(message)

func _check() -> void:
	if AudioServer.get_driver_name() != "Dummy" or not OS.get_user_data_dir().replace("\\", "/").contains("/release_1215/preferences/"):
		quit(9)
		return
	var settings = root.get_node("GameSettings")
	var locale = root.get_node("GameLocale")
	var cases := {"zh_CN":"zh_CN", "zh-Hans":"zh_CN", "zh-Hant-HK":"zh_TW","zh_MO":"zh_TW","de_AT":"de", "en-GB":"en", "pt_PT":"pt_BR", "ru":"ru", "es_MX":"es", "fr_FR":"en"}
	for example in cases:
		_expect(settings.first_launch_language(example) == cases[example], example)
	var prefs: Dictionary = settings.defaults()
	prefs.master_volume = 0
	prefs.language = "zh_TW"
	settings.settings_path = "user://test_settings.cfg"
	for rate in [0, 30, 60, 120, 144, 240]:
		prefs.max_fps = rate
		_expect(settings.save_values(prefs) == OK, "save")
		settings._background = true
		settings._apply_frame_limit()
		_expect(Engine.max_fps == 30 and settings.values.max_fps == rate, "background")
		settings._background = false
		settings._apply_frame_limit()
		_expect(Engine.max_fps == rate, "restored")
		settings.reload_settings(false)
		_expect(Engine.max_fps == rate and AudioServer.is_bus_mute(0) and locale.get_language() == "zh_TW", "explicit preferences")
	locale.set_language("zh_CN")
	locale.load_catalogs()
	_expect(locale._english_entries.is_empty(), "deferred catalog")
	locale.set_language("de")
	_expect(locale._english_entries.size() > 5900, "fallback data")
	locale.set_language("en")
	_expect(locale.text("动物远征队")=="Animal Expedition","English after delayed load")
	for voice in root.find_children("*", "AudioStreamPlayer", true, false): voice.stop()
	OS.delay_msec(160)
	print("PREFERENCES failures=", issues)
	quit(1 if issues else 0)
