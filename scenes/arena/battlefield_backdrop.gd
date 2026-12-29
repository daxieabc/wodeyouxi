extends Node2D
## Illustrated ground replaces only tile rendering; deployment and navigation keep their grids.

const FRAME_RIM := 13.0
const SCENES := preload("res://scenes/map/room_art.gd").GROUNDS
const WARMUP := preload("res://scenes/ui/transition_assets.gd")
const SURFACES := preload("res://assets/ui/pixel/storybook_surfaces.png")
const BOARD_PALETTES := [
	{"shade": Color("71938b73"), "seam": Color("304e45")},
	{"shade": Color("96706469"), "seam": Color("694332")},
	{"shade": Color("46597977"), "seam": Color("2f3851")},
]
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const REFINED := preload("res://scenes/arena/battle_stone_refinement_art.gd")
const LAYOUT := preload("res://scenes/arena/battlefield_layout.gd")
const FOREST_STONE := preload("res://scenes/arena/forest_stone_art.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const FOREST_PEDESTALS := [
	preload("res://assets/ui/battle_stone/forest_reserve_pedestal.png"),
	preload("res://assets/ui/battle_stone/forest_reserve_pedestal_clipped.png"),
	preload("res://assets/ui/battle_stone/forest_reserve_pedestal_weathered.png"),
]
const FOREST_VARIANT_ORDER := [0, 1, 0, 2, 1, 0, 2, 0, 1, 2]

var game_state: GameState = load("res://data/game_state/game_state.tres")
var chapter_index := 0
var _painting := TextureRect.new()
var _scenery := preload("res://scenes/map/chapter_scenery.gd").new()
var background_texture: Texture2D:
	get: return _painting.texture
	set(value): _painting.texture = value
var stone_texture: AtlasTexture
var board_rect := Rect2(384, 192, 512, 384)
var _forest_bench: Node2D
var bench_origin := Vector2(320, 640):
	set(at):
		bench_origin = at
		if is_instance_valid(_forest_bench):
			_forest_bench.position = at
var deployment_grid_visible: bool:
	get: return game_state.current_phase == GameState.Phase.PREPARATION


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Always remain behind world units, dropped equipment and the HUD readability wash.
	z_index = -20
	_painting.name = "GroundPainting"
	_painting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_painting.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_painting.show_behind_parent = true
	add_child(_painting)
	_scenery.name = "PaintedScenery"
	_scenery.on_map = false
	_painting.add_child(_scenery)
	var pedestals: Array[Texture2D] = []
	for column in LAYOUT.BENCH_BOUNDS.size.x:
		var variant: int = FOREST_VARIANT_ORDER[column % FOREST_VARIANT_ORDER.size()]
		pedestals.append(FOREST_PEDESTALS[variant])
	_forest_bench = FOREST_STONE.make_strip(pedestals, Vector2(LAYOUT.CELL_SIZE.x, 0), Vector2(60, 60))
	_forest_bench.name = "ForestReserveStones"
	_forest_bench.position = bench_origin
	add_child(_forest_bench)
	game_state.changed.connect(queue_redraw)
	get_viewport().size_changed.connect(queue_redraw)
	apply_chapter(chapter_index)


func apply_chapter(index: int) -> void:
	# Finishing a threaded load can flush a pending draw. Keep the previous
	# background and frame paired until both new textures are available.
	var next_chapter := clampi(index, 0, SCENES.size() - 1)
	var ground := WARMUP.take(SCENES[next_chapter]) as Texture2D
	var frame := REFINED.board(next_chapter)
	chapter_index = next_chapter
	stone_texture = frame
	background_texture = ground
	_scenery.chapter = chapter_index
	if is_instance_valid(_forest_bench):
		_forest_bench.visible = chapter_index == 0
	queue_redraw()


func _draw() -> void:
	# Initial load has no previous chapter. apply_chapter queues the first draw.
	if not stone_texture: return
	# The painted scenery shares the background's cover crop and stays beneath the board.
	var world_view := get_canvas_transform().affine_inverse() * get_viewport_rect()
	_painting.position = world_view.position
	_painting.size = world_view.size
	_draw_reserve()
	_draw_stage(BOARD_PALETTES[chapter_index])


func _draw_stage(palette: Dictionary) -> void:
	if chapter_index == 2:
		GRAVEYARD.draw_board_frame(self, board_rect, FRAME_RIM)
	else:
		var rim_tint := Color(1.0, 0.98, 0.92) if chapter_index == 1 else Color.WHITE
		STONE.draw_frame(self, stone_texture, board_rect.grow(FRAME_RIM), FRAME_RIM, rim_tint, 100)
	# One continuous painting across the field. The top three ranks are in shade.
	var tile := SURFACES.get_size() * 0.5
	var origin := Vector2(chapter_index % 2, chapter_index >> 1) * tile
	draw_texture_rect_region(SURFACES, board_rect, Rect2(origin, tile).grow(-3))
	draw_rect(Rect2(board_rect.position, board_rect.size * Vector2(1, 0.5)), palette.shade)
	var seam: Color = palette.seam
	_draw_grid(seam)
	var middle := board_rect.position + Vector2(0, LAYOUT.PLAYER_FIRST_ROW * LAYOUT.CELL_SIZE.y)
	draw_rect(board_rect,Color(seam,0.30),false,1,false)
	draw_line(middle,middle + Vector2(board_rect.size.x,0),Color(seam,0.52),1,false)
	for x in [-FRAME_RIM * 0.5, board_rect.size.x + FRAME_RIM * 0.5]:
		var at := middle+Vector2(x,0)
		draw_polyline(PackedVector2Array([at+Vector2(0,-4),at+Vector2(4,0),at+Vector2(0,4),at+Vector2(-4,0),at+Vector2(0,-4)]),Color(seam,0.8),1,false)


func _draw_grid(seam: Color) -> void:
	# Keep the painted light and shadow continuous beneath the tile edges.
	# The lower-right shade and upper-left glint use the same pixel pitch
	# on each side of the deployment line, including during combat.
	var cell := LAYOUT.CELL_SIZE
	var glint := Color(Color.WHITE, 0.24)
	var shade := Color(seam, 0.11)
	for row in LAYOUT.ROWS:
		for column in LAYOUT.COLUMNS:
			var at := board_rect.position + Vector2(column, row) * cell
			if (column + row) % 2:
				draw_rect(Rect2(at, cell), Color(seam, 0.07))
			draw_rect(Rect2(at + Vector2(1,1), Vector2(cell.x-2,1)), glint)
			draw_rect(Rect2(at + Vector2(1,2), Vector2(1,cell.y-3)), glint)
			draw_rect(Rect2(at + Vector2(1,cell.y-2), Vector2(cell.x-1,2)), shade)
			draw_rect(Rect2(at + Vector2(cell.x-2,1), Vector2(2,cell.y-3)), shade)
			draw_rect(Rect2(at + Vector2(2,2), Vector2(4,2)), glint)
			draw_rect(Rect2(at + Vector2(2,4), Vector2(2,2)), glint)
	for column in range(1, LAYOUT.COLUMNS):
		var start := board_rect.position + Vector2(column * cell.x, 0)
		draw_line(start, start + Vector2(0, board_rect.size.y), Color(seam,0.37), 1, false)
	for row in range(1, LAYOUT.ROWS):
		if row == LAYOUT.PLAYER_FIRST_ROW: continue
		var start := board_rect.position + Vector2(0, row * cell.y)
		draw_line(start, start + Vector2(board_rect.size.x, 0), Color(seam,0.37), 1, false)


func _draw_reserve() -> void:
	if chapter_index == 0:
		return
	# Each stone stays inside its real 64 px reserve cell; gaps show the chapter ground.
	for column in LAYOUT.BENCH_BOUNDS.size.x:
		var at := bench_origin + Vector2(column * LAYOUT.CELL_SIZE.x + 2, 3)
		var bounds := Rect2(at, Vector2(60, 60))
		if chapter_index == 1:
			DESERT.draw_pedestal(self, bounds, FOREST_VARIANT_ORDER[column])
		else:
			GRAVEYARD.draw_pedestal(self, bounds, FOREST_VARIANT_ORDER[column])
