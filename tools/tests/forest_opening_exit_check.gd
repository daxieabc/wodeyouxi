extends SceneTree
## Independent reachability scan after each of the first three safe battles.
var failures := 0
var forks := 0
var checks := 0
var kinds
var seen := {}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, note: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures <= 5: push_error(note)

func _walk(room, previous: int) -> void:
	var key := Vector3i(room.row,room.column,previous)
	if seen.has(key): return
	seen[key] = true
	var fights := previous + int(room.type in [kinds.MONSTER,kinds.ELITE])
	if fights > 3 or room.next_rooms.is_empty(): return
	if fights == 3:
		var elite := false
		var alternative := false
		for child in room.next_rooms:
			if child.type == kinds.ELITE: elite = true
			else: alternative = true
		_check(not elite or alternative, "Only elite after protected opening at " + str(key))
		if elite: forks += 1
	for child in room.next_rooms: _walk(child,fights)

func _fingerprint(graph: Array, generator: Node) -> Array:
	var result := []
	for row: Array in graph:
		for room in generator._active(row):
			result.append([room.type, room.position, room.room_seed, room.next_rooms.map(func(n): return n.column)])
	return result

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/release_1215/balance/") or AudioServer.get_driver_name() != "Dummy":
		quit(90)
		return
	var generator = load("res://scenes/map/map_generator.gd").new()
	kinds = load("res://data/room/room.gd").Type
	generator.rng.seed = 1
	var fallback: Array = generator._fallback_graph()
	var errors = generator.validate_map(fallback)
	_check(errors.is_empty(),"fallback: "+str(errors))
	seen.clear()
	_walk(fallback[0][3],0)
	# Deliberately remove a legal fork in the fallback graph. This route
	# reaches its third fight via non-combat rooms on floors 3 and 4.
	var approach = fallback[4][5]
	var ordinary = fallback[5][3]
	var elite = fallback[5][5]
	approach.next_rooms.erase(ordinary)
	_check("forced_opening_elite" in generator.validate_map(fallback), "lost forest detour detected")
	_check(approach.next_rooms == [elite], "validator never repairs in-place")
	_check(generator._validate_routes(fallback,true).is_empty(), "generation restores the fork")
	_check(ordinary in approach.next_rooms and elite in approach.next_rooms, "both options retained")
	_check(generator.validate_map(fallback).is_empty(), "restored graph meets all budgets")
	if failures:
		quit(1)
		generator.free()
		return
	var args := OS.get_cmdline_user_args()
	var count := 12 if args.is_empty() else int(args[0])
	var fallbacks := 0
	var templates := []
	var catalog = load("res://data/enemies/enemy_catalog.gd")
	for id in catalog.ids_for_chapter(0):
		templates.append(load("res://data/enemies/%s.tres" % id))
	for sample in count:
		var value := 49037 + 131 * sample
		var first := []
		for level in [0,3,4,5,5]:
			var graph: Array = generator.generate_map(value,level)
			if generator.used_fallback: fallbacks += 1
			_check(generator.generation_attempts <= 100, "retry bound")
			var before := _fingerprint(graph,generator)
			_check(generator.validate_map(graph).is_empty(), "all path budgets and crossings")
			_check(before == _fingerprint(graph,generator), "validation must be read only")
			if first.is_empty(): first = before
			_check(before == first,"seeded map must be stable")
			seen.clear()
			_walk(graph[0][3],0)
	generator.free()
	root.get_node("MusicPlayer").player.stop()
	await create_timer(1.85).timeout
	print("OPENING_EXIT samples=",count*5," forks=",forks," fallbacks=",fallbacks," checks=",checks," failures=",failures)
	quit(1 if failures else 0)
