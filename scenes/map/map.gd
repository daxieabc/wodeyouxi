class_name Map
extends Node2D

const SCROLL_SPEED := 70.0
const BOSS_TOP := 200.0
const MAP_ROOM := preload("res://scenes/map/map_room.tscn")
const MAP_LINE := preload("res://scenes/map/map_line.tscn")
const CARTOGRAPHER := preload("res://scenes/map/map_cartographer_style.gd")
const EXPLORATION := preload("res://scenes/map/map_exploration.gd")

@onready var map_generator: MapGenerator = $MapGenerator
@onready var lines: Node2D = %Lines
@onready var rooms: Node2D = %Rooms
@onready var visuals: Node2D = $Visuals
@onready var camera_2d: Camera2D = $Camera2D
var map_data: Array[Array]
var floors_climbed: int
var last_room: Room
var camera_edge_y: float
var hud: MapHUD
var chapter_index := 0
var _last_clip_camera_y := INF
var _auto_camera_y := 0.0
var can_enter_rooms := true
var selected_room_type := -1
var exploration = EXPLORATION.new()
signal event_rewards_requested
signal annotations_changed
var route_ink: Control
var _hovered_room: MapRoom
var _scenery := preload("res://scenes/map/chapter_scenery.gd").new()

func _process(_delta: float) -> void:
	_refresh_map_visibility()

## Refresh map clipping before the first rendered frame after a scene handoff.
func refresh_guidance() -> void:
	if not is_node_ready() or not is_inside_tree() or is_queued_for_deletion(): return
	_refresh_map_visibility()

func _refresh_map_visibility() -> void:
	if not visible or _last_clip_camera_y == camera_2d.position.y:
		return
	_last_clip_camera_y = camera_2d.position.y
	camera_2d.force_update_scroll()
	exploration.update_transform(visuals)
	for room_node: MapRoom in rooms.get_children():
		var at := room_node.get_global_transform_with_canvas().origin
		var boss := room_node.room.type == Room.Type.BOSS
		var bottom := _room_bottom_limit(at.x) - (MapArt.icon_hit_radius(Room.Type.BOSS) if boss else 0.0)
		room_node.visible = at.y >= (BOSS_TOP if boss else 148.0) and at.y <= bottom
		room_node.input_pickable = room_node.visible
	if _hovered_room and not _hovered_room.visible:
		clear_room_hover()
	for route: Line2D in lines.get_children():
		route.queue_redraw()

func _room_bottom_limit(x: float) -> float:
	# The raised route strip overlaps only the right of the legend. Allow
	# for the flag on the side of a visited landmark as well as its base.
	var bottom := get_viewport_rect().size.y - 138.0
	if hud and hud.ink_note and x + 58.0 >= hud.ink_note.global_position.x:
		bottom = minf(bottom, hud.ink_note.global_position.y - 48.0)
	return bottom

func _ready() -> void:
	for backdrop_node: Control in $MapBackground.get_children():
		backdrop_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_fit_screen)
	# Keep the final boss near the upper half of the viewport, with its approach visible.
	camera_edge_y = MapGenerator.Y_DIST * (map_generator.floor_count() - 3)
	var backdrop := "res://assets/environments/scenes/map_forest.png"
	if ResourceLoader.exists(backdrop):
		$MapBackground/Background.texture = load(backdrop)
	exploration.attach($MapBackground/Background)
	_scenery.name = "PaintedScenery"
	$MapBackground/Background.add_child(_scenery)
	hud = MapHUD.new()
	add_child(hud)
	hud.ink_note.resized.connect(_reflow_route, CONNECT_DEFERRED)
	hud.menu_requested.connect(_open_menu)
	hud.event_rewards_requested.connect(func(): event_rewards_requested.emit())
	hud.type_filter_requested.connect(toggle_type_filter)
	var ink_layer := CanvasLayer.new()
	ink_layer.name = "RouteInkLayer"
	ink_layer.layer = 2
	add_child(ink_layer)
	route_ink = preload("res://scenes/map/map_route_ink.gd").new()
	route_ink.name = "RouteInk"
	ink_layer.add_child(route_ink)
	route_ink.configure(self)
	route_ink.changed.connect(func(): annotations_changed.emit())
	hud.ink_undo_button.pressed.connect(route_ink.undo)
	hud.ink_clear_button.pressed.connect(route_ink.clear_marks)
	set_chapter(chapter_index)
	_fit_screen()

func _fit_screen() -> void:
	# Camera offsets track the expanded viewport so screen coordinates do not
	# drift on wide/tall windows. Route ink remains in the graph's local space.
	camera_2d.offset = get_viewport_rect().size * 0.5
	_center_routes()
	_reflow_route()
	if is_instance_valid(route_ink): route_ink.queue_redraw()

func _reflow_route() -> void:
	# Preserve manual scrolling when the note is folded or the window changes.
	if is_equal_approx(camera_2d.position.y, _auto_camera_y):
		_frame_next_rooms()
	_last_clip_camera_y = INF

func _center_routes() -> void:
	var left := INF
	var right := -INF
	for map_room: MapRoom in rooms.get_children():
		left = minf(left, map_room.position.x)
		right = maxf(right, map_room.position.x)
	var center_x := (left + right) * 0.5 if rooms.get_child_count() > 0 else 0.0
	visuals.position.x = get_viewport_rect().size.x * 0.5 - center_x

func export_annotations() -> Dictionary:
	return route_ink.export_marks() if is_instance_valid(route_ink) else {}

func import_annotations(value: Dictionary) -> void:
	if is_instance_valid(route_ink): route_ink.import_marks(value)

func set_chapter(index: int) -> void:
	clear_type_filter()
	if chapter_index != clampi(index, 0, 2) and is_instance_valid(route_ink): route_ink.reset()
	chapter_index = clampi(index, 0, 2)
	_scenery.chapter = chapter_index
	exploration.set_chapter(chapter_index)
	if is_node_ready():
		map_generator.chapter_index = chapter_index
	if hud:
		hud.set_chapter(chapter_index)
		var backgrounds := ["map_forest", "map_desert", "map_graveyard"]
		var path := "res://assets/environments/scenes/%s.png" % backgrounds[chapter_index]
		if ResourceLoader.exists(path):
			$MapBackground/Background.texture = load(path)
		_update_routes()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("scroll_up"):
		camera_2d.position.y -= SCROLL_SPEED * GameSettings.values.map_scroll_speed
	elif event.is_action_pressed("scroll_down"):
		camera_2d.position.y += SCROLL_SPEED * GameSettings.values.map_scroll_speed
	camera_2d.position.y = clampf(camera_2d.position.y, -camera_edge_y, 0)

func generate_new_map() -> void:
	floors_climbed = 0
	last_room = null
	var map_seed: int = preload("res://custom_nodes/expedition_random.gd").rng("map:%d" % chapter_index).seed
	map_data = map_generator.generate_map(map_seed)
	preload("res://custom_nodes/adventure_event_runtime.gd").install_treasure_route(map_data, chapter_index)
	preload("res://custom_nodes/adventure_event_runtime.gd").install_scholar_route(map_data, chapter_index)
	create_map()

func enter_boss_portal() -> Room:
	if map_data.is_empty(): return null
	for room: Room in map_data[-1]:
		if room.type != Room.Type.BOSS: continue
		room.selected = true
		last_room = room
		floors_climbed = room.row + 1
		for map_room: MapRoom in rooms.get_children(): map_room.available = false
		_update_routes()
		hud.update_progress(floors_climbed)
		return room
	return null

func load_map(data: Array[Array], floors_completed: int, last_room_climbed: Room) -> void:
	floors_climbed = floors_completed
	map_data = data
	map_generator.repair_crossed_routes(map_data)
	last_room = last_room_climbed
	# Older saves had a boss node without a configured encounter.
	for floor_rooms: Array in map_data:
		for room: Room in floor_rooms:
			if room.type == Room.Type.BOSS and not room.battle_stats:
				room.battle_stats = load("res://data/battle_stats/battles/skull_boss_battle.tres") as BattleStats
	create_map()
	if floors_climbed > 0 and last_room:
		unlock_next_rooms()
	else:
		unlock_floor()

func create_map() -> void:
	clear_room_hover()
	clear_type_filter()
	if is_instance_valid(route_ink): route_ink.reset()
	_last_clip_camera_y = INF
	hud.set_map_shape(map_data)
	for holder: Node in [rooms, lines]:
		for child: Node in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
	for current_floor: Array in map_data:
		for room: Room in current_floor:
			if not room.next_rooms.is_empty() or room.type == Room.Type.BOSS:
				_spawn_room(room)
	# Center the complete route graph, including the irregular positions in old saves.
	_center_routes()
	visuals.position.y = 546
	# Saved maps may use an earlier spacing. Scroll limits follow their actual ink positions.
	var boss_y := _floor_position_y(map_data.size() - 1)
	camera_edge_y = maxf(0.0, 250.0 - visuals.position.y - boss_y)
	_frame_next_rooms()
	_update_routes()
	hud.update_progress(floors_climbed)

func unlock_floor(which_floor: int = floors_climbed) -> void:
	for map_room: MapRoom in rooms.get_children():
		map_room.available = can_enter_rooms and map_room.room.row == which_floor and not map_room.room.selected
	_update_routes()
	refresh_guidance()

func unlock_next_rooms() -> void:
	if not last_room:
		unlock_floor(0)
		return
	for map_room: MapRoom in rooms.get_children():
		map_room.available = can_enter_rooms and last_room.next_rooms.has(map_room.room) and not map_room.room.selected
	_update_routes()
	refresh_guidance()

func show_map() -> void:
	TooltipHandler.hide_status_toast()
	clear_type_filter()
	show()
	$MapBackground.show()
	hud.show()
	hud.update_stats()
	hud.update_progress(floors_climbed)
	camera_2d.enabled = true
	_frame_next_rooms()
	_last_clip_camera_y = INF
	refresh_guidance()

func hide_map() -> void:
	clear_room_hover()
	hide()
	$MapBackground.hide()
	hud.hide()
	camera_2d.enabled = false

func toggle_type_filter(type: int) -> void:
	if type == Room.Type.CAMPFIRE:
		type = Room.Type.TREASURE
	if not MapArt.NAMES.has(type):
		return
	selected_room_type = -1 if selected_room_type == type else type
	_apply_type_filter()

func clear_type_filter() -> void:
	selected_room_type = -1
	_apply_type_filter()

func _apply_type_filter() -> void:
	if is_instance_valid(rooms):
		for map_room: MapRoom in rooms.get_children():
			map_room.set_type_filter(selected_room_type)
	if hud:
		hud.set_type_filter(selected_room_type)

func _frame_next_rooms() -> void:
	if floors_climbed == 0 or map_data.is_empty():
		camera_2d.position.y = 0.0
		_auto_camera_y = 0.0
		return
	var next_y := _floor_position_y(mini(floors_climbed, map_data.size() - 1))
	if last_room and not last_room.next_rooms.is_empty():
		next_y = 0.0
		for next: Room in last_room.next_rooms:
			next_y += next.position.y
		next_y /= last_room.next_rooms.size()
	var final_approach := floors_climbed >= map_data.size() - 1
	var camera_y := visuals.position.y + next_y - 400.0
	# Frame the approach to the boss together with the camp and its preceding
	# stop. On earlier floors the latest stop is the bottom of the route.
	var oldest_row := floors_climbed - (2 if final_approach else 1)
	for node: MapRoom in rooms.get_children():
		if not node.room.selected or node.room.row < oldest_row: continue
		var point := visuals.position + node.position
		camera_y = maxf(camera_y, point.y - _room_bottom_limit(point.x) + 1.0)
	_auto_camera_y = clampf(camera_y, -camera_edge_y, 0.0)
	camera_2d.position.y = _auto_camera_y

func _floor_position_y(index: int) -> float:
	var sum := 0.0
	var count := 0
	for room: Room in map_data[index]:
		if not room.next_rooms.is_empty() or room.type == Room.Type.BOSS:
			sum += room.position.y
			count += 1
	return sum / maxi(count, 1)

func _spawn_room(room: Room) -> void:
	var map_room := MAP_ROOM.instantiate() as MapRoom
	rooms.add_child(map_room)
	map_room.room = room
	map_room.clicked.connect(_on_map_room_clicked)
	map_room.selected.connect(_on_map_room_selected)
	map_room.mouse_entered.connect(_hover_room.bind(map_room))
	map_room.mouse_exited.connect(clear_room_hover.bind(map_room))
	_connect_lines(room)

func _hover_room(node: MapRoom) -> void:
	if not node.is_visible_in_tree() or route_ink.is_drawing(): return
	if _hovered_room: _hovered_room.set_hovered(false)
	_hovered_room = node
	node.set_hovered(true)
	hud.show_room_info(node.room, node.get_global_transform_with_canvas().origin, node.elite_ahead.visible)
	_preview_routes(node.room if can_enter_rooms and node.available else null)

func clear_room_hover(node: MapRoom = null) -> void:
	if not _hovered_room or (node and _hovered_room != node): return
	_hovered_room.set_hovered(false)
	_hovered_room = null
	hud.hide_room_info()
	_preview_routes(null)

func _preview_routes(origin: Room) -> void:
	# A two-edge preview includes every exit of the hovered stop and of its children.
	for route: Line2D in lines.get_children():
		var source: Room = route.get_meta("from_room")
		route.preview = origin != null and not route.traversed and (source == origin or source in origin.next_rooms)

func _connect_lines(room: Room) -> void:
	for next: Room in room.next_rooms:
		var route = MAP_LINE.instantiate()
		route.set_route(room.position, next.position, room.row * 31 + room.column * 7 + next.column * 17)
		route.set_meta("from_room", room)
		route.set_meta("to_room", next)
		lines.add_child(route)

func _update_routes() -> void:
	clear_room_hover()
	var colors := CARTOGRAPHER.palette(chapter_index)
	var warn_at_fork := PlayerStats.difficulty_level >= 3 and last_room != null and last_room.next_rooms.size() > 1
	for map_room: MapRoom in rooms.get_children():
		map_room.is_current = map_room.room == last_room
		map_room.set_elite_warning(warn_at_fork and map_room.available and _elite_ahead(map_room.room))
	for route: Line2D in lines.get_children():
		var from_room: Room = route.get_meta("from_room")
		var to_room: Room = route.get_meta("to_room")
		if from_room.selected and to_room.selected:
			route.traversed = true
			route.default_color = colors.ink
			route.width = 4.0
		elif from_room == last_room:
			route.traversed = false
			route.default_color = colors.dark
			route.width = 4.0
		else:
			route.traversed = false
			route.default_color = colors.muted
			if last_room and from_room.row <= last_room.row:
				route.default_color.a = 0.50
			route.width = 4.0
		route.queue_redraw()
	exploration.rebuild(map_data)
	camera_2d.force_update_scroll()
	exploration.update_transform(visuals)

func _elite_ahead(room: Room) -> bool:
	# Check the first battle *after* this choice, even across intermediate supply stops.
	# A single ordinary exit means an elite is still avoidable.
	if room.next_rooms.is_empty(): return false
	for next: Room in room.next_rooms:
		if next.type == Room.Type.ELITE: continue
		if next.type in [Room.Type.MONSTER, Room.Type.BOSS] or not _elite_ahead(next): return false
	return true

func _on_map_room_clicked(_room: Room) -> void:
	UISounds.play(&"route")
	# Block every old location immediately, including a double click during scene handoff.
	for map_room: MapRoom in rooms.get_children():
		map_room.available = false

func _on_map_room_selected(room: Room) -> void:
	if not can_enter_rooms: return
	last_room = room
	floors_climbed = room.row + 1
	_update_routes()
	hud.update_progress(floors_climbed)
	Events.map_exited.emit(room)

func _open_menu() -> void:
	var run := get_parent()
	if run.has_node("PauseMenu"):
		run.get_node("PauseMenu")._pause()
