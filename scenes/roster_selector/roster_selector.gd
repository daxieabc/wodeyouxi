extends Control

const MORALE_RULES = preload("res://custom_nodes/morale_rules.gd")

var difficulty_level := 0

signal closed(character: CharacterStats)

const RULES = preload("res://scenes/roster_selector/roster_rules.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")
const STYLE = preload("res://scenes/roster_selector/roster_style.gd")
const BOARD = preload("res://scenes/roster_selector/roster_board.gd")
const COLLECTION = preload("res://custom_nodes/animal_collection.gd")
const TRAIT_TEXT = preload("res://scenes/traits/link_text.gd")
const SPECIES = preload("res://data/roster/animal_species.gd")
const NO_ACTIVE_SYNERGIES := "暂无达到门槛的族群"
const SYNERGY_PREVIEW_NOTE := "预览按不同动物计算，实战以上阵为准。"

var character: CharacterStats
var selected_ids: Array[String] = RULES.default_ids()
var _recommended_team: Dictionary = {}
var _pool_source := "leader"
var current_cost := 1
var tabs: Array[Button] = []
var animal_buttons: Dictionary = {}
var board_buttons: Dictionary = {}
var column_lists: Array[HBoxContainer] = []
var focused_id := "orange_cat"
var swap_id := ""
var grid: Control
var status_label: Label
var hero_label: Label
var unlock_label: Label
var start_button: Button
var _committed := false
var _book: Control
var _unlocked_ids: Array[String] = []
var overview: GridContainer
var replacement_prompt: Control
var library_overlay: Control
var _collection_copies: Dictionary = {}
var _progress_check_elapsed := 0.0

func _ready() -> void:
	theme = STYLE.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	GameLocale.language_changed.connect(_refresh_tooltips)
	if not character:
		character = load("res://data/character/warrior.tres")
	_choose_starter(true)
	_collection_copies = COLLECTION.status().copies
	_unlocked_ids.assign(_collection_copies.keys())
	BOARD.build(self)
	_select_cost(1)
	_refresh_overview()
	_fit_layout()

func _fit_layout() -> void:
	# Keep the two panels together on wider screens. Taller screens feed the
	# extra height to all five rows and the candidate list.
	for child in get_children():
		if not child is Control or child.anchor_right != 0.0 or child.anchor_bottom != 0.0: continue
		child.set_anchor(SIDE_LEFT, .5, true)
		child.set_anchor(SIDE_RIGHT, .5, true)
		child.offset_left -= 640.0
		child.offset_right -= 640.0
	for control: Control in [$CostColumns, $CompanionDrawer]:
		control.anchor_bottom = 1.0
		control.offset_bottom = -112.0
	for control: Control in [$FooterGuide, $LinkGuide, status_label, $DefaultButton, $SavePresetButton,
			$LeaderPoolButton, $GeneralPoolButton, $LoadPresetButton, $BestiaryButton, $BackButton, start_button]:
		control.set_anchor(SIDE_TOP, 1.0, true)
		control.set_anchor(SIDE_BOTTOM, 1.0, true)
		control.offset_top -= 720.0
		control.offset_bottom -= 720.0

func _process(delta: float) -> void:
	if _committed or not is_visible_in_tree(): return
	_progress_check_elapsed += delta
	if _progress_check_elapsed < .5: return
	_progress_check_elapsed = 0.0
	var copies: Dictionary = COLLECTION.status().copies
	if copies == _collection_copies: return
	_collection_copies = copies
	_unlocked_ids.assign(_collection_copies.keys())
	_select_cost(current_cost)
	# Selected copies survive a refresh; discard their cached hover text.
	for entry: Dictionary in RULES.animals():
		for card: Button in pool_cards_for(entry.id): _prepare_card_tooltip(card, entry)

func _select_cost(cost: int) -> void:
	current_cost = clampi(cost, 1, RULES.QUOTAS.size())
	swap_id = ""
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	animal_buttons.clear()
	var locked_count := 0
	for entry: Dictionary in RULES.animals():
		if int(entry.cost) != current_cost: continue
		if String(entry.id) not in _unlocked_ids:
			locked_count += 1
			continue
		var card := BOARD.animal_card(self, entry, true)
		grid.add_child(card)
		animal_buttons[entry.id] = card
	var slots := animal_buttons.size()
	if locked_count > 0:
		var stack := BOARD.locked_stack(self, locked_count)
		stack.position = BOARD.candidate_position(slots)
		grid.add_child(stack)
		slots += 1
	grid.custom_minimum_size = Vector2(380, ceili(slots / 2.0) * 70 - 4)
	if not animal_buttons.has(focused_id) and not animal_buttons.is_empty():
		focused_id = animal_buttons.keys()[0]
	grid.get_parent().scroll_vertical = 0
	_refresh(false)

func pool_cards_for(id: String) -> Array[Button]:
	var cards: Array[Button] = []
	for card: Button in board_buttons.values():
		if card.get_meta("animal_id") == id: cards.append(card)
	return cards

func _preview_animal(id: String) -> void:
	if id not in _unlocked_ids or focused_id == id or _has_modal(): return
	focused_id = id
	for card: Button in animal_buttons.values() + board_buttons.values():
		STYLE.pool_card(card, card.get_meta("animal_id") == id)

func _add_candidate(id: String) -> void:
	if _has_modal() or _committed or not animal_buttons.has(id) or animal_buttons[id].disabled: return
	_preview_animal(id)
	if RULES.counts(selected_ids)[current_cost - 1] == RULES.QUOTAS[current_cost - 1]:
		swap_id = "" if id == swap_id else id
		UISounds.play(&"click")
		_refresh(false)
		return
	_change_animal(id, 1)

func _cancel_swap() -> void:
	if swap_id.is_empty(): return
	swap_id = ""
	_refresh(false)

func _return_pool_card(card: Button) -> void:
	if _has_modal() or _committed or not is_instance_valid(card): return
	var id := String(card.get_meta("animal_id"))
	if not selected_ids.has(id): return
	if not swap_id.is_empty():
		if id == swap_id:
			_cancel_swap()
			return
		if int(card.get_meta("cost")) != current_cost: return
		# Make the replacement atomic. Recheck the collection immediately
		# before committing in case a profile refresh has changed availability.
		if selected_ids.count(swap_id) >= PROGRESSION.get_copy_count(swap_id):
			_cancel_swap()
			_set_status("同名卡数量超出收藏数。", true)
			return
		selected_ids[selected_ids.find(id)] = swap_id
		focused_id = swap_id
		swap_id = ""
		_pool_source = "custom"
		if not _recommended_team.is_empty() and id not in selected_ids and id in _recommended_team.ids:
			_recommended_team = {}
		BOARD.remove_pool_card(self, card)
		UISounds.play(&"card_slide")
		_refresh()
		return
	focused_id = id
	BOARD.remove_pool_card(self, card)
	_change_animal(id, -1)
	var cost: int = UnitStats.get_template(id).gold_cost
	if current_cost != cost: _select_cost(cost)
	# Show where the returned card went, including keyboard navigation.
	if animal_buttons.has(id):
		animal_buttons[id].grab_focus()
		grid.get_parent().ensure_control_visible(animal_buttons[id])

func _prepare_card_tooltip(card: Button, entry: Dictionary) -> void:
	if entry.id not in _unlocked_ids:
		card.set_card_tooltip("通过伙伴招募解锁")
		return
	# Keep an immediate text summary, but only load a combat template for the
	# card whose tooltip Godot actually asks to display.
	var title := "%s · %d费" % [entry.name, entry.cost]
	var evolution := TRAIT_TEXT.evolution_source(entry.id)
	card.set_card_tooltip(title + ("\n\n" + evolution if not evolution.is_empty() else ""), _animal_tooltip.bind(entry.id, title, evolution))

func _animal_tooltip(id: String, title: String, evolution: String) -> String:
	var stats := UnitStats.get_template(id)
	var ability := preload("res://data/roster/animal_passive_rules.gd").description_for(id, 1)
	var details := "%s\n生命%d · 攻击%d · %s\n\n%s\n\n%s" % [title, stats.get_max_health(), stats.get_attack_damage(), stats.get_attack_range_text(), ability, TRAIT_TEXT.compact(stats, _unlocked_ids)]
	if not evolution.is_empty(): details += "\n\n" + evolution
	return details + "\n\n" + GameLocale.text("收藏 %d/3 · 每带1张，招募池增加9只一星棋子。" % int(_collection_copies.get(id, 0)))


func _refresh_tooltips(_language: String) -> void:
	for entry: Dictionary in RULES.animals():
		var cards := pool_cards_for(entry.id)
		if animal_buttons.has(entry.id): cards.append(animal_buttons[entry.id])
		for card: Button in cards:
			_prepare_card_tooltip(card, entry)
	_refresh()

func _has_modal() -> bool:
	return is_instance_valid(replacement_prompt) or is_instance_valid(library_overlay) or is_instance_valid(_book)

func _change_animal(id: String, amount: int) -> void:
	if id not in _unlocked_ids or _committed or _has_modal():
		return
	var animal_cost: int = UnitStats.get_template(id).gold_cost
	if amount > 0 and selected_ids.count(id) >= PROGRESSION.get_copy_count(id):
		_set_status("同名卡数量超出收藏数。", true)
		return
	if amount < 0 and selected_ids.has(id):
		selected_ids.erase(id)
		UISounds.play(&"card_slide")
	elif amount > 0 and RULES.counts(selected_ids)[animal_cost - 1] < RULES.QUOTAS[animal_cost - 1]:
		selected_ids.append(id)
		UISounds.play(&"card_slide")
	elif amount > 0:
		_set_status(GameLocale.text("已满"), true)
		UISounds.play(&"error")
		return
	_pool_source = "custom"
	if not _recommended_team.is_empty() and id not in selected_ids and id in _recommended_team.ids:
		_recommended_team = {}
	_refresh()

func _refresh(update_overview := true) -> void:
	var counts := RULES.counts(selected_ids)
	var total := 0
	for quota: int in RULES.QUOTAS: total += quota
	BOARD.refresh_headers(self, counts, total)
	BOARD.refresh_columns(self)
	BOARD.refresh_candidates(self)
	BOARD.refresh_link(self)
	hero_label.text = "领队 · %s" % character.character_name
	unlock_label.text = "已解锁 %d / %d" % [_unlocked_ids.size(), PROGRESSION.total_animals()]
	hero_label.tooltip_text = GameLocale.format("%s · 士气%d/%d · 金币%d", [GameLocale.text(character.character_name), MORALE_RULES.INITIAL, MORALE_RULES.MAXIMUM, character.init_gold])
	_update_start_state()
	if update_overview:
		_refresh_overview()

func _update_start_state() -> void:
	var error := RULES.validation_error(selected_ids, character.hero_id)
	start_button.disabled = not error.is_empty() or _committed or not swap_id.is_empty()
	_set_status(error, true)

func _set_status(message: String, warning := false) -> void:
	status_label.text = message
	status_label.visible = not message.is_empty()
	var guide := get_node("FooterGuide") as Control
	guide.visible = status_label.visible
	get_node("LinkGuide").visible = not guide.visible
	status_label.add_theme_color_override("font_color", STYLE.WARNING if warning else STYLE.MUTED)

func _species_progress(species: Dictionary) -> String:
	var threshold: int = species.thresholds[species.level - 1]
	return "%d/%d" % [species.count, threshold]

func _refresh_overview() -> void:
	overview.columns = 2
	for node in overview.get_children():
		overview.remove_child(node)
		node.queue_free()
	var active := SPECIES.active_species_for_ids(selected_ids)
	if active.is_empty():
		overview.columns = 1
		_summary_line(NO_ACTIVE_SYNERGIES)
	for species: Dictionary in active:
		var card := preload("res://scenes/roster_selector/roster_card.gd").new()
		card.name = species.id
		card.custom_minimum_size = Vector2(186, 38)
		card.pressed.connect(_show_synergies)
		STYLE.animal_card(card)
		var heading := GameLocale.text(species.name)
		var progress := _species_progress(species)
		var trait_data := SPECIES.get_trait_for(species.required_ids[0])
		card.tooltip_text = "%s · %s\n%s" % [heading, progress, GameLocale.text(TRAIT_TEXT.description(trait_data, _unlocked_ids))]
		overview.add_child(card)
		_species_portraits(card, species, true)
		_child_label(card, heading, Vector2(62, 5), Vector2(83, 28), 16)
		var count := _child_label(card, progress, Vector2(145, 5), Vector2(35, 28), 16, STYLE.MOSS)
		count.name = "PoolCount"
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _species_portraits(card: Control, species: Dictionary, compact := false) -> void:
	var portraits := 0
	for member: String in species.required_ids:
		if member not in selected_ids: continue
		if compact:
			BOARD.portrait(card, member, Vector2(3 + portraits * 27, 4), Vector2(28, 30))
		else:
			BOARD.portrait(card, member, Vector2(4 + portraits * 34, 7), Vector2(36, 40))
		portraits += 1
		if portraits == 2: break

func _show_synergies() -> void:
	_cancel_swap()
	if is_instance_valid(replacement_prompt): return
	var active := SPECIES.active_species_for_ids(selected_ids)
	replacement_prompt = preload("res://scenes/ui/decision_panel.gd").new()
	add_child(replacement_prompt)
	replacement_prompt.present("招募池族群预览", NO_ACTIVE_SYNERGIES if active.is_empty() else SYNERGY_PREVIEW_NOTE, [])
	var row_area := replacement_prompt.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var body := replacement_prompt.find_children("*", "RichTextLabel", true, false)[0] as RichTextLabel
	body.custom_minimum_size.y = 26
	var cancel: Button = replacement_prompt.buttons.cancel
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel.custom_minimum_size.x = 168
	row_area.show()
	row_area.custom_minimum_size.y = 234
	STYLE.restyle_dialog(replacement_prompt)
	var rows := row_area.get_child(0) as GridContainer
	rows.columns = 2
	rows.add_theme_constant_override("v_separation", 6)
	for species: Dictionary in active:
		var card := Panel.new()
		card.custom_minimum_size = Vector2(284, 54)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", STYLE.surface(STYLE.SOFT, STYLE.EDGE))
		rows.add_child(card)
		_species_portraits(card, species)
		_child_label(card, GameLocale.text(species.name), Vector2(82, 4), Vector2(134, 46), 16)
		var count := _child_label(card, _species_progress(species), Vector2(218, 4), Vector2(56, 46), 16, STYLE.MOSS)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _summary_line(value: String) -> void:
	var label := Label.new()
	label.name = "EmptySynergies"
	label.custom_minimum_size.x = 370
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", STYLE.MUTED)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overview.add_child(label)

func _restore_default() -> void:
	_open_library("recommend")

func _choose_starter(leader: bool) -> void:
	if _committed or _has_modal(): return
	swap_id = ""
	_pool_source = "leader" if leader else "general"
	selected_ids = RULES.default_ids(character.hero_id if leader else "")
	_recommended_team = {}
	if leader:
		var team := RULES.leader_team(character.hero_id)
		if not team.is_empty() and team.ids.all(func(id): return id in selected_ids):
			_recommended_team = {"name":team.name, "ids":team.ids.duplicate()}
	if is_instance_valid(start_button): _refresh()

func _save_preset() -> void:
	var error := RULES.validation_error(selected_ids, character.hero_id)
	if not error.is_empty():
		_set_status(error, true)
		return
	_open_library("save")

func _load_preset() -> void:
	_open_library("load")

func _open_library(mode: String) -> void:
	_cancel_swap()
	if is_instance_valid(library_overlay): return
	library_overlay = preload("res://scenes/roster_selector/roster_library_panel.gd").new()
	library_overlay.mode = mode
	library_overlay.hero_id = character.hero_id
	library_overlay.draft = selected_ids.duplicate()
	library_overlay.applied.connect(func(ids: Array[String], caption: String):
		selected_ids = ids.duplicate()
		if mode == "recommend":
			var team: Dictionary = library_overlay.visible_teams[library_overlay.selected]
			_recommended_team = {"name": team.name, "ids": team.ids.duplicate()}
			_pool_source = "leader" if team.id == RULES.LINKS.LEADERS[character.hero_id].team else "recommend"
		elif mode == "load":
			_recommended_team = {}
			_pool_source = "custom"
		_refresh()
		_set_status(GameLocale.text("预设已保存") if mode == "save" else GameLocale.text("已采用：%s" % caption)))
	add_child(library_overlay)

func commit_starting_resources() -> bool:
	if _committed or _has_modal() or not swap_id.is_empty(): return false
	if not RULES.validation_error(selected_ids, character.hero_id).is_empty():
		return false
	_committed = true
	PlayerStats.start_new_run(character, selected_ids, difficulty_level)
	if not _recommended_team.is_empty():
		_recommended_team["core_ids"] = RULES.link_pair(character.hero_id, _recommended_team.ids)
		PlayerStats.guidance_state["recommended_team"] = _recommended_team.duplicate(true)
	return true

func _start_run() -> void:
	if not commit_starting_resources():
		return
	_refresh()
	var error := get_tree().change_scene_to_file("res://scenes/run/run.tscn")
	if error != OK:
		_set_status("进入远征失败，请返回选人后重试。", true)

func _open_bestiary() -> void:
	_cancel_swap()
	if is_instance_valid(_book):
		return
	_book = load("res://scenes/bestiary/bestiary.tscn").instantiate()
	_book.progress_hero = character.hero_id
	add_child(_book)

func _back() -> void:
	if _committed:
		return
	closed.emit(character)
	queue_free()

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if _has_modal(): return
	if not swap_id.is_empty() and (event.is_action_pressed("pause") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed)):
		get_viewport().set_input_as_handled()
		_cancel_swap()
		return
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()

func _button(node_name: String, text: String, at: Vector2, dimensions: Vector2, callback: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.position = at
	button.size = dimensions
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_font_override("font", STYLE.font_at(20))
	STYLE.button(button)
	button.pressed.connect(callback)
	add_child(button)
	preload("res://scenes/ui/localized_layout.gd").bind(button, dimensions, 20, 16)
	return button

func _label(text: String, at: Vector2, dimensions: Vector2, font_size: int, color := STYLE.INK) -> Label:
	var label := _child_label(self, text, at, dimensions, font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _child_label(parent: Node, text: String, at: Vector2, dimensions: Vector2, font_size: int, color := STYLE.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = dimensions
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", STYLE.font_at(font_size))
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label, dimensions, font_size)
	return label

func _style(fill: Color, border: Color, _border_width := 2) -> StyleBoxTexture:
	return STYLE.surface(fill, border)
