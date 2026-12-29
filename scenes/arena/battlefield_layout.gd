extends RefCounted
## Deployment uses 8x6 cells; battle movement remains continuous world-space navigation.
const COLUMNS := 8
const ROWS := 6
const ENEMY_ROWS := 3
const PLAYER_FIRST_ROW := 3
const CELL_SIZE := Vector2(64,64)
const PLAYER_BOUNDS := Rect2i(0,PLAYER_FIRST_ROW,COLUMNS,ROWS-PLAYER_FIRST_ROW)
const ENEMY_BOUNDS := Rect2i(0,0,COLUMNS,ENEMY_ROWS)
const BENCH_BOUNDS := Rect2i(0,0,10,1)
# Persist all formation positions independently from their current screen placement.
const SAVED_BOARD_ORIGIN := Vector2(384,128)
const SAVED_BENCH_ORIGIN := Vector2(320,640)

static func configure(arena: Node) -> void:
	var area := arena.get_node("GameArea") as TileMapLayer
	# The old neutral lane used decorative tiles. Reuse the ordinary odd row.
	for x in COLUMNS:
		var source := Vector2i(x,1)
		area.set_cell(Vector2i(x,3),area.get_cell_source_id(source),area.get_cell_atlas_coords(source),area.get_cell_alternative_tile(source))
	for cell in area.get_used_cells():
		if not Rect2i(0,0,COLUMNS,ROWS).has_point(cell): area.erase_cell(cell)
	var walls := arena.get_node("Visuals/Walls") as TileMapLayer
	var board_start := walls.local_to_map(walls.to_local(area.to_global(Vector2.ZERO)))
	var left := board_start.x-1
	var right := board_start.x+COLUMNS
	var bottom := board_start.y+ROWS
	# Leave the space below the board clear for the controls and reserve bench.
	# Top and side walls retain their original art; no 64px lower rim is drawn.
	for cell in walls.get_used_cells():
		if cell.y>=bottom or cell.x<left or cell.x>right: walls.erase_cell(cell)

static func normalize_saved_party(_arena: Node) -> void:
	PlayerStats.current_units_info = normalized_party(PlayerStats.current_units_info,SAVED_BOARD_ORIGIN,SAVED_BENCH_ORIGIN)

static func saved_position_for_display(position: Vector2, arena: Node) -> Vector2:
	if Rect2(SAVED_BENCH_ORIGIN,Vector2(640,64)).has_point(position):
		return arena.get_node("Bench").global_position+position-SAVED_BENCH_ORIGIN
	return arena.get_node("GameArea").global_position+position-SAVED_BOARD_ORIGIN

static func normalized_party(party: Array[Dictionary], board_origin: Vector2, bench_origin: Vector2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var used_board: Array[Vector2i] = []
	var used_bench: Array[Vector2i] = []
	var pending: Array[Dictionary] = []
	for record in party:
		# Copy the record, not the unit or its equipped Items: no star/equipment loss.
		var copy := record.duplicate()
		result.append(copy)
		var position: Vector2 = record.get("pos",board_origin)
		var board_tile := Vector2i(((position-board_origin)/CELL_SIZE).floor())
		var bench_tile := Vector2i(((position-bench_origin)/CELL_SIZE).floor())
		if BENCH_BOUNDS.has_point(bench_tile) and not used_bench.has(bench_tile):
			copy.pos = bench_origin+Vector2(bench_tile)*CELL_SIZE
			used_bench.append(bench_tile)
		elif PLAYER_BOUNDS.has_point(board_tile) and not used_board.has(board_tile):
			copy.pos = board_origin+Vector2(board_tile)*CELL_SIZE
			used_board.append(board_tile)
		else:
			pending.append({"record":copy,"board_tile":board_tile,"was_bench":BENCH_BOUNDS.has_point(bench_tile)})
	# Reserve valid saves first so moving an old rear-row piece cannot steal them.
	for entry in pending:
		var target := Vector2i(-1,-1)
		if not entry.was_bench:
			target = nearest_free_anchor(entry.board_tile,Vector2i.ONE,PLAYER_BOUNDS,used_board)
		if target!=Vector2i(-1,-1):
			entry.record.pos = board_origin+Vector2(target)*CELL_SIZE
			used_board.append(target)
		else:
			target = nearest_free_anchor(Vector2i.ZERO,Vector2i.ONE,BENCH_BOUNDS,used_bench)
			if target!=Vector2i(-1,-1):
				entry.record.pos = bench_origin+Vector2(target)*CELL_SIZE
				used_bench.append(target)
			else:
				# Even a duplicate legacy bench slot can be recovered onto the board.
				target = nearest_free_anchor(entry.board_tile,Vector2i.ONE,PLAYER_BOUNDS,used_board)
				if target!=Vector2i(-1,-1):
					entry.record.pos = board_origin+Vector2(target)*CELL_SIZE
					used_board.append(target)
				else:
					# Population blessings can fill the board beyond the normal ten-unit cap.
					# Keep malformed excess records intact rather than silently deleting data.
					push_error("Saved party exceeds both deployment and reserve capacity; original record retained")
	return result

static func nearest_free_anchor(requested: Vector2i, footprint: Vector2i, bounds: Rect2i, occupied: Array[Vector2i]) -> Vector2i:
	var best := Vector2i(-1,-1)
	var distance := INF
	for y in range(bounds.position.y,bounds.end.y-footprint.y+1):
		for x in range(bounds.position.x,bounds.end.x-footprint.x+1):
			var anchor := Vector2i(x,y)
			var free := true
			for fy in footprint.y:
				for fx in footprint.x:
					if occupied.has(anchor+Vector2i(fx,fy)): free = false
			var candidate_distance := Vector2(anchor).distance_squared_to(Vector2(requested))
			if free and candidate_distance<distance:
				best = anchor
				distance = candidate_distance
	return best

static func normalize_enemy_positions(encounter: BattleStats) -> void:
	var occupied: Array[Vector2i] = []
	var indices: Array[int] = []
	var positions: Array[Vector2i] = []
	for i in encounter.enemies.size():
		indices.append(i)
		positions.append(Vector2i.ZERO)
	# Large entities reserve their complete footprint before normal enemies.
	indices.sort_custom(func(a,b):
		var a_size: Vector2i = encounter.enemies[a].footprint
		var b_size: Vector2i = encounter.enemies[b].footprint
		return a<b if a_size.x*a_size.y==b_size.x*b_size.y else a_size.x*a_size.y>b_size.x*b_size.y)
	for i in indices:
		var requested: Vector2i = encounter.enemies_position[i] if i<encounter.enemies_position.size() else Vector2i.ZERO
		var footprint: Vector2i = encounter.enemies[i].footprint.max(Vector2i.ONE)
		var tile := nearest_free_anchor(requested,footprint,ENEMY_BOUNDS,occupied)
		if tile==Vector2i(-1,-1):
			push_error("Enemy encounter exceeds the 8x3 deployment region")
			return
		positions[i] = tile
		for y in footprint.y:
			for x in footprint.x: occupied.append(tile+Vector2i(x,y))
	encounter.enemies_position = positions
