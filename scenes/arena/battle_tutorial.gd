extends Control
## A lesson inside the production Arena: every task observes the real transaction.
signal finished(skipped: bool)
signal progress_changed

const RULES := preload("res://custom_nodes/battle_tutorial_rules.gd")
const SPOTLIGHT := preload("res://scenes/ui/journey_spotlight.gd")
const TEXT := preload("res://scenes/arena/battle_tutorial_text.gd")
const LESSONS := TEXT.LESSONS
const STYLE := preload("res://scenes/collection/observation_style.gd")
const STORAGE := preload("res://scenes/arena/equipment_storage.gd")
const BOARD := preload("res://scenes/arena/battlefield_layout.gd")

var arena: Arena
var stage_index := 0
var lesson_index := 0
var panel: PanelContainer
var next_button: Button
var skip_button: Button
var title_label: Label
var body_label: Label
var task_label: Label
var progress_label: Label
var error_label: Label
var spotlight: Control
var visual_layer: CanvasLayer
var _poll := 0.0
var _refresh_completed := false
var _battle_won := false
var _hint := ""
var _range_seen := false
var _report_was_visible := true
var _traits_viewed := false
var _progress_bar: ProgressBar

static func prepare_player(stage: int = 0) -> void:
	stage = clampi(stage, 0, LESSONS.size() - 1)
	PlayerStats.guidance_state = {"battle_tutorial_active": true, "battle_tutorial_stage": stage, "battle_tutorial_step": LESSONS[stage][0][0]}
	PlayerStats.current_units_info = []
	PlayerStats.bench_items_info = []
	if stage >= 1:
		PlayerStats.current_units_info.append(_party_member("orange_cat", 2, Vector2i(3, 3)))
	if stage == 2:
		PlayerStats.current_units_info.append(_party_member("duck", 1, Vector2i(2, 5)))
		PlayerStats.current_units_info.append(_party_member("crow", 1, Vector2i(4, 5)))
		PlayerStats.bench_items_info.append({"item": load("res://custom_nodes/equipment_catalog.gd").create("iron_fang"), "tile": Vector2i.ZERO})
	PlayerStats.restore_progression(3 if stage == 2 else 1, 0)
	PlayerStats.gold = 30
	PlayerStats.hp = preload("res://custom_nodes/morale_rules.gd").INITIAL
	PlayerStats.free_rerolls = 0
	PlayerStats.animal_free_refresh = false
	PlayerStats.blessings = []
	PlayerStats.chapter_blessing_choices = {}
	PlayerStats.training_by_id = {}
	PlayerStats.event_progress = {}
	PlayerStats.animal_utility_state = {}
	PlayerStats.room_passive_claims = {}
	PlayerStats.animal_refresh_shop = ""
	PlayerStats.gambling_active = false
	PlayerStats.run_finished = false
	PlayerStats.animal_health_bonus = 0.0
	PlayerStats.apothecary_bonuses = {}
	var owned := {}
	for info: Dictionary in PlayerStats.current_units_info:
		owned[info.state.get_unit_id()] = 3 if info.state.tier == 2 else 1
	var offers: Array = ["orange_cat", "orange_cat", "orange_cat", "", ""] if stage == 0 else ["", "", "", "", ""]
	if stage == 2: offers = ["turtle", "", "", "", ""]
	PlayerStats.recruit_state = {
		"floor_key": "tutorial:%d" % stage, "inventory_version": 1,
		"capacity": {"orange_cat": 9, "duck": 9, "crow": 9, "turtle": 9}, "owned_copies": owned,
		"offers": offers,
		"bought": [false, false, false, false, false], "locked": false,
	}

static func _party_member(id: String, tier: int, tile: Vector2i) -> Dictionary:
	var stats := load("res://data/units/%s.tres" % id).duplicate(true) as UnitStats
	stats.tier = tier
	stats.reset_health()
	stats.reset_mana()
	return {"state": stats, "pos": Arena.BATTLEFIELD.SAVED_BOARD_ORIGIN + Vector2(tile) * Arena.CELL_SIZE, "items": [], "party_id": "tutorial_" + id}

static func create_battle_stats(stage: int = 0) -> BattleStats:
	stage = clampi(stage, 0, LESSONS.size() - 1)
	var battle := BattleStats.new()
	var enemy := load("res://data/enemies/moss_zombie.tres").duplicate(true) as UnitStats
	enemy.tier = 1
	var health: int = 180
	var damage: int = 2
	enemy.max_health.assign([health, health, health])
	enemy.attack_damage.assign([damage, damage, damage])
	enemy.attack_speed = 0.6
	enemy.armor = 2
	enemy.magic_resist = 2
	battle.enemies.assign([enemy])
	battle.enemies_position.assign([Vector2i(4, 1)])
	battle.enemy_bounty_enabled = false
	battle.xp_reward = 0
	battle.encounter_id = "tutorial_layer_%d" % (stage + 1)
	battle.encounter_name = "教学第%d层" % (stage + 1)
	return battle

func setup(owner_arena: Arena) -> void:
	stage_index = clampi(stage_index, 0, LESSONS.size() - 1)
	arena = owner_arena
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.set_meta("battle_tutorial", true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var handler := arena.get_node("BattleHandler") as BattleHandler
	handler.apply_player_damage = false
	handler.allow_retry_choice = false
	handler.battle_resolved.connect(_on_battle_resolved)
	TooltipHandler.popup.inspection_dismissed.connect(_on_inspection_dismissed)
	GameLocale.language_changed.connect(_update_progress.unbind(1))
	arena.card_shop.get_node("VBoxContainer/Actions/RerollButton").reroll_requested.connect(func(): _refresh_completed = true)
	var terrain := arena.get_node("BattlefieldTerrain")
	terrain.cells = {Vector2i(1, 1): "grass", Vector2i(6, 2): "grass", Vector2i(2, 3): "grass", Vector2i(5, 5): "grass"}
	terrain.queue_redraw()
	var report := arena.get_node("UI/CombatStatisticsPanel") as Control
	_report_was_visible = report.visible
	report.hide()
	_build_ui()
	_refresh_step()
	_layout(0.0)

func step_key() -> String:
	return LESSONS[stage_index][lesson_index][0]

func _build_ui() -> void:
	visual_layer = CanvasLayer.new()
	visual_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	visual_layer.layer = 10
	add_child(visual_layer)
	spotlight = SPOTLIGHT.new()
	visual_layer.add_child(spotlight)
	panel = PanelContainer.new()
	panel.name = "LessonCard"
	panel.theme = MapArt.paper_theme()
	panel.add_theme_stylebox_override("panel", preload("res://scenes/settings/settings_style.gd").sheet(Vector2(18, 18)))
	visual_layer.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	panel.add_child(stack)
	progress_label = _label(STYLE.MUTED)
	stack.add_child(progress_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size.y = 5
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for key in ["background", "fill"]:
		var surface := StyleBoxFlat.new()
		surface.bg_color = Color("cfc3a6") if key == "background" else Color("64805a")
		_progress_bar.add_theme_stylebox_override(key, surface)
	stack.add_child(_progress_bar)
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", STYLE.surface("green"))
	stack.add_child(ribbon)
	title_label = _label(STYLE.LIGHT_INK)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ribbon.add_child(title_label)
	body_label = _label(STYLE.INK)
	stack.add_child(body_label)
	stack.add_child(HSeparator.new())
	task_label = _label(Color("85451c"))
	stack.add_child(task_label)
	error_label = _label(Color("9b3829"))
	error_label.hide()
	stack.add_child(error_label)
	next_button = Button.new()
	next_button.custom_minimum_size.y = 38
	STYLE.button(next_button, true)
	next_button.pressed.connect(_acknowledge)
	stack.add_child(next_button)
	skip_button = Button.new()
	skip_button.text = "返回主菜单"
	skip_button.tooltip_text = TEXT.RESUME
	skip_button.flat = true
	skip_button.custom_minimum_size.y = 30
	skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	skip_button.add_theme_color_override("font_color", STYLE.MUTED)
	skip_button.pressed.connect(func(): finished.emit(true))
	stack.add_child(skip_button)

func _label(ink: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_constant_override("line_spacing", 4)
	label.add_theme_color_override("font_color", ink)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _update_progress() -> void:
	var total: int = LESSONS[stage_index].size()
	progress_label.text = GameLocale.format(TEXT.PROGRESS, [stage_index + 1, lesson_index + 1, total])
	_progress_bar.max_value = total
	_progress_bar.value = lesson_index + 1

func _refresh_step() -> void:
	var key := step_key()
	PlayerStats.guidance_state["battle_tutorial_step"] = key
	PlayerStats.guidance_state["battle_tutorial_stage"] = stage_index
	_update_progress()
	error_label.hide()
	if key == "evolution":
		# Complete the practice trio in place. The lesson uses the regular
		# picker, but its temporary cat cannot mark a profile discovery.
		var cat := _animal("orange_cat")
		if cat and cat.stats.tier == 2:
			cat.stats.tier = 3
			cat.stats.reset_health()
			PlayerStats.recruit_state.owned_copies["orange_cat"] = 9
			arena.capture_party()
			arena.play_merge_feedback(cat, PackedVector2Array())
	if key in ["battle", "result"]:
		arena.get_node("UI/CombatStatisticsPanel").show()
		arena.card_shop.hide()
		arena.get_node("UI/StartBattleButton").hide()
	else:
		# A lesson can unlock actions without a transaction or a wallet change.
		arena.card_shop._update_availability()
		arena.card_shop.get_node("VBoxContainer/Actions/XPButton")._on_player_stats_changed()
		arena.get_node("UI/StartBattleButton")._update()
	_present_prompt(true)
	progress_changed.emit()

func _present_prompt(force := false) -> void:
	var key := step_key()
	var hint := _current_hint()
	if not force and _hint == hint: return
	_hint = hint
	var lines: Array = TEXT.PROMPTS[hint] if hint in TEXT.PROMPTS else LESSONS[stage_index][lesson_index].slice(1)
	title_label.text = lines[0]
	body_label.text = lines[1]
	task_label.text = TEXT.DISMISS if hint == "close" else lines[2]
	next_button.visible = hint != "close" and (key in ["grass", "field", "result"] or (key in ["traits", "range"] and hint == key))
	next_button.text = ("完成教学" if stage_index == 2 else "下一教学层") if key == "result" else "我明白了"
	skip_button.visible = not (key == "result" and stage_index == 2) and not arena.evolution_panel.visible

func _advance() -> void:
	if lesson_index >= LESSONS[stage_index].size() - 1: return
	lesson_index += 1
	_refresh_step()

func _acknowledge() -> void:
	if not next_button.visible or get_tree().paused: return
	match step_key():
		"result": finished.emit(false)
		"grass", "field": _advance()
		"traits":
			if _traits_viewed and _formation_ready(): _advance()
		"range":
			if _range_seen: _advance()

func completion_failed() -> void:
	error_label.text = "保存未完成，请稍后再试。教学内容仍保留在这里。"
	error_label.show()

func _process(delta: float) -> void:
	if not is_instance_valid(arena) or arena.is_queued_for_deletion() or not is_instance_valid(panel): return
	if get_tree().paused:
		# Keep the spotlight synchronized without advancing the lesson.
		if arena.evolution_panel.visible:
			_present_prompt()
			_layout(delta)
		return
	_poll += delta
	if _poll >= 0.06:
		_poll = 0.0
		_observe()
	_present_prompt()
	_layout(delta)

func _observe() -> void:
	var cat := _animal("orange_cat")
	match step_key():
		"buy":
			if cat: _advance()
		"deploy":
			if cat and cat in arena.arena_unit_grid.get_all_units(): _advance()
		"range":
			var circle = arena.game_area.get_node("AttackRangeDisplay")
			_range_seen = cat != null and circle.visible and circle.selected_unit == cat and circle.radius > 0.0
		"merge":
			if cat and cat.stats.tier >= 2: _advance()
		"refresh":
			if _refresh_completed: _advance()
		"lock":
			if PlayerStats.recruit_state.get("locked", false): _advance()
		"unlock":
			if not PlayerStats.recruit_state.get("locked", false): _advance()
		"level":
			if PlayerStats.level >= 3: _advance()
		"team":
			if _animal("duck") and _animal("crow"): _advance()
		"formation":
			if _formation_ready(): _advance()
		"traits":
			var hover = arena.traits.hover_details
			if is_instance_valid(hover.primary) and hover.primary.is_visible_in_tree() and is_instance_valid(hover.source_chip):
				var trait_data: Trait = hover.source_chip.trait_data
				if trait_data.kind == "species" and trait_data.name == "鸟族": _traits_viewed = true
		"evolution":
			if cat and cat.stats.evolution_branch >= 0 and not arena.evolution_panel.visible: _advance()
		"equip", "reequip":
			if cat and not cat.item_handler.equipped_items.is_empty(): _advance()
		"unequip":
			if not arena.item_bench.unit_grid.get_all_occupied_tiles().is_empty(): _advance()
		"spare":
			if _animal("turtle"): _advance()
		"sell":
			if not _animal("turtle") and int(PlayerStats.recruit_state.owned_copies.get("turtle", 0)) == 0: _advance()
		"start":
			if arena.unit_spawner.game_state.is_battling(): _advance()

func _on_inspection_dismissed(source: Node) -> void:
	if not is_inside_tree() or get_tree().paused or not source is UnitTooltipHandler: return
	var target := _inspection_target()
	if step_key() in ["inspect", "scout"] and target and source.unit == target:
		_advance()

func _inspection_target() -> Unit:
	match step_key():
		"inspect": return _animal("orange_cat")
		"sell": return _animal("turtle")
		"scout":
			var enemies := arena.unit_spawner.enemy_grid.get_all_units()
			if not enemies.is_empty(): return enemies[0]
	return null

func _open_details() -> UnitTooltip:
	var popup := TooltipHandler.popup
	if not popup.is_visible_in_tree() or not popup.content_container.get_child_count(): return null
	return popup.content_container.get_child(0) as UnitTooltip

func _current_hint() -> String:
	var key := step_key()
	var details := _open_details()
	if details and details.inspected_unit and key != "battle" and not arena.evolution_panel.visible:
		if key not in ["inspect", "scout", "sell"]: return "close"
		return key if details.inspected_unit.get_ref() == _inspection_target() else "wrong"
	if key in ["start", "traits", "formation"] or (key in ["inspect", "range"] and stage_index == 0):
		var correction := _formation_hint()
		if not correction.is_empty(): return correction
	match key:
		"range":
			if _range_seen: return "range"
		"merge":
			if int(PlayerStats.recruit_state.owned_copies.get("orange_cat", 0)) == 2: return "merge"
		"level":
			if PlayerStats.level == 2: return "level"
		"team":
			if _animal("duck"): return "crow"
			if _animal("crow"): return "duck"
		"traits":
			if _traits_viewed: return "traits"
		"evolution":
			var picker = arena.evolution_panel
			if picker.visible:
				return "evolution_pick" if picker._selected_branch < 0 else "evolution_apply"
		"sell":
			if is_instance_valid(arena.farewell_button.pending): return "farewell_confirm"
			if arena.farewell_button.selecting: return "farewell_pick"
		"equip", "unequip", "reequip":
			var wearer := _wearer()
			if wearer and wearer != _animal("orange_cat"): return "remove" if key == "unequip" else "transfer"
		"result":
			if not _battle_won: return "lost"
	return ""

func _formation_hint() -> String:
	var grid := arena.arena_unit_grid
	var cat := _animal("orange_cat")
	if not cat: return ""
	if stage_index == 0: return "" if cat in grid.get_all_units() else "return_cat"
	var front := BOARD.PLAYER_FIRST_ROW
	var cat_tile = grid.units.find_key(cat)
	if cat_tile == null or cat_tile.y != front: return "front"
	for id in ["duck", "crow"]:
		var animal := _animal(id)
		if not animal: continue
		var tile = grid.units.find_key(animal)
		if tile == null or tile.y <= front: return "back_" + id
	return ""

func _wearer() -> Unit:
	for unit: Unit in arena.arena_unit_grid.get_all_units() + arena.bench_unit_grid.get_all_units():
		if not unit.item_handler.equipped_items.is_empty(): return unit
	return null

func _animal(id: String) -> Unit:
	for unit: Unit in arena.arena_unit_grid.get_all_units() + arena.bench_unit_grid.get_all_units():
		if is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.is_in_group("units") and unit.stats.get_unit_id() == id: return unit
	return null

func _formation_ready() -> bool:
	var cat := _animal("orange_cat")
	if not cat or cat.stats.tier < 2: return false
	if stage_index > 0 and (not _animal("duck") or not _animal("crow")): return false
	return _formation_hint().is_empty()

func ready_to_fight() -> bool:
	return step_key() == "start" and _formation_ready()

func _on_battle_resolved(won: bool, _damage: int) -> void:
	_battle_won = won
	# Hiding the native receipt restores the shop and the ordinary Continue
	# button. Do it before presenting the tutorial's single review action.
	arena.battle_reward.hide()
	lesson_index = LESSONS[stage_index].size() - 1
	_refresh_step()

func _control_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _unit_rect(unit: Unit) -> Rect2:
	var collider := unit.get_node("CollisionShape2D") as CollisionShape2D
	var rect := collider.get_global_transform_with_canvas() * collider.shape.get_rect()
	if unit.tier_icon.is_visible_in_tree():
		rect = rect.merge(_control_rect(unit.tier_icon))
	return rect.grow(6)

func _board_rect(cells: Rect2i) -> Rect2:
	return arena.game_area.get_global_transform_with_canvas() * Rect2(Vector2(cells.position) * Arena.CELL_SIZE, Vector2(cells.size) * Arena.CELL_SIZE)

func _placement_targets(rects: Array[Rect2], hint: String) -> void:
	var id := "orange_cat"
	var cells := BOARD.PLAYER_BOUNDS
	match hint:
		"front": cells.size.y = 1
		"back_duck", "back_crow":
			id = hint.trim_prefix("back_")
			cells.position.y += 1
			cells.size.y -= 1
	var actor := _animal(id)
	if actor:
		var source := _unit_rect(actor)
		var destination := _board_rect(cells)
		# Before grabbing, point at the animal. Once held, point at the drop area.
		if actor.drag_and_drop.dragging:
			rects.append(destination)
			if not destination.encloses(source): rects.append(source)
		else:
			rects.append(source)
			rects.append(destination)

func _equipment_targets(rects: Array[Rect2]) -> void:
	var bench := arena.item_bench
	var storage := bench.get_global_transform_with_canvas()
	var worn := _wearer()
	var dragged := get_tree().get_first_node_in_group("dragging")
	var source := Rect2()
	if worn:
		var strip = worn.get_node("EquippedItems")
		if not strip.chips.is_empty(): source = _control_rect(strip.chips[0]).grow(5)
	else:
		# Use the visible pedestal, including a different slot after unequipping.
		for tile: Vector2i in bench.unit_grid.get_all_occupied_tiles():
			var item: BenchItem = bench.unit_grid.units[tile]
			if not is_instance_valid(item) or not item.is_visible_in_tree(): continue
			source = storage * Rect2(bench.to_local(item.global_position) - Vector2(24, 24), Vector2(48, 48))
			break
	var cat := _animal("orange_cat")
	if not cat: return
	var destination := storage * STORAGE.DROP_RECT if step_key() == "unequip" else _unit_rect(cat)
	if source.has_area() and not dragged: rects.append(source)
	rects.append(destination)
	if dragged is BenchItem and source.has_area(): rects.append(source)

func _evolution_targets(rects: Array[Rect2]) -> void:
	var picker = arena.evolution_panel
	if not picker.visible:
		var cat := _animal("orange_cat")
		var marker: Control = picker.marker_for(cat) if cat else null
		if is_instance_valid(marker): rects.append(_control_rect(marker))
		elif cat: rects.append(_unit_rect(cat))
		return
	if _hint == "evolution_apply": rects.append(_control_rect(picker._confirm))
	else:
		for card: Button in picker._branches: rects.append(_control_rect(card))
	rects.append(_control_rect(picker._card))

func _dismiss_target(popup: Rect2) -> Rect2:
	# A real empty square, clear of both the instructions and the open details.
	var blocked := arena.arena_unit_grid.get_occupied_cells() + arena.unit_spawner.enemy_grid.get_occupied_cells()
	for y in [3, 2, 4, 1, 5, 0]:
		for x in [3, 4, 2, 5, 1, 6, 0, 7]:
			var cell := Vector2i(x, y)
			if cell in blocked or cell in arena.get_node("BattlefieldTerrain").cells: continue
			var tile := _board_rect(Rect2i(cell, Vector2i.ONE))
			if not popup.intersects(tile) and not panel.get_global_rect().intersects(tile):
				return Rect2(tile.get_center() - Vector2(17, 17), Vector2(34, 34))
	return Rect2()

func _focus_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var key := step_key()
	if key == "evolution" and _hint != "close":
		_evolution_targets(rects)
		return rects
	var details := _open_details()
	if details and details.inspected_unit:
		var popup := _control_rect(TooltipHandler.popup)
		if key == "sell" and details.inspected_unit.get_ref() == _animal("turtle") and details.sell_button.visible:
			rects.append(_control_rect(details.sell_button))
		else:
			var blank := _dismiss_target(popup)
			if blank.has_area(): rects.append(blank)
		rects.append(popup)
		return rects
	if key == "deploy" or _hint in ["front", "back_crow", "back_duck", "return_cat"]:
		_placement_targets(rects, _hint)
		return rects
	match key:
		"buy", "merge", "spare", "team":
			for card: UnitCard in arena.card_shop.shop_cards.get_children():
				if card.unit_stats and not card.bought and RULES.allows("buy", card.unit_stats.get_unit_id()):
					if card.is_hovered(): rects.push_front(_control_rect(card))
					else: rects.append(_control_rect(card))
			# The shop preview shares UnitTooltip, but clicking still targets the offer.
			if details: rects.append(_control_rect(TooltipHandler.popup))
		"sell":
			if _hint != "farewell_pick":
				var target := _control_rect(arena.farewell_button)
				var quote: Label = arena.farewell_button.get_node("PartnerQuote")
				if quote.visible: target = target.merge(_control_rect(quote))
				rects.append(target)
			var partner := _animal("turtle")
			if partner and not partner.is_in_group("dragging") and _hint != "farewell_confirm": rects.append(_unit_rect(partner))
		"inspect", "scout":
			var unit := _inspection_target()
			if unit: rects.append(_unit_rect(unit))
		"range":
			var cat := _animal("orange_cat")
			var display = arena.game_area.get_node("AttackRangeDisplay")
			if _range_seen and display.visible and display.selected_unit == cat:
				var half: Vector2 = Vector2.ONE * display.radius
				rects.append(display.get_global_transform_with_canvas() * Rect2(display.circle_center - half, half * 2))
			elif cat:
				rects.append(_unit_rect(cat))
		"refresh": rects.append(_control_rect(arena.card_shop.get_node("VBoxContainer/Actions/RerollButton")))
		"lock", "unlock": rects.append(_control_rect(arena.card_shop.lock_button))
		"level":
			rects.append(_control_rect(arena.card_shop.get_node("VBoxContainer/Actions/XPButton")))
			rects.append(_control_rect(arena.get_node("UI/BattleControls").leader_status))
			rects.append(_control_rect(arena.battle_header.formation_badge))
		"traits":
			for trait_data: Trait in arena.traits.current_traits:
				if trait_data.kind == "species" and trait_data.name == "鸟族":
					rects.append(_control_rect(arena.traits.current_traits[trait_data]))
			var hover = arena.traits.hover_details
			for detail in [hover.primary, hover.secondary]:
				if is_instance_valid(detail) and detail.is_visible_in_tree(): rects.append(_control_rect(detail))
		"equip", "unequip", "reequip": _equipment_targets(rects)
		"grass":
			for cell: Vector2i in arena.get_node("BattlefieldTerrain").cells:
				rects.append(_board_rect(Rect2i(cell, Vector2i.ONE)))
		"field":
			rects.append(_control_rect(arena.battle_header.power_preview))
			rects.append(_control_rect(arena.battle_header.morale_panel))
		"start":
			if _formation_ready():
				rects.append(_control_rect(arena.get_node("UI/StartBattleButton")))
				if stage_index == 0: rects.append(_unit_rect(_animal("orange_cat")))
		"result":
			# The lesson card already contains and highlights its own Next button.
			rects.append(_control_rect(arena.get_node("UI/CombatStatisticsPanel")))
	return rects

func _layout(delta: float) -> void:
	var view := get_viewport_rect().size
	var key := step_key()
	var review := key in ["battle", "result"]
	var evolution_open: bool = key == "evolution" and arena.evolution_panel.visible
	visual_layer.layer = arena.evolution_panel.layer + 1 if evolution_open else 10
	visual_layer.visible = arena.is_visible_in_tree() and (not arena.evolution_panel.visible or (evolution_open and _control_rect(arena.evolution_panel._card).position.x >= 195))
	if not visual_layer.visible: return
	var report := _control_rect(arena.get_node("UI/CombatStatisticsPanel"))
	var bottom := _control_rect(arena.farewell_button).position.y - 8.0
	if key == "sell": bottom -= 38.0 # Allow space for the name and value while dragging.
	var width := 220.0 if key == "traits" else 246.0
	if evolution_open:
		width = clampf(_control_rect(arena.evolution_panel._card).position.x - 14.0, 180, width)
	panel.custom_minimum_size.x = width
	panel.size.x = width
	panel.size.y = panel.get_combined_minimum_size().y
	var at := Vector2(6, minf(report.position.y, bottom - panel.size.y))
	if review:
		at = Vector2(view.x - panel.size.x - 8, 92)
	elif evolution_open:
		at.y = (view.y - panel.size.y) * 0.5
	elif _open_details() and Rect2(at, panel.size).intersects(_control_rect(TooltipHandler.popup)):
		at.x = view.x - panel.size.x - 8
	panel.position = at.max(Vector2(6, 6)).round()
	spotlight.visible = key != "battle"
	if spotlight.visible:
		var avoid: Array[Rect2] = []
		if key in ["deploy", "formation", "level"] or _hint in ["return_cat", "back_duck", "back_crow", "front"]:
			for actor in arena.bench_unit_grid.get_all_units() + arena.arena_unit_grid.get_all_units():
				avoid.append(_unit_rect(actor))
			avoid.append(_control_rect(arena.card_shop.get_node("VBoxContainer/Actions/RerollButton")))
		spotlight.present(_focus_rects(), view, Rect2(panel.position, panel.size), bool(GameSettings.values.get("reduce_motion", false)), delta, avoid, key == "range" and _hint == "range")

func _exit_tree() -> void:
	if is_instance_valid(arena):
		var report := arena.get_node_or_null("UI/CombatStatisticsPanel")
		if report: report.visible = _report_was_visible
