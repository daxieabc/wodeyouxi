extends SceneTree
## Headless regression against the campaign Map scene. No campaign save is loaded.

var failures := 0
var map

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok: failures += 1

func _room(row: int, column: int, type: int, exits: Array = []):
	var room = load("res://data/room/room.gd").new()
	room.row = row
	room.column = column
	room.type = type
	room.position = Vector2(column * 100, -row * 146)
	room.next_rooms.assign(exits)
	return room

func _spot(room):
	for node in map.rooms.get_children():
		if node.room == room: return node

func _preview() -> Array:
	var edges := []
	for route in map.lines.get_children():
		if route.preview:
			edges.append([route.get_meta("from_room"), route.get_meta("to_room")])
	return edges

func _run() -> void:
	var kinds = load("res://data/room/room.gd").Type
	var end = _room(5, 3, kinds.BOSS)
	var inn = _room(4, 1, kinds.SHOP, [end])
	var elite = _room(4, 3, kinds.ELITE, [end])
	var camp = _room(4, 5, kinds.TREASURE, [end])
	var direct = _room(3, 1, kinds.ELITE, [inn])
	var event = _room(3, 3, kinds.EVENT, [elite])
	var normal = _room(3, 5, kinds.MONSTER, [camp])
	var risk = _room(2, 2, kinds.MONSTER, [direct, event])
	var safe = _room(2, 4, kinds.MONSTER, [event, normal])
	var fork = _room(1, 3, kinds.EVENT, [risk, safe])
	var start = _room(0, 3, kinds.MONSTER, [fork])
	start.selected = true
	fork.selected = true
	var graph: Array[Array] = [[start], [fork], [risk, safe], [direct, event, normal], [inn, elite, camp], [end]]
	root.get_node("PlayerStats").difficulty_level = 5
	map = load("res://scenes/map/map.tscn").instantiate()
	root.add_child(map)
	map.load_map(graph, 2, fork)
	map.show_map()
	await process_frame
	var left = _spot(risk)
	var right = _spot(safe)
	var trail = map.lines.get_child(0)
	var ink: Color = trail.default_color
	_check(left.elite_ahead.visible and not right.elite_ahead.visible, "only unavoidable elite exits are marked, including via event")
	_check(not map._elite_ahead(inn), "boss is not an elite")
	left.mouse_entered.emit()
	_check(map.hud.elite_notice.visible, "shield is explained without revealing the hidden encounter")
	_check(_preview() == [[risk, direct], [risk, event], [direct, inn], [event, elite]], "two steps only, including all branches")
	_check(trail.traversed and trail.default_color == ink and _spot(fork).visit_marker.visible, "history and current flag intact")
	_check(left.reachable_light.visible and right.reachable_light.visible and not map.hud.room_info.visible, "reachable lights intact, no future encounter card")
	right.mouse_entered.emit()
	left.mouse_exited.emit()
	_check(not map.hud.elite_notice.visible, "safe route clears the elite explanation")
	_check(_preview() == [[safe, event], [safe, normal], [event, elite], [normal, camp]], "late exit preserves new branch")
	right.mouse_exited.emit()
	_check(_preview().is_empty(), "mouse exit clears preview")
	_spot(direct).mouse_entered.emit()
	_check(_preview().is_empty(), "locked room has no preview")
	left.mouse_entered.emit()
	map.hud.ink_pen.button_pressed = true
	right.mouse_entered.emit()
	_check(_preview().is_empty() and left.reachable_light.modulate == right.reachable_light.modulate, "pen clears and blocks hover")
	map.hud.ink_pen.button_pressed = false
	left.mouse_entered.emit()
	map.hide_map()
	_check(_preview().is_empty(), "hiding map clears hover")
	map.show_map()
	map.can_enter_rooms = false
	map.unlock_next_rooms()
	left.mouse_entered.emit()
	_check(_preview().is_empty() and not left.elite_ahead.visible, "no selection aids while viewing map from battle")
	map.can_enter_rooms = true
	root.get_node("PlayerStats").difficulty_level = 2
	map.unlock_next_rooms()
	left.mouse_entered.emit()
	_check(not left.elite_ahead.visible and _preview().size() == 4, "route preview on lower difficulties")
	var click := InputEventAction.new()
	click.action = &"select"
	click.pressed = true
	left._on_input_event(root, click, 0)
	_check(_preview().is_empty() and map.last_room == risk and left.visit_marker.visible, "selection clears preview and advances history")
	_check(map.exploration.links.size() == 2 and map.export_annotations().is_empty(), "preview leaves only genuine history, no pen strokes")
	map.queue_free()
	await process_frame
	quit(failures)
