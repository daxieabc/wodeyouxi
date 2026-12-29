class_name ItemUI
extends TextureRect

@export var tooltip_offset: Vector2i
const ACTIONS = preload("res://scenes/item_ui/equipment_actions.gd")
@export var item: Item:
	set(value):
		item = value
		
		if not is_node_ready():
			return
		
		if not item:
			icon.hide()
			var handler := _handler()
			visible = get_index() < (handler.capacity() if handler else ItemHandler.get_item_limit())
			return
		
		icon.texture = item.sprite_texture
		icon.material = preload("res://assets/shaders/expedition_icon.tres")
		icon.show()
		show()
		tooltip_text = ""


@onready var icon: TextureRect = $Icon
var _drag_pressed := false
var _press_at := Vector2.ZERO


func _ready() -> void:
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(40,40)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4
	icon.offset_top = 4
	icon.offset_right = -4
	icon.offset_bottom = -4
	item = self.item
	mouse_entered.connect(_show_tooltip)
	mouse_exited.connect(func(): TooltipHandler.hide_equipment(self))


func _show_tooltip() -> void:
	if item:
		TooltipHandler.show_equipment(self,item,get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size))


func _input(event: InputEvent) -> void:
	if not _drag_pressed: return
	if event.is_action_released("select") or event.is_action_pressed("cancel_drag"):
		_drag_pressed = false
	elif event is InputEventMouseMotion and event.position.distance_to(_press_at) >= 6.0:
		_drag_pressed = false
		var handler := _handler()
		var viewport := get_viewport()
		if handler and TooltipHandler.begin_equipment_drag(handler,item,event.position):
			viewport.set_input_as_handled()

func _handler() -> ItemHandler:
	var ancestor := get_parent()
	while ancestor and not ancestor is UnitTooltip:
		ancestor = ancestor.get_parent()
	return ancestor.item_handler if ancestor and is_instance_valid(ancestor.item_handler) else null

func _gui_input(event: InputEvent) -> void:
	if not item: return
	if event.is_action_pressed("select"):
		var handler := _handler()
		if handler and handler.can_manage_item(item):
			_drag_pressed = true
			_press_at = get_global_mouse_position()
		accept_event()
		return
	if not event.is_action_pressed("tooltip"): return
	var handler := _handler()
	if not handler: return
	accept_event()
	var menu := ACTIONS.new()
	menu.source_handler = handler
	menu.selected_item = item
	menu.popup_position = get_global_mouse_position()
	get_tree().root.add_child(menu)
	TooltipHandler.hide_equipment()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.popup.hide_popup()
