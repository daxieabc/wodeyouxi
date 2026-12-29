extends CanvasLayer
## The source retains ownership until one validated drop commits. The proxy
## outlives the unit popup and cannot strand equipment on cancellation or save.
var source_handler: ItemHandler
var selected_item: Item
var storage: PlayArea
var arena: Node
var icon: TextureRect
var active := false
var _pointer := Vector2.ZERO
var _target_hint: Panel
var _hint_style: StyleBoxFlat

static func unit_at(owner_arena: Node, center: Vector2):
	# Hit testing and storage use world coordinates; mouse events use viewport coordinates.
	if not is_instance_valid(owner_arena): return null
	var closest: Area2D
	var distance := INF
	for grid_name in ["GameArea/BattleUnitGrid", "GameArea/ArenaUnitGrid", "Bench/BenchUnitGrid"]:
		var grid := owner_arena.get_node_or_null(grid_name) as UnitGrid
		if not grid: continue
		for candidate in grid.units.values():
			var unit := candidate as Area2D
			if not (unit is Unit or unit is BattleUnit): continue
			if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_visible_in_tree() or not unit.stats or unit.stats.team != UnitStats.Team.PLAYER: continue
			if not unit.item_handler._is_managed_owner(): continue
			var collider := unit.get_node("CollisionShape2D") as CollisionShape2D
			var shape := collider.shape as RectangleShape2D
			if not shape: continue
			var hit := Rect2(-shape.size / 2.0, shape.size).has_point(collider.to_local(center))
			var strip := unit.get_node_or_null("EquippedItems") as Control
			if not hit and is_instance_valid(strip) and strip.is_visible_in_tree():
				hit = Rect2(Vector2.ZERO, strip.size).has_point(strip.get_global_transform().affine_inverse() * center)
			if not hit: continue
			var next_distance := collider.global_position.distance_squared_to(center)
			if next_distance < distance:
				closest = unit
				distance = next_distance
	return closest

func begin(handler: ItemHandler, item: Item, at: Vector2) -> bool:
	if get_tree().paused or get_tree().get_first_node_in_group("dragging") or not is_instance_valid(handler) or not handler.can_manage_item(item): return false
	source_handler = handler
	selected_item = item
	storage = handler._resolve_bench()
	if not is_instance_valid(storage): return false
	arena = storage.get_parent()
	active = true
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().focus_exited.connect(cancel, CONNECT_ONE_SHOT)
	get_viewport().mouse_exited.connect(cancel, CONNECT_ONE_SHOT)
	add_to_group("dragging")
	add_to_group("equipment_drag")
	_target_hint = Panel.new()
	_target_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_style = StyleBoxFlat.new()
	_hint_style.draw_center = false
	_hint_style.set_border_width_all(2)
	_hint_style.set_corner_radius_all(8)
	_target_hint.add_theme_stylebox_override("panel", _hint_style)
	add_child(_target_hint)
	icon = TextureRect.new()
	icon.texture = item.sprite_texture
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2(36,36)
	add_child(icon)
	_pointer = at
	_sync()
	return true

func drag_center() -> Vector2:
	return _pointer

func world_drag_center() -> Vector2:
	return storage.get_canvas_transform().affine_inverse() * _pointer

func _sync() -> void:
	icon.position = drag_center() - icon.size / 2.0
	var center := world_drag_center()
	var target = unit_at(arena, center)
	var allowed := false
	_target_hint.hide()
	if target:
		allowed = target.item_handler != source_handler and target.item_handler.can_receive_item(selected_item)
		var collider: CollisionShape2D = target.get_node("CollisionShape2D")
		var shape := collider.shape as RectangleShape2D
		var rect := collider.get_global_transform_with_canvas() * Rect2(-shape.size / 2.0, shape.size)
		_target_hint.position = rect.position
		_target_hint.size = rect.size
		_hint_style.border_color = Color("81ad75") if allowed else Color("c78375")
		_target_hint.show()
	else:
		allowed = storage.resolve_drop(center).tile != Vector2i(-1, -1)
	icon.modulate = Color.WHITE if allowed else Color(1.0, 0.76, 0.71, 0.85)

func _process(_delta: float) -> void:
	if not active: return
	if not _valid_source() or get_tree().paused:
		cancel()
		return
	_sync()

func _valid_source() -> bool:
	return not get_tree().paused and is_instance_valid(arena) and arena.is_inside_tree() and not arena.is_queued_for_deletion() and is_instance_valid(storage) and storage.is_inside_tree() and not storage.is_queued_for_deletion() and storage.is_visible_in_tree() and is_instance_valid(source_handler) and source_handler.can_manage_item(selected_item)

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if not active: return
	if event is InputEventMouse:
		_pointer = event.position
	if event is InputEventMouseMotion:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			cancel()
		elif _valid_source():
			_sync()
	if event.is_action_pressed("cancel_drag") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		cancel()
	elif event.is_action_released("select"):
		get_viewport().set_input_as_handled()
		drop(drag_center())

func drop(center: Vector2) -> bool:
	if not active: return false
	_pointer = center
	var success := false
	var destination_page := -1
	if _valid_source():
		var world_center := world_drag_center()
		var target = unit_at(arena, world_center)
		if target:
			success = source_handler.transfer_item(selected_item, target.item_handler)
		else:
			var plan: Dictionary = storage.resolve_drop(world_center)
			if plan.tile != Vector2i(-1,-1):
				success = source_handler.unequip_item_to(selected_item, storage, plan.tile)
				if success: destination_page = storage.page_for_tile(plan.tile)
	_finish()
	UISounds.play(&"equip" if success else &"back")
	if success and destination_page >= 0 and is_instance_valid(storage): storage.set_page(destination_page)
	return success

func cancel() -> void:
	_finish()

func _finish() -> void:
	if not active: return
	active = false
	remove_from_group("dragging")
	remove_from_group("equipment_drag")
	if is_instance_valid(icon): icon.hide()
	if is_instance_valid(_target_hint): _target_hint.hide()
	queue_free()
