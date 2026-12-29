extends CanvasLayer

var selected_item: Item
var source_handler: ItemHandler
var bench_item: BenchItem
var popup_position := Vector2(-1, -1)
var panel: PanelContainer
var description_label: Label
var status_label: Label
var unequip_button: Button
var discard_button: Button
var confirm_button: Button
var cancel_button: Button
var confirming := false
var _notice_until := 0

func _ready() -> void:
	name = "EquipmentActions"
	layer = 30
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.15, 0.23, 0.18, 0.22)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			queue_free()
	)
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.theme = MapArt.paper_theme()
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.custom_minimum_size = Vector2(428, 286)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f3f5e6")
	style.border_color = Color("6f967c")
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.corner_detail = 3
	style.set_content_margin_all(18)
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	column.add_child(heading)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = selected_item.sprite_texture if selected_item else null
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	heading.add_child(icon)
	var title := _label(selected_item.name if selected_item else "装备已不可用", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := _button("CloseButton", "关闭", queue_free)
	heading.add_child(close)
	description_label = _label(selected_item.description if selected_item else "", 19)
	description_label.custom_minimum_size = Vector2(386, 72)
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description_label)
	status_label = _label("", 17)
	status_label.custom_minimum_size = Vector2(386, 44)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	unequip_button = _button("UnequipButton", "卸下到背包", _unequip)
	unequip_button.visible = is_instance_valid(source_handler)
	actions.add_child(unequip_button)
	discard_button = _button("DiscardButton", "丢弃装备…", request_discard)
	actions.add_child(discard_button)
	confirm_button = _button("ConfirmDiscardButton", "确认丢弃", confirm_discard)
	confirm_button.hide()
	actions.add_child(confirm_button)
	cancel_button = _button("CancelDiscardButton", "保留装备", cancel_confirmation)
	cancel_button.hide()
	actions.add_child(cancel_button)
	var viewport_size := get_viewport().get_visible_rect().size
	panel.position = (viewport_size - panel.custom_minimum_size) / 2 if popup_position.x < 0 else popup_position.clamp(Vector2(12, 12), viewport_size - panel.custom_minimum_size - Vector2(12, 12))
	_update_state()

func _process(_delta: float) -> void:
	_update_state()

func _valid_source() -> bool:
	if ItemHandler.equipment_locked() or not selected_item:
		return false
	if is_instance_valid(source_handler):
		return source_handler.can_manage_item(selected_item)
	return is_instance_valid(bench_item) and bench_item._is_current_item() and bench_item.item == selected_item

func _update_state() -> void:
	if not is_instance_valid(discard_button):
		return
	var valid := _valid_source()
	discard_button.disabled = not valid
	unequip_button.disabled = not valid
	confirm_button.disabled = not valid
	if not valid:
		status_label.text = "结算或牌局中无法调整装备。" if ItemHandler.equipment_locked() else "装备已经转移、动物已阵亡或不属于当前队伍。"
	elif confirming:
		status_label.text = "丢弃「%s」？无法找回或退款。" % selected_item.name
	elif Time.get_ticks_msec() < _notice_until:
		return
	else:
		status_label.text = "装备上限 %d 件" % source_handler.capacity() if source_handler else ""
	status_label.visible = not status_label.text.is_empty()

func request_discard() -> void:
	if not _valid_source():
		return
	confirming = true
	discard_button.hide()
	unequip_button.hide()
	confirm_button.show()
	cancel_button.show()
	_update_state()

func cancel_confirmation() -> void:
	confirming = false
	confirm_button.hide()
	cancel_button.hide()
	discard_button.show()
	unequip_button.visible = is_instance_valid(source_handler)
	_update_state()

func confirm_discard() -> void:
	if not confirming or not _valid_source():
		return
	var succeeded := source_handler.discard_item(selected_item) if is_instance_valid(source_handler) else bench_item.discard_owned_item()
	if succeeded:
		UISounds.play(&"discard")
		queue_free()

func _unequip() -> void:
	if _valid_source() and source_handler.unequip_item(selected_item):
		UISounds.play(&"equip")
		queue_free()
	elif _valid_source():
		UISounds.play(&"error")
		status_label.text = "背包已满。请先腾出一格，装备会继续保留。"
		_notice_until = Time.get_ticks_msec() + 2500

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if event.is_action_pressed("pause") and not event.is_echo():
		UISounds.play(&"back")
		get_viewport().set_input_as_handled()
		if confirming:
			cancel_confirmation()
		else:
			queue_free()

func _label(text: String, font_size: int) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", Color("35554f"))
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

func _button(node_name: String, text: String, callback: Callable) -> Button:
	var result := Button.new()
	result.name = node_name
	result.text = text
	result.add_theme_font_size_override("font_size", 18)
	result.custom_minimum_size.y = 38
	result.pressed.connect(callback)
	return result
