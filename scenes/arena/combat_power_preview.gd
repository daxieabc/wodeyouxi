extends Control
## Preparation-only graphical comparison; the opening snapshot remains battle data.
const MATCHUP := preload("res://custom_nodes/combat_matchup.gd")
const FOREST_BALANCE := preload("res://scenes/arena/forest_combat_balance_art.gd")
const EXPLANATION := "按上阵阵容、族群、领队和场地估算。站位、克制和随机效果会影响战果。"
const BALANCE_EXPLANATION := "爪印代表我方，徽记代表敌方。双方就绪时，较强的一侧压低，横梁平表示势均力敌。"
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const COMPARISONS := ["劣势明显", "略处下风", "势均力敌", "略占上风", "优势明显"]
# Presentation only. In campaign logs, small allied leads were more dependable
# against ordinary formations than bosses. Enemy leads remain less conclusive.
# Never feed this margin back into encounter budgets or the combat simulator.
const LEAD_MARGIN := {"normal": 10, "elite": 12, "boss": 15}
const ENCOUNTER_NAMES := {"normal": "遭遇战", "elite": "精英据点", "boss": "首领要塞"}

var arena: Arena
var ally_power := 0
var enemy_power := 0
var raw_ally_power := 0
var raw_enemy_power := 0
var frozen := false
var _elapsed := 0.0
var _hover: PanelContainer
var _shown_tier := 2.0
var _target_tier := 2.0
var _painted_chapter := -1

func setup(owner_arena: Arena) -> void:
	arena = owner_arena
	if arena.get_meta("combat_calibration", false):
		hide()
		set_process(false)
		return
	name = "CombatPowerPreview"
	if size == Vector2.ZERO:
		size = FOREST_BALANCE.FOOTPRINT
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)
	item_rect_changed.connect(_hide_hint)
	arena.unit_spawner.game_state.changed.connect(_phase_changed)
	GameLocale.language_changed.connect(func(_language): _render())
	mouse_entered.connect(_show_hint)
	mouse_exited.connect(_hide_hint)
	_phase_changed()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 0.3:
		_elapsed = 0.0
		if not frozen:
			refresh()
	if not is_equal_approx(_shown_tier, _target_tier):
		_shown_tier = move_toward(_shown_tier, _target_tier, delta * 5.0)
		queue_redraw()

func _phase_changed() -> void:
	frozen = arena.unit_spawner.game_state.current_phase != GameState.Phase.PREPARATION
	set_process(not frozen)
	visible = not frozen
	if frozen:
		_hide_hint()
		var opening: Dictionary = arena.get_meta("opening_power", {})
		if not opening.is_empty():
			raw_ally_power = int(opening.allies)
			raw_enemy_power = int(opening.enemies)
			ally_power = int(opening.get("preview_allies", raw_ally_power))
			enemy_power = int(opening.get("preview_enemies", raw_enemy_power))
	else:
		show()
		refresh.call_deferred()
	_render()

func refresh() -> void:
	if frozen or not is_instance_valid(arena):
		return
	var matchup := MATCHUP.evaluate(arena, false)
	ally_power = int(matchup.allies)
	enemy_power = int(matchup.enemies)
	raw_ally_power = int(matchup.raw_allies)
	raw_enemy_power = int(matchup.raw_enemies)
	_render()

func capture_opening() -> void:
	# Capture before the production handler removes preparation enemy pieces.
	frozen = false
	refresh()
	# Run history uses these raw totals to set the next encounter's power floor.
	# A more accurate presentation must never rescale the actual enemy route.
	arena.set_meta("opening_power", {"allies": raw_ally_power, "enemies": raw_enemy_power,
		"preview_allies": ally_power, "preview_enemies": enemy_power})
	frozen = true
	hide()
	_hide_hint()

static func comparison_tier(allied: int, enemy: int, kind := "") -> int:
	if allied <= 0: return 2 if enemy <= 0 else 0
	if enemy <= 0: return 4
	if allied * 2 >= enemy * 3: return 4
	if allied * 100 > enemy * (100 + int(LEAD_MARGIN.get(kind, 15))): return 3
	if enemy * 100 <= allied * 115: return 2
	if enemy * 2 < allied * 3: return 1
	return 0

func _encounter_kind() -> String:
	return str(arena.get_meta("encounter_kind", "")) if is_instance_valid(arena) else ""

func _render() -> void:
	var previous_shown := _shown_tier
	var previous_target := _target_tier
	_target_tier = float(comparison_tier(ally_power, enemy_power, _encounter_kind()))
	if raw_ally_power <= 0 or raw_enemy_power <= 0:
		_target_tier = 2.0
	if GameSettings.values.get("reduce_motion", false):
		_shown_tier = _target_tier
	if previous_shown != _shown_tier or previous_target != _target_tier or (is_instance_valid(arena) and _painted_chapter != arena.chapter_index):
		queue_redraw()
	if is_instance_valid(_hover):
		var label := _hover.get_child(0) as Label
		if label:
			label.text = _description()

func _comparison_state() -> String:
	if raw_ally_power <= 0:
		return "等待布阵"
	if raw_enemy_power <= 0:
		return "暂无敌军"
	return COMPARISONS[comparison_tier(ally_power, enemy_power, _encounter_kind())]

func _description() -> String:
	var title := GameLocale.text(_comparison_state())
	var kind := _encounter_kind()
	if kind in ENCOUNTER_NAMES:
		title = GameLocale.text(ENCOUNTER_NAMES[kind]) + " · " + title
	var explanation := GameLocale.text(BALANCE_EXPLANATION)
	if kind in LEAD_MARGIN and raw_ally_power > 0 and raw_enemy_power > 0:
		explanation += "\n" + GameLocale.format("我方领先超过 %d%% 时，天平向我方倾斜。", [LEAD_MARGIN[kind]])
	return title + "\n" + explanation + "\n\n" + GameLocale.text(EXPLANATION)

func _draw() -> void:
	if is_instance_valid(arena) and size.x > 0 and size.y > 0:
		_painted_chapter = arena.chapter_index
		FOREST_BALANCE.draw(self, _shown_tier, _painted_chapter)

func _show_hint() -> void:
	_hide_hint()
	if frozen or not is_visible_in_tree():
		return
	_hover = PanelContainer.new()
	_hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover.z_index = 30
	var graveyard := arena.chapter_index == 2
	var paper: Color = GRAVEYARD.SIDEBAR.header if graveyard else Color("f1efdc")
	var edge: Color = GRAVEYARD.SIDEBAR.edge if graveyard else Color("84947b")
	_hover.add_theme_stylebox_override("panel", preload("res://scenes/arena/sidebar_style.gd").style(paper, edge, 6))
	var label := Label.new()
	label.custom_minimum_size = Vector2(320, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", GRAVEYARD.INK if graveyard else Color("34483e"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = _description()
	_hover.add_child(label)
	get_parent().add_child(_hover)
	var hint_width := _hover.get_combined_minimum_size().x
	var centered_x := position.x + (size.x - hint_width) * 0.5
	var last_x := get_viewport_rect().size.x - hint_width - 8.0
	_hover.position = Vector2(clampf(centered_x, 8.0, last_x), position.y + size.y + 6.0).round()

func _hide_hint() -> void:
	if is_instance_valid(_hover):
		_hover.hide()
		_hover.queue_free()
	_hover = null

func _exit_tree() -> void:
	_hide_hint()
