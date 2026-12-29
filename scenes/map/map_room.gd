class_name MapRoom
extends Area2D

signal clicked(room: Room)
signal selected(room: Room)

const TRAIL_FLAG := preload("res://assets/ui/map_icons/trail_flag.svg")
const CURRENT_FLAG := preload("res://assets/ui/map_icons/trail_current.svg")
const ROOM_ART := preload("res://scenes/map/room_art.gd")

@onready var sprite_2d: Sprite2D = $Visuals/Sprite2D
@onready var reachable_light: Sprite2D = $ReachableLight
@onready var visuals: Node2D = $Visuals
@onready var visit_marker: Sprite2D = $VisitMarker
@onready var elite_ahead: Sprite2D = $EliteAhead
@onready var hit_shape: CollisionShape2D = $CollisionShape2D
var available := false : set = set_available
var room: Room : set = set_room
var is_current := false : set = set_current
var _hovered := false
var _warn_elite := false
var _selecting := false
var filter_active := false
var filter_match := false

func set_type_filter(type: int) -> void:
	filter_active = type >= 0
	filter_match = room != null and (room.type == type or (type == Room.Type.TREASURE and room.type == Room.Type.CAMPFIRE))
	_refresh()

func _ready() -> void:
	hit_shape.shape = hit_shape.shape.duplicate()
	_refresh()

func set_available(value: bool) -> void:
	available = value
	if available and room and room.type in [Room.Type.MONSTER,Room.Type.ELITE,Room.Type.BOSS]:
		preload("res://data/campaign/chapter_data.gd").preview_room_encounter(room)
	if available and room:
		ROOM_ART.request(room)
	_refresh()

func set_current(value: bool) -> void:
	is_current = value
	_refresh()

func set_room(value: Room) -> void:
	room = value
	position = room.position
	_refresh()

func _refresh() -> void:
	if not is_node_ready() or not room:
		return
	var display_type := Room.Type.ELITE if int(room.event_state.get("treasure_bonus", 0)) > 0 else room.type
	sprite_2d.texture = MapArt.landmark(display_type, room.chapter_index)
	var bounds := Vector2.ZERO
	if sprite_2d.texture:
		var limit := Vector2(96, 70) if room.type == Room.Type.BOSS else Vector2(78, 60)
		bounds = MapArt.landmark_draw_size(sprite_2d.texture, limit)
		sprite_2d.scale = bounds / sprite_2d.texture.get_size()
	hit_shape.shape.size = Vector2(124, 132) if room.type == Room.Type.BOSS else Vector2(78, 94)
	hit_shape.position = Vector2.ZERO if room.type == Room.Type.BOSS else Vector2(0, 10)
	# History remains a readable landmark; the flag sits beside it instead of
	# covering it with a completed-node mask. Only the latest stop gets amber.
	visit_marker.texture = CURRENT_FLAG if is_current else TRAIL_FLAG
	visit_marker.visible = room.selected
	visit_marker.position = Vector2(bounds.x * 0.5 - 2, bounds.y * 0.40)
	_refresh_tint()

func _refresh_tint() -> void:
	if not is_node_ready() or not room:
		return
	var reachable := available and not room.selected
	var filtered_out := filter_active and not filter_match
	reachable_light.visible = reachable and not filtered_out
	elite_ahead.visible = reachable_light.visible and _warn_elite
	reachable_light.modulate.a = 1.0 if _hovered else 0.81
	if filtered_out:
		visuals.modulate = Color(0.78, 0.83, 0.78, 0.45)
	elif reachable:
		visuals.modulate = Color(1.34, 1.28, 1.17) if _hovered else Color(1.20, 1.16, 1.09)
	elif is_current:
		visuals.modulate = Color(1.08, 1.06, 1.02)
	elif filter_active:
		visuals.modulate = Color.WHITE
	else:
		visuals.modulate = Color("ccd0be") if room.selected else Color(0.86, 0.90, 0.85, 0.86)

func show_selected() -> void:
	_refresh()

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not available or _selecting or not event.is_action_pressed("select"):
		return
	_selecting = true
	room.selected = true
	clicked.emit(room)
	_refresh()
	selected.emit(room)
	get_viewport().set_input_as_handled()

func set_hovered(value: bool) -> void:
	_hovered = value
	_refresh_tint()

func set_elite_warning(value: bool) -> void:
	_warn_elite = value
	_refresh_tint()
