class_name UnitTooltipHandler
extends Node

@export var unit: Area2D


func _ready() -> void:
	unit.input_event.connect(_on_input_event.unbind(1))


func can_inspect() -> bool:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_visible_in_tree(): return false
	if not (unit is Unit or unit is BattleUnit) or not unit.input_pickable: return false
	if get_tree().paused or get_tree().get_first_node_in_group("dragging"): return false
	var arena := unit.get_parent()
	while arena and not arena is Arena: arena = arena.get_parent()
	return arena != null and arena.is_node_ready() and not arena.battle_reward.visible


func hover_rect() -> Rect2:
	var collider := unit.get_node("CollisionShape2D") as CollisionShape2D
	return collider.get_global_transform_with_canvas() * collider.shape.get_rect()


func _get_tooltip() -> UnitTooltip:
	if not (unit is Unit or unit is BattleUnit):
		return
		
	var new_tooltip := TooltipHandler.UNIT_TOOLTIP.instantiate() as UnitTooltip
	new_tooltip.stats = unit.stats
	new_tooltip.item_handler = unit.item_handler
	new_tooltip.inspected_unit = weakref(unit)
	return new_tooltip


func _on_input_event(_viewport: Node, event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_RIGHT: return
	if not can_inspect() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	var popup: GamePopup = TooltipHandler.popup
	# Do not replace an unrelated notification or equipment-management popup.
	if popup.visible and popup.content_container.get_child_count() > 0:
		if not popup.content_container.get_child(0).has_method("is_inspection_panel"): return
	popup.show_popup(_get_tooltip(), Vector2i.ZERO, self, false)
	get_viewport().set_input_as_handled()
