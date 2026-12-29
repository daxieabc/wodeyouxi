extends Control

signal closed

const GUIDE_STYLE := preload("res://scenes/bestiary/field_guide_style.gd")
const GUIDE_LAYOUT := preload("res://scenes/bestiary/field_guide_layout.gd")
const Catalog := preload("res://data/roster/animal_catalog.gd")
const ENCYCLOPEDIA := preload("res://scenes/bestiary/encyclopedia_catalog.gd")
const ENEMIES := preload("res://data/enemies/enemy_catalog.gd")
const ENEMY_SKILLS = preload("res://scenes/ui/enemy_skill_text.gd")
const DISCOVERY := preload("res://custom_nodes/enemy_discovery.gd")
const EQUIPMENT := preload("res://custom_nodes/equipment_catalog.gd")
const FORGE := preload("res://custom_nodes/equipment_forge.gd")
const PROGRESSION := preload("res://custom_nodes/hero_progression.gd")
const COLLECTION := preload("res://custom_nodes/animal_collection.gd")
const EVOLUTION := preload("res://custom_nodes/evolution_service.gd")
const PATH_STYLE := preload("res://scenes/ui/evolution_style.gd")
const COST_COLORS := [Color("c4d0c1"), Color("b0cfaa"), Color("a9c9dc"), Color("c6b6d7"), Color("dac793")]
const DIRECTIONS := ["down", "right", "up"]
const PREVIEW_SPRITE := preload("res://scenes/bestiary/specimen_sprite.gd")
const ROTATION_NAMES := ["右侧", "右下", "正面", "左下", "左侧", "左上", "背面", "右上"]
var category := "animals"
var search_text := ""
var cost_filter := 0
var scope_filter := 0
var selected_entry: Dictionary = {}
var selected_tier := 1
var evolution_buttons: Array[Button] = []
var evolution_progress: Label
var _discoveries := {}
var _preview_branch := -1
var displayed_stats: UnitStats
var previews: Array[AnimatedSprite2D] = []
var direction_labels: Array[Label] = []
var rotation_buttons: Array[Button] = []
var rotation_index := 0
var selected_action: StringName = &"idle"
var motion_controls: HBoxContainer
var action_buttons: Dictionary = {}
var entry_buttons: Dictionary = {}
var search_field: LineEdit
var cost_picker: OptionButton
var scope_picker: OptionButton
var grid: GridContainer
var list_scroll: ScrollContainer
var empty_label: Label
var count_label: Label
var detail_title: Label
var tags_label: Label
var stats_label: Label
var art_note: Label
var detail_text: RichTextLabel
var detail_scroll: ScrollContainer
var animal_button: Button
var enemy_button: Button
var category_buttons: Dictionary = {}
var unit_preview_row: HBoxContainer
var equipment_preview: TextureRect
var unknown_detail: Panel
var tier_buttons: Array[Button] = []
var attribute_grid: GridContainer
var attribute_values: Array[Label] = []
var _closing := false
var progress_hero := ""
var _unlocked_ids: Array[String] = []
var _copy_counts: Dictionary = {}
var _discovered_enemy_ids: Array[String] = []
var _progress_check_elapsed := 0.0
var _catalogs := {}
var _cards_by_category := {}
var _visible_entries := {}

func _ready() -> void:
	theme = GUIDE_STYLE.notebook_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_ALWAYS
	if progress_hero not in PROGRESSION.HERO_IDS:
		progress_hero = PlayerStats.hero_id if PlayerStats.hero_id in PROGRESSION.HERO_IDS else "warrior"
	_build_interface()
	detail_text.meta_clicked.connect(_open_equipment_recipe)
	PlayerStats.relics_changed.connect(func():
		if category == "equipment": _refresh_details())
	PlayerStats.evolutions_changed.connect(func():
		if category == "animals": _refresh_list())
	_refresh_list()

func _process(delta: float) -> void:
	_progress_check_elapsed += delta
	if _progress_check_elapsed < 0.5:
		return
	_progress_check_elapsed = 0.0
	if (category == "animals" and _copy_counts != COLLECTION.status().copies) or (category == "enemies" and _discovered_enemy_ids != DISCOVERY.discovered_ids()):
		_refresh_list()

func _build_interface() -> void:
	GUIDE_LAYOUT.build(self)

func _center_preview(sprite: AnimatedSprite2D, panel: Panel) -> void:
	var hero := bool(sprite.get_meta("hero_preview", false))
	var ground := panel.size.y - (36.0 if hero else 54.0)
	var center_y := ground - 16.0 * float(sprite.get_meta("view_zoom", 1.0)) if sprite.get_meta("foot_anchored", false) else 92.0
	sprite.position = Vector2(panel.size.x / 2.0, center_y).round()

func _flow_label(parent: Node, text: String, font_size: int, color := Color("293f36")) -> Label:
	var label := _label(parent, text, Vector2.ZERO, Vector2.ZERO, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _category_entries() -> Array[Dictionary]:
	if not _catalogs.has(category):
		_catalogs[category] = ENCYCLOPEDIA.entries(category)
	return _catalogs[category]

func get_filtered_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var unknown_entries: Array[Dictionary] = []
	var query := search_text.strip_edges().to_lower()
	for entry: Dictionary in _category_entries():
		if category == "animals" and cost_filter > 0 and int(entry.cost) != cost_filter:
			continue
		if category == "equipment" and cost_filter > 0 and int(entry.grade) != cost_filter - 1:
			continue
		if category == "equipment" and scope_filter > 0 and entry.scope != ("unit" if scope_filter == 1 else "global"):
			continue
		if _is_unknown_enemy(entry):
			# Search only the public placeholder, never the concealed identity,
			# English name, biome, mechanics or minimum difficulty.
			if query.is_empty() or ("未知敌人 unknown enemy " + GameLocale.text("未知敌人").to_lower()).contains(query):
				unknown_entries.append(entry)
			continue
		if _is_locked_animal(entry):
			if query.is_empty() or ("未解锁动物 locked animal " + GameLocale.text("未解锁动物").to_lower()).contains(query):
				unknown_entries.append(entry)
			continue
		if query.is_empty():
			result.append(entry)
			continue
		var haystack := "%s %s %s" % [entry.name, entry.id, " ".join(entry.tags)]
		if category == "equipment": haystack += " " + str(entry.description)
		# Search what the player sees, while retaining Chinese and stable IDs.
		haystack += " " + GameLocale.text(entry.name)
		for tag: String in entry.tags:
			haystack += " " + GameLocale.text(tag)
		if category == "equipment": haystack += " " + GameLocale.text(str(entry.description))
		if category == "animals":
			var flags := int(_discoveries.get(entry.id, 0))
			for branch in 2:
				if flags & (1 << branch):
					haystack += " " + str(EVOLUTION.CATALOG.effects_for(entry.id, branch).name)
		if not haystack.to_lower().contains(query):
			continue
		result.append(entry)
	result.append_array(unknown_entries)
	return result

func _is_unknown_enemy(entry: Dictionary) -> bool:
	return category == "enemies" and str(entry.get("id", "")) not in _discovered_enemy_ids

func _is_locked_animal(entry: Dictionary) -> bool:
	return category == "animals" and str(entry.get("id", "")) not in _unlocked_ids

func set_category(value: String) -> void:
	if value == "relics": value = "equipment"
	if not ENCYCLOPEDIA.SECTIONS.has(value):
		return
	category = value
	search_text = ""
	cost_filter = 0
	scope_filter = 0
	selected_tier = 1
	_preview_branch = -1
	if is_node_ready():
		search_field.text = ""
		_update_category_controls()
		cost_picker.select(0)
		scope_picker.select(0)
		_refresh_list()

func _update_category_controls() -> void:
	search_field.placeholder_text = ENCYCLOPEDIA.SECTIONS[category].search
	search_field.editable = true
	scope_picker.visible = category == "equipment"
	cost_picker.clear()
	cost_picker.add_item("全部品质" if category == "equipment" else "全部费用", 0)
	if category == "equipment":
		for grade in 3:
			cost_picker.add_item(EQUIPMENT.GRADE_NAMES[grade], grade + 1)
	else:
		for cost in range(1, 6):
			cost_picker.add_item("%d费 · %s" % [cost, UnitStats.RARITY_NAMES[cost - 1]], cost)
	cost_picker.disabled = category == "enemies"
	GUIDE_LAYOUT.reflow(self)

func set_scope_filter(value: int) -> void:
	scope_filter = clampi(value, 0, 2)
	if is_node_ready():
		scope_picker.select(scope_filter)
		_refresh_list()

func set_search(value: String) -> void:
	search_text = value
	if is_node_ready():
		if search_field.text != value:
			search_field.text = value
		_refresh_list()

func set_cost_filter(value: int) -> void:
	cost_filter = clampi(value, 0, 3 if category == "equipment" else 5)
	if is_node_ready():
		cost_picker.select(cost_filter)
		_refresh_list()

func clear_filters() -> void:
	set_category(category)
	search_field.grab_focus()

func _refresh_list() -> void:
	# GridContainer skips hidden controls. Reuse each page's cards until the
	# profile changes their copy labels, silhouettes or discovery status.
	for button: Button in entry_buttons.values(): button.hide()
	entry_buttons.clear()
	_visible_entries.clear()
	var cards: Dictionary = _cards_by_category.get_or_add(category, {})
	var changed := false
	if category == "animals":
		var copies: Dictionary = COLLECTION.status().copies
		var discovered := EVOLUTION.discovered()
		changed = copies != _copy_counts or discovered != _discoveries
		_discoveries = discovered
		_copy_counts = copies
		_unlocked_ids.assign(_copy_counts.keys())
	elif category == "enemies":
		var encountered := DISCOVERY.discovered_ids()
		changed = encountered != _discovered_enemy_ids
		_discovered_enemy_ids = encountered
	if changed:
		for card: Button in cards.values():
			grid.remove_child(card)
			card.queue_free()
		cards.clear()
	list_scroll.scroll_vertical = 0
	for key in category_buttons:
		category_buttons[key].set_pressed_no_signal(category == key)
	cost_picker.disabled = category == "enemies"
	var entries := get_filtered_entries()
	for entry: Dictionary in entries:
		_visible_entries[entry.id] = entry
		if not cards.has(entry.id):
			_create_entry_button(entry)
			cards[entry.id] = entry_buttons[entry.id]
		else:
			entry_buttons[entry.id] = cards[entry.id]
			entry_buttons[entry.id].show()
		# A profile can change while a search only materializes a subset.
		var slot := entry_buttons.size() - 1
		if cards[entry.id].get_index() != slot: grid.move_child(cards[entry.id], slot)
	$DetailPanel/EmptyPage.visible = entries.is_empty()
	$DetailPanel/Details.visible = not entries.is_empty()
	var total := _category_entries().size()
	evolution_progress.visible = category == "animals"
	if evolution_progress.visible:
		var found := 0
		for animal in _category_entries():
			var flags := int(_discoveries.get(animal.id, 0))
			found += (flags & 1) + ((flags >> 1) & 1)
		evolution_progress.text = "%s   %d / %d" % [GameLocale.text("进化图鉴"), found, total * 2]
	if category == "animals": count_label.text = "已解锁 %d / %d · 显示 %d" % [_unlocked_ids.size(), total, entries.size()]
	elif category == "enemies": count_label.text = "已遭遇 %d / %d · 显示 %d" % [_discovered_enemy_ids.size(), total, entries.size()]
	else: count_label.text = "收录 %d 种%s  ·  当前显示 %d" % [total, ENCYCLOPEDIA.SECTIONS[category].noun, entries.size()]
	if entries.is_empty():
		selected_entry = {}
		_refresh_details()
	else:
		var current_id: String = str(selected_entry.get("id", ""))
		select_entry(current_id if entry_buttons.has(current_id) else str(entries[0].id))

func _create_entry_button(entry: Dictionary) -> void:
	var unknown_enemy := _is_unknown_enemy(entry)
	var locked_animal := _is_locked_animal(entry)
	var hidden := unknown_enemy or locked_animal
	var button := Button.new()
	button.name = "Entry_" + entry.id
	button.custom_minimum_size = Vector2(124, 188)
	GUIDE_STYLE.button(button, true)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var color: Color = COST_COLORS[int(entry.cost) - 1] if category == "animals" else Color("b7c6b2")
	if hidden: color = Color("c5cec2")
	if category == "equipment": color = EQUIPMENT.GRADE_COLORS[entry.grade]
	button.pressed.connect(select_entry.bind(entry.id))
	button.tooltip_text = "未知敌人\n在远征中遭遇后记录资料。" if unknown_enemy else "%s · %s" % [entry.name, " / ".join(entry.tags)]
	if locked_animal: button.tooltip_text = "通过伙伴招募解锁"
	if category == "enemies" and not unknown_enemy:
		button.tooltip_text += "\nN%d起出现" % ENEMIES.minimum_difficulty(entry.id)
	if category == "equipment":
		button.tooltip_text = ""
	grid.add_child(button)
	GUIDE_STYLE.rule(button, Vector2(10, 8), Vector2(12, 4), color.darkened(.15))
	var leaf := GUIDE_LAYOUT.leaf(button, Rect2(-39, 1, 35, 23), Control.PRESET_TOP_RIGHT)
	leaf.name = "SelectionSprig"
	leaf.hide()
	entry_buttons[entry.id] = button
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not hidden:
		portrait.texture = entry.icon if category == "equipment" else UnitStats.PORTRAITS.get_preview(entry.id, category == "enemies")
		portrait.material = preload("res://assets/shaders/expedition_icon.tres")
		if not portrait.texture and category != "equipment":
			portrait.texture = UnitStats.get_template(entry.id, category == "enemies").get_portrait(1)
	portrait.visible = not hidden
	portrait.position = Vector2(14, 18)
	portrait.size = Vector2(96, 96)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(portrait)
	if category == "animals" and not hidden:
		var flags := int(_discoveries.get(entry.id, 0))
		for branch in 2:
			if not (flags & (1 << branch)): continue
			var path := EVOLUTION.CATALOG.effects_for(entry.id, branch)
			var mark := GUIDE_LAYOUT.picture(button, PATH_STYLE.stamp(path.element, 1), Vector2(28 + 16 * branch, 4), Vector2(13, 13))
			mark.name = "Discovered%d" % branch
			button.tooltip_text += "\n" + str(path.name)
	if locked_animal:
		var silhouette := preload("res://scenes/bestiary/unknown_portrait.gd").new()
		silhouette.name = "UnknownPortrait"
		silhouette.position = Vector2(14, 18)
		silhouette.size = Vector2(96, 96)
		button.add_child(silhouette)
	if unknown_enemy:
		var question := _label(button, "?", Vector2(14, 18), Vector2(96, 96), 50, GUIDE_STYLE.MUTED)
		question.name = "UnknownMark"
		question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var title := _label(button, "未解锁" if locked_animal else "未知敌人" if unknown_enemy else entry.name, Vector2(4, 120), Vector2(116, 40), 20, GUIDE_STYLE.INK)
	title.name = "EntryName"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var caption_text := "未遭遇" if unknown_enemy else ("首领" if "首领" in entry.tags else "敌人")
	if category == "animals":
		var copies := int(_copy_counts.get(entry.id, 0))
		caption_text = "招募后解锁" if locked_animal else "%d费 · %d/3" % [entry.cost, copies]
	elif category == "equipment":
		caption_text = "全队效果" if entry.scope == "global" else "单体效果"
	elif category == "enemies" and not unknown_enemy and ENEMIES.minimum_difficulty(entry.id) > 0:
		caption_text = "N%d起出现" % ENEMIES.minimum_difficulty(entry.id)
	var caption := _label(button, caption_text, Vector2(4, 164), Vector2(116, 18), 16, GUIDE_STYLE.MUTED)
	caption.name = "CollectionStatus"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.resized.connect(_layout_entry_button.bind(button))
	_layout_entry_button(button)

func _layout_entry_button(button: Button) -> void:
	for child_name in ["Portrait", "UnknownPortrait", "UnknownMark"]:
		var portrait := button.get_node_or_null(child_name) as Control
		if portrait:
			GUIDE_LAYOUT.fit_rect(portrait, Rect2((button.size.x - 96.0) * 0.5, 18, 96, 96))
	GUIDE_LAYOUT.fit_rect(button.get_node("EntryName"), Rect2(4, 120, button.size.x - 8.0, 40))
	GUIDE_LAYOUT.fit_rect(button.get_node("CollectionStatus"), Rect2(4, 164, button.size.x - 8.0, 18))

func select_entry(id: String) -> void:
	if id != selected_entry.get("id", ""): _preview_branch = -1
	if _visible_entries.has(id): selected_entry = _visible_entries[id]
	for entry_id in entry_buttons:
		var selected: bool = entry_id == selected_entry.get("id")
		var button: Button = entry_buttons[entry_id]
		button.set_pressed_no_signal(selected)
		button.get_node("SelectionSprig").visible = selected
		button.get_node("CollectionStatus").add_theme_color_override("font_color", GUIDE_STYLE.INK if selected else GUIDE_STYLE.MUTED)
	_refresh_details()

func set_tier(value: int) -> void:
	_preview_branch = -1
	selected_tier = clampi(value, 1, 3)
	if is_node_ready():
		_refresh_details()

func preview_evolution(branch: int) -> void:
	if not motion_controls.visible or branch not in [0, 1]: return
	if not (int(_discoveries.get(selected_entry.id, 0)) & (1 << branch)): return
	_preview_branch = -1 if branch == _preview_branch else branch
	selected_tier = 3
	_refresh_details()

func _update_evolution_buttons() -> void:
	var flags := int(_discoveries.get(selected_entry.id, 0))
	if _preview_branch >= 0 and not (flags & (1 << _preview_branch)): _preview_branch = -1
	for branch in 2:
		var button := evolution_buttons[branch]
		button.disabled = not (flags & (1 << branch))
		button.set_pressed_no_signal(_preview_branch == branch)
		if button.disabled:
			button.text = "？  " + GameLocale.text("未发现")
			button.icon = null
			button.tooltip_text = GameLocale.text("将伙伴升至三星后，点击头顶的标记选择进化方向。")
		else:
			var option: Dictionary = EVOLUTION.CATALOG.branches(selected_entry.id)[branch]
			button.text = option.name
			button.icon = PATH_STYLE.stamp(option.element, 2)
			button.tooltip_text = "%s · %s\n%s" % [GameLocale.text("已发现"), option.name, option.description]

func _refresh_details() -> void:
	detail_scroll.scroll_vertical = 0
	unknown_detail.hide()
	var locked_animal := not selected_entry.is_empty() and _is_locked_animal(selected_entry)
	unknown_detail.get_node("UnknownMark").visible = not locked_animal
	unknown_detail.get_node("LockedAnimalPortrait").visible = locked_animal
	var is_unit := category in ["animals", "enemies"]
	motion_controls.visible = category == "animals" and not selected_entry.is_empty() and not locked_animal
	attribute_grid.visible = is_unit and not selected_entry.is_empty() and not _is_unknown_enemy(selected_entry) and not locked_animal
	stats_label.visible = category == "equipment" and not selected_entry.is_empty()
	unit_preview_row.visible = is_unit and not selected_entry.is_empty()
	equipment_preview.visible = category == "equipment" and not selected_entry.is_empty()
	equipment_preview.texture = null
	for button in rotation_buttons:
		button.visible = is_unit and not selected_entry.is_empty()
		button.disabled = selected_entry.is_empty()
	# Clear the previous identity before doing any resource work or branching.
	for index in previews.size():
		previews[index].stop()
		previews[index].hide()
		previews[index].sprite_frames = null
		direction_labels[index].visible = not selected_entry.is_empty()
	for index in tier_buttons.size():
		tier_buttons[index].visible = is_unit and not selected_entry.is_empty()
		tier_buttons[index].set_pressed_no_signal(index + 1 == selected_tier)
		tier_buttons[index].disabled = selected_entry.is_empty()
	if selected_entry.is_empty():
		displayed_stats = null
		detail_title.text = ""
		tags_label.text = ""
		stats_label.text = ""
		art_note.text = ""
		detail_text.text = ""
		for preview in previews:
			preview.hide()
		return
	if _is_unknown_enemy(selected_entry) or locked_animal:
		displayed_stats = null
		detail_title.text = "未解锁动物" if locked_animal else "未知敌人"
		tags_label.text = ""
		stats_label.text = ""
		art_note.text = ""
		detail_text.text = "通过伙伴招募解锁" if locked_animal else "在远征中遭遇后记录资料。"
		unit_preview_row.hide()
		unknown_detail.show()
		for button in tier_buttons + rotation_buttons:
			button.hide()
			button.disabled = true
		for label in direction_labels: label.hide()
		return
	if category == "equipment":
		_refresh_equipment_details()
		return
	displayed_stats = UnitStats.get_template(selected_entry.id, category == "enemies").duplicate()
	displayed_stats.tier = selected_tier
	if category == "animals":
		_update_evolution_buttons()
		displayed_stats.evolution_branch = _preview_branch
	detail_title.text = displayed_stats.name
	tags_label.text = "%s  ·  %s" % [" / ".join(selected_entry.tags), "%d费 · %s" % [displayed_stats.gold_cost, displayed_stats.get_rarity_name()] if category == "animals" else "占地 %d×%d" % [displayed_stats.footprint.x, displayed_stats.footprint.y]]
	if category == "animals":
		var copies := int(_copy_counts.get(selected_entry.id, 0))
		tags_label.text = ("未拥有 · 收藏 0 / 3" if copies == 0 else "已拥有 · 收藏 %d / 3" % copies) + "\n" + tags_label.text
	elif category == "enemies":
		tags_label.text += "  ·  N%d起出现" % ENEMIES.minimum_difficulty(selected_entry.id)
	for index in previews.size():
		var preview = previews[index]
		preview.show()
		preview.configure_preview(displayed_stats, category == "animals")
		preview.facing = StringName(DIRECTIONS[index])
		if index == 1:
			preview.facing = PREVIEW_SPRITE.DIRECTIONS[rotation_index]
		preview.preview_action(selected_action if category == "animals" else &"idle")
		# The main specimen is magnified for inspecting equipment; auxiliary views
		# remain small. Transparent source padding never controls display size.
		var display_extent := displayed_stats.get_body_extent()
		if displayed_stats.get_sprite_content_extent() <= 0.0:
			var historical_canvas: Vector2 = preview.sprite_frames.get_frame_texture(preview.animation, 0).get_size()
			display_extent = maxf(historical_canvas.x, historical_canvas.y) * displayed_stats.get_sprite_scale()
		var zoom := minf(6.0, 154.0 / display_extent) if index == 1 else minf(2.0, 86.0 / display_extent)
		preview.set_preview_zoom(zoom)
		preview.set_meta("foot_anchored", not displayed_stats.sprite_anchor.is_equal_approx(Vector2(0.5, 0.5)))
		_center_preview(preview, preview.get_parent())
	direction_labels[1].text = ROTATION_NAMES[rotation_index]
	_update_motion_controls()
	art_note.text = ""
	stats_label.text = "生命 %d    攻击 %d    攻速 %.2f次/秒\n护甲 %d    魔抗 %d    %s\n法术强度 %d" % [displayed_stats.get_max_health(), displayed_stats.get_attack_damage(), displayed_stats.attack_speed, displayed_stats.armor, displayed_stats.magic_resist, displayed_stats.get_attack_range_text(), displayed_stats.ability_power]
	if displayed_stats.max_mana > 0:
		stats_label.text += "    法力 %d / %d" % [displayed_stats.starting_mana,displayed_stats.max_mana]
	var values := [str(displayed_stats.get_max_health()), str(displayed_stats.get_attack_damage()), "%.2f/s" % displayed_stats.attack_speed, str(displayed_stats.armor), str(displayed_stats.magic_resist), "近战" if displayed_stats.is_melee() else "%d格" % displayed_stats.attack_range, str(displayed_stats.ability_power), "%d/%d" % [displayed_stats.starting_mana, displayed_stats.max_mana] if displayed_stats.max_mana > 0 else "—"]
	for index in attribute_values.size(): attribute_values[index].text = values[index]
	attribute_values[2].tooltip_text = "每秒攻击次数"
	attribute_values[5].tooltip_text = displayed_stats.get_attack_range_text()
	var text := "[b][color=#%s]能力[/color][/b]\n" % GUIDE_STYLE.SLATE.to_html(false)
	if category == "enemies":
		text = "%s\n\n" % selected_entry.description + text
		text += ENEMY_SKILLS.description(displayed_stats)
		text += "\n\n显示裸装基础属性；关卡强化可能提高实际战斗数值。"
	else:
		text += GameLocale.text(displayed_stats.get_attack_type_text()) + " · " + GameLocale.text(displayed_stats.get_attack_description()) + "\n\n"
		text += preload("res://data/roster/animal_passive_rules.gd").description_for(str(selected_entry.id), selected_tier)
		text += "\n\n收藏 %d / 3张 · 本局最多携带%d张" % [_copy_counts.get(selected_entry.id, 0), _copy_counts.get(selected_entry.id, 0)]
		text += "\n\n"
		const DESCRIPTIONS := preload("res://scenes/traits/link_text.gd")
		text += DESCRIPTIONS.details(displayed_stats, true, false, _unlocked_ids, false)
		if _preview_branch >= 0:
			text = "[color=#83512c]%s[/color]\n\n" % DESCRIPTIONS.evolution_details(displayed_stats) + text
	detail_text.text = text
	detail_text.scroll_to_line(0)

func _refresh_equipment_details() -> void:
	displayed_stats = null
	var item: Item = EQUIPMENT.create(selected_entry.id, true)
	detail_title.text = item.name
	tags_label.text = "%s · %s · %s" % [EQUIPMENT.GRADE_NAMES[item.grade], "全队效果" if item.is_global() else "单体效果", selected_entry.tags[1]]
	equipment_preview.texture = item.sprite_texture
	equipment_preview.material = preload("res://assets/shaders/expedition_icon.tres")
	art_note.text = "1星1件 · 2星2件 · 3星3件"
	stats_label.text = "商人基础售价 %d 金币" % selected_entry.price
	var text := "[b][color=#35554f]属性与效果[/color][/b]\n%s" % item.description
	var recipe := FORGE.recipe_for_result(String(item.id))
	text += "\n\n[b][color=#35554f]合成来源[/color][/b]\n"
	if recipe.is_empty():
		text += "酒馆购买或战斗掉落。"
	else:
		text += "%s ＋ %s\n→ %s · 工费 %d 金币" % [_equipment_recipe_link(recipe.sources[0]), _equipment_recipe_link(recipe.sources[1]), item.name, int(recipe.fee)]
		text += "\n也可在酒馆购买或战斗掉落。"
	var next_recipes := FORGE.recipes_using(String(item.id))
	if not next_recipes.is_empty():
		text += "\n\n[b][color=#35554f]可合成去向[/color][/b]"
		for next: Dictionary in next_recipes:
			var other: String = next.sources[1] if next.sources[0] == String(item.id) else next.sources[0]
			text += "\n＋ %s → %s · %d 金币" % [_equipment_recipe_link(other), _equipment_recipe_link(next.result), int(next.fee)]
	if item.is_global():
		text += "\n\n上阵后全队生效，同名不叠加。穿戴者阵亡后本场仍有效，卸下最后一件则失效。"
	else:
		text += "\n\n仅限穿戴者。基础属性可叠加，同名特效不叠加。"
	detail_text.text = text
	detail_text.scroll_to_line(0)

func _equipment_recipe_link(id: String) -> String:
	return "[url=equipment:%s][color=#447d82]%s[/color][/url]" % [id, EQUIPMENT.CATALOG[id].name]

func _open_equipment_recipe(value: Variant) -> void:
	var target := str(value)
	if not target.begins_with("equipment:"): return
	var id := target.trim_prefix("equipment:")
	if not EQUIPMENT.CATALOG.has(id): return
	search_text = ""
	cost_filter = 0
	scope_filter = 0
	search_field.text = ""
	set_category("equipment")
	select_entry(id)

func rotate_preview(step: int) -> void:
	if displayed_stats == null:
		return
	rotation_index = posmod(rotation_index + step, PREVIEW_SPRITE.DIRECTIONS.size())
	var preview = previews[1]
	preview.facing = PREVIEW_SPRITE.DIRECTIONS[rotation_index]
	preview.preview_action(selected_action if category == "animals" else &"idle")
	direction_labels[1].text = ROTATION_NAMES[rotation_index]
	_update_motion_controls()

func set_preview_action(action: StringName) -> void:
	if category != "animals" or displayed_stats == null or action not in [&"idle", &"walk", &"attack"]:
		return
	selected_action = action
	for preview in previews:
		preview.preview_action(action)
	_update_motion_controls()

func _update_motion_controls() -> void:
	for action in action_buttons:
		action_buttons[action].set_pressed_no_signal(action == selected_action)

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if event is InputEventKey and event.pressed and not event.echo and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	queue_free()

func _panel(parent: Node, at: Vector2, dimensions: Vector2, color: Color) -> Panel:
	var panel := Panel.new()
	panel.position = at
	panel.size = dimensions
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", GUIDE_STYLE.face(color, GUIDE_STYLE.EDGE))
	parent.add_child(panel)
	return panel

func _label(parent: Node, text: String, at: Vector2, dimensions: Vector2, font_size: int, color := Color("293f36")) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = dimensions
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", GUIDE_STYLE.font_at(font_size))
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label, dimensions, font_size)
	return label

func _button(parent: Node, node_name: String, caption: String, at: Vector2, dimensions: Vector2, callback: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_font_override("font", GUIDE_STYLE.pixel_font())
	button.position = at
	button.size = dimensions
	button.pressed.connect(callback)
	GUIDE_STYLE.button(button)
	parent.add_child(button)
	preload("res://scenes/ui/localized_layout.gd").bind(button, dimensions, 20)
	return button
