extends SceneTree
## Verify real casts against the live arena ledger and report, with isolated user data.
var failed := 0
var arena
var ledger
var panel
var skill
var allies: Array
var foes: Array

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok: failed += 1

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/followup_20261215/leader_stats/") or AudioServer.get_driver_name() != "Dummy":
		quit(90)
		return
	root.get_node("MusicPlayer").player.stop()
	root.get_node("GameLocale").set_language("zh_CN")
	for hero in ["warrior", "priest", "wizard", "ranger"]:
		_start(hero)
		match hero:
			"warrior": _shield()
			"priest": _healing()
			"wizard": _damage()
			"ranger":
				skill.advance(6.0)
				_check(ledger.leader_record.cast_time == 6.0 and ledger.leader_record.affected == 2, "Tailwind keeps timing and affected allies")
		_report(hero)
		arena.queue_free()
		for i in 3: await process_frame
	root.get_node("CombatSounds").stop()
	await create_timer(0.35, true, false, true).timeout
	print("LEADER EFFECT failed=", failed)
	quit(failed)

func _start(hero: String) -> void:
	var player = root.get_node("PlayerStats")
	var roster: Array[String] = []
	player.start_new_run(load("res://data/character/%s.tres" % hero), roster, 0, false)
	player.level = 4
	arena = load("res://scenes/arena/arena.tscn").instantiate()
	root.add_child(arena)
	var state = arena.unit_spawner.game_state
	state.current_phase = state.Phase.PREPARATION
	var pairs := {"warrior":["black_bear","panda"], "priest":["crab","otter"], "ranger":["beagle","corgi"], "wizard":["crow","duck"]}
	for id: String in pairs[hero]:
		var at = arena.game_area.get_global_from_tile(arena.arena_unit_grid.get_first_empty_tile()) - arena.HALF_CELL_SIZE
		arena.unit_spawner.spawn_player_unit(load("res://data/units/%s.tres" % id).duplicate(), at)
	for x in [3, 4]:
		arena.unit_spawner.spawn_enemy_unit(load("res://data/enemies/goblin_slinger.tres").duplicate(), Vector2i(x, 0))
	state.current_phase = state.Phase.BATTLE
	skill = arena.get_node("BattleHandler").leader_skill
	ledger = arena.get_node("CombatStatistics")
	panel = arena.get_node("UI/CombatStatisticsPanel")
	allies = get_nodes_in_group("player_units")
	foes = get_nodes_in_group("enemy_units")
	panel._refresh()
	_check(skill.link_count == 2 and panel.cast_label.tooltip_text.is_empty(), hero + " waits for a real linked cast")

func _shield() -> void:
	for actor in allies: actor.stats.health = actor.stats.get_max_health() / 2
	var a = allies[0]
	var b = allies[1]
	a.effects.add_shield("other", 10, 1.0)
	skill.advance(0.1)
	var record: Dictionary = ledger.leader_record
	var guard: float = a.effects.shields.leader_guard.amount
	_check(record.shield_granted == roundi(guard + b.effects.shields.leader_guard.amount), "grant excludes other shields")
	a._on_hurt(17, {"team":1, "damage_kind":"true", "transfer":true})
	_check(record.shield_absorbed == 7 and ledger.records[a.combat_id].absorbed == 17, "only the leader layer receives credit")
	a.effects.absorb(3.0)
	b.effects.tick(6.1)
	_check(record.shield_absorbed == 7, "stripped and expired shield points give no credit")
	a.effects.absorb(2.0, 1.5, ledger)
	_check(record.shield_absorbed == 9, "shield vulnerability credits prevented damage, not points consumed")
	ledger.finish_battle()
	a.effects.absorb(1.0, 1.0, ledger)
	_check(record.shield_absorbed == 9, "finished ledger is frozen")

func _healing() -> void:
	var a = allies[0]
	var b = allies[1]
	a.stats.health = 10
	b.stats.health = b.stats.get_max_health() - 3
	a.effects.add_debuff("reduction", {"healing_reduction": 0.5}, 4)
	skill.advance(1)
	var record: Dictionary = ledger.leader_record
	var first: int = a.stats.health - 10
	_check(first > 0 and first < roundi(a.stats.get_max_health() * 0.4), "healing reduction applied before cleanse")
	_check(record.heal_targets == [{"name":a.stats.name, "amount":first}, {"name":b.stats.name, "amount":3}], "targets stay in cast order, overheal excluded")
	_check(record.healing == first + 3 and record.affected == 2, "target values sum to effective healing once")
	_check(a.feedback._linked_heal_time == 0.0 and b.feedback._linked_heal_time > 0.0 and b.feedback._rescue.text == "+3", "only the second effective heal carries its linked glint")

func _damage() -> void:
	foes[0].stats.health = 3
	foes[1].effects.add_shield("other", 10, 4.0)
	var original: int = foes[1].stats.health
	skill.advance(12.0)
	var actual := 3 + original - int(foes[1].stats.health)
	var record: Dictionary = ledger.leader_record
	_check(record.affected == 2 and record.damage == actual and actual > 3, "Starfall counts actual health lost after armor, shields and overkill")
	_check(ledger.records.values().all(func(row): return row.damage == 0), "Starfall does not inflate animal damage")

func _report(hero: String) -> void:
	panel._refresh()
	var tip: String = panel.cast_label.tooltip_text
	var record: Dictionary = ledger.leader_record
	_check(panel.cast_label.visible and tip.contains(record.skill) and tip.contains("释放时存活"), hero + " tooltip preserves timing and survivors")
	_check(panel.cast_badge.visible and panel.cast_badge.texture != null and tip.contains("已上阵 2/2"), hero + " linked skill has the deployed species crest")
	_check(panel.cast_badge.get_parent() == panel and panel.cast_badge.position.x + panel.cast_badge.size.x <= panel.cast_label.position.x, hero + " crest stays outside the clipped text area")
	var review := Control.new()
	root.add_child(review)
	var builder = load("res://scenes/battle_reward/result_details.gd").new()
	builder.rebuild_review(review, ledger)
	_check(review.has_node("LinkCrest") and review.get_node("Leader").tooltip_text == tip, hero + " receipt and sidebar share exact cast totals")
	review.queue_free()
	builder.free()
	match hero:
		"warrior": _check(tip.contains("发放护盾 %d · 实际吸收 9" % record.shield_granted), "grant and block remain distinct")
		"wizard": _check(tip.contains("有效伤害 %d" % record.damage), "tooltip includes effective damage")
		"priest": _check(tip.contains("有效治疗 %d" % record.healing) and tip.contains("2. %s +3" % allies[1].stats.name), "tooltip includes target breakdown")
		"ranger": _check(tip.split("\n").size() == 3, "no estimated bonus damage")
	print("REPORT ", tip.replace("\n", " / "))
	var locale = root.get_node("GameLocale")
	var cjk := RegEx.create_from_string("[一-鿿]")
	for code in ["zh_TW", "en", "de", "es", "pt_BR", "ru"]:
		locale.set_language(code)
		panel._refresh_cast()
		var translated: String = panel.cast_label.tooltip_text
		var complete := translated.split("\n").size() == tip.split("\n").size()
		_check(complete and (not locale.uses_wide_layout() or cjk.search(translated) == null), code + " " + translated.replace("\n", " / "))
	locale.set_language("zh_CN")
	panel.enemy_side = true
	panel._refresh()
	_check(not panel.cast_label.visible and not panel.cast_badge.visible, hero + " hidden on enemy tab")
