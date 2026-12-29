extends SceneTree
## Run headlessly with an isolated followup_20261215/link profile and Dummy audio.
var failures := 0
var arena
var board
var header

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok: failures += 1

func _frames() -> void:
	for i in 3: await process_frame

func _deploy(id: String):
	var at = arena.game_area.get_global_from_tile(board.get_first_empty_tile()) - arena.HALF_CELL_SIZE
	return arena.unit_spawner.spawn_player_unit(load("res://data/units/%s.tres" % id).duplicate(), at)

func _move(unit, source, target) -> void:
	source.unit_grid.remove_unit(source.unit_grid.units.find_key(unit))
	arena.unit_mover._move_unit(unit, target, target.unit_grid.get_first_empty_tile())

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/followup_20261215/link/") or AudioServer.get_driver_name() != "Dummy":
		quit(90)
		return
	var player = root.get_node("PlayerStats")
	var locale = root.get_node("GameLocale")
	root.get_node("MusicPlayer").player.stop()
	locale.set_language("zh_CN")
	var roster: Array[String] = []
	player.start_new_run(load("res://data/character/ranger.tres"), roster, 0, false)
	player.level = 5
	arena = load("res://scenes/arena/arena.tscn").instantiate()
	root.add_child(arena)
	header = arena.battle_header
	board = arena.arena_unit_grid
	var reserve = arena.unit_spawner.bench
	await _frames()
	header.game_state.current_phase = header.game_state.Phase.PREPARATION
	board.begin_update()
	var dog = _deploy("corgi")
	var puppy = _deploy("beagle")
	board.end_update()
	await _frames()
	_check(not header._moment and header._link_feedback.active, "restored linked board stays silent")
	_move(dog, arena.game_area, arena.game_area)
	await _frames()
	_check(not header._moment, "same-board reposition does not break the link")
	dog.drag_and_drop._start_dragging()
	var tile = board.units.find_key(dog)
	board.remove_unit(tile)
	await _frames()
	_check(not header._moment, "transient drag removal stays silent")
	board.add_unit(tile, dog)
	dog.drag_and_drop._cancel_dragging()
	await _frames()
	_check(not header._moment, "cancelled drag stays silent")
	_deploy("beagle")
	_move(puppy, arena.game_area, reserve)
	await _frames()
	_check(not header._moment, "removing a spare copy preserves the link")
	_move(dog, arena.game_area, reserve)
	await _frames()
	_check(header._moment and header._moment.visible and header._moment.text == "疾风齐射 6秒→10秒", "losing the second distinct dog delays Tailwind")
	var old_tween = header._moment_tween
	_move(puppy, reserve, arena.game_area)
	await _frames()
	_check(header._moment_tween == old_tween and not header._link_feedback.active, "two copies of the same dog never activate the link")
	_move(dog, reserve, arena.game_area)
	await _frames()
	_check(header._moment.text == "疾风齐射 10秒→6秒" and header._moment_tween != old_tween, "redeployment immediately replaces loss notification")
	_check(header._moment.mouse_filter == Control.MOUSE_FILTER_IGNORE and not header.blessing_scroll.visible, "temporary notice borrows only the blessing strip")
	await _check_locales(locale)
	locale.set_language("zh_CN")
	arena.unit_spawner.spawn_enemy_unit(load("res://data/enemies/goblin_slinger.tres").duplicate(), Vector2i(6, 0))
	header.game_state.current_phase = header.game_state.Phase.BATTLE
	_check(not header._moment.visible and header.blessing_scroll.visible, "battle start immediately restores blessing controls")
	board.remove_unit(board.units.find_key(dog))
	await _frames()
	_check(not header._moment.visible, "combat changes cannot produce formation notices")
	header._on_leader_cast("ranger", 3)
	_check(header._moment.text == "疾风齐射 ×3", "actual leader cast still has its own notice")
	arena.queue_free()
	await _frames()
	root.get_node("CombatSounds").stop()
	await create_timer(0.25, true, false, true).timeout
	print("LEADER LINK failures=", failures)
	quit(failures)

func _check_locales(locale) -> void:
	var feedback = load("res://scenes/arena/leader_link_feedback.gd").new()
	for code in ["zh_CN", "zh_TW", "en", "es", "de", "pt_BR", "ru"]:
		locale.set_language(code)
		for hero in ["ranger", "warrior", "wizard", "priest"]:
			feedback.observe(hero, 1)
			var gain = feedback.observe(hero, 2)
			var loss = feedback.observe(hero, 1)
			_check(not gain.is_empty() and gain != loss and (not locale.uses_wide_layout() or not gain.contains("第二人")), code + " " + gain + " / " + loss)
			for text in [gain, loss]:
				header._show_moment(text, Color.BLACK, 1.0)
				await _frames()
				var label: Label = header._moment
				var font := label.get_theme_font("font")
				var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
				var available := label.size.x - label.get_theme_stylebox("normal").get_minimum_size().x
				if width > available: _check(false, "%s overflow %s: %d > %d" % [code, text, width, available])
