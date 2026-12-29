extends SceneTree
## Measure blocking CPU time at real catalog, collection and roster UI entry points.
## Use an isolated APPDATA containing transition_perf_20261214. No player saves.

var _samples := {}
var _failures := PackedStringArray()
var _start: int

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().contains("transition_perf_20261214"):
		printerr("Set APPDATA and LOCALAPPDATA to a dedicated transition_perf_20261214 directory.")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://catalog_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	if slots.create_profile(0, "图鉴检查") != OK or slots.select(0) != OK:
		printerr("Could not create isolated profile.")
		quit(2)
		return
	if "--split" in OS.get_cmdline_user_args():
		_measure_resources()
	for pass_index in 2:
		print("CATALOG PASS ", pass_index + 1)
		await _book()
		await _collection()
		await _roster("warrior")
	for hero in ["ranger", "wizard", "priest"]:
		await _roster(hero)
	await _complete_profile()
	await _draw()
	for voice in root.get_node("MusicPlayer").get_children():
		if voice is AudioStreamPlayer: voice.stop()
	for frame in 5: await process_frame
	print("CATALOG MS ", JSON.stringify(_samples))
	print("CATALOG FAILURES ", _failures)
	quit(0 if _failures.is_empty() else 1)

func _begin() -> void:
	_start = Time.get_ticks_usec()

func _measure_resources() -> void:
	var selector = load("res://scenes/roster_selector/roster_selector.gd")
	var units = load("res://data/units/unit_stats.gd")
	_begin()
	var theme = selector.STYLE.theme()
	_end("first.theme", theme != null)
	_begin()
	var animals = selector.RULES.animals()
	_end("first.catalog", animals.size() == 65)
	_begin()
	var portrait = units.PORTRAITS.get_preview("orange_cat", false)
	_end("first.portrait", portrait != null)
	_begin()
	var ids = selector.PROGRESSION.get_unlocked_ids()
	for id in ids: units.get_template(id)
	_end("first.templates", ids.size() > 0)
	_begin()
	var frames = units.get_template("orange_cat").get_sprite_frames()
	_end("first.animation", frames != null)

func _end(label: String, valid: bool, activate_at := 0) -> void:
	var now := Time.get_ticks_usec()
	_sample(label, (now - _start) / 1000.0, valid)
	if activate_at > 0:
		# The real parent scenes preload their children, so this isolates the
		# work from the button press until _ready returns.
		_sample(label + ".activate", (now - activate_at) / 1000.0, valid)

func _sample(label: String, elapsed: float, valid: bool) -> void:
	if not _samples.has(label): _samples[label] = []
	_samples[label].append(elapsed)
	if not valid: _failures.append(label)
	print("CATALOG ", label, " ", elapsed, "ms ", valid)

func _book() -> void:
	_begin()
	var scene = load("res://scenes/bestiary/bestiary.tscn")
	var activate_at := Time.get_ticks_usec()
	var book = scene.instantiate()
	root.add_child(book)
	_end("book.open", book.entry_buttons.size() == 65, activate_at)
	await process_frame
	_begin()
	book.select_entry("orange_cat")
	book.set_tier(3)
	_end("book.animal", book.selected_entry.id == "orange_cat" and book.selected_tier == 3)
	for category in ["enemies", "equipment", "animals"]:
		_begin()
		book.set_category(category)
		_end("book." + category, book.category == category and not book.entry_buttons.is_empty())
		await process_frame
	for query in ["猫", ""]:
		_begin()
		book.set_search(query)
		_end("book.search" if query else "book.reset", book.entry_buttons.has("orange_cat"))
		await process_frame
	for category in ["enemies", "equipment", "animals"]:
		_begin()
		book.set_category(category)
		_end("book.repeat." + category, book.category == category and not book.entry_buttons.is_empty())
		await process_frame
		_check_visible_cards(book)
	book.queue_free()
	await process_frame

func _collection() -> void:
	_begin()
	var script = load("res://scenes/collection/collection_screen.gd")
	var activate_at := Time.get_ticks_usec()
	var screen = script.new()
	root.add_child(screen)
	_end("collection.open", screen.mode == "search", activate_at)
	await process_frame
	for mode in ["exchange", "search"]:
		_begin()
		screen._switch_mode(mode)
		_end("collection." + mode, screen.mode == mode and (mode == "search" or is_instance_valid(screen.exchange_button)))
		await process_frame
		if mode == "exchange":
			var grid = screen.content.get_node("ExchangeScroll").get_child(0)
			var choice = grid.get_child(1)
			var id := str(choice.name)
			_begin()
			choice.pressed.emit()
			_end("collection.pick", screen.selected_id == id)
			await process_frame
	screen.queue_free()
	await process_frame

func _roster(hero: String) -> void:
	_begin()
	var scene = load("res://scenes/roster_selector/roster_selector.tscn")
	var character = load("res://data/character/%s.tres" % hero)
	var activate_at := Time.get_ticks_usec()
	var pool = scene.instantiate()
	pool.character = character
	root.add_child(pool)
	_end("pool." + hero, not pool.selected_ids.is_empty() and not pool.start_button.disabled, activate_at)
	await process_frame
	if hero == "warrior":
		var candidate: Button = pool.animal_buttons.orange_cat
		_begin()
		var tooltip := candidate.get_tooltip()
		_end("pool.tooltip", tooltip.contains("生命") and tooltip.contains("三星进化") and tooltip.contains("收藏 ") and tooltip.contains("9只一星棋子"))
		for cost in [2, 3, 4, 5, 1]:
			_begin()
			pool._select_cost(cost)
			_end("pool.cost%d" % cost, pool.current_cost == cost and not pool.animal_buttons.is_empty())
			await process_frame
		for mode in ["recommend", "save", "load"]:
			_begin()
			match mode:
				"recommend": pool._restore_default()
				"save": pool._save_preset()
				"load": pool._load_preset()
			var overlay = pool.library_overlay
			_end("pool." + mode, is_instance_valid(overlay) and overlay.mode == mode)
			await process_frame
			if mode == "recommend":
				_begin()
				overlay._group(true)
				_end("pool.locked", overlay.locked_group and not overlay.visible_teams.is_empty())
				await process_frame
			else:
				_begin()
				overlay._select_slot(0)
				_end("pool.select_" + mode, overlay.selected == 0)
				await process_frame
			if mode == "save":
				overlay.name_input.text = "测试"
				overlay.name_input.text_changed.emit(overlay.name_input.text)
				_begin()
				overlay._apply()
				if overlay.overwrite_armed: overlay._apply()
				_end("pool.confirm_save", overlay.is_queued_for_deletion())
			elif mode == "load":
				_begin()
				overlay._apply()
				_end("pool.confirm_load", overlay.is_queued_for_deletion())
			overlay.queue_free()
			await process_frame
		_begin()
		pool.pool_cards_for("orange_cat")[0].pressed.emit()
		_end("pool.remove", not pool.selected_ids.has("orange_cat") and pool.start_button.disabled)
		await process_frame
		_begin()
		pool.animal_buttons.orange_cat.pressed.emit()
		_end("pool.add", pool.selected_ids.has("orange_cat") and not pool.start_button.disabled)
		await process_frame
	pool.queue_free()
	await process_frame

func _check_visible_cards(book) -> void:
	var visible_ids := []
	for card in book.grid.get_children():
		if card.visible: visible_ids.append(str(card.name).trim_prefix("Entry_"))
	if visible_ids != book.entry_buttons.keys(): _failures.append("book.order." + book.category)

func _complete_profile() -> void:
	var book = load("res://scenes/bestiary/bestiary.tscn").instantiate()
	root.add_child(book)
	book.set_category("enemies")
	if book.displayed_stats != null: _failures.append("unknown enemies exposed")
	book.set_category("animals")
	book.select_entry("rhino")
	if book.displayed_stats != null: _failures.append("locked animal exposed")
	var catalog = load("res://data/roster/animal_catalog.gd")
	var progression = load("res://custom_nodes/hero_progression.gd")
	var discovery = load("res://custom_nodes/enemy_discovery.gd")
	var profile: ConfigFile = progression._read()
	var copies := {}
	for animal in catalog.get_animals(): copies[animal.id] = 3
	profile.set_value("collection", "unlocked_ids", copies.keys())
	profile.set_value("collection", "copies", copies)
	var enemies: Array[String] = []
	for enemy in catalog.get_enemies(): enemies.append(enemy.id)
	if progression._save(profile) != OK or discovery.record_ids(enemies) != OK:
		_failures.append("complete profile")
	for category in ["animals", "enemies", "equipment"]:
		_begin()
		book.set_category(category)
		_end("full." + category, not book.entry_buttons.is_empty())
		await process_frame
		_check_visible_cards(book)
		for card in book.entry_buttons.values():
			var icon = card.get_node("Portrait")
			if not icon.visible or not icon.texture: _failures.append(str(card.name))
	book.queue_free()
	await process_frame

func _draw() -> void:
	var slots = load("res://custom_nodes/save_slots.gd")
	if slots.create_profile(1, "搜寻检查") != OK or slots.select(1) != OK:
		_failures.append("draw profile")
		return
	var screen = load("res://scenes/collection/collection_screen.gd").new()
	root.add_child(screen)
	var collection = load("res://custom_nodes/animal_collection.gd")
	var before: Dictionary = collection.status()
	_begin()
	screen._request_visitors()
	_end("collection.draw", screen._search_results.size() == 5)
	var state: Dictionary = collection.status()
	if state.coins != before.coins or state.free_searches != 0: _failures.append("draw pricing")
	for id in screen._search_results:
		if state.copies[id] != before.copies.get(id, 0) + 1: _failures.append("draw grant " + id)
	var completed_at := Time.get_ticks_usec()
	await process_frame
	_begin()
	screen.camp.finish_arrival()
	_end("collection.skip", screen.camp.state in ["arriving", "choosing"])
	while screen.camp.state == "arriving" and Time.get_ticks_usec() - completed_at < 5000000:
		await process_frame
	_sample("collection.arrival_wait", (Time.get_ticks_usec() - completed_at) / 1000.0,
		screen.camp.state == "choosing" and screen.camp.visitors.size() == 5 and screen.offers.size() == 5
		and not screen.selected_id.is_empty() and screen.status_label.text.contains("已获得5只动物"))
	screen.offers[1].pressed.emit()
	if screen.selected_id != screen._search_results[1]: _failures.append("visitor selection")
	# Replay the saved result with and without motion. Neither replay can grant
	# another copy, and interrupted arrivals must not repopulate the exchange.
	screen._refresh(true)
	var start := Time.get_ticks_usec()
	while screen.camp.state == "arriving" and Time.get_ticks_usec() - start < 6000000:
		await process_frame
	if screen.camp.state != "choosing" or screen.offers.size() != 5: _failures.append("natural arrival")
	screen._refresh()
	if screen.camp.state != "choosing" or screen.offers.size() != 5: _failures.append("quick arrival")
	screen._refresh(true)
	screen._switch_mode("exchange")
	await process_frame
	if screen.mode != "exchange" or not screen.camp.visitors.is_empty() or state != collection.status():
		_failures.append("interrupt arrival")
	screen.queue_free()
	await process_frame
