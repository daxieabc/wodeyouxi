extends SceneTree
## Regression for the five-tier presentation. This does not start combat.
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/release_1215/balance/") or AudioServer.get_driver_name() != "Dummy":
		quit(90)
		return
	var scale = load("res://scenes/arena/combat_power_preview.gd")
	var matchup = load("res://custom_nodes/combat_matchup.gd")
	for kind in ["normal", "elite", "boss", "event", "tutorial", ""]:
		var margin: int = {"normal":10, "elite":12}.get(kind, 15)
		_check(scale.comparison_tier(100 + margin, 100, kind) == 2, kind + " close upper boundary")
		_check(scale.comparison_tier(101 + margin, 100, kind) == 3, kind + " slight lead")
		_check(scale.comparison_tier(150, 100, kind) == 4, kind + " decisive")
		_check(scale.comparison_tier(100, 115, kind) == 2, kind + " unchanged lower boundary")
		_check(scale.comparison_tier(100, 116, kind) == 1, kind + " slight deficit")
		_check(scale.comparison_tier(100, 150, kind) == 0, kind + " large deficit")
		var previous := -1
		for allied in range(0,201):
			var current: int = scale.comparison_tier(allied, 100, kind)
			_check(current >= previous, "%s monotone at %d" % [kind, allied])
			previous = current
	var subject := {"id":"orange_cat", "position":[1,4], "power":300, "unburdened_eligible":true,
		"values":{"max_health":100,"attack":10.0,"attack_speed":1.0,"armor":0,"magic_resist":0}}
	for chapter in 3:
		for hero in ["warrior", "ranger", "priest", "wizard"]:
			var context := {"chapter":chapter,"hero_id":hero,"blessings":["unburdened"]}
			var full: Dictionary = matchup.from_profiles([subject],[subject],context)
			var light: Dictionary = matchup.from_profiles([subject],[subject],context,false)
			_check(light.size() == 4 and full.has("profiles"), "diagnostic fields stay optional")
			for key in ["allies","enemies","raw_allies","raw_enemies"]:
				_check(light[key] == full[key], "%s %s %s" % [hero,chapter,key])
	_check(subject.values.max_health == 100, "read-only formation")
	var arena = load("res://scenes/arena/arena.gd").new()
	var ui = scale.new()
	ui.arena = arena
	ui.raw_ally_power = 113
	ui.ally_power = 113
	ui.raw_enemy_power = 100
	ui.enemy_power = 100
	var language := root.get_node("GameLocale")
	for code in language.LANGUAGES:
		language.set_language(code)
		for kind in scale.LEAD_MARGIN:
			arena.set_meta("encounter_kind",kind)
			var description: String = ui._description()
			_check(str(scale.LEAD_MARGIN[kind]) in description, "%s %s threshold" % [code,kind])
			_check(language.text(scale.ENCOUNTER_NAMES[kind]) in description, "%s %s title" % [code,kind])
			_check(ui._comparison_state() == ("势均力敌" if kind == "boss" else "略占上风"), "state " + kind)
			if language.uses_wide_layout():
				_check(RegEx.create_from_string("[\\x{3400}-\\x{9fff}]").search(description) == null, code + " " + description)
	language.set_language("zh_CN")
	ui.raw_ally_power = 0
	_check("等待布阵" in ui._description() and "15%" not in ui._description(), "no margin without army")
	ui.free()
	arena.free()
	print("OUTLOOK checks=",checks," failures=",failures)
	quit(1 if failures else 0)
