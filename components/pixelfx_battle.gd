extends Sprite2D
## Short baked PixelFX clips. Combat code supplies confirmed timings and positions.

const GROUP := &"adapted_pixelfx"
const MANIFEST := "res://assets/effects/pixelfx_adapted/manifest.json"
const MAX_ON_BOARD := 24
const MAX_SPAN := 224.0
const DEPTH := -4
const CONTACT_CLIPS := ["hit", "paw", "thump", "block"]
const MAX_CONTACT_SPAN := 42.0
const CONTACT_SPEED_LIMIT := 1.5
static var _entries: Dictionary = {}
static var _frames: Dictionary = {}

var effect_id := ""
var elapsed := 0.0
var span := 0.0
var _clip: SpriteFrames
var _fps := 1.0
var _count := 0
var _frame := -1
var _reduced := false
var _contact := false
var _first_draw := -1


static func play(context: Node, id: String, world_position: Vector2, painted_width: float, angle := 0.0, contact := false) -> Node2D:
	if not is_instance_valid(context) or not context.is_inside_tree() or not world_position.is_finite():
		return null
	var parent := context
	while parent and not parent.has_node("BattleHandler"):
		parent = parent.get_parent()
	if not parent:
		return null
	var board := parent.get_node_or_null("GameArea") as Node2D
	if not board or not parent.get_node("BattleHandler").game_state.is_battling():
		return null
	return _spawn(board, id, world_position, painted_width, angle, contact)


static func at_feet(actor: Node2D) -> Vector2:
	var skin = actor.get_node_or_null("Skin")
	if skin:
		var visible: Rect2 = skin.get_visible_body_rect()
		return skin.global_position + Vector2(visible.get_center().x, visible.end.y - 1.0)
	return actor.global_position


static func _entry(id: String) -> Dictionary:
	if _entries.is_empty() and FileAccess.file_exists(MANIFEST):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if data is Dictionary:
			_entries = data.get("effects", {})
	return _entries.get(id, {})


static func _spawn(board: Node2D, id: String, world_position: Vector2, painted_width: float, angle: float, contact: bool) -> Node2D:
	var entry := _entry(id)
	if entry.is_empty() or not is_finite(painted_width) or painted_width < 4.0 or painted_width > MAX_SPAN or not is_finite(angle):
		return null
	var existing := 0
	for node in board.get_tree().get_nodes_in_group(GROUP):
		if node.get_parent() == board and not node.is_queued_for_deletion():
			existing += 1
	if existing >= MAX_ON_BOARD:
		return null
	var path: String = entry.get("resource", "")
	if not _frames.has(path):
		if not ResourceLoader.exists(path):
			return null
		_frames[path] = load(path)
	var clip := _frames[path] as SpriteFrames
	if not clip or not clip.has_animation(&"default"):
		return null
	var count := clip.get_frame_count(&"default")
	var fps := clip.get_animation_speed(&"default")
	if count < 1 or fps <= 0.0:
		return null
	var settings := board.get_tree().root.get_node_or_null("GameSettings")
	var reduced := bool(settings.values.get("reduce_motion", false)) if settings else false
	var effect = new()
	effect.effect_id = id
	effect.name = "PixelFx_" + id
	effect.span = painted_width
	effect._clip = clip
	effect._fps = fps
	effect._count = count
	effect._reduced = reduced
	effect.z_as_relative = false
	effect.z_index = DEPTH
	if contact and id in CONTACT_CLIPS and painted_width <= MAX_CONTACT_SPAN:
		# New board children at z=0 draw after BattleUnitGrid and below bars (1).
		effect.z_index = 0
		effect._contact = true
		effect._first_draw = Engine.get_frames_drawn()
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect.scale = Vector2.ONE * painted_width / maxf(1.0, float(entry.get("painted_span", 1.0)))
	effect.position = board.to_local(world_position).round()
	effect.rotation = wrapf(angle, -PI, PI)
	var origin: Array = entry.get("origin", [])
	if origin.size() == 2:
		var frame_size := clip.get_frame_texture(&"default", 0).get_size()
		effect.offset = frame_size * 0.5 - Vector2(float(origin[0]), float(origin[1]))
	if effect._contact and id == "paw":
		# The first stroke starts 16 texels behind the atlas pivot. Let the
		# next two strokes sweep into the target instead of across the cat.
		effect.offset += Vector2(14, -2)
	effect._show_at(0.0)
	board.add_child(effect)
	return effect


func _ready() -> void:
	add_to_group(GROUP)


func _process(delta: float) -> void:
	if _contact:
		# A physics collision can spawn the spark before this same frame's
		# idle pass. Let the launch texture reach the screen before advancing.
		if _first_draw >= 0 and _first_draw == Engine.get_frames_drawn():
			_first_draw = -1
			return
		# Protect the bright opening frames at accelerated battle speeds.
		# Keep the simulation, telegraphs and skill effects on their own clocks.
		delta /= maxf(1.0, Engine.time_scale / CONTACT_SPEED_LIMIT)
	_show_at(elapsed + delta)


func _show_at(age: float) -> void:
	elapsed = age
	var duration := _count / _fps
	if elapsed >= (minf(duration, 0.24) if _reduced else duration):
		queue_free()
		return
	var frame := 0 if _reduced else mini(_count - 1, floori(elapsed * _fps))
	if frame != _frame:
		_frame = frame
		texture = _clip.get_frame_texture(&"default", frame)
