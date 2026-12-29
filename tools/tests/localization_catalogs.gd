extends SceneTree
## Offline regression for the production translation service and its actual
## catalogs. Run headless with an isolated profile and --audio-driver Dummy.

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var service := root.get_node("GameLocale")
	var source: Dictionary = service.english.entries
	var han := RegEx.create_from_string("[\\x{3400}-\\x{9fff}]")
	var entities := RegEx.create_from_string("&(?:amp|quot|lt|gt|apos|#[0-9]+);")
	var tags := RegEx.create_from_string("\\[/?(?:color|b)[^\\]]*\\]")
	for code: String in service.LANGUAGES:
		service.set_language(code)
		var expected := {}
		if code == "en":
			expected = source
		elif code != "zh_CN":
			# Check the actual file, independently of runtime fallback.
			expected = (load("res://data/localization/%s.json" % code) as JSON).data
			_check(expected.size() == source.size(), code + " catalog size")
		for key: String in source:
			if code == "zh_CN":
				_check(service.text(key) == key, "Simplified source " + key)
				continue
			var value: String = expected.get(key, "")
			if value.is_empty() or service.text(key) != value:
				_check(false, code + " missing " + key)
				continue
			if service.uses_wide_layout():
				_check(han.search(value) == null, code + " contains untranslated Chinese " + key)
				_check(entities.search(value) == null, code + " contains HTML entities " + key)
			var reference: String = key if code == "zh_TW" else source[key]
			_check(reference.count("\n") == value.count("\n"), code + " line breaks " + key)
			if "[" in reference or "[" in value:
				_check(_matches(tags, value) == _matches(tags, reference), code + " markup " + key)
		var title: String = service.text("动物远征队")
		_check(TranslationServer.translate("动物远征队") == title, code + " native title")
		_check(root.title == title, code + " window title")
		_check(service.format("第%d幕 · %s", [2, "森林"]) == service.text("第%d幕 · %s") % [2, service.text("森林")], code + " nested text")
		_check(service.text("合计 47") == service.text("合计 %d") % 47, code + " numeric template")
		var rich: String = service.text("[color=#abcdef]橘猫[/color]\n随行苗圃")
		_check(rich == "[color=#abcdef]%s[/color]\n%s" % [service.text("橘猫"), service.text("随行苗圃")], code + " rich text")
		_check(service.text("Nova 42") == "Nova 42", code + " player text")
		print("LOCALE ", code, " ", source.size(), " keys, title=", title, ", sample=", rich.replace("\n", " / "))
	service.set_language("zh_TW")
	_check(service.text("橘猫、随行苗圃") == "橘貓、隨行苗圃", "Traditional fragments and punctuation")
	service.set_language("zh_CN")
	_check(TranslationServer.translate("橘猫") == "橘猫", "Traditional does not leak into Simplified")
	for message: String in service.catalog_errors:
		_check(false, message)
	print("LOCALIZATION CATALOGS failures=", failures)
	quit(1 if failures else 0)

func _matches(pattern: RegEx, value: String) -> PackedStringArray:
	var result := PackedStringArray()
	for token in pattern.search_all(value):
		result.append(token.get_string())
	return result

func _check(valid: bool, message: String) -> void:
	if not valid:
		failures += 1
		if failures < 30:
			push_error(message)
