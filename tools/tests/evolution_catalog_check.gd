extends SceneTree
## Read-only roster and card-copy regression. Launch with an isolated player profile.

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/evolution_catalog_qa/"):
		push_error("Use isolated evolution_catalog_qa player data")
		quit(90)
		return
	var catalog = load("res://data/roster/evolutions.gd")
	var roster: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/animal_catalog.json"))
	var locale := root.get_node("GameLocale")
	var guide = load("res://scenes/bestiary/field_guide_style.gd")
	var font: Font = guide.pixel_font()
	var style = load("res://scenes/ui/evolution_style.gd")
	var seen := {}
	_check(catalog.ROUTES.size() == roster.size() and roster.size() == 65, "Playable species count")
	_check(catalog.branches("zombie").is_empty(), "No enemy evolutions")
	_check(catalog.effects_for("orange_cat", -1).is_empty() and catalog.effects_for("orange_cat", 2).is_empty(), "No default evolution")
	for animal: Dictionary in roster:
		var id: String = animal.id
		var routes: Array = catalog.branches(id)
		_check(routes.size() == 2, "Two choices for " + id)
		if routes.size() != 2: continue
		_check(routes[0].element != routes[1].element and routes[0].effect != routes[1].effect, id + " distinct options")
		for data: Dictionary in routes:
			_check(style.COLORS.has(data.element) and style.STAMPS.has(data.element), "Missing emblem for " + id)
			var signature := "%s.%s.%s" % [data.trigger, data.target, data.effect]
			_check(not seen.has(signature), "Distinct combination for " + id + " " + signature)
			seen[signature] = true
			_check(data.count > 0 and data.every > 0 and data.duration >= 0 and data.power >= 0, id + " positive rule bounds")
			if data.trigger == "cast" or data.effect == "mana":
				_check(animal.max_mana > 0, id + " needs an active skill")
			if data.trigger == "hit":
				_check(animal.attack_speed > 0, id + " needs a basic attack")
			if data.effect in ["physical", "pierce", "magic", "poison", "burn"]:
				_check(animal.ad[-1] > 0, id + " must have attack power")
			if data.effect in ["arcane", "burn_ap"]:
				_check(animal.ability_power > 0, id + " must have spell power")
		routes[0].power = -1.0
		_check(catalog.effects_for(id, 0).power >= 0, id + " isolated preview")
	var codepoints := {}
	for language: String in locale.LANGUAGES:
		locale.set_language(language)
		var names := {}
		var max_height := 0.0
		var max_width := 0.0
		var longest := ""
		for id: String in catalog.ROUTES:
			var branches: Array = catalog.branches(id)
			for i in 2:
				var data: Dictionary = branches[i]
				var key := "%s.%s.%d" % [language, id, i]
				_check(not data.name.is_empty() and not names.has(data.name), key + " unique localized name")
				names[data.name] = true
				_check(catalog.effects_for(id, i).name == data.name, key + " same display name in battle")
				var copy: String = data.description
				_check(copy.length() >= 10 and not copy.contains("{") and not copy.contains("}"), key + " full explanation")
				if language not in ["zh_CN", "zh_TW"]:
					_check(not copy.contains("。") and not data.name.contains("猫"), key + " translated copy")
				for glyph: String in data.name + copy:
					codepoints[glyph.unicode_at(0)] = glyph
				var width := font.get_string_size(data.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
				_check(width <= 352, key + " name clipped")
				max_width = maxf(width, max_width)
				var size := font.get_multiline_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, 348, 16, -1,
					TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
				var rows: int = ceili(size.y / font.get_height(16))
				var height := size.y + 5 * (rows - 1)
				_check(height <= 142.0, key + " explanation clipped (%s)" % height)
				if height > max_height:
					max_height = height
					longest = data.name
		print(language, " ", names.size(), " branches. Max width ", max_width, "px, body ", max_height, "px ", longest)
	for cp: int in codepoints:
		if cp > 32:
			_check(font.has_char(cp), "Unsupported glyph " + codepoints[cp])
	locale.set_language("zh_CN")
	print("EVOLUTION CATALOG ", checks, " checks, failures=", failures.size())
	quit(1 if not failures.is_empty() else 0)
