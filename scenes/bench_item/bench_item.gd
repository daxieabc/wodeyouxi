class_name BenchItem
extends Area2D

@export var item: Item : set = _set_item
@export var item_db: ItemDB

@onready var drag_and_drop: DragAndDrop = $DragAndDrop
@onready var item_sprite: Sprite2D = $ItemSprite

var hovered_unit: Area2D
var hovered_bench_item: BenchItem
var item_bench: PlayArea
var current_tile := Vector2i(-1, -1)
var _drop_in_progress := false
const ACTIONS = preload("res://scenes/item_ui/equipment_actions.gd")
const GAME_STATE = preload("res://data/game_state/game_state.tres")
const EQUIPMENT_DRAG = preload("res://scenes/item_ui/equipment_drag.gd")


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_set_item(item)
	if not Engine.is_editor_hint():
		area_entered.connect(_on_area_entered)
		area_exited.connect(_on_area_exited)
		drag_and_drop.drag_canceled.connect(_on_drag_canceled)
		drag_and_drop.dropped.connect(_on_dropped)
		input_event.connect(_on_input_event)
		mouse_entered.connect(func():
			if _is_current_item() and not drag_and_drop.dragging:
				TooltipHandler.show_equipment(self, item, get_global_transform_with_canvas() * Rect2(-18, -18, 36, 36))
		)
		drag_and_drop.drag_started.connect(func(): TooltipHandler.hide_equipment())
		mouse_exited.connect(func(): TooltipHandler.hide_equipment(self))
		GAME_STATE.changed.connect(_refresh_drag_state)
		PlayerStats.recruit_changed.connect(_refresh_drag_state)
		_refresh_drag_state()


func _refresh_drag_state() -> void:
	if not is_instance_valid(drag_and_drop):
		return
	drag_and_drop.enabled = is_visible_in_tree() and not ItemHandler.equipment_locked()
	if not drag_and_drop.enabled and drag_and_drop.dragging:
		drag_and_drop._cancel_dragging()


func _get_tooltip() -> DetailedTooltip:
	var new_tooltip := TooltipHandler.DETAILED_TOOLTIP.instantiate() as DetailedTooltip
	var data := new_tooltip.DetailedTooltipData.new()
	data.texture = item_sprite.texture
	data.title = item.name
	data.description = item.description
	new_tooltip.tooltip_data = data
	return new_tooltip


func _set_item(new_item: Item) -> void:
	item = new_item

	if new_item == null or not is_instance_valid(drag_and_drop):
		return

	item_sprite.set_texture(item.sprite_texture)
	item_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if item.sprite_texture:
		item_sprite.scale = Vector2.ONE * 32.0 / maxf(item.sprite_texture.get_width(), item.sprite_texture.get_height())


func _on_area_entered(area: Area2D) -> void:
	if _can_equip_unit(area):
		hovered_unit = area
	elif area is BenchItem and area != self and area.item_bench == item_bench and area._is_current_item():
		hovered_bench_item = area


func _on_area_exited(area: Area2D) -> void:
	if area == hovered_unit:
		hovered_unit = null
	elif area == hovered_bench_item:
		hovered_bench_item = null


func _on_drag_canceled(starting_position: Vector2) -> void:
	global_position = starting_position


func _on_dropped(starting_position: Vector2) -> void:
	if _drop_in_progress: return
	_drop_in_progress = true
	_drop_owned(starting_position)
	_drop_in_progress = false

func _drop_owned(starting_position: Vector2) -> void:
	# A drag callback may outlive its source cell or hovered combat actor.
	if ItemHandler.equipment_locked() or not _is_current_item():
		global_position = starting_position
		return
	# Resolve the actual release position, not last physics-frame overlap signals.
	var target = EQUIPMENT_DRAG.unit_at(item_bench.get_parent(), global_position)
	if _can_equip_unit(target):
		if equip_to_handler(target.item_handler):
			UISounds.play(&"equip")
			return

	# Finished equipment swaps positions; forging belongs to the blacksmith.
	if item_bench:
		if item_bench.has_method("resolve_drop"):
			if item_bench.commit_drop(self, item_bench.resolve_drop(global_position, self)):
				if global_position != starting_position: UISounds.play(&"unit_place")
				return
			global_position = starting_position
			return
		var drop_tile := item_bench.get_closest_empty_tile(get_global_mouse_position(), self)
		if drop_tile != Vector2i(-1, -1):
			_remove_from_grid()
			global_position = item_bench.get_global_from_tile(drop_tile)
			current_tile = drop_tile
			item_bench.unit_grid.add_unit(drop_tile, self)
			UISounds.play(&"unit_place")
			return

	# 4. 无效位置 → 回弹
	global_position = starting_position


func equip_to_handler(unit_handler: ItemHandler) -> bool:
	if not _is_current_item() or not is_instance_valid(unit_handler) or not _can_equip_unit(unit_handler.get_parent()): return false
	var was_blocked := unit_handler.is_blocking_signals()
	unit_handler.set_block_signals(true)
	var accepted := unit_handler.add_item(item)
	if accepted:
		hide()
		_remove_from_grid()
	unit_handler.set_block_signals(was_blocked)
	if accepted:
		unit_handler.items_changed.emit()
		queue_free()
	return accepted


func _is_current_item() -> bool:
	if not is_visible_in_tree() or is_queued_for_deletion() or not item:
		return false
	if not is_instance_valid(item_bench) or not item_bench.is_inside_tree() or item_bench.is_queued_for_deletion():
		return false
	if item_bench.get_parent().is_queued_for_deletion():
		return false
	var grid := item_bench.unit_grid
	return is_instance_valid(grid) and grid.is_inside_tree() and not grid.is_queued_for_deletion() and grid.units.get(current_tile) == self


func _can_equip_unit(unit) -> bool:
	if ItemHandler.equipment_locked():
		return false
	if not is_instance_valid(unit) or not (unit is Unit or unit is BattleUnit):
		return false
	if not unit.is_inside_tree() or unit.is_queued_for_deletion() or not unit.is_visible_in_tree():
		return false
	if not unit.stats or unit.stats.team != UnitStats.Team.PLAYER:
		return false
	if unit is Unit and not unit.is_in_group("units"):
		return false
	if unit is BattleUnit and (unit.is_dying or not unit.is_in_group("player_units")):
		return false
	if not is_instance_valid(item_bench) or not item_bench.is_inside_tree():
		return false
	var arena := item_bench.get_parent()
	if not arena.is_ancestor_of(unit):
		return false
	return unit.item_handler._is_managed_owner() and _registered_in_grid(arena, unit)


func _registered_in_grid(node: Node, unit: Node) -> bool:
	if not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	if node is UnitGrid and node.units.values().has(unit):
		return true
	for child in node.get_children():
		if _registered_in_grid(child, unit):
			return true
	return false


# 更新自身的物品显示（用于合成结果替换）
func _remove_from_grid() -> void:
	if is_instance_valid(item_bench) and current_tile != Vector2i(-1, -1) and item_bench.unit_grid.units.get(current_tile) == self:
		item_bench.unit_grid.remove_unit(current_tile)
		current_tile = Vector2i(-1, -1)


func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _is_current_item():
		return
	if event.is_action_pressed("tooltip"):
		if drag_and_drop.dragging:
			return
		var menu := ACTIONS.new()
		menu.bench_item = self
		menu.selected_item = item
		menu.popup_position = get_global_mouse_position()
		TooltipHandler.hide_equipment()
		get_tree().root.add_child(menu)
		get_viewport().set_input_as_handled()


func discard_owned_item() -> bool:
	if ItemHandler.equipment_locked() or not _is_current_item():
		return false
	_remove_from_grid()
	queue_free()
	return true
