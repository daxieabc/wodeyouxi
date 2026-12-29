extends SceneTree
## Run with --headless --audio-driver Dummy --fixed-fps 60.
## Cover crowded combat, a sealed lane and nearly coincident obstacle edges.
var nav
var area
var grid
var scene: PackedScene
var failures := 0
var slot := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, detail: String) -> void:
	print("PASS " if condition else "FAIL ", detail)
	if not condition:
		failures += 1

func _run() -> void:
	nav = root.get_node("UnitNavigation")
	scene = load("res://scenes/battle_unit/battle_unit.tscn")
	await _pharaoh()
	await _blocked_lane()
	await _close_edges()
	quit(failures)

func _close_edges() -> void:
	_start_board()
	# The bear sets the mesh padding. The expanded cat and duck outlines
	# meet at two vertices 1/128 px apart in this crowded formation.
	_unit("black_bear", Vector2(573.596, 273.525))
	_unit("orange_cat", Vector2(723.031677, 344.067413))
	_unit("duck", Vector2(753.015747, 399.652649))
	nav.initialize(grid, area)
	nav._rebuild_mesh()
	var cell := NavigationServer2D.map_get_cell_size(nav.navigation_map)
	var raster := cell * NavigationServer2D.map_get_merge_rasterizer_cell_scale(nav.navigation_map)
	var vertices: PackedVector2Array = nav._polygon.get_vertices()
	var occupied := {}
	for point in vertices:
		occupied[Vector2i((point / raster).floor())] = true
	_check(not vertices.is_empty() and occupied.size() == vertices.size(), "distinct baked vertices retain separate raster cells")
	await _clear()

func _start_board() -> void:
	slot = 0
	grid = load("res://custom_nodes/unit_grid.gd").new()
	grid.size = Vector2i(8, 6)
	area = load("res://custom_nodes/play_area.gd").new()
	area.tile_set = TileSet.new()
	area.tile_set.tile_size = Vector2i(64, 64)
	area.position = Vector2(384, 192)
	area.unit_grid = grid
	area.add_child(grid)
	root.add_child(area)

func _unit(id: String, center: Vector2, enemy := false):
	var unit = scene.instantiate()
	grid.add_child(unit)
	unit.add_to_group("enemy_units" if enemy else "player_units")
	var folder := "enemies" if id == "scarab_pharaoh" else "units"
	var stats = load("res://data/%s/%s.tres" % [folder, id]).duplicate()
	stats.team = 1 if enemy else 0
	unit.stats = stats
	unit.stats.reset_health()
	unit.stats.reset_mana()
	unit.global_position += center - unit.get_battle_center()
	grid.add_unit(Vector2i(slot % 8, slot / 8), unit)
	slot += stats.footprint.x
	return unit

func _clear() -> void:
	nav._clear_navigation()
	area.queue_free()
	await process_frame
	await process_frame

func _pursue(actor, enemy, ticks: int) -> void:
	var turns := 0
	var previous := Vector2.ZERO
	var distance := 0.0
	var last: Vector2 = actor.get_battle_center()
	for tick in ticks:
		await physics_frame
		var now: Vector2 = actor.get_battle_center()
		var desired: Vector2 = nav._agents[actor].desired_velocity
		if desired.dot(previous) < -300:
			turns += 1
		previous = desired
		distance += now.distance_to(last)
		last = now
		if actor.detect_range.is_unit_in_range(enemy, actor.global_position):
			break
	_check(actor.detect_range.is_unit_in_range(enemy, actor.global_position),
		"%s reached attack range, distance %.1f px, %d reversals" % [actor.stats.unit_id, distance, turns])
	_check(turns <= 1, "no recurring reversals")

func _pharaoh() -> void:
	_start_board()
	var actor = _unit("lion", Vector2(790.34, 333.95))
	_unit("panda", Vector2(562.09, 330.26))
	_unit("black_bear", Vector2(618.88, 361.59))
	_unit("brown_bear", Vector2(732.86, 310.15))
	_unit("orange_cat", Vector2(672.72, 350.08))
	var enemy = _unit("scarab_pharaoh", Vector2(640, 256), true)
	actor.unit_ai.enabled = true
	nav.initialize(grid, area)
	await _pursue(actor, enemy, 300)
	await _clear()

func _blocked_lane() -> void:
	_start_board()
	var origin := Vector2(480, 352)
	var actor = _unit("turtle", origin)
	var enemy = _unit("turtle", Vector2(768, 352), true)
	var wall := []
	for index in 6:
		wall.append(_unit("black_bear", Vector2(640, 224 + index * 64)))
	actor.unit_ai.enabled = true
	nav.initialize(grid, area)
	for tick in 90:
		await physics_frame
	_check(origin.is_equal_approx(actor.get_battle_center()) and nav._get_attack_path(actor, enemy).is_empty(),
		"no way through a closed line")
	wall[2].queue_free()
	await _pursue(actor, enemy, 360)
	await _clear()
