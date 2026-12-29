class_name DragAndDrop
extends Node

signal drag_canceled(starting_position: Vector2)
signal drag_started
signal dropped(starting_position: Vector2)

@export var enabled: bool = true
@export var target: Area2D
## Dragging follows the actual input event, including releases between frames.
@export var use_pointer_events := false

var starting_position: Vector2
var offset := Vector2.ZERO
var dragging := false
var _pointer := Vector2.ZERO


func _ready() -> void:
	assert(target, "No target set for DragAndDrop Component!")
	target.input_event.connect(_on_target_input_event.unbind(1))
	if use_pointer_events:
		get_window().focus_exited.connect(_cancel_if_dragging)
		get_viewport().mouse_exited.connect(_cancel_if_dragging)


func _process(_delta: float) -> void:
	if dragging and target:
		target.global_position = drag_position()


func pointer_position() -> Vector2:
	return _pointer if use_pointer_events else get_viewport().get_mouse_position()


func drag_position() -> Vector2:
	return target.get_canvas_transform().affine_inverse() * pointer_position() + offset


func _cancel_if_dragging() -> void:
	if dragging: _cancel_dragging()


func _input(event: InputEvent) -> void:
	if dragging and use_pointer_events:
		if event is InputEventMouse: _pointer = event.position
		if event.is_action_pressed("pause") or (event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0):
			_cancel_dragging()
			if event.is_action_pressed("pause"): get_viewport().set_input_as_handled()
			return
	if dragging and event.is_action_pressed("cancel_drag"):
		_cancel_dragging()
		get_viewport().set_input_as_handled()
	elif dragging and event.is_action_released("select"):
		_drop()


func _end_dragging() -> void:
	dragging = false
	target.remove_from_group("dragging")
	target.z_index = 0


func _cancel_dragging() -> void:
	_end_dragging()
	drag_canceled.emit(starting_position)


func _start_dragging(pointer_event: InputEventMouse = null) -> void:
	dragging = true
	starting_position = target.global_position
	target.add_to_group("dragging")
	target.z_index = 99
	_pointer = pointer_event.position if pointer_event else get_viewport().get_mouse_position()
	var pointer := target.get_canvas_transform().affine_inverse() * _pointer if use_pointer_events else target.get_global_mouse_position()
	offset = target.global_position - pointer
	drag_started.emit()


func _drop() -> void:
	# Release may arrive before this frame's _process movement.
	target.global_position = drag_position()
	_end_dragging()
	dropped.emit(starting_position)
	

func _on_target_input_event(_viewport: Node, event: InputEvent) -> void:
	if not enabled:
		return

	var dragging_object := get_tree().get_first_node_in_group("dragging")
	
	if not dragging and dragging_object:
		return
	
	if not dragging and event.is_action_pressed("select"):
		_start_dragging(event as InputEventMouse)
