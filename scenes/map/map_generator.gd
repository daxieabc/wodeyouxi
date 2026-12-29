class_name MapGenerator
extends Node

const X_DIST := 100
const Y_DIST := 146
const FLOORS := 16 # Maximum; use floor_count() for the current act.
const MAP_WIDTH := 7
const CHAPTERS := preload("res://data/campaign/chapter_data.gd")
const DIFFICULTY := preload("res://custom_nodes/difficulty_rules.gd")
const M := Room.Type.MONSTER
const E := Room.Type.ELITE
const Q := Room.Type.EVENT
const T := Room.Type.SHOP
const C := Room.Type.TREASURE
const B := Room.Type.BOSS
const POOL_TYPES := [M,E,Q,T,C]
const BASE_ELITE_COUNT := 5
const TAVERN_COUNT := 3
@export var battle_stats_pool: BattleStatsPool
var chapter_index := 0
var map_data: Array[Array] = []
var rng := RandomNumberGenerator.new()
var generation_attempts := 0
var generated_difficulty := 0
var used_fallback := false

func generate_map(seed_value: int = -1, difficulty_override: int = -1) -> Array[Array]:
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	generated_difficulty = clampi(difficulty_override if difficulty_override >= 0 else PlayerStats.difficulty_level, 0, 5)
	used_fallback = false
	for attempt in 100:
		generation_attempts = attempt + 1
		map_data = _make_graph()
		if _assign_types() and _validate_routes(map_data, true).is_empty():
			_populate_encounters()
			return map_data
	used_fallback = true
	map_data = _fallback_graph()
	assert(validate_map(map_data).is_empty(), "Fallback route must pass the same all-path checks")
	_populate_encounters()
	return map_data

func _active(row: Array) -> Array[Room]:
	var result: Array[Room] = []
	for room: Room in row:
		if room.get_meta("active", false) or not room.next_rooms.is_empty() or room.type == B:
			result.append(room)
	return result

func _make_graph() -> Array[Array]:
	var result: Array[Array] = []
	for row in floor_count():
		var columns := [1, 3, 5]
		if row in [0,floor_count()-2,floor_count()-1]: columns = [3]
		elif row in [2,3,5,6,7,8,10,11,12] and rng.randf() < 0.35: columns = [0,2,4,6]
		var nodes: Array[Room] = []
		var drift := sin(row * 0.85) * 24.0 + rng.randf_range(-10,10)
		for column in MAP_WIDTH:
			var room := Room.new()
			room.row = row
			room.column = column
			room.rules_version = 5
			room.chapter_index = chapter_index
			room.room_seed = rng.randi()
			room.position = Vector2(column * X_DIST + drift + rng.randf_range(-12,12), -row * Y_DIST + rng.randf_range(-22,22))
			room.set_meta("active", column in columns)
			nodes.append(room)
		result.append(nodes)
	for row in floor_count() - 1:
		_connect_rows(_active(result[row]), _active(result[row + 1]))
	return result

func floor_count() -> int:
	return CHAPTERS.map_room_count(chapter_index)

func event_count_min() -> int:
	return 10 if chapter_index == 0 else 9

func camp_count_min() -> int:
	return 5 if chapter_index == 2 else 6

func elite_count() -> int:
	return BASE_ELITE_COUNT

func _assign_types() -> bool:
	# Allocate a room pool before filling the map. A small per-node elite weight
	# loses most of its density to early-floor and adjacency restrictions.
	var room_count := 0
	for row in map_data: room_count += _active(row).size()
	var event_count := clampi(roundi(rng.randfn(event_count_min()+2, 1.0)), event_count_min(), event_count_min()+4)
	var random_camps := rng.randi_range(camp_count_min()-1, camp_count_min())
	var fixed_monsters := _active(map_data[0]).size() + _active(map_data[1]).size() + _active(map_data[4]).size()
	var fixed_camps := _active(map_data[6]).size()
	# Reserve every guaranteed supply/recovery node before sampling the pool.
	var remaining := [0, elite_count(), event_count, TAVERN_COUNT, maxi(0, random_camps-fixed_camps)]
	remaining[0] = room_count-fixed_monsters-fixed_camps-2-remaining[1]-remaining[2]-remaining[3]-remaining[4]
	if remaining.any(func(count): return count < 0): return false
	var streaks := {}
	for row in floor_count():
		for room in _active(map_data[row]):
			var parents: Array[Room] = []
			if row > 0:
				for parent in _active(map_data[row-1]):
					if parent.next_rooms.has(room): parents.append(parent)
			if row in [0,1,4]:
				room.type = M
			elif row == 6:
				room.type = C
			elif row == floor_count()-2: room.type = C
			elif row == floor_count()-1: room.type = B
			else:
				var weights := PackedFloat32Array(remaining)
				# Restricted types have fewer eligible locations in which to spend
				# their pool; prioritize them once their placement window opens.
				weights[1] *= 2.2
				weights[4] *= 1.7
				if row < 5: weights[1] = 0.0
				if row < 5 or row == floor_count()-3: weights[4] = 0.0
				for parent in parents:
					if parent.type in [E,T,C]: weights[POOL_TYPES.find(parent.type)] = 0
					if int(streaks.get(parent, 0)) >= 3:
						weights[0] = 0.0
						weights[1] = 0.0
					# Repeated landmarks can still lead to different routes. Never
					# repeat one if both arms go straight to the same destination.
					for sibling: Room in parent.next_rooms:
						if sibling.type == Room.Type.NOT_ASSIGNED: continue
						weights[POOL_TYPES.find(sibling.type)] *= 0.0 if sibling.next_rooms == room.next_rooms else 0.1
				var pick := rng.rand_weighted(weights)
				if pick < 0: return false
				remaining[pick] -= 1
				room.type = POOL_TYPES[pick]
			var streak := 0
			if room.type in [M,E]:
				streak = 1
				for parent in parents: streak = maxi(streak, int(streaks.get(parent, 0)) + 1)
			streaks[room] = streak
	return remaining.all(func(count): return count == 0)

func _populate_encounters() -> void:
	for row in map_data:
		for room in _active(row):
			if room.type in [M,E,B]: room.battle_stats = CHAPTERS.make_room_encounter(room, -1, [], generated_difficulty)

func validate_map(data: Array[Array]) -> PackedStringArray:
	return _validate_routes(data, false)

# During generation only, connect the nearest existing ordinary node without
# moving art or crossing another route. The all-path checks below still apply
# to every new prefix. If no legal link exists, use the bounded generation loop.
func _add_ordinary_exit(room: Room, current: Array[Room], targets: Array[Room]) -> bool:
	var best: Room
	for target in targets:
		if target.type != M or absi(target.column - room.column) > 3: continue
		if best and absf(best.position.x - room.position.x) <= absf(target.position.x - room.position.x): continue
		if _can_link(room, target, current): best = target
	if not best: return false
	room.next_rooms.append(best)
	return true

func _validate_routes(data: Array[Array], allow_detours: bool) -> PackedStringArray:
	var errors := PackedStringArray()
	if data.size() != floor_count(): return ["floor_count"]
	var states: Dictionary = {}
	if _active(data[0]).size() != 1 or _active(data[-1]).size() != 1: return ["single_start_and_boss"]
	var totals := {M:0,E:0,Q:0,T:0,C:0,B:0}
	# Exact min/max over all reachable prefixes; never a sampled route.
	for row in floor_count():
		if _active(data[row]).is_empty(): return ["empty_floor"]
		if _has_crossing(_active(data[row])): return ["crossed_routes"]
		for room in _active(data[row]):
			if room.type not in totals: return ["unknown_room_type"]
			totals[room.type] += 1
			if row == 0 and room.type != M or row == floor_count()-2 and room.type != C or row == floor_count()-1 and room.type != B: return ["fixed_endpoint"]
			if room.type in [E,C] and row < 5 or room.type == B and row != floor_count()-1: return ["early_elite_or_boss"]
			var parents: Array[Room] = []
			if row > 0:
				for parent in _active(data[row-1]):
					if parent.next_rooms.has(room): parents.append(parent)
				if parents.is_empty(): return ["unreachable"]
			var counts := [int(room.type==M),int(room.type in [M,E]),int(room.type==E),int(room.type==T),int(room.type==C),int(room.type==Q),0]
			var out_types: Array[int] = []
			for next: Room in room.next_rooms:
				if row == floor_count()-1 or next.row != row+1 or next not in _active(data[row+1]): return ["invalid_edge"]
				if not out_types.has(next.type):
					out_types.append(next.type)
				elif next.next_rooms.size() == 1:
					# Forced supply and battle floors bypass the weighted draw.
					for sibling: Room in room.next_rooms:
						if sibling == next: break
						if sibling.type == next.type and sibling.next_rooms == next.next_rooms:
							return ["duplicate_route"]
			counts[6] = int(out_types.size()>1)
			var low := counts.duplicate()
			var high := counts.duplicate()
			var streak := int(room.type in [M,E])
			var elite_paths := 1 if row == 0 else 0
			if not parents.is_empty():
				for i in counts.size():
					var smallest := 100
					var largest := 0
					for parent in parents:
						if not states.has(parent): return ["unreachable_parent"]
						smallest = mini(smallest,states[parent].low[i])
						largest = maxi(largest,states[parent].high[i])
					low[i] += smallest
					high[i] += largest
				for parent in parents:
					elite_paths |= int(states[parent].elite_paths)
					if room.type in [E,T,C] and parent.type == room.type: return ["consecutive_service_or_elite"]
					if room.type in [M,E]: streak = maxi(streak,states[parent].streak+1)
			if streak>3: return ["consecutive_battles"]
			if room.type == E and low[0] < 3: return ["early_elite_supply"]
			# The first three ordinary encounters are protected. A service
			# chain can postpone the fourth fight, so use reachable counts,
			# not the row. An elite always requires at least 3 ordinary fights.
			if chapter_index == 0 and low[1] == 3 and out_types == [E]:
				if not allow_detours or not _add_ordinary_exit(room, _active(data[row]), _active(data[row+1])):
					return ["forced_opening_elite"]
				low[6] += 1
				high[6] += 1
			if row<floor_count()-1 and room.next_rooms.is_empty(): return ["dead_end"]
			if room.type == E: elite_paths <<= 1
			states[room] = {"low":low,"high":high,"streak":streak,"elite_paths":elite_paths}
	var finish: Dictionary = states[_active(data[-1])[0]]
	var lo: Array = finish.low
	var hi: Array = finish.high
	if lo[0]<2 or lo[1]<3 or hi[1]>floor_count()-5: errors.append("battle_budget")
	if int(finish.elite_paths) & 13 != 13 or hi[2]>4: errors.append("elite_routes")
	if hi[3]>4 or lo[4]<2 or hi[4]>4 or hi[5]>8: errors.append("service_budget")
	if lo[6]<2: errors.append("choice_budget")
	if totals[E]!=elite_count() or totals[T]!=TAVERN_COUNT or totals[Q]<event_count_min() or totals[Q]>event_count_min()+4 or totals[C]<camp_count_min() or totals[C]>camp_count_min()+1:
		errors.append("room_pool")
	return errors

func _fallback_graph() -> Array[Array]:
	var result := _make_graph()
	var patterns := [[M],[M,M,M],[Q,Q,T],[M,Q,Q],[M,M,M],[E,Q,E],[C,C,C],[E,Q,E],[Q,M,T],[M,Q,Q],[C,C,C],[E,T,Q],[M,Q,M],[C],[B]]
	if floor_count() > 15:
		patterns.insert(12, [M,Q,M])
		# The right-hand service path can arrive with exactly three fights.
		# Leave a normal exit in the middle, keeping both elite nodes.
		patterns[5] = [E,M,E]
	elif floor_count() < 15:
		patterns[10] = [C,Q,C]
		patterns.remove_at(12)
	for row in floor_count():
		var columns := [1,3,5]
		if patterns[row].size()==1: columns = [3]
		elif patterns[row].size()==2: columns = [2,4]
		for room: Room in result[row]:
			room.next_rooms.clear()
			room.set_meta("active",room.column in columns)
		var nodes := _active(result[row])
		for i in nodes.size(): nodes[i].type = patterns[row][mini(i,patterns[row].size()-1)]
	for row in floor_count()-1:
		# These early rightward forks and later leftward forks retain the existing
		# 0/2/3-elite alternatives and two distinct choices on every fallback path.
		var rightward := row in [2,3,5,6] if chapter_index == 0 else row in [2,3,4,5]
		_connect_rows(_active(result[row]), _active(result[row+1]), 1 if rightward else -1)
	return result

func _can_link(source: Room, target: Room, current: Array) -> bool:
	for other: Room in current:
		if other == source: continue
		for destination: Room in other.next_rooms:
			if destination == target: continue
			if (source.position.x - other.position.x) * (target.position.x - destination.position.x) < 0:
				return false
			if Geometry2D.segment_intersects_segment(source.position, target.position, other.position, destination.position) != null:
				return false
	return true

func _connect_rows(current: Array, next: Array, preferred_direction := 0) -> void:
	# Seeded straight-through backbone, then cover every destination and add
	# optional forks only where they preserve left-to-right ordering.
	for i in current.size():
		var source: Room = current[i]
		if not source.next_rooms.is_empty(): continue
		var center := roundi(float(i) / maxi(1,current.size()-1) * (next.size()-1))
		var candidates := next.duplicate()
		candidates.sort_custom(func(a,b): return absi(next.find(a)-center) < absi(next.find(b)-center))
		for target: Room in candidates:
			if _can_link(source,target,current):
				source.next_rooms.append(target)
				break
	for j in next.size():
		var target: Room = next[j]
		if current.any(func(source): return source.next_rooms.has(target)): continue
		var center := roundi(float(j) / maxi(1,next.size()-1) * (current.size()-1))
		var candidates := current.duplicate()
		candidates.sort_custom(func(a,b): return absi(current.find(a)-center) < absi(current.find(b)-center))
		for source: Room in candidates:
			if _can_link(source,target,current):
				source.next_rooms.append(target)
				break
	var order := current.duplicate()
	if preferred_direction < 0: order.reverse()
	if preferred_direction == 0:
		for i in range(order.size()-1,0,-1):
			var j := rng.randi_range(0,i)
			var swap = order[i]
			order[i] = order[j]
			order[j] = swap
	for source: Room in order:
		var center := roundi(float(current.find(source)) / maxi(1,current.size()-1) * (next.size()-1))
		var direction := preferred_direction if preferred_direction != 0 else (1 if rng.randf() < .5 else -1)
		for j in [center + direction, center - direction]:
			if j < 0 or j >= next.size() or source.next_rooms.has(next[j]): continue
			if _can_link(source,next[j],current):
				source.next_rooms.append(next[j])
				break

func _has_crossing(current: Array) -> bool:
	for source: Room in current:
		for target: Room in source.next_rooms:
			if not _can_link(source,target,current): return true
	return false

func repair_crossed_routes(data: Array[Array]) -> void:
	# Repair legacy links in place: never reroll rooms, move landmarks, or erase
	# the selected path. Already planar layers remain byte-for-byte unchanged.
	for row in data.size()-1:
		var current := _active(data[row])
		if not _has_crossing(current): continue
		var next := _active(data[row+1])
		current.sort_custom(func(a,b): return a.position.x < b.position.x)
		next.sort_custom(func(a,b): return a.position.x < b.position.x)
		for source: Room in current:
			var travelled: Array[Room] = []
			for target: Room in source.next_rooms:
				if source.selected and target.selected: travelled.append(target)
			source.next_rooms.assign(travelled)
		_connect_rows(current,next,1 if row % 2 == 0 else -1)
