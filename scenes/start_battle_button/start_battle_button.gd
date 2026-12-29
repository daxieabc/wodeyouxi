class_name StartBattleButton
extends Button

const FOREST_ART := preload("res://scenes/start_battle_button/forest_battle_action_art.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const LOCALIZED_LAYOUT := preload("res://scenes/ui/localized_layout.gd")

@export var game_state: GameState
@export var arena_grid: UnitGrid

var chapter_index := 0


func _ready() -> void:
	theme = MapArt.paper_theme()
	var caption_label: Label = $HBoxContainer/Label
	custom_minimum_size = Vector2(126, 38)
	caption_label.add_theme_font_size_override("font_size", 20)
	caption_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	caption_label.add_theme_constant_override("shadow_offset_y", 0)
	caption_label.add_theme_constant_override("shadow_offset_x", 0)
	LOCALIZED_LAYOUT.bind(caption_label, Vector2(194, 34), 20, 16)
	caption_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	apply_chapter(chapter_index)
	pressed.connect(_on_pressed)
	PlayerStats.player_level_changed.connect(_update)
	PlayerStats.player_population_changed.connect(_update)
	arena_grid.unit_grid_changed.connect(_update)
	game_state.changed.connect(_update)
	_update()


func apply_chapter(chapter: int) -> void:
	chapter_index = clampi(chapter, 0, 2)
	var caption_row: HBoxContainer = $HBoxContainer
	caption_row.anchor_left = FOREST_ART.CAPTION_LEFT
	caption_row.anchor_right = FOREST_ART.CAPTION_RIGHT
	caption_row.offset_left = 0
	caption_row.offset_right = 0
	caption_row.offset_top = -1
	caption_row.offset_bottom = -1
	var caption_label: Label = $HBoxContainer/Label
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.size_flags_vertical = Control.SIZE_FILL
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, empty)
	_update_caption_color()


func _update_caption_color() -> void:
	var label := get_node_or_null("HBoxContainer/Label") as Label
	if label:
		var inks := [FOREST_ART.INK, DESERT.DARK, GRAVEYARD.INK]
		label.add_theme_color_override("font_color", inks[chapter_index])
	queue_redraw()


func _draw() -> void:
	match chapter_index:
		1: DESERT.draw_start_action(self)
		2: GRAVEYARD.draw_start_action(self)
		_: FOREST_ART.draw(self)


func _update() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	var units_used := arena_grid.get_all_units().size()
	var caption := "开始战斗"
	var battling := game_state.is_battling()
	var reviewing := game_state.current_phase == GameState.Phase.BATTLE_FINISH
	if reviewing:
		caption = "继续前进"
	elif battling:
		caption = "战斗进行中"
	elif game_state.current_phase != GameState.Phase.PREPARATION:
		caption = "等待战斗结算"
	elif units_used == 0:
		caption = "请先上阵棋子"
	elif units_used > PlayerStats.get_population_limit():
		caption = "超过上阵上限"
	elif arena_grid.has_illegal_deployment():
		caption = "请移出封锁格"
	disabled = not reviewing and not can_start_battle()
	if reviewing:
		var reward := get_parent().get_parent().get_node_or_null("BattleReward") as BattleReward
		disabled = not reward or not reward.can_continue_forward()
		if not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("continue"): disabled = true
	$HBoxContainer/Label.text = caption
	_update_caption_color()


func can_start_battle() -> bool:
	if not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("start"): return false
	var lesson := get_parent().get_node_or_null("BattleTutorial")
	if lesson and not lesson.ready_to_fight(): return false
	if get_parent().get_parent().get_meta("encounter_resolved", false) or get_parent().get_parent().get_meta("event_reward_review", false):
		return false
	var units_used := arena_grid.get_all_units().size()
	return game_state.current_phase == GameState.Phase.PREPARATION and units_used > 0 and units_used <= PlayerStats.get_population_limit() and not arena_grid.has_illegal_deployment()


func _on_pressed() -> void:
	if get_tree().paused:
		return
	if game_state.current_phase == GameState.Phase.BATTLE_FINISH:
		if not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("continue"): return
		var reward := get_parent().get_parent().get_node_or_null("BattleReward") as BattleReward
		if reward and reward.can_continue_forward():
			UISounds.play(&"confirm")
			reward.continue_forward()
		return
	if not can_start_battle():
		return

	UISounds.play(&"confirm")
	game_state.current_phase = GameState.Phase.BATTLE
