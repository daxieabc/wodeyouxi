class_name XPButton
extends Button

@export var gold_cost: int = 4
@export var xp_provided: int = 4
@export var xp_sound: AudioStream
const GAME_STATE = preload("res://data/game_state/game_state.tres")
const POPULATION = preload("res://custom_nodes/blessing_population.gd")
const DOUBLE_TAP_MS := 350
var _first_click_target := 0
var _double_click_target := 0
var _shortcut_started := -1
var _shortcut_target := 0


func _ready() -> void:
	theme = MapArt.paper_theme()
	PlayerStats.player_gold_changed.connect(_on_player_stats_changed)
	PlayerStats.player_level_changed.connect(_on_player_stats_changed)
	PlayerStats.player_population_changed.connect(_on_player_stats_changed)
	PlayerStats.player_xp_changed.connect(_on_player_stats_changed)
	PlayerStats.recruit_changed.connect(_on_player_stats_changed)
	GAME_STATE.changed.connect(_on_player_stats_changed)
	GameLocale.language_changed.connect(func(_language): _on_player_stats_changed())
	GameSettings.settings_changed.connect(func(): cancel_shortcut(); _on_player_stats_changed())
	mouse_exited.connect(_reset_clicks)
	visibility_changed.connect(_reset_input)
	# Also clear a double press released outside the button, after Button has
	# dispatched any successful release/pressed signal for this event.
	button_up.connect(func(): _clear_double_click.call_deferred())
	_on_player_stats_changed()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_reset_input()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		cancel_shortcut()
		if event.double_click and _first_click_target > 0:
			_double_click_target = _first_click_target
		else:
			_first_click_target = PlayerStats.get_population_limit() + 1
			_double_click_target = 0
	elif event is InputEventKey or event is InputEventJoypadButton:
		_clear_double_click()


func _clear_double_click() -> void:
	_double_click_target = 0


func _reset_clicks() -> void:
	_first_click_target = 0
	_clear_double_click()


func cancel_shortcut() -> void:
	_shortcut_started = -1
	_shortcut_target = 0


func _reset_input() -> void:
	_reset_clicks()
	cancel_shortcut()


func purchase_from_shortcut() -> void:
	_reset_clicks()
	if disabled or ItemHandler.preparation_locked():
		cancel_shortcut()
		return
	var now := Time.get_ticks_msec()
	var target := 0
	if _shortcut_started >= 0 and now - _shortcut_started <= DOUBLE_TAP_MS:
		target = _shortcut_target
		# Each pair belongs to just one level; a third tap starts a new pair.
		cancel_shortcut()
	else:
		_shortcut_started = now
		_shortcut_target = PlayerStats.get_population_limit() + 1
	_buy_experience(target)


func _bundles_to_next_level() -> int:
	var remaining := maxi(0, PlayerStats.get_current_xp_requirement() - PlayerStats.xp)
	return maxi(1, ceili(remaining / float(maxi(1, xp_provided))))


func _on_player_stats_changed() -> void:
	var expansion := POPULATION.available()
	var cost: int = POPULATION.COST if expansion else gold_cost
	disabled = PlayerStats.run_finished or ItemHandler.preparation_locked() or PlayerStats.gold < cost or (PlayerStats.is_max_level() and not expansion) or not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("xp")
	text = "等级已满" if PlayerStats.is_max_level() else "经验 %d金" % gold_cost
	if ItemHandler.preparation_locked(): _reset_input()
	if expansion:
		text = "人口 %d金" % POPULATION.COST
		tooltip_text = GameLocale.text("人口上限 +1，可重复购买。领队等级和招募概率不变。")
		tooltip_text += "\n" + GameLocale.format("当前人口上限：%d。", [PlayerStats.get_population_limit()])
		return
	if PlayerStats.is_max_level():
		tooltip_text = ""
		return
	tooltip_text = GameLocale.format("每次 +%d 经验", [xp_provided])
	var total := _bundles_to_next_level() * gold_cost
	if PlayerStats.gold < total:
		tooltip_text += "\n" + GameLocale.text("升级还差 %d 金") % (total - PlayerStats.gold)
	else:
		var pattern := "双击：%d金币升至等级%d，余量经验保留。" if total > gold_cost else "还需 %d 金升至 %d 级，多余经验保留。"
		tooltip_text += "\n" + GameLocale.text(pattern) % [total, PlayerStats.level + 1]
	tooltip_text += "\n" + GameLocale.format("当前等级%d，经验%d/%d。", [PlayerStats.level, PlayerStats.xp, PlayerStats.get_current_xp_requirement()])


func _make_custom_tooltip(for_text: String) -> Object:
	var label := Label.new()
	label.custom_minimum_size.x = 320
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_size_override("font_size", 16)
	label.text = for_text
	return label


func _on_pressed() -> void:
	var target := _double_click_target
	_clear_double_click()
	cancel_shortcut()
	_buy_experience(target)


func _buy_experience(target := 0) -> void:
	if not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("xp"): return
	if PlayerStats.run_finished or ItemHandler.preparation_locked():
		return
	# The first click remains instant. If it already reached the original target,
	# the second click must not buy toward another level.
	if target > 0 and PlayerStats.get_population_limit() >= target:
		return
	if POPULATION.available():
		if POPULATION.purchase():
			_on_player_stats_changed()
			UISounds.play_stream(xp_sound)
		return
	if PlayerStats.is_max_level() or PlayerStats.gold < gold_cost:
		return
	var bundles := _bundles_to_next_level() if target > 0 else 1
	var cost := bundles * gold_cost
	if PlayerStats.gold < cost:
		UISounds.play(&"error")
		TooltipHandler.show_timed_popup(GameLocale.format("快速升级需要%d金币。", cost), 1.6)
		return
	var previous_level := PlayerStats.level
	PlayerStats.gold -= cost
	PlayerStats.xp += xp_provided * bundles
	_on_player_stats_changed()
	if PlayerStats.level > previous_level:
		UISounds.play_stream(xp_sound)
	else:
		UISounds.play(&"xp_mark")
