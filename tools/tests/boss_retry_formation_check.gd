extends SceneTree
## Exercise both saved boss checkpoints against the production battle controls.
var failures := 0
var player
var chapters
var history
var recap

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok: failures += 1

func _settle() -> void:
	for tick in 10: await process_frame

func _arena(room):
	var arena = load("res://scenes/arena/arena.tscn").instantiate()
	root.add_child(arena)
	arena.loot_room = room
	arena.set_meta("encounter_kind", "boss")
	arena.set_meta("settlement_id", "retry-%d" % room.battle_retry_count)
	arena.battle_stats = chapters.create_encounter(room.battle_stats, 0, room)
	arena.get_node("BattleHandler").allow_retry_choice = true
	arena.prepare_arena()
	return arena

func _reload(room):
	var path := "user://retry.res"
	_check(ResourceSaver.save(room, path) == OK, "room checkpoint saved")
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)

func _reserve(arena, id: String, tier := 1):
	var stats = load("res://data/units/%s.tres" % id).duplicate()
	stats.tier = tier
	return arena.unit_spawner.spawn_unit(stats)

func _click(button: Button) -> void:
	var center := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = center
		event.global_position = center
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func _check_reserves(arena, note) -> void:
	var button: Button = note.get_node("ShowLinkedReserves")
	var gold: int = player.gold
	var original := history.formation(arena.arena_unit_grid) as Dictionary
	var bench = arena.bench_unit_grid
	var duplicate_bear = _reserve(arena, "black_bear")
	var bear = _reserve(arena, "black_bear", 2)
	var rabbit = _reserve(arena, "rabbit")
	await _settle()
	_check(not button.visible, "duplicates and unrelated reserves cannot complete a link")
	var panda = _reserve(arena, "panda")
	await _settle()
	_check(button.is_visible_in_tree() and not note.get_node("unchanged").visible, "combined prompt shares the last report line")
	var locale = root.get_node("GameLocale")
	for language in locale.LANGUAGES:
		locale.set_language(language)
		await _settle()
		var font := button.get_theme_font("font")
		var width := font.get_string_size(locale.text(button.text), HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
		_check(width <= button.size.x and note.get_global_rect().encloses(button.get_global_rect()), "combined reserve prompt fits " + language)
	locale.set_language("zh_CN")
	await _click(button)
	_check(bench.has_node("RetryReserveHighlights") and note._reserve_cells == [Vector2i(1, 0), Vector2i(3, 0)], "click marks only the two distinct matching reserves")
	_check(player.gold == gold and history.formation(arena.arena_unit_grid) == original, "highlight is read-only")
	await _click(button)
	_check(not bench.has_node("RetryReserveHighlights"), "second click cancels the marks")
	bench.remove_unit(Vector2i(1, 0))
	arena.unit_mover._move_unit(bear, arena.game_area, Vector2i(4, 3))
	await _settle()
	_check(button.visible and note._reserve_cells == [Vector2i(3, 0)], "one deployed type leaves only the missing reserve highlighted")
	await _click(button)
	var cancel := InputEventAction.new()
	cancel.action = "cancel_drag"
	cancel.pressed = true
	root.push_input(cancel, true)
	await process_frame
	_check(not button.button_pressed and not bench.has_node("RetryReserveHighlights"), "cancel clears marks without deploying a unit")
	await _click(button)
	bench.remove_unit(Vector2i(3, 0))
	arena.unit_mover._move_unit(panda, arena.game_area, Vector2i(5, 3))
	await _settle()
	_check(not button.visible and not bench.has_node("RetryReserveHighlights"), "active link removes prompt and marks")
	for unit in [bear, duplicate_bear, panda, rabbit]: unit.queue_free()
	await _settle()
	var original_id: String = player.hero_id
	player.hero_id = "ranger"
	var first = _reserve(arena, "beagle")
	await _settle()
	_check(not button.visible and not button.tooltip_text.contains("第6秒"), "only one canine cannot advance the cast")
	var second = _reserve(arena, "corgi")
	await _settle()
	_check(button.visible and button.tooltip_text.contains("第6秒"), "two available canine types explain the earlier cast")
	player.hero_id = original_id
	first.queue_free()
	second.queue_free()
	await _settle()

func _check_first_link() -> void:
	var records := {}
	var piece := {"unit_id":"duck", "tier":1, "name":"duck", "damage":0, "healing":0, "taken":0, "dead":false}
	var battle := {"id":"first", "act":0, "boss":false, "won":true, "seconds":1}
	recap.add_battle(records, battle, [piece, piece])
	battle.merge({"id":"link", "linked":true, "leader_id":"wizard"}, true)
	var crow := piece.duplicate()
	crow.unit_id = "crow"
	recap.add_battle(records, battle, [piece, crow])
	battle.id = "later"
	recap.add_battle(records, battle, [piece, crow])
	var link: Dictionary = recap.summary(records, []).first_link
	_check(link.number == 2 and link.removed == ["duck"] and link.added == ["crow"], "first link keeps duplicate-aware swaps")

func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or not OS.get_user_data_dir().replace("\\", "/").contains("/retry_formation/"):
		quit(90)
		return
	player = root.get_node("PlayerStats")
	chapters = load("res://data/campaign/chapter_data.gd")
	history = load("res://custom_nodes/map_battle_history.gd")
	recap = load("res://custom_nodes/run_recap.gd")
	_check_first_link()
	player.start_new_run(load("res://data/character/warrior.tres"), [] as Array[String], 0, false)
	player.hp = 7
	player.level = 4
	player.gold = 19
	var slot := Vector2i(3, 3)
	var cat = load("res://data/units/orange_cat.tres").duplicate()
	cat.reset_health()
	var layout = load("res://scenes/arena/battlefield_layout.gd")
	player.current_units_info.append({"state":cat, "items":[], "pos":layout.SAVED_BOARD_ORIGIN + Vector2(slot) * 64, "party_id":"cat"})
	var room = load("res://data/room/room.gd").new()
	room.type = room.Type.BOSS
	room.rules_version = 5
	room.row = 15
	room.room_seed = 311
	chapters.prepare_room_encounter(room)
	var arena = _arena(room)
	await _settle()
	var enemies: Array = history.snapshot(arena.unit_spawner.enemy_grid.get_all_units())
	var handler = arena.get_node("BattleHandler")
	arena.get_node("UI/StartBattleButton").pressed.emit()
	var actor = arena.battle_grid.get_unit_at_cell(slot)
	handler.combat_statistics.record_wanted(actor)
	handler.combat_statistics.elapsed = 2.0
	handler.combat_statistics.record_incoming(actor.combat_id, 5, 0, {"name":"test"}, true)
	handler.combat_statistics.record_death(actor.combat_id, actor.global_position)
	handler.combat_statistics.record_leader_cast(4.0, 1, 1)
	player.gold = 11
	handler._check_battle_result(false, true)
	recap.record(player.run_records, arena, room, false)
	arena.queue_free()
	await _settle()
	room = _reload(room)
	_check(room.pending_defeat.boss_opening.opening_gold == 19, "opening gold predates battle spending")
	_check(history.record(room, "retry-0", enemies, false, room.pending_defeat.paid_loss), "defeat recorded exactly once")
	room.battle_history.back()["retry_gold"] = player.gold
	room.battle_retry_count += 1
	room.pending_defeat.clear()
	room = _reload(room)
	arena = _arena(room)
	await _settle()
	var panel = arena.get_node("UI/CombatStatisticsPanel")
	var note = panel.get_node("RetryFirstLoss")
	var hint = note.get_node("unchanged")
	var heading = note.get_node("heading")
	_check(heading.text.contains("上次通缉") and heading.tooltip_text.contains("斥候") and heading.tooltip_text.contains("早2秒"), "committed target and loss gap survive both checkpoints")
	_check(hint.is_visible_in_tree() and panel.get_global_rect().encloses(hint.get_global_rect()), "same formation reminder fits below the previous casualty")
	var locale = root.get_node("GameLocale")
	for language in locale.LANGUAGES:
		locale.set_language(language)
		await _settle()
		var font: Font = hint.get_theme_font("font")
		var width := font.get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
		_check(width <= hint.size.x and panel.get_global_rect().encloses(hint.get_global_rect()), "reminder fits " + language)
	locale.set_language("zh_CN")
	var grid = arena.arena_unit_grid
	var unit = grid.get_unit_at_cell(slot)
	unit.add_to_group("dragging")
	grid.remove_unit(slot)
	await _settle()
	_check(hint.visible, "a drag does not flicker the reminder")
	unit.remove_from_group("dragging")
	var moved := slot + Vector2i.RIGHT
	grid.add_unit(moved, unit)
	await _settle()
	_check(not hint.visible, "different tile hides the reminder")
	_check(history.boss_opening(room, grid).repositioned, "committed move identified by original party id")
	grid.remove_unit(moved)
	grid.add_unit(slot, unit)
	unit.stats.tier = 2
	await _settle()
	_check(not hint.visible, "star upgrade is a formation change")
	_check(not history.boss_opening(room, grid).repositioned, "star upgrade is not repositioning")
	unit.stats.tier = 1
	unit.set_meta("party_id", "other-cat")
	await _settle()
	_check(not hint.visible, "same species and tier on a different piece counts as a change")
	unit.set_meta("party_id", "cat")
	await _settle()
	_check(hint.visible and not history.boss_opening(room, grid).formation_changed, "restored original lineup shows the reminder again")
	await _check_reserves(arena, note)
	handler = arena.get_node("BattleHandler")
	arena.get_node("UI/StartBattleButton").pressed.emit()
	arena.battle_grid.get_unit_at_cell(slot).stats.health = 1
	handler._check_battle_result(true)
	_check(not room.pending_defeat.boss_opening.formation_changed and room.pending_defeat.battle_summary.first.is_empty(), "unchanged retry can time out with no casualties")
	recap.record(player.run_records, arena, room, false)
	history.record(room, "retry-1", enemies, false, room.pending_defeat.paid_loss)
	room.battle_retry_count += 1
	room.pending_defeat.clear()
	arena.queue_free()
	await _settle()
	arena = _arena(room)
	await _settle()
	note = arena.get_node("UI/CombatStatisticsPanel/RetryFirstLoss")
	_check(note.get_node("unchanged").visible and not note.get("_marker"), "no-casualty retry compares the last lineup without a marker")
	unit = arena.arena_unit_grid.get_unit_at_cell(slot)
	unit.stats.tier = 2
	_reserve(arena, "black_bear")
	_reserve(arena, "panda")
	await _settle()
	await _click(note.get_node("ShowLinkedReserves"))
	_check(arena.bench_unit_grid.has_node("RetryReserveHighlights"), "retry can mark reserves without a previous casualty")
	handler = arena.get_node("BattleHandler")
	arena.get_node("UI/StartBattleButton").pressed.emit()
	_check(not note.visible and handler.boss_opening.formation_changed, "starting combat captures final formation and clears the reminder")
	_check(not note._reserve_marks, "combat immediately clears the reserve highlight")
	for enemy in get_nodes_in_group("enemy_units"): enemy.stats.health = 1
	handler._check_battle_result(true)
	_check(arena.battle_reward.was_victory, "changed lineup reaches a winning settlement")
	recap.record(player.run_records, arena, room, true)
	recap.record(player.run_records, arena, room, true)
	var attempts: Array = recap.summary(player.run_records, []).boss_attempts
	_check(attempts[0].wanted.size() == 1 and attempts[0].wanted[0].party_id == "cat" and not attempts[1].has("wanted"), "committed mark keeps exact party id and does not transfer to the next attempt")
	_check(attempts.size() == 3 and not attempts[0].won and not attempts[1].formation_changed and attempts[2].won and attempts[2].formation_changed and attempts[1].opening_gold == 11, "recap keeps retry outcomes and deduplicates repeated settlements")
	var retry: Dictionary = recap.summary(player.run_records, []).retries
	_check(retry.total == 2 and retry.wins == 1 and retry.comparable == 2 and retry.moved == 0, "only completed retries count towards wins and movement")
	_check(retry.unchanged == 1 and retry.repeat_losses == 1 and retry.gold.front() == "11 → 11", "unchanged losses and both gold snapshots are preserved")
	_check(recap.retry_summary(attempts, 2).total == 0, "a different act never inherits the retry stats")
	arena.queue_free()
	# Let the queued victory cue reach its player before stopping audio.
	await _settle()
	for voice in root.find_children("*", "AudioStreamPlayer", true, false): voice.stop()
	# Dummy audio mixes on a real-time thread even with --fixed-fps.
	OS.delay_msec(150)
	await _settle()
	quit(failures)
