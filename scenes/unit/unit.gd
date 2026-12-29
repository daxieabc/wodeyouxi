class_name Unit
extends Area2D

const SKIN_OFFSET := Vector2(32, 32)
# In a 64 px cell the flat stone surface is centered at y=28. The lip
# below the surface carries the stars. Gear stays on the right edge.
const RESERVE_FACE_Y := 28.0
const RESERVE_FEET_Y := 41.0

@export var stats: UnitStats : set = _set_stats

@onready var skin: UnitSprite = $Visuals/Skin
@onready var tier_icon: TierIcon = $TierIcon
@onready var drag_and_drop: DragAndDrop = $DragAndDrop
@onready var item_handler: ItemHandler = $ItemHandler
@onready var animations: UnitAnimations = $UnitAnimations

var is_hovered := false
var _grid_visual_offset := Vector2.ZERO
var _grid_visual_floor := -1.0


func _ready() -> void:
	_set_stats(stats)
	drag_and_drop.drag_started.connect(_on_drag_started)
	drag_and_drop.drag_canceled.connect(_on_drag_canceled)


func _set_stats(value: UnitStats) -> void:
	if stats and stats.changed.is_connected(_refresh_visual_position):
		stats.changed.disconnect(_refresh_visual_position)
	stats = value
	if value == null or not is_instance_valid(tier_icon):
		return
	
	stats = value.duplicate()
	skin.center_in_cell = true
	# Match the space for the short rank icon above with equal space below.
	var margin := TierIcon.SHORT_STAR_PIXELS.size() + 2.0
	skin.deployment_height_limit = Arena.CELL_SIZE.y * stats.footprint.y - 2.0 * margin if stats.team == UnitStats.Team.PLAYER else 0.0
	skin.configure(stats)
	var body := RectangleShape2D.new()
	body.size = Vector2.ONE * clampf(stats.get_body_extent(), 40.0, 60.0) + Vector2(stats.footprint - Vector2i.ONE) * Arena.CELL_SIZE
	$CollisionShape2D.shape = body
	skin.face_direction(Vector2.UP if stats.team == UnitStats.Team.PLAYER else Vector2.DOWN)
	tier_icon.stats = stats
	stats.changed.connect(_refresh_visual_position)
	_refresh_visual_position()


func set_grid_visual_offset(value: Vector2, floor_y := -1.0) -> void:
	_grid_visual_offset = value
	_grid_visual_floor = floor_y
	_refresh_visual_position()


func _refresh_visual_position() -> void:
	if not is_instance_valid(skin) or stats == null: return
	var reserve := _grid_visual_floor >= 0.0
	skin.set_on_reserve(reserve)
	var center := SKIN_OFFSET + Vector2(stats.footprint - Vector2i.ONE) * Arena.HALF_CELL_SIZE + _grid_visual_offset
	queue_redraw()
	if reserve:
		# Center the projected footprint, with hind paws on the near half.
		var body := skin.rest_body_rect
		var feet := minf(RESERVE_FEET_Y, RESERVE_FACE_Y + body.size.y * 0.35)
		skin.position = Vector2(center.x, roundf(feet - body.end.y))
		$CollisionShape2D.position = Vector2(center.x, RESERVE_FACE_Y)
		tier_icon.compact = false
		tier_icon.position = Vector2(center.x - tier_icon.size.x * 0.5, _grid_visual_floor - tier_icon.size.y + 2.0)
		return
	$CollisionShape2D.position = center
	skin.position = center
	# Fit the rank above the animal without moving it off its picking target.
	var headroom := roundf(center.y + skin.rest_body_rect.position.y)
	tier_icon.compact = headroom < tier_icon.size.y + 1.0
	var badge_height := float(TierIcon.SHORT_STAR_PIXELS.size()) if tier_icon.compact else tier_icon.size.y
	tier_icon.position = Vector2(center.x - tier_icon.size.x * 0.5, maxf(1.0, headroom - badge_height - 2.0)).round()


func _draw() -> void:
	if _grid_visual_floor < 0.0 or not is_instance_valid(skin): return
	var half_width := clampf(roundf(skin.rest_body_rect.size.x * 0.48), 8.0, 18.0)
	var at := Vector2(skin.position.x, RESERVE_FACE_Y + 4.0)
	var shade := Color("362f2533")
	for band in [[4, -7, 2], [1, -5, 2], [0, -3, 7], [2, 4, 2], [5, 6, 2]]:
		var width := half_width - float(band[0])
		draw_rect(Rect2(at.x - width, at.y + band[1], 2.0 * width, band[2]), shade)


func reset_after_dragging(starting_position: Vector2) -> void:
	global_position = starting_position


func _on_drag_started() -> void:
	WorldSounds.personality(stats)
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()


func _on_drag_canceled(starting_position: Vector2) -> void:
	reset_after_dragging(starting_position)


func _on_mouse_entered() -> void:
	if drag_and_drop.dragging:
		return
	
	is_hovered = true
	z_index = 1


func _on_mouse_exited() -> void:
	if drag_and_drop.dragging:
		return
	
	is_hovered = false
	z_index = 0
