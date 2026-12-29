extends SceneTree
## Use an isolated APPDATA folder named guidance_check and --audio-driver Dummy.
var failures := 0
var checks := 0
var player
var locale
var chapters
var advice

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, description: String) -> void:
	checks += 1
	if value: return
	failures += 1
	push_error(description)

func _wait(count := 6) -> void:
	for i in count: await process_frame

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/guidance_check/") or AudioServer.get_driver_name() != "Dummy":
		quit(90)
		return
	player = root.get_node("PlayerStats")
	locale = root.get_node("GameLocale")
	chapters = load("res://data/campaign/chapter_data.gd")
	advice = load("res://custom_nodes/formation_advisor.gd")
	root.size = Vector2i(1280,720)
	var hero = load("res://data/character/ranger.tres")
	player.start_new_run(hero, [] as Array[String], 0, false)
	player.difficulty_level = 5
	var room_type = load("res://data/room/room.gd")
	for i in 3:
		player.run_records["0:%d:0" % i] = {"fought":true,"kind":room_type.Type.MONSTER}
	var examples := {}
	for n in 128:
		var room = room_type.new()
		room.type = room_type.Type.MONSTER
		room.row = 5
		room.rules_version = 5
		room.room_seed = n
		var encounter = chapters.preview_room_encounter(room)
		if encounter.mechanic_variant in ["cooperation","tempo"]: examples[encounter.mechanic_variant] = room
		if examples.size() == 2: break
	_check(examples.size() == 2, "seeded enhanced encounters")
	for kind in examples:
		await _inspect(examples[kind], kind)
	_matchups()
	locale.set_language("zh_CN")
	var save = load("res://data/save_game/save_game.gd").new()
	advice.toggle_target("orange_cat")
	save.capture_player()
	player.start_new_run(hero, [] as Array[String], 0, false)
	_check(not advice.is_target("orange_cat"), "new journey resets personal targets")
	save.restore_player()
	_check(advice.is_target("orange_cat"), "resuming the journey restores personal targets")
	await _wait()
	print("GUIDANCE ", checks, " checks, failures=", failures)
	quit(1 if failures else 0)

func _inspect(room, kind: String) -> void:
	var arena = load("res://scenes/arena/arena.tscn").instantiate()
	root.add_child(arena)
	arena.loot_room = room
	arena.battle_stats = chapters.create_encounter(room.battle_stats, 0, room)
	arena.prepare_arena()
	await _wait()
	var note: Label = arena.battle_header._journey_note
	var tags = arena.get_node("EnemyCounterPreview")._tags.values().filter(func(t):return not t._mark.is_empty())
	_check(tags.size() == (2 if kind == "cooperation" else 1), "marked casters for " + kind)
	if not tags.is_empty():
		for code in locale.LANGUAGES:
			locale.set_language(code)
			await _wait()
			var actor := str(locale.text(tags[0].unit.stats.name))
			_check(note.visible and actor in note.text, "%s %s expected %s in %s" % [kind, code, actor, note.text])
			_check(("× 2" if kind == "cooperation" else "80%") in note.text, code + " rule " + note.text)
			_check(actor in note.tooltip_text, code + " details")
			_check((locale.text("强化战获胜额外获得 %d 经验。") % 2) in note.tooltip_text, code + " reinforcement XP " + note.tooltip_text)
			if locale.uses_wide_layout():
				_check(RegEx.create_from_string("[\\x{3400}-\\x{9fff}]").search(note.tooltip_text) == null, code + " " + note.tooltip_text)
	locale.set_language("zh_CN")
	if kind == "cooperation":
		await _offers(arena)
	arena.queue_free()
	await _wait()

func _right(card: Button) -> void:
	var pos := card.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	root.push_input(move,true)
	await _wait()
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.global_position = pos
		click.button_index = MOUSE_BUTTON_RIGHT
		click.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		click.pressed = down
		root.push_input(click,true)
		await process_frame
	await _wait(14)

func _offers(arena) -> void:
	var shop = arena.card_shop
	var cards = shop.shop_cards.get_children()
	player.gold = 0
	var first = cards[0]
	var id = first.unit_stats.get_unit_id()
	var before = player.recruit_state.duplicate(true)
	await _right(first)
	_check(first.disabled and first._marks.tracked, "unaffordable card marked")
	_check(player.gold == 0 and before == player.recruit_state, "right click never spends or rerolls")
	var footer = root.get_node("TooltipHandler").popup.find_child("RecruitmentNotes",true,false)
	_check(is_instance_valid(footer) and footer.size.y >= 16 and "取消目标" in footer.text, "bookmark explanation fits")
	for card in cards:
		if card.unit_stats: _check(card._marks.tracked == (card.unit_stats.get_unit_id() == id), "same animal across all offers")
	await _right(first)
	_check(not first._marks.tracked and not advice.is_target(id), "second right click cancels")
	var xp = shop.get_node("VBoxContainer/Actions/XPButton")
	player.level = 5
	player.xp = 0
	player.gold = 2
	var total: int = xp._bundles_to_next_level() * xp.gold_cost
	_check(xp.tooltip_text.contains("还差 %d 金" % (total-2)), "upgrade shortfall")
	player.gold = total
	_check(xp.tooltip_text.contains("双击") and xp.tooltip_text.contains("%d金币" % total), "exact double click price")
	xp.purchase_from_shortcut()
	xp.purchase_from_shortcut()
	_check(player.gold == 0 and player.level == 6, "two shortcuts spend the quoted total")

func _matchups() -> void:
	var battle = load("res://data/battle_stats/battle_stats.gd").new()
	var duck = load("res://data/units/duck.tres")
	_check(advice.matchup_hints(battle, []).is_empty(), "no unsupported counters")
	for id in ["mummy","goblin_bomber","goblin_raider","zombie_spitter","goblin_king"]:
		var enemy = load("res://data/enemies/%s.tres" % id).duplicate()
		enemy.unit_id = id
		battle.enemies.append(enemy)
	var hints = advice.matchup_hints(battle,[duck])
	for id in ["tiger","elephant","polar_bear","red_crowned_crane","golden_monkey","orca","beagle"]:
		_check(hints.has(id), "matchup " + id)
