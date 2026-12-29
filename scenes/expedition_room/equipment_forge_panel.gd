extends PanelContainer
## The merchant's recipe workspace. Preview never mutates the inventory.

signal craft_requested(recipe_id: String, token: Array)
signal unequip_requested(unit_index: int, item_token: String)
signal recipe_selected(recipe_id: String)

const FORGE := preload("res://custom_nodes/equipment_forge.gd")
const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const ForestStyle := preload("res://scenes/expedition_room/forest_tavern_style.gd")
const MerchantWall := preload("res://scenes/expedition_room/merchant_wall_art.gd")
const Guide := preload("res://scenes/bestiary/field_guide_style.gd")
const CampButtons := preload("res://scenes/roster_selector/roster_style.gd")
const INK := Color("45352c")
const MUTED := Color("6c594d")
const GOLD := Color("845b2e")

var room: Room
var selected_recipe := ""
var preview_data: Dictionary = {}
var craft_button: Button
var recipe_buttons: Dictionary = {}
var worn_buttons: Array[Button] = []
var _recipes: VBoxContainer
var _details: VBoxContainer
var _actions: VBoxContainer
var _only_ready: CheckButton
var _forest := false

func setup(data: Room, recipe_id := "") -> void:
	room = data
	_forest = data.chapter_index == 0
	selected_recipe = recipe_id
	if is_node_ready(): _refresh_recipes()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	name = "ForgeWorkspace"
	var chapter := MerchantWall.chapter(room.chapter_index)
	var sheet := Guide.sheet(Vector2(12, 16))
	sheet.modulate_color = Color.WHITE.lerp(MerchantWall.PAPER[chapter], 0.22)
	sheet.set_content_margin_all(16 if _forest else 18)
	add_theme_stylebox_override("panel", sheet)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16 if _forest else 22)
	add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 240 if _forest else 260
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.05 if _forest else 0.85
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	_label(left, "合成配方", 24)
	_only_ready = CheckButton.new()
	_only_ready.text = "只看可合成"
	_only_ready.add_theme_font_override("font", ForestStyle.body_font())
	_only_ready.add_theme_font_size_override("font_size", 20)
	Guide.button(_only_ready)
	left.add_child(_only_ready)
	_only_ready.toggled.connect(func(_pressed): _refresh_recipes())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_recipes = VBoxContainer.new()
	_recipes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipes.add_theme_constant_override("separation", 7)
	scroll.add_child(_recipes)
	var divider := VSeparator.new()
	columns.add_child(divider)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.65
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	var details_scroll := ScrollContainer.new()
	details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(details_scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 7)
	details_scroll.add_child(_details)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	right.add_child(_actions)
	_refresh_recipes()

func _refresh_recipes() -> void:
	if not is_instance_valid(_recipes): return
	_clear(_recipes)
	recipe_buttons.clear()
	var recipes := FORGE.recipes()
	# Ready recipes first; the order remains stable within each group.
	var ordered: Array = []
	for ready in [true, false]:
		for recipe: Dictionary in recipes:
			var plan := FORGE.preview(room, recipe.id)
			if bool(plan.ok) == ready and (ready or not _only_ready.button_pressed):
				ordered.append(recipe)
	for recipe: Dictionary in ordered:
		var plan := FORGE.preview(room, recipe.id)
		var item: Item = plan.item
		var button := Button.new()
		button.set_meta("pixel_ui", true)
		button.name = "ForgeRecipe_" + str(recipe.id)
		button.text = "%s\n%s · %d 金币" % [item.name, "可合成" if plan.ok else GEAR.GRADE_NAMES[item.grade], plan.fee]
		button.icon = item.sprite_texture
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 42)
		button.add_theme_constant_override("h_separation", 12)
		button.add_theme_font_size_override("font_size", 17)
		button.custom_minimum_size.y = 62
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.toggle_mode = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = item.description
		Guide.button(button, true)
		button.add_theme_font_override("font", ForestStyle.body_font())
		button.pressed.connect(select_recipe.bind(str(recipe.id)))
		_recipes.add_child(button)
		recipe_buttons[recipe.id] = button
	if ordered.is_empty():
		_label(_recipes, "暂无可合成装备", 17, MUTED)
	if selected_recipe.is_empty() and not ordered.is_empty(): selected_recipe = str(ordered[0].id)
	if not selected_recipe.is_empty(): select_recipe(selected_recipe)

func select_recipe(recipe_id: String) -> void:
	var plan := FORGE.preview(room, recipe_id)
	if not plan.has("item"): return
	selected_recipe = recipe_id
	preview_data = plan
	worn_buttons.clear()
	for id: String in recipe_buttons: recipe_buttons[id].set_pressed_no_signal(id == recipe_id)
	_clear(_details)
	_clear(_actions)
	var output: Item = plan.item
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	_details.add_child(heading)
	_icon(heading, output, 64)
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_label(title, output.name, 26)
	_label(title, "%s装备" % GEAR.GRADE_NAMES[output.grade], 16, GOLD)
	_label(_details, str(GEAR.CATALOG[recipe_id].description), 19)
	_details.add_child(HSeparator.new())
	_label(_details, "所需材料", 18, MUTED)
	var materials := HBoxContainer.new()
	materials.add_theme_constant_override("separation", 10)
	_details.add_child(materials)
	for index in plan.materials.size():
		if index > 0:
			var plus := _label(materials, "+", 25, GOLD)
			plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var entry: Dictionary = plan.materials[index]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slip := Guide.attribute_card().duplicate() as StyleBoxTexture
		slip.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", slip)
		materials.add_child(card)
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 3)
		card.add_child(body)
		var icon := _icon(body, GEAR.create(entry.id), 40)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var label := _label(body, str(entry.name), 17)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label = _label(body, "拥有 %d / 需要 %d" % [entry.owned,entry.required], 16, INK if entry.owned >= entry.required else Color("914d38"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_add_worn_materials(body, str(entry.id))
	_action_label("消耗两件闲置装备，成品放回原位。", MUTED)
	craft_button = Button.new()
	craft_button.set_meta("pixel_ui", true)
	craft_button.name = "ForgeConfirm"
	craft_button.text = "合成 · %d 金币" % plan.fee
	craft_button.custom_minimum_size.y = 52
	craft_button.add_theme_font_override("font", ForestStyle.body_font())
	craft_button.add_theme_font_size_override("font_size", 20)
	CampButtons.button(craft_button, true)
	craft_button.disabled = not plan.ok
	craft_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Capture this exact preview. An old callback cannot silently use new copies.
	var token: Array = plan.token.duplicate(true)
	craft_button.pressed.connect(func(): craft_requested.emit(recipe_id, token))
	_actions.add_child(craft_button)
	if not str(plan.message).is_empty(): _action_label(str(plan.message), Color("874a35"))
	recipe_selected.emit(recipe_id)

func _action_label(text: String, color: Color) -> void:
	var label := _label(_actions, text, 16, color)
	# A footer has no width during its first layout pass. Avoid a tall wrapped
	# minimum that would make the entire shop grow beyond the viewport.
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	label.mouse_filter = Control.MOUSE_FILTER_PASS

func _add_worn_materials(parent: Control, material_id: String) -> void:
	var worn := FORGE.worn_materials(material_id)
	if worn.is_empty(): return
	var scroll := ScrollContainer.new()
	scroll.name = "WornMaterials_" + material_id
	scroll.custom_minimum_size.y = mini(worn.size(), 2) * 36
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	for entry: Dictionary in worn:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 32
		row.add_theme_constant_override("separation", 6)
		rows.add_child(row)
		var animal := _label(row, "%s %s" % [str(entry.name), "★".repeat(clampi(int(entry.tier), 1, 3))], 15)
		animal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		animal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var button := Button.new()
		button.set_meta("pixel_ui", true)
		button.name = "ForgeUnequip_" + str(entry.item_token)
		button.text = "卸下"
		button.custom_minimum_size = Vector2(56, 32)
		button.add_theme_font_override("font", ForestStyle.body_font())
		button.add_theme_font_size_override("font_size", 15)
		CampButtons.button(button)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.set_meta("unit_index", int(entry.unit_index))
		button.set_meta("item_token", str(entry.item_token))
		button.pressed.connect(_request_unequip.bind(int(entry.unit_index), str(entry.item_token)))
		row.add_child(button)
		worn_buttons.append(button)

func _request_unequip(unit_index: int, item_token: String) -> void:
	unequip_requested.emit(unit_index, item_token)

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _label(parent: Node, text: String, font_size: int, color := INK) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _icon(parent: Node, item: Item, extent: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = item.sprite_texture
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * extent
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon

