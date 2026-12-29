extends Control

signal event_rewards_requested
signal map_requested

const CHAPTER_DATA := preload("res://data/campaign/chapter_data.gd")
const ENCOUNTER_NOTE := preload("res://scenes/arena/encounter_note.gd")
const ART := preload("res://scenes/arena/compact_header_art.gd")
const JOURNEY := preload("res://custom_nodes/adventure_event_runtime.gd")
const LEADER := preload("res://custom_nodes/leader_active_skill.gd")
const FOREST_NAVIGATION := preload("res://scenes/arena/forest_navigation_style.gd")
const FOREST_STONE := preload("res://scenes/arena/forest_stone_art.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const MORALE_ART := preload("res://scenes/arena/battle_morale_meter.gd")
const BLESSING_STRIP := preload("res://scenes/arena/ribbon_relics.gd")
const PORTRAIT_CLIP := preload("res://scenes/arena/portrait_clip.gdshader")
const BLESSING_ROW_LEFT := 66.0
const PROFILE_END_MARGIN := 10.0
const PROFILE_WIDTH := BLESSING_ROW_LEFT + BLESSING_STRIP.WIDTH + PROFILE_END_MARGIN
const JOURNEY_WIDTH := 568.0
const JOURNEY_GAP := 8

@export var arena_grid: UnitGrid

var profile_panel: Panel
var portrait: TextureRect
var leader_handler: BattleHandler
var morale_panel: Panel
var team_label: Label
var formation_badge: Control
var power_preview: Control
var blessing_scroll: BLESSING_STRIP
var menu_button: Button
var map_button: Button
var event_rewards_button: Button
var _journey_row: HBoxContainer
var _journey_space := Rect2()
var _journey_note: Label
var _preview_delay := 0.0
var game_state: GameState
var chapter_index := 0
var _painted_chapter := -1
var _moment: Label
var _moment_tween: Tween
var _lone_winner := false
var _link_feedback := preload("res://scenes/arena/leader_link_feedback.gd").new()
var _pending_link_count := -1


func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_profile()
	_build_blessings()
	PlayerStats.recruit_changed.connect(_update_blessings)
	GameLocale.language_changed.connect(_update_blessings.unbind(1))
	_build_menu()
	_build_team_count()
	power_preview = preload("res://scenes/arena/combat_power_preview.gd").new()
	add_child(power_preview)
	power_preview.setup.call_deferred(get_parent().get_parent())
	_build_event_rewards()
	PlayerStats.recruit_changed.connect(_update_event_rewards)
	GameLocale.language_changed.connect(_update_event_rewards.unbind(1))
	GameLocale.language_changed.connect(_update_team.unbind(1))
	var spawner := get_parent().get_parent().get_node_or_null("UnitSpawner")
	if spawner:
		game_state = spawner.game_state
		game_state.changed.connect(_on_phase_changed)
		game_state.changed.connect(_update_event_rewards)
	PlayerStats.player_level_changed.connect(_update_team)
	PlayerStats.player_population_changed.connect(_update_team)
	if arena_grid:
		arena_grid.unit_grid_changed.connect(_update_team)
	leader_handler = get_node_or_null("../../BattleHandler")
	if leader_handler:
		leader_handler.leader_skill_changed.connect(_refresh_leader)
		leader_handler.leader_cast.connect(_on_leader_cast)
		leader_handler.lone_victory.connect(_on_lone_victory)
	_update_team()
	apply_chapter(chapter_index)


func _on_leader_cast(hero: String, affected: int) -> void:
	# A cast can itself finish combat. Preserve the victor in that case.
	if _lone_winner: return
	var title := GameLocale.text(LEADER.definition(hero).name)
	var ink := Color({"warrior":"754320", "ranger":"234932", "wizard":"3f4075", "priest":"306065"}.get(hero,"314235"))
	_show_moment("%s ×%d" % [title, affected], ink, 1.12)

func _on_lone_victory(animal: String) -> void:
	_lone_winner = true
	_show_moment(GameLocale.format("险胜 · %s", [GameLocale.text(animal)]), Color("714117"), 2.2)

func _show_moment(message: String, ink: Color, duration: float) -> void:
	# Borrow the blessing strip briefly, leaving the board and warnings visible.
	if not _moment:
		_moment = Label.new()
		_moment.name = "BattleMoment"
		_moment.position = Vector2(BLESSING_ROW_LEFT - 1, 13)
		_moment.size = Vector2(BLESSING_STRIP.WIDTH + 2, 32)
		_moment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_moment.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_moment.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_moment.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_moment.clip_text = true
		_moment.add_theme_font_size_override("font_size", 16)
		_moment.add_theme_color_override("font_color", Color("fff3cf"))
		profile_panel.add_child(_moment)
		preload("res://scenes/ui/localized_layout.gd").bind(_moment, _moment.size, 16, 12)
	if _moment_tween and _moment_tween.is_valid(): _moment_tween.kill()
	_moment.add_theme_stylebox_override("normal", _style(ink, Color("d9ad64"), 4))
	_moment.text = message
	_moment.modulate.a = 1.0
	blessing_scroll.hide()
	_moment.show()
	_moment_tween = create_tween().set_ignore_time_scale(true)
	if not GameSettings.values.get("reduce_motion",false):
		_moment_tween.tween_property(_moment,"modulate:a",1.0,0.09).from(0.1)
	_moment_tween.tween_interval(duration)
	_moment_tween.tween_callback(_finish_moment)

func _finish_moment() -> void:
	_moment.hide()
	blessing_scroll.show()
	_lone_winner = false

func _build_profile() -> void:
	profile_panel = _section("Profile", Vector2(6, 4), Vector2(PROFILE_WIDTH, 59))
	profile_panel.draw.connect(func():
		if chapter_index == 0:
			FOREST_STONE.draw_profile_backing(profile_panel)
		elif chapter_index == 1:
			DESERT.draw_profile(profile_panel)
		else:
			GRAVEYARD.draw_profile(profile_panel))
	var frame := Panel.new()
	frame.name = "PortraitFrame"
	frame.position = Vector2(4, 3)
	frame.size = Vector2(52, 52)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile_panel.add_child(frame)
	portrait = TextureRect.new()
	portrait.name = "Portrait"
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.position = Vector2(6, 5)
	portrait.size = Vector2(48, 48)
	portrait.mouse_filter = Control.MOUSE_FILTER_PASS
	portrait.texture = PlayerStats.portrait
	var mask := ShaderMaterial.new()
	mask.shader = PORTRAIT_CLIP
	portrait.material = mask
	portrait.tooltip_text = PlayerStats.character_name
	profile_panel.add_child(portrait)


func _build_team_count() -> void:
	morale_panel = _section("MoralePanel", Vector2.ZERO, MORALE_ART.STONE_SIZE)
	formation_badge = preload("res://scenes/arena/formation_badge.gd").new()
	formation_badge.name = "FormationBadge"
	formation_badge.size = Vector2(170, 72)
	add_child(formation_badge)
	team_label = formation_badge.count_label


func _build_event_rewards() -> void:
	_journey_row = HBoxContainer.new()
	_journey_row.name = "JourneyRow"
	_journey_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_journey_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_journey_row.add_theme_constant_override("separation", JOURNEY_GAP)
	add_child(_journey_row)
	_journey_note = Label.new()
	_journey_note.name = "JourneyStatus"
	_journey_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_journey_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_journey_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journey_note.size_flags_vertical = Control.SIZE_FILL
	_journey_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_journey_note.clip_text = true
	_journey_note.mouse_filter = Control.MOUSE_FILTER_PASS
	_journey_note.add_theme_font_size_override("font_size", 16)
	_journey_row.add_child(_journey_note)
	event_rewards_button = Button.new()
	event_rewards_button.name = "PendingEventRewards"
	event_rewards_button.text = "领取旅途约定"
	event_rewards_button.clip_text = true
	event_rewards_button.add_theme_font_size_override("font_size",16)
	event_rewards_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	event_rewards_button.pressed.connect(func(): event_rewards_requested.emit())
	_journey_row.add_child(event_rewards_button)
	preload("res://scenes/ui/localized_layout.gd").bind(event_rewards_button, Vector2(188, 22), 16)
	_update_event_rewards()

func layout_journey_row(left: float, right: float) -> void:
	# The profile, waiting sprouts and navigation own the ends of the header.
	var height := clampf(formation_badge.position.y - 6.0, 22.0, 30.0)
	var top := maxf(3.0, formation_badge.position.y - height - 6.0)
	_journey_space = Rect2(left, top, right - left, height)
	_fit_journey_row()

func _process(delta: float) -> void:
	# A swap removes and re-adds both pieces. Compare the final board once.
	if _pending_link_count >= 0 and not get_tree().get_first_node_in_group("dragging"):
		var message := _link_feedback.observe(PlayerStats.hero_id, _pending_link_count)
		_pending_link_count = -1
		if not message.is_empty() and not get_parent().get_parent().get_meta("battle_tutorial", false):
			_show_moment(message, Color("234932") if _link_feedback.active else Color("813c24"), 1.65)
	if is_instance_valid(map_button):
		map_button.disabled = not can_open_map()
		map_button.tooltip_text = "战斗中无法查看地图" if game_state and game_state.is_battling() else "查看地图"
	if is_instance_valid(event_rewards_button) and event_rewards_button.visible:
		event_rewards_button.disabled = get_parent().get_parent().get_meta("event_reward_review",false) or get_tree().get_first_node_in_group("dragging") != null
	# Equipment changes need not move a unit or emit a grid signal.
	if _journey_note.visible:
		_preview_delay -= delta
		if _preview_delay <= 0.0:
			_refresh_journey_preview()

func can_open_map() -> bool:
	var arena := get_parent().get_parent() as Arena
	if not arena or not arena.is_node_ready() or not game_state or PlayerStats.run_finished: return false
	if arena.get_meta("battle_tutorial", false): return false
	if arena.get_meta("event_reward_review", false) or get_tree().get_first_node_in_group("dragging"): return false
	if arena.battle_reward.visible: return false
	return game_state.current_phase == GameState.Phase.PREPARATION or arena.battle_reward.can_continue_forward()

func _update_event_rewards() -> void:
	if not is_instance_valid(event_rewards_button): return
	var arena := get_parent().get_parent()
	var preparing := game_state != null and game_state.current_phase == GameState.Phase.PREPARATION
	preparing = preparing and not arena.get_meta("encounter_resolved", false) and not JOURNEY.is_dummy(arena.loot_room)
	event_rewards_button.custom_minimum_size.x = 188 if GameLocale.uses_wide_layout() else 128
	event_rewards_button.visible = preparing and not JOURNEY.pending_options().is_empty()
	event_rewards_button.disabled = arena.get_meta("event_reward_review",false) or get_tree().get_first_node_in_group("dragging") != null
	event_rewards_button.tooltip_text = "\n".join(JOURNEY.status_summary())
	var colors: Dictionary = ART.palette(chapter_index)
	for state in ["normal","hover","pressed","disabled"]:
		event_rewards_button.add_theme_stylebox_override(state,_style(colors.track.lightened(0.14 if state == "hover" else 0.04),colors.edge,4))
	event_rewards_button.add_theme_color_override("font_color",colors.ink)
	_journey_note.visible = preparing
	if preparing:
		_journey_note.add_theme_color_override("font_color", colors.ink)
		_journey_note.add_theme_stylebox_override("normal", _style(colors.track.lightened(0.1),colors.edge,4))
		_refresh_journey_preview()

func _refresh_journey_preview() -> void:
	_preview_delay = 0.25
	var details := JOURNEY.status_summary(arena_grid, false)
	var room: Room = get_parent().get_parent().loot_room
	var hint := ENCOUNTER_NOTE.caption(room.battle_stats) if room else ""
	if not hint.is_empty():
		var preview := hint if details.is_empty() else "%s   +%d" % [hint,details.size()]
		var arena := get_parent().get_parent()
		var stats: BattleStats = arena.battle_stats
		var kind := str(arena.get_meta("encounter_kind", "elite" if room.type == Room.Type.ELITE else "normal"))
		var extra := preload("res://custom_nodes/battle_attempt_rules.gd").extra_experience(
			room, true, kind, PlayerStats.difficulty_level, stats.xp_reward if stats else 0)
		if extra > 0:
			details.push_front(GameLocale.text("强化战获胜额外获得 %d 经验。") % extra)
		details.push_front(ENCOUNTER_NOTE.caption(room.battle_stats, true))
		_set_journey_note(preview, details)
		return
	if room and room.type == Room.Type.BOSS and room.battle_retry_count == 1:
		details.push_front(GameLocale.format("首次重打按%d格士气计算属性", [room.boss_opening_morale]))
	if details.size() <= 1:
		_set_journey_note("" if details.is_empty() else details[0], details)
	else:
		var line := "%s    %s" % [details[0].get_slice(" · ",0),details[1].get_slice(" · ",0)]
		if details.size() > 2: line += "   +%d" % (details.size() - 2)
		_set_journey_note(line, details)

func _set_journey_note(caption: String, details: Array[String]) -> void:
	_journey_note.visible = not caption.is_empty()
	_journey_note.text = caption
	_journey_note.tooltip_text = "\n".join(details)
	_fit_journey_row()

func _fit_journey_row() -> void:
	if not is_inside_tree() or not _journey_space.has_area(): return
	var width := 0.0
	if _journey_note.visible:
		var font := _journey_note.get_theme_font("font")
		width = ceilf(font.get_string_size(GameLocale.text(_journey_note.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 28
	if event_rewards_button.visible:
		width += event_rewards_button.custom_minimum_size.x
		if _journey_note.visible: width += JOURNEY_GAP
	width = minf(width, minf(_journey_space.size.x, JOURNEY_WIDTH))
	_journey_row.size = Vector2(width, _journey_space.size.y)
	var centered := (get_viewport_rect().size.x - width) * 0.5
	var x := clampf(centered, _journey_space.position.x, _journey_space.end.x - width)
	_journey_row.position = Vector2(x, _journey_space.position.y).round()

func _build_blessings() -> void:
	blessing_scroll = BLESSING_STRIP.new()
	blessing_scroll.name = "BlessingScroll"
	blessing_scroll.position = Vector2(BLESSING_ROW_LEFT, 12)
	blessing_scroll.size = Vector2(BLESSING_STRIP.WIDTH, BLESSING_STRIP.ICON_SIZE)
	profile_panel.add_child(blessing_scroll)
	_update_blessings()


func _update_blessings() -> void:
	blessing_scroll.populate(PlayerStats.blessings)


func _build_menu() -> void:
	map_button = Button.new()
	map_button.name = "MapButton"
	map_button.text = "地图"
	map_button.position = Vector2(1044, 23)
	map_button.size = Vector2(70, 37)
	map_button.add_theme_font_size_override("font_size", 18)
	map_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	map_button.pressed.connect(func(): map_requested.emit())
	add_child(map_button)
	preload("res://scenes/ui/localized_layout.gd").bind(map_button, map_button.size, 18)
	menu_button = Button.new()
	menu_button.name = "MenuButton"
	menu_button.text = "菜单"
	menu_button.position = Vector2(1156, 23)
	menu_button.size = Vector2(70, 37)
	menu_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	menu_button.add_theme_font_size_override("font_size", 18)
	add_child(menu_button)
	preload("res://scenes/ui/localized_layout.gd").bind(menu_button, menu_button.size, 18, 16)


func _apply_chapter_art() -> void:
	if _painted_chapter == chapter_index:
		return
	_painted_chapter = chapter_index
	blessing_scroll.apply_chapter(chapter_index)
	_style_portrait()
	profile_panel.queue_redraw()
	FOREST_NAVIGATION.button(map_button, "map", chapter_index)
	FOREST_NAVIGATION.button(menu_button, "gear", chapter_index)


func _style_portrait() -> void:
	var frame: Panel = $Profile/PortraitFrame
	frame.add_theme_stylebox_override("panel", FOREST_NAVIGATION.portrait_frame(chapter_index))
	frame.position.y = 1
	frame.size = Vector2(56, 56)
	portrait.position.x = 8
	var mask := portrait.material as ShaderMaterial
	mask.set_shader_parameter("chamfered", true)
	var region := Vector4(0, 0, 1, 1)
	if portrait.texture:
		var source := portrait.texture.get_size()
		var crop := Vector2.ONE * minf(source.x, source.y) / source
		var inset := (Vector2.ONE - crop) * 0.5
		region = Vector4(inset.x, inset.y, crop.x, crop.y)
	mask.set_shader_parameter("portrait_region", region)


func apply_chapter(chapter: int) -> void:
	chapter_index = clampi(chapter, 0, CHAPTER_DATA.COUNT - 1)
	_apply_chapter_art()
	_update_event_rewards()
	if is_instance_valid(formation_badge): formation_badge.apply_chapter(chapter_index)


func _on_phase_changed() -> void:
	_link_feedback.reset()
	if game_state.is_battling() and _moment and _moment.visible:
		_moment_tween.kill()
		_finish_moment()
	_update_team()

func _update_team() -> void:
	var count := _refresh_leader()
	_pending_link_count = count if game_state and game_state.current_phase == GameState.Phase.PREPARATION else -1
	var used := arena_grid.get_all_units().size() if arena_grid else 0
	formation_badge.present(used,PlayerStats.get_population_limit())
	if is_instance_valid(_journey_note) and _journey_note.visible and game_state and game_state.current_phase == GameState.Phase.PREPARATION:
		_refresh_journey_preview()


func _refresh_leader() -> int:
	var hero := PlayerStats.hero_id
	var skill := LEADER.definition(hero)
	var count := 0
	var state := GameLocale.text(LEADER.RULES_TEXT)
	if is_instance_valid(leader_handler) and is_instance_valid(leader_handler.leader_skill) and game_state and game_state.is_battling():
		count = leader_handler.leader_skill.link_count
		state = leader_handler.leader_skill.status_text()
	elif arena_grid:
		var ids: Array[String] = []
		for unit in arena_grid.get_all_units():
			if unit.is_in_group("units") and unit.stats: ids.append(unit.stats.get_unit_id())
		count = LEADER.LINKS.count_deployed(hero, ids)
	portrait.tooltip_text = "\n".join([GameLocale.text(PlayerStats.character_name) + " · " + GameLocale.text(skill.name),
		GameLocale.text(skill.description), LEADER.LINKS.deployed(hero, count) + " · " + LEADER.LINKS.detail(hero), state])
	return count


func _section(node_name: String, at: Vector2, dimensions: Vector2) -> Panel:
	# Transparent section bounds retain the public nodes without separate cards.
	var panel := Panel.new()
	panel.name = node_name
	panel.position = at
	panel.size = dimensions
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(panel)
	return panel


func _style(fill: Color, border: Color, corner: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(corner)
	style.corner_detail = 1
	style.anti_aliasing = false
	return style
