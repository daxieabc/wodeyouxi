extends Control
## Read-only prediction for a reserve animal replacing an occupied board cell.
const SPECIES := preload("res://data/roster/animal_species.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const ROW := 24

var _arena: Arena
var _incoming: Unit
var _outgoing: Unit
var _rows: Array[Dictionary] = []

func setup(arena: Arena) -> void:
	_arena = arena
	name = "DeploymentSwapPreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arena.arena_unit_grid.unit_grid_changed.connect(clear)
	GameLocale.language_changed.connect(clear.unbind(1))
	hide()

func clear() -> void:
	if not _incoming and not visible: return
	_incoming = null
	_outgoing = null
	_rows.clear()
	hide()

func present(incoming: Unit, outgoing: Unit, tile: Vector2i) -> void:
	if incoming == _incoming and outgoing == _outgoing: return
	clear()
	_incoming = incoming
	_outgoing = outgoing
	_rows = _changes(_arena.arena_unit_grid.get_all_units(), incoming, outgoing, PlayerStats.hero_id)
	if _rows.is_empty(): return
	var font := PIXELS.font_at(16)
	var width := 0.0
	for row: Dictionary in _rows:
		width = maxf(width, font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	size = Vector2(ceilf(width) + 46, ROW * _rows.size() + 10)
	# Keep native pixels on the UI layer and leave the highlighted cell unobscured.
	var board := _arena.game_area
	var bounds := board.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, Vector2(board.get_used_rect().size) * Arena.CELL_SIZE)
	var cell := board.get_canvas_transform() * (board.get_global_from_tile(tile) - Vector2(0, Arena.HALF_CELL_SIZE.y))
	var x := clampf(cell.x - size.x * 0.5, bounds.position.x + 4, bounds.end.x - size.x - 4)
	position = Vector2(x, cell.y - size.y - 18).round()
	show()
	queue_redraw()

static func _changes(board: Array[Unit], incoming: Unit, outgoing: Unit, hero: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var slot := board.find(outgoing)
	if slot < 0 or not Trait._eligible(incoming) or not Trait._eligible(outgoing): return rows
	# Replace the piece before counting distinct types. Another copy of the
	# outgoing animal may still fill the same species and leader requirements.
	var after := board.duplicate()
	after[slot] = incoming
	var affected := {}
	for unit: Unit in [outgoing, incoming]:
		var link := SPECIES.get_trait_for(unit.stats.get_unit_id())
		if link: affected[link] = true
	for link: Trait in affected:
		var old_level := link.get_level(link.get_unique_unit_count(board))
		var new_level := link.get_level(link.get_unique_unit_count(after))
		if old_level == new_level: continue
		var text := GameLocale.text(link.name) + "  "
		if GameLocale.uses_wide_layout():
			text += "%s %d → %d" % [GameLocale.text("等级"), old_level, new_level]
		else:
			text += "%s → %s" % [GameLocale.format("%d级", old_level), GameLocale.format("%d级", new_level)]
		rows.append({"text":text, "icon":link.icon, "gain":new_level > old_level})
	var before_count := _leader_count(hero, board)
	var after_count := _leader_count(hero, after)
	if before_count != after_count:
		var text := "%s → %d/%d" % [LINKS.progress(hero, before_count), after_count, LINKS.REQUIRED]
		rows.append({"text":text, "icon":PlayerStats.portrait, "gain":after_count > before_count})
	return rows

static func _leader_count(hero: String, units: Array[Unit]) -> int:
	var ids: Array[String] = []
	for unit: Unit in units:
		if Trait._eligible(unit) and unit.is_in_group("units"): ids.append(unit.stats.get_unit_id())
	return LINKS.count_deployed(hero, ids)

func _draw() -> void:
	var paper := STONE.sidebar_palette(_arena.chapter_index)
	draw_style_box(PIXELS.surface(paper.paper, paper.edge), Rect2(Vector2.ZERO, size))
	for i in _rows.size():
		var row := _rows[i]
		var top := 5 + i * ROW
		var ink := Color("226042") if row.gain else Color("963e30")
		if row.icon: draw_texture_rect(row.icon, Rect2(8, top + 1, 22, 22), false)
		draw_string(PIXELS.font_at(16), Vector2(36, top + 18), row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
