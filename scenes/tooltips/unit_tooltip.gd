class_name UnitTooltip
extends PanelContainer

const INSPECTION = preload("res://custom_nodes/unit_inspection.gd")
const LINKS = preload("res://scenes/traits/link_text.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")
const STYLE = preload("res://scenes/arena/sidebar_style.gd")
const CHIP = preload("res://scenes/ui/compact_info_chip.gd")
const INFO = preload("res://scenes/ui/compact_unit_info.gd")
const SKILL_ICONS = preload("res://scenes/ui/animal_skill_icons.gd")
const INK := Color("304d49")
const MUTED := Color("526b62")
const TINTS := [Color("dde4d4"), Color("d4e5c6"), Color("cee3e9"), Color("e0d8ea"), Color("efdfb8")]

var inspected_unit: WeakRef
@export var stats: UnitStats:
	set(value):
		if stats and stats.changed.is_connected(_on_stats_changed): stats.changed.disconnect(_on_stats_changed)
		stats = value
		if stats and is_node_ready():
			stats.changed.connect(_on_stats_changed)
			_on_stats_changed()
@export var item_handler: ItemHandler:
	set(value):
		if is_instance_valid(item_handler) and item_handler.items_changed.is_connected(_on_items_changed): item_handler.items_changed.disconnect(_on_items_changed)
		item_handler = value
		if is_instance_valid(item_handler) and is_node_ready():
			item_handler.items_changed.connect(_on_items_changed)
			_on_items_changed()

var unit_name: Label
var identity: Label
var portrait: TextureRect
var portrait_frame: PanelContainer
var context_label: Label
var item_container: HBoxContainer
var equipment_hint: Label
var species_rows: Array[Dictionary] = []
var metric_values: Dictionary = {}
var metric_captions: Dictionary = {}
var sell_button: Button
var evolve_button: Button
var skill_text: RichTextLabel
var skill_icon: TextureRect
var _skill_icons: VBoxContainer
var _skill_scroll: ScrollContainer
var _metric_chips: Dictionary = {}
var _item_panels: Array[Panel] = []
var _trait_strip: HFlowContainer
var _equipment_row: HBoxContainer
var _growth_chip: PanelContainer
var _trait_signature := ""
var _identity_signature := ""
var _unlocked_ids: Array[String] = []
var _unlock_context := ""
var _elapsed := 0.0

func is_inspection_panel() -> bool:
	return true

func compact_role_keys() -> Array[String]:
	return INFO.role_keys(stats)

func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(412, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := STYLE.style(Color("f1efdc"), Color("567e74"), 7)
	paper.set_content_margin_all(14)
	paper.shadow_color = Color(0.05,0.14,0.12,0.3)
	paper.shadow_size = 4
	add_theme_stylebox_override("panel", paper)
	_refresh_unlocks()
	_build()
	minimum_size_changed.connect(_fit_skill_height.call_deferred)
	get_viewport().size_changed.connect(_fit_skill_height.call_deferred)
	stats = self.stats
	item_handler = self.item_handler
	GameLocale.language_changed.connect(_language_changed)
	_refresh_values()

func _build() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var header := HBoxContainer.new()
	header.name = "IdentityHeader"
	header.add_theme_constant_override("separation", 9)
	column.add_child(header)
	portrait_frame = PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(60,60)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(portrait_frame)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(portrait)
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_theme_constant_override("separation", 0)
	header.add_child(title)
	unit_name = _text(title, "", 22)
	unit_name.clip_text = true
	unit_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity = _text(title, "", 13)
	context_label = _text(title, "", 12, MUTED)
	context_label.custom_minimum_size.y = 18
	context_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var header_details := VBoxContainer.new()
	header_details.name = "TraitsAndEquipment"
	header_details.custom_minimum_size.x = 166
	header_details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_details.add_theme_constant_override("separation", 5)
	header.add_child(header_details)
	_trait_strip = HFlowContainer.new()
	_trait_strip.name = "TraitIcons"
	_trait_strip.add_theme_constant_override("h_separation", 5)
	_trait_strip.add_theme_constant_override("v_separation", 4)
	header_details.add_child(_trait_strip)
	_build_equipment(header_details)
	var attributes := PanelContainer.new()
	attributes.name = "Attributes"
	var attributes_surface := STYLE.style(Color("e5e9da"), Color("b3c3ae"), 4)
	attributes_surface.set_border_width_all(1)
	attributes_surface.content_margin_left = 7
	attributes_surface.content_margin_right = 7
	attributes_surface.content_margin_top = 5
	attributes_surface.content_margin_bottom = 5
	attributes.add_theme_stylebox_override("panel", attributes_surface)
	column.add_child(attributes)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	attributes.add_child(grid)
	for key in ["health", "mana", "attack", "attack_speed", "armor", "magic_resist", "power", "range"]: _metric(grid, key, Vector2(0,25))
	_growth_chip = CHIP.new()
	_growth_chip.configure(INFO.icon("growth"), "", "永久成长", "", Vector2(32,30))
	_growth_chip.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(_growth_chip)
	var divider := HSeparator.new()
	column.add_child(divider)
	var skills := HBoxContainer.new()
	skills.add_theme_constant_override("separation", 10)
	column.add_child(skills)
	_skill_icons = VBoxContainer.new()
	_skill_icons.name = "SkillIcons"
	_skill_icons.add_theme_constant_override("separation", 4)
	_skill_icons.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	skills.add_child(_skill_icons)
	skill_icon = TextureRect.new()
	skill_icon.name = "AnimalSkillIcon"
	skill_icon.custom_minimum_size = Vector2(60,60)
	skill_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skill_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skill_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	skill_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_icons.add_child(skill_icon)
	_skill_scroll = ScrollContainer.new()
	_skill_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	skills.add_child(_skill_scroll)
	skill_text = RichTextLabel.new()
	skill_text.name = "SkillDescription"
	skill_text.bbcode_enabled = true
	skill_text.fit_content = true
	skill_text.scroll_active = false
	skill_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skill_text.add_theme_font_size_override("normal_font_size", 16)
	skill_text.add_theme_font_size_override("bold_font_size", 16)
	skill_text.add_theme_constant_override("line_separation", 4)
	skill_text.add_theme_color_override("default_color", INK)
	_skill_scroll.add_child(skill_text)
	skill_text.resized.connect(_fit_skill_height)
	evolve_button = Button.new()
	evolve_button.name = "EvolveButton"
	evolve_button.custom_minimum_size.y = 40
	evolve_button.focus_mode = Control.FOCUS_NONE
	preload("res://scenes/ui/evolution_style.gd").button(evolve_button, Color("f4ba69"))
	evolve_button.pressed.connect(_evolve_inspected_unit)
	evolve_button.hide()
	column.add_child(evolve_button)
	sell_button = Button.new()
	sell_button.name = "SellButton"
	sell_button.custom_minimum_size.y = 40
	sell_button.focus_mode = Control.FOCUS_NONE
	sell_button.set_meta("custom_hover_motion", true)
	sell_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sell_button.add_theme_font_size_override("font_size", 16)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill := Color("e4cc9c") if state == "normal" else Color("efdcb8") if state == "hover" else Color("cbb47f") if state == "pressed" else Color("dedfd2")
		var surface := STYLE.style(fill, Color("ad996a"), 6)
		surface.content_margin_top = 5
		surface.content_margin_bottom = 5
		sell_button.add_theme_stylebox_override(state, surface)
		sell_button.add_theme_color_override("font_" + state + "_color" if state != "normal" else "font_color", MUTED if state == "disabled" else INK)
	sell_button.pressed.connect(_sell_inspected_unit)
	column.add_child(sell_button)

func _build_equipment(parent: Control) -> void:
	_equipment_row = HBoxContainer.new()
	_equipment_row.name = "Equipment"
	_equipment_row.add_theme_constant_override("separation", 6)
	parent.add_child(_equipment_row)
	item_container = HBoxContainer.new()
	item_container.name = "ItemContainer"
	item_container.add_theme_constant_override("separation", 4)
	_equipment_row.add_child(item_container)
	for index in 3:
		var slot := preload("res://scenes/item_ui/item_ui.tscn").instantiate() as ItemUI
		item_container.add_child(slot)
		slot.texture = null
		slot.custom_minimum_size = Vector2(32,32)
		var surface := Panel.new()
		surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(surface)
		slot.move_child(surface, 0)
		surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_item_panels.append(surface)
	equipment_hint = _text(_equipment_row, "", 12, MUTED)
	equipment_hint.mouse_filter = Control.MOUSE_FILTER_PASS

func _fit_skill_height() -> void:
	# Only long skill descriptions scroll; equipment and sale stay reachable.
	if not is_inside_tree() or not is_instance_valid(_skill_scroll): return
	var fixed_height := get_combined_minimum_size().y - maxf(_skill_icons.get_combined_minimum_size().y, _skill_scroll.get_combined_minimum_size().y)
	var available := maxf(60, get_viewport_rect().size.y - 16 - fixed_height)
	var limit := minf(available, minf(186, get_viewport_rect().size.y * 0.25))
	_skill_scroll.custom_minimum_size.y = clampf(skill_text.get_content_height() + 4, 60, limit)

func _metric(parent: Node, key: String, dimensions: Vector2) -> void:
	var chip := CHIP.new()
	chip.configure(INFO.icon(key), "0", INFO.METRICS[key], "", dimensions)
	chip.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	chip.name = key.capitalize().replace(" ", "")
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(chip)
	var caption := _text(chip.get_child(0), GameLocale.text(INFO.METRICS[key]), 12, MUTED)
	chip.get_child(0).move_child(caption, 1)
	metric_captions[key] = caption
	chip.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_metric_chips[key] = chip
	metric_values[key] = chip.value_label

func _text(parent: Node, caption: String, font_size := 16, color := INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _actor() -> Node:
	return inspected_unit.get_ref() if inspected_unit else null

func _arena() -> Arena:
	var node := _actor()
	while is_instance_valid(node):
		if node is Arena: return node
		node = node.get_parent()
	return null

func inspection_snapshot() -> Dictionary:
	return INSPECTION.snapshot(stats, item_handler, _actor()) if stats else {}

func _process(delta: float) -> void:
	if inspected_unit and (not is_instance_valid(_actor()) or _actor().is_queued_for_deletion()):
		_close()
		return
	_elapsed += delta
	if _elapsed < 0.15: return
	_elapsed = 0
	_refresh_values()

func _on_stats_changed() -> void:
	if not is_node_ready() or not stats: return
	var signature := "%d:%s:%d:%d:%s:%s" % [stats.get_instance_id(), stats.name, stats.tier, stats.rarity, stats.team, GameLocale.get_language()]
	if signature == _identity_signature:
		_refresh_values()
		return
	_identity_signature = signature
	unit_name.text = stats.name
	unit_name.tooltip_text = stats.name
	unit_name.mouse_filter = Control.MOUSE_FILTER_PASS
	portrait.texture = stats.get_portrait()
	portrait.material = preload("res://assets/shaders/expedition_icon.tres")
	portrait_frame.add_theme_stylebox_override("panel", STYLE.style(TINTS[stats.rarity], Color("839d8b"), 4))
	identity.text = "%s · %s · %s" % ["★".repeat(stats.tier), GameLocale.text(stats.get_rarity_name()), GameLocale.text("魔法" if stats.uses_magic_attack() else "物理") if stats.uses_attack_stats() else GameLocale.text("不普攻")] if stats.team == UnitStats.Team.PLAYER else GameLocale.text("首领" if stats.is_boss else "敌方单位")
	identity.tooltip_text = GameLocale.text(stats.get_attack_description())
	_on_items_changed()

func _on_items_changed() -> void:
	if not is_node_ready() or not item_container: return
	var items: Array[Item] = []
	if is_instance_valid(item_handler): items.assign(item_handler.equipped_items)
	var capacity := ItemHandler.get_item_limit(stats)
	for index in 3:
		var slot := item_container.get_child(index) as ItemUI
		slot.item = items[index] if index < items.size() else null
		slot.visible = index < capacity
		var tint: Color = [Color("e0e7d6"),Color("d5e7e6"),Color("ebdfc5")][clampi(slot.item.grade,0,2)] if slot.item else Color("e5e6d7")
		var style := STYLE.style(tint, Color("8ea395"), 3)
		style.set_border_width_all(1)
		_item_panels[index].add_theme_stylebox_override("panel", style)
	equipment_hint.text = "%d/%d" % [items.size(),capacity]
	equipment_hint.tooltip_text = GameLocale.text("当前装备") + "  " + equipment_hint.text
	_equipment_row.visible = stats.team == UnitStats.Team.PLAYER or not items.is_empty()
	_refresh_values()

func _refresh_values() -> void:
	if not is_node_ready() or not stats: return
	_refresh_unlocks()
	var state := inspection_snapshot()
	metric_values.health.text = "%d/%d" % [state.health, state.max_health]
	metric_values.mana.text = "%d/%d" % [state.mana, state.max_mana] if state.max_mana > 0 else str(state.shield)
	_metric_chips.mana.icon.texture = INFO.icon("mana" if state.max_mana > 0 else "shield")
	_metric_chips.mana.heading = GameLocale.text("法力" if state.max_mana > 0 else "护盾")
	for key: String in metric_captions:
		metric_captions[key].text = GameLocale.text(INFO.METRICS[key])
	metric_captions.mana.text = _metric_chips.mana.heading
	_metric_chips.mana.detail = GameLocale.format("护盾 %d", state.shield)
	metric_values.attack.text = INFO.number(state.attack)
	metric_values.attack_speed.text = "%.2f" % state.attack_speed
	for key in ["power", "armor", "magic_resist"]: metric_values[key].text = INFO.number(state[key])
	metric_values.range.text = str(stats.attack_range) if state.can_attack else "—"
	_metric_chips.range.detail = GameLocale.text(stats.get_attack_range_text() if state.can_attack else "不攻击")
	_metric_chips.attack_speed.detail = GameLocale.format("%.2f 次/秒", state.attack_speed)
	_metric_chips.attack.detail = GameLocale.text(stats.get_attack_description())
	_metric_chips.power.detail = GameLocale.text(stats.get_attack_description()) if stats.uses_magic_attack() else GameLocale.text("法术强度")
	if stats.uses_magic_attack() and stats.uses_attack_stats(): _metric_chips.power.detail += "\n" + GameLocale.format("当前魔法普攻伤害：%s", INFO.number(state.basic_attack))
	var growth := GameLocale.format("永久成长  攻击 +%d · 生命 +%d", [stats.permanent_attack,stats.permanent_health])
	if stats.permanent_healing > 0: growth += "\n" + GameLocale.format("永久治疗 +%d", stats.permanent_healing)
	if stats.permanent_power > 0: growth += "\n永久法强 +%d" % stats.permanent_power
	_growth_chip.detail = growth
	_growth_chip.visible = stats.permanent_attack != 0 or stats.permanent_health != 0 or stats.permanent_healing != 0 or stats.permanent_power != 0
	var arena := _arena()
	var finished: bool = arena != null and arena.unit_spawner.game_state.current_phase == GameState.Phase.BATTLE_FINISH
	var context := GameLocale.text("战斗结束时属性" if finished and state.live else "实时战斗属性" if state.live else "常驻属性")
	context_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	context_label.text = context
	_refresh_traits()
	_refresh_sale()


func _refresh_sale() -> void:
	var actor := _actor()
	var arena := _arena()
	sell_button.visible = stats.team == UnitStats.Team.PLAYER and is_instance_valid(actor)
	evolve_button.visible = actor is Unit and is_instance_valid(arena) and is_instance_valid(arena.evolution_panel) and is_instance_valid(arena.evolution_panel.marker_for(actor))
	if evolve_button.visible:
		evolve_button.text = GameLocale.text("选择进化方向")
	if not sell_button.visible: return
	var controls: Node = arena.get_node_or_null("UI/BattleControls") if arena else null
	var error := "战斗中 · 已锁定"
	if actor is Unit and controls:
		error = controls._sale_error(actor)
	sell_button.disabled = not error.is_empty()
	sell_button.text = GameLocale.format("送别 · 获得 %d 金币", stats.get_gold_value())
	sell_button.tooltip_text = GameLocale.text(error)

func _evolve_inspected_unit() -> void:
	var actor := _actor()
	var arena := _arena()
	if actor is Unit and arena and arena.evolution_panel:
		arena.evolution_panel._open(actor)

func _sell_inspected_unit() -> void:
	var actor := _actor()
	var arena := _arena()
	if not actor is Unit or not arena: return
	if arena.farewell_button.request_farewell(actor):
		_close()
	else:
		_refresh_sale()
		if not arena.item_handler.last_error.is_empty(): sell_button.tooltip_text = GameLocale.text(arena.item_handler.last_error)

func _refresh_traits() -> void:
	var signature := "%s:%d:%s:%d" % [
		stats.get_unit_id(), stats.tier, GameLocale.get_language(), stats.evolution_branch]
	if signature != _trait_signature:
		_trait_signature = signature
		_build_traits()
	var arena := _arena()
	var units: Array[Unit] = []
	if arena: units.assign(arena.arena_unit_grid.get_all_units())
	var actor := _actor()
	var participating := actor is BattleUnit or units.has(actor)
	for row: Dictionary in species_rows:
		var trait_data: Trait = row.trait_data
		var count := trait_data.get_unique_unit_count(units)
		var known: bool = row.known
		var active := known and participating and trait_data.is_active_for_units(units)
		if actor is BattleUnit:
			var synergy: Node = actor.get_synergy()
			active = known and synergy != null and trait_data.link_id in synergy.get_active_species_ids()
		row.panel.detail = row.description + "\n" + (GameLocale.format("%s · %d/%d", [GameLocale.text("已激活" if active else "待上阵" if not participating else "未激活"),count,trait_data.next_requirement(count)]) if known else GameLocale.text("未解锁"))
		if row.active != active:
			row.active = active
			row.panel.set_active(active)

func _build_traits() -> void:
	for node in _trait_strip.get_children():
		_trait_strip.remove_child(node)
		node.queue_free()
	species_rows.clear()
	skill_icon.texture = SKILL_ICONS.for_animal(stats.get_unit_id()) if stats.team == UnitStats.Team.PLAYER else INFO.icon("damage")
	skill_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	skill_icon.tooltip_text = INFO.skill_description(stats)
	var skill_description := INFO.skill_description(stats)
	var lines := skill_description.split("\n")
	if stats.team == UnitStats.Team.PLAYER and lines.size() > 1: lines.remove_at(0)
	var formatted: PackedStringArray = []
	for line: String in lines:
		var separator := line.find("：")
		if separator < 0: separator = line.find(":")
		formatted.append("[b]%s[/b]\n%s" % [line.left(separator), line.substr(separator + 1)] if separator >= 0 else line)
	var evolution := LINKS.evolution_details(stats)
	if not evolution.is_empty(): formatted.append(evolution)
	skill_text.text = "\n\n".join(formatted)
	_skill_scroll.scroll_vertical = 0
	_fit_skill_height.call_deferred()
	_trait_strip.visible = stats.team == UnitStats.Team.PLAYER
	if stats.team != UnitStats.Team.PLAYER: return
	for trait_data: Trait in stats.traits:
		if trait_data.kind != "species": continue
		var chip := CHIP.new()
		var species_name := GameLocale.text(LINKS.display_name(trait_data, _unlocked_ids))
		var title := GameLocale.text("族群") + " · " + species_name
		var description := INFO.trait_description(trait_data, _unlocked_ids)
		chip.configure(INFO.trait_icon(trait_data, _unlocked_ids), species_name, title, description, Vector2(0,26), 18)
		chip.value_label.add_theme_font_size_override("font_size", 12)
		chip.set_meta("trait_id", trait_data.link_id)
		_trait_strip.add_child(chip)
		species_rows.append({"trait_data":trait_data,"panel":chip,"description":description,
			"known":LINKS.is_known(trait_data, _unlocked_ids),"active":false})

func _language_changed(_language: String) -> void:
	_refresh_unlocks(true)
	_trait_signature = ""
	_on_stats_changed()

func _refresh_unlocks(force := false) -> void:
	var context := "%s:%s" % [PROGRESSION.profile_path, PlayerStats.run_finished]
	if not force and context == _unlock_context: return
	_unlock_context = context
	_unlocked_ids.assign(PROGRESSION.get_unlocked_ids())
	_trait_signature = ""

func _close() -> void:
	var parent := get_parent()
	while parent:
		if parent is GamePopup:
			parent.hide_popup()
			return
		parent = parent.get_parent()
