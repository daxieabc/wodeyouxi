extends Node2D
## Draw battle-clock telegraphs under the pieces.

const NATURE := preload("res://components/enemy_warning_nature.gd")
const MAGIC := preload("res://components/enemy_warning_magic.gd")
const LIMIT := 96
const FADE_SECONDS := .32
const TERRAIN_MARK_DEPTH := -6
const METER_DEPTH := 24
const NATURE_SHAPES := {
	"volley": "zone", "death_burst": "zone", "王杖重击": "zone", "骨刺爆发": "zone",
	"pull": "lane", "吞沙引潮": "cone", "sunder": "target", "slow": "target",
	"blight": "target", "rally": "target", "damage_boost": "target", "通缉令": "target",
	"孢子盛放": "target", "疫种播撒": "target", "疫种蔓延": "zone",
}
const MAGIC_SHAPES := {
	"seal": "target", "drain": "target", "siphon": "target", "mend": "target",
	"ward": "target", "soul_link": "target", "blink": "gate", "summon": "summon",
	"沙棺封葬": "target", "黄沙归葬": "target", "疫冕汲取": "target", "镇魂钟鸣": "target",
	"余音回荡": "target", "禁狱复写": "target", "王陵裁决": "lane",
}

var source: Node
var marks: Array[Dictionary] = []
var tails: Array[Dictionary] = []
var _meter_layer: Node2D
var _board_clip: Control
var _ground_layer: Node2D
var _dimmed_gear := {}


func _ready() -> void:
	z_as_relative = false
	z_index = TERRAIN_MARK_DEPTH
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Clip only ground footprints. The interrupt bar and unit-attached signs
	# remain free to extend above a piece, even on the top row.
	var board = load("res://scenes/arena/battlefield_layout.gd")
	_board_clip = Control.new()
	_board_clip.name = "BoardClip"
	_board_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_clip.size = board.CELL_SIZE * Vector2(board.COLUMNS, board.ROWS)
	add_child(_board_clip)
	_ground_layer = Node2D.new()
	_ground_layer.name = "GroundWarnings"
	_ground_layer.draw.connect(_draw_marks.bind(_ground_layer, true))
	_board_clip.add_child(_ground_layer)
	_meter_layer = Node2D.new()
	_meter_layer.name = "EnemyInterruptMeter"
	_meter_layer.z_as_relative = false
	_meter_layer.z_index = METER_DEPTH
	_meter_layer.draw.connect(_draw_meter_layer)
	add_child(_meter_layer)


func follow(counter: Node) -> void:
	name = "EnemySkillMarks"
	source = counter
	# The handler owns GameArea before the combat service is prepared.
	var handler := counter.get_parent()
	var area := handler.get("game_area") as Node2D if handler else null
	if area: _clip_to_board(area.global_position)


func _clip_to_board(board_origin: Vector2) -> void:
	# The camera zooms the same world-space rectangle as the tile layer.
	_board_clip.position = to_local(board_origin)
	_board_clip.clip_contents = true


# A caster's theme matters for seals. The fungal variant is a local flower
# ring, while the other casters use a lunar seal on exactly the same target.
static func painter_for(kind: String, shape: String, fungal := false) -> Script:
	if fungal:
		return NATURE if kind == "seal" and shape == "target" else null
	if NATURE_SHAPES.get(kind) == shape or (kind == "疫种播撒" and shape == "zone"):
		return NATURE
	if MAGIC_SHAPES.get(kind) == shape:
		return MAGIC
	return null


func _process(_delta: float) -> void:
	if not is_instance_valid(source):
		_restore_gear()
		return
	var was_visible := not marks.is_empty() or not tails.is_empty()
	marks = collect(source)
	tails = _collect_tails(source)
	if not marks.is_empty() or not _dimmed_gear.is_empty():
		_check_cone_edges()
	if was_visible or not marks.is_empty() or not tails.is_empty():
		_redraw_marks()


func _exit_tree() -> void:
	_restore_gear()


func _restore_gear(keep := {}) -> void:
	for id in _dimmed_gear.keys():
		if keep.has(id): continue
		var previous: Dictionary = _dimmed_gear[id]
		var strip := previous.node.get_ref() as Control
		if is_instance_valid(strip): strip.modulate.a = previous.alpha
		_dimmed_gear.erase(id)


func _check_cone_edges() -> void:
	# Preserve the equipment and its interaction. Only soften the strip where
	# it obscures the actual outline of a live warning, never its fading tail.
	var keep := {}
	for row in marks:
		if row.shape != "cone": continue
		for actor in get_tree().get_nodes_in_group("player_units"):
			if not actor is BattleUnit or actor.is_dying: continue
			var strip := actor.get_node_or_null("EquippedItems") as Control
			if not strip or not strip.is_visible_in_tree(): continue
			if not _touches_sector_edge(row, strip.get_global_rect().grow(2)): continue
			var id := strip.get_instance_id()
			keep[id] = true
			if not _dimmed_gear.has(id):
				_dimmed_gear[id] = {"node": weakref(strip), "alpha": strip.modulate.a}
				strip.modulate.a *= .22
	if not _dimmed_gear.is_empty(): _restore_gear(keep)


static func _touches_sector_edge(row: Dictionary, rect: Rect2) -> bool:
	var origin: Vector2 = row.a
	var aim := origin.direction_to(row.b)
	var half := float(row.angle) * .5
	var offset := rect.get_center() - origin
	for angle: float in [-half, half]:
		var edge := aim.rotated(angle) * float(row.radius)
		# Separating axes of an axis-aligned strip and a finite segment.
		if not rect.intersects(Rect2(origin, edge).abs(), true): continue
		if absf(edge.cross(offset)) <= edge.orthogonal().abs().dot(rect.size) * .5:
			return true
	return absf(aim.angle_to(offset)) <= half and absf(offset.length() - row.radius) <= rect.size.length() * .5


func _redraw_marks() -> void:
	queue_redraw()
	if is_instance_valid(_ground_layer):
		_ground_layer.queue_redraw()
	if is_instance_valid(_meter_layer):
		_meter_layer.queue_redraw()


func _draw() -> void:
	_draw_marks(self, false)


static func _is_ground(row: Dictionary) -> bool:
	return row.shape in ["cone", "zone", "lane"]


func _draw_marks(canvas: Node2D, ground: bool) -> void:
	var settings := get_node_or_null("/root/GameSettings")
	var reduced := bool(settings.values.get("reduce_motion", false)) if settings else false
	if not reduced:
		for row in tails:
			if _is_ground(row) == ground:
				_draw_world_mark(canvas, row, false)
	for row in marks:
		if row.shape != "meter" and _is_ground(row) == ground:
			_draw_world_mark(canvas, row, reduced)


func _draw_meter_layer() -> void:
	for row in marks:
		if row.shape == "meter":
			_draw_world_mark(_meter_layer, row, false)


static func _draw_world_mark(canvas: Node2D, row: Dictionary, reduced: bool) -> void:
	var local := row.duplicate()
	local.a = canvas.to_local(row.a)
	local.b = canvas.to_local(row.b)
	if reduced:
		# Keep a legible mature silhouette with a small final tightening.
		local.progress = .65 + .23 * float(row.progress)
	draw_mark(canvas, local)


static func make_mark(kind: String, shape: String, origin: Vector2, target: Vector2,
		radius: float, angle := 0.0, progress := 0.0, inner := 0.0) -> Dictionary:
	return {"kind": kind, "shape": shape, "a": origin, "b": target, "radius": radius,
		"angle": angle, "progress": progress, "inner": inner}


static func _supported(kind: String, shape: String, fungal: bool) -> bool:
	if shape == "meter":
		return kind == "吞沙引潮" and not fungal
	return painter_for(kind, shape, fungal) != null


static func collect(counter: Node) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not is_instance_valid(counter) or not counter.active:
		return rows
	for row: Dictionary in counter.skill_fx_marks():
		if _supported(row.kind, row.shape, row.get("fungal", false)):
			rows.append(row)
		if rows.size() >= LIMIT:
			break
	return rows


static func _collect_tails(counter: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if is_instance_valid(counter) and counter.active and counter.has_method("skill_fx_tails"):
		result.assign(counter.skill_fx_tails())
	return result


static func draw_mark(canvas: CanvasItem, row: Dictionary) -> void:
	if row.shape == "meter":
		_draw_interrupt_meter(canvas, row)
		return
	var painter := painter_for(row.kind, row.shape, row.get("fungal", false))
	if painter:
		painter.paint(canvas, row, float(row.get("release_age", -1.0)))


static func _draw_interrupt_meter(canvas: CanvasItem, row: Dictionary) -> void:
	var half_width := minf(row.radius, 26.0)
	var track := Rect2(row.b - Vector2(half_width, 3), Vector2(half_width * 2.0, 6))
	canvas.draw_rect(track.grow(1), Color("573b31"))
	canvas.draw_rect(track, Color("675847"))
	var filled := roundf(track.size.x * clampf(row.progress, 0.0, 1.0))
	if filled > 0.0:
		canvas.draw_rect(Rect2(track.position, Vector2(filled, 6)), Color("dd8549"))
		canvas.draw_rect(Rect2(track.position, Vector2(filled, 2)), Color("ffda92"))

