extends Node

signal path_calculated(points: PackedVector2Array, moving_unit: BattleUnit)

const NO_POSITION := Vector2(-1, -1)
const BODY_RADIUS := 15.5 # Smallest supported animal; mesh grows for larger movers.
const MOVE_SPEED := 64.0
const REPATH_INTERVAL := 0.25
const WAYPOINT_DISTANCE := 4.0
const FACING_TRAVEL_DISTANCE := 3.0
# Intersecting body outlines can bake distinct vertices only 1/128 px apart.
# With the minimum merge scale of 0.1, a 0.05 cell keeps those edges distinct.
const NAV_CELL_SIZE := 0.05

var battle_grid: UnitGrid
var game_area: PlayArea
var walkable_bounds: Rect2
var navigation_map := RID()
var _region := RID()
var _polygon: NavigationPolygon
var _agents: Dictionary = {}
var _mesh_dirty := false
var _static_obstacles: Array[BattleUnit] = []
var _obstacle_rects: Dictionary = {}


func initialize(grid: UnitGrid, area: PlayArea) -> void:
	_clear_navigation()
	battle_grid = grid
	game_area = area
	# Deployment cells only define the outer arena boundary. Combat positions
	# and paths use world-space points, never cell centers or cell reservations.
	var first_center := area.get_global_from_tile(Vector2i.ZERO)
	walkable_bounds = Rect2(first_center - Arena.HALF_CELL_SIZE, Vector2(grid.size) * Arena.CELL_SIZE)
	navigation_map = NavigationServer2D.map_create()
	NavigationServer2D.map_set_use_async_iterations(navigation_map, false)
	NavigationServer2D.map_set_cell_size(navigation_map, NAV_CELL_SIZE)
	NavigationServer2D.map_set_merge_rasterizer_cell_scale(navigation_map, 0.1)
	NavigationServer2D.map_set_active(navigation_map, true)
	_region = NavigationServer2D.region_create()
	NavigationServer2D.region_set_use_async_iterations(_region, false)
	NavigationServer2D.region_set_map(_region, navigation_map)
	battle_grid.unit_grid_changed.connect(update_occupied_tiles)
	_mesh_dirty = true
	update_occupied_tiles()


func _notification(what: int) -> void:
	# Server-owned avoidance agents keep simulating even when Node processing
	# stops. Preserve their routes and velocities through pause and resume.
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		for agent: Dictionary in _agents.values():
			NavigationServer2D.agent_set_paused(agent.rid, what == NOTIFICATION_PAUSED)


func _exit_tree() -> void:
	_clear_navigation()


func _clear_navigation() -> void:
	if is_instance_valid(battle_grid) and battle_grid.unit_grid_changed.is_connected(update_occupied_tiles):
		battle_grid.unit_grid_changed.disconnect(update_occupied_tiles)
	for unit in _agents.keys():
		_remove_agent(unit)
	if _region.is_valid():
		NavigationServer2D.free_rid(_region)
		_region = RID()
	if navigation_map.is_valid():
		NavigationServer2D.free_rid(navigation_map)
		navigation_map = RID()
	_static_obstacles.clear()
	_obstacle_rects.clear()
	_polygon = null


func update_occupied_tiles() -> void:
	if not is_instance_valid(battle_grid) or not navigation_map.is_valid():
		return
	var obstacles: Array[BattleUnit] = []
	var rectangles: Dictionary = {}
	for node in battle_grid.units.values():
		if not node is BattleUnit or not _is_live(node):
			continue
		var unit := node as BattleUnit
		if not _agents.has(unit):
			_add_agent(unit)
		if _is_anchored(unit):
			obstacles.append(unit)
			rectangles[unit] = _body_rect(unit)
	if rectangles != _obstacle_rects:
		_static_obstacles = obstacles
		_obstacle_rects = rectangles
		_mesh_dirty = true


func _is_anchored(unit: BattleUnit) -> bool:
	if unit.unit_ai.movement_overridden: return false
	# Attackers, casters and economic animals remain physical obstacles even
	# though their animal definition is not permanently stationary. RVO alone
	# cannot plan a route around a row of these bodies.
	if unit.stats.stationary or not unit.unit_ai.enabled or not unit.can_auto_attack():
		return true
	var state: State = unit.unit_ai.fsm.state
	return state != null and not state is ChaseState


func _add_agent(unit: BattleUnit) -> void:
	_mesh_dirty = true
	var rid := NavigationServer2D.agent_create()
	_agents[unit] = {"rid": rid, "target": null, "path": PackedVector2Array(), "elapsed": REPATH_INTERVAL, "facing_origin": unit.get_battle_center(), "desired_velocity": Vector2.ZERO}
	NavigationServer2D.agent_set_map(rid, navigation_map)
	NavigationServer2D.agent_set_position(rid, unit.get_battle_center())
	NavigationServer2D.agent_set_radius(rid, _avoidance_radius(unit))
	NavigationServer2D.agent_set_max_speed(rid, get_move_speed(unit))
	NavigationServer2D.agent_set_neighbor_distance(rid, 180.0)
	NavigationServer2D.agent_set_max_neighbors(rid, 32)
	NavigationServer2D.agent_set_time_horizon_agents(rid, 0.6)
	NavigationServer2D.agent_set_time_horizon_obstacles(rid, 0.6)
	NavigationServer2D.agent_set_avoidance_priority(rid, 1.0)
	NavigationServer2D.agent_set_avoidance_enabled(rid, true)
	NavigationServer2D.agent_set_paused(rid, not can_process())
	NavigationServer2D.agent_set_avoidance_callback(rid, _on_safe_velocity.bind(unit))
	unit.tree_exiting.connect(_remove_agent.bind(unit), CONNECT_ONE_SHOT)


func _remove_agent(unit: BattleUnit) -> void:
	if not _agents.has(unit):
		return
	NavigationServer2D.free_rid(_agents[unit].rid)
	_agents.erase(unit)
	if is_instance_valid(unit) and unit.tree_exiting.is_connected(_remove_agent.bind(unit)):
		unit.tree_exiting.disconnect(_remove_agent.bind(unit))
	if _static_obstacles.has(unit):
		_static_obstacles.erase(unit)
		_mesh_dirty = true


func _rebuild_mesh() -> void:
	if not _mesh_dirty or not navigation_map.is_valid():
		return
	_mesh_dirty = false
	var source := NavigationMeshSourceGeometryData2D.new()
	source.add_traversable_outline(_rect_outline(walkable_bounds))
	for unit in _static_obstacles:
		if _is_live(unit):
			source.add_obstruction_outline(_avoidance_outline(unit))
	_polygon = NavigationPolygon.new()
	_polygon.agent_radius = _largest_moving_radius()
	_polygon.cell_size = NAV_CELL_SIZE
	NavigationServer2D.bake_from_source_geometry_data(_polygon, source)
	NavigationServer2D.region_set_navigation_polygon(_region, _polygon)
	# Synchronize when a standing formation changes, never for ordinary chase
	# movement. This also releases a new gap as soon as an attacker moves/dies.
	NavigationServer2D.map_force_update(navigation_map)
	for data: Dictionary in _agents.values():
		data.elapsed = REPATH_INTERVAL


func _physics_process(delta: float) -> void:
	if not is_instance_valid(battle_grid) or battle_grid.is_queued_for_deletion():
		if navigation_map.is_valid():
			_clear_navigation()
		return
	for unit in _agents.keys():
		if not _is_live(unit):
			_remove_agent(unit)
	update_occupied_tiles()
	_rebuild_mesh()
	for unit: BattleUnit in _agents.keys():
		var data: Dictionary = _agents[unit]
		var rid: RID = data.rid
		var move_speed := get_move_speed(unit)
		# Contact checks, physical sweeping and RVO must use the same live body.
		NavigationServer2D.agent_set_radius(rid, _avoidance_radius(unit))
		NavigationServer2D.agent_set_max_speed(rid, move_speed)
		NavigationServer2D.agent_set_position(rid, unit.get_battle_center())
		var target: BattleUnit = data.target as BattleUnit if is_instance_valid(data.target) else null
		if not unit.unit_ai.enabled or unit.stats.stationary or not _is_live(target):
			stop_unit(unit)
			continue
		if unit.detect_range.is_unit_in_range(target, unit.global_position):
			data.desired_velocity = Vector2.ZERO
			NavigationServer2D.agent_set_velocity(rid, Vector2.ZERO)
			continue
		data.elapsed += delta
		# An empty result is a completed query too. Retrying it every tick made
		# blocked formations substantially more expensive than moving ones.
		if data.elapsed >= REPATH_INTERVAL:
			data.elapsed = 0.0
			data.path = _get_attack_path(unit, target)
			path_calculated.emit(data.path, unit)
		var path: PackedVector2Array = data.path
		var had_path := not path.is_empty()
		var center := unit.get_battle_center()
		while not path.is_empty() and center.distance_to(path[0]) <= (0.5 if path.size() == 1 else WAYPOINT_DISTANCE):
			path.remove_at(0)
		data.path = path
		if had_path and path.is_empty():
			# Reaching an old goal while its target moves is not a failed query.
			# Continue chasing next tick rather than pausing for the retry timer.
			data.elapsed = REPATH_INTERVAL
		var velocity := Vector2.ZERO
		if not path.is_empty():
			var direction := center.direction_to(path[0])
			velocity = direction * minf(move_speed, center.distance_to(path[0]) / delta)
		data.desired_velocity = velocity
		NavigationServer2D.agent_set_avoidance_priority(rid, 0.5)
		NavigationServer2D.agent_set_velocity(rid, velocity)


func find_reachable_target(moving_unit: BattleUnit, candidates: Array[BattleUnit]) -> BattleUnit:
	_rebuild_mesh()
	var selected: BattleUnit
	var best_length := INF
	var best_index := candidates.size()
	var origin := moving_unit.get_battle_center()
	var attack_radius := moving_unit.stats.get_attack_radius(moving_unit.detect_range.base_range_size)
	var origin_slack := _mesh_origin_slack(origin)
	var ordered: Array[Dictionary] = []
	for index in candidates.size():
		var candidate := candidates[index]
		if not _is_live(candidate):
			continue
		if moving_unit.detect_range.is_unit_in_range(candidate, moving_unit.global_position):
			return candidate
		if moving_unit.stats.stationary:
			continue
		# The opponent's circumscribed body radius includes every possible
		# melee/ranged contact point. This is a lower bound, never a chosen goal.
		var lower_bound := maxf(0.0, origin.distance_to(candidate.get_battle_center()) - attack_radius - _avoidance_radius(candidate) - origin_slack)
		ordered.append({"unit":candidate,"lower_bound":lower_bound,"index":index})
	ordered.sort_custom(func(a: Dictionary,b: Dictionary): return a.index < b.index if a.lower_bound == b.lower_bound else a.lower_bound < b.lower_bound)
	for entry: Dictionary in ordered:
		if entry.lower_bound > best_length + 0.001: break
		var candidate: BattleUnit = entry.unit
		var path := _get_attack_path(moving_unit, candidate)
		if path.is_empty():
			continue
		var length := _path_length(path)
		if length < best_length or (length == best_length and entry.index < best_index):
			selected = candidate
			best_length = length
			best_index = entry.index
	return selected


func _mesh_origin_slack(origin: Vector2) -> float:
	if not navigation_map.is_valid() or NavigationServer2D.map_get_iteration_id(navigation_map) == 0: return 0.0
	# Paths may start at a projected mesh point, especially for smaller bodies
	# beside a mesh padded for large animals. Discount that projection distance
	# so pruning remains conservative for the existing path scoring rule.
	return origin.distance_to(NavigationServer2D.map_get_closest_point(navigation_map, origin))


func is_ready() -> bool:
	_rebuild_mesh()
	return navigation_map.is_valid() and NavigationServer2D.map_get_iteration_id(navigation_map) > 0 and NavigationServer2D.region_get_iteration_id(_region) > 0


func request_move(unit: BattleUnit, target: BattleUnit) -> void:
	if not _agents.has(unit) or unit.stats.stationary or not _is_live(target):
		return
	var data: Dictionary = _agents[unit]
	if data.target != target:
		data.target = target
		data.path = PackedVector2Array()
		data.elapsed = REPATH_INTERVAL
		data.facing_origin = unit.get_battle_center()
		data.desired_velocity = Vector2.ZERO
		unit.skin.face_direction(target.get_battle_center() - unit.get_battle_center())


func stop_unit(unit: BattleUnit) -> void:
	if not _agents.has(unit):
		return
	var data: Dictionary = _agents[unit]
	data.target = null
	data.path = PackedVector2Array()
	data.facing_origin = unit.get_battle_center()
	data.desired_velocity = Vector2.ZERO
	NavigationServer2D.agent_set_velocity(data.rid, Vector2.ZERO)
	NavigationServer2D.agent_set_velocity_forced(data.rid, Vector2.ZERO)
	NavigationServer2D.agent_set_avoidance_priority(data.rid, 1.0)


func can_occupy_position(unit: BattleUnit, center: Vector2) -> bool:
	update_occupied_tiles()
	return _can_occupy(unit, center)


func teleport_unit(unit: BattleUnit, center: Vector2, _show_transition := true) -> bool:
	if not _is_live(unit) or not can_occupy_position(unit, center): return false
	stop_unit(unit)
	unit.global_position += center - unit.get_battle_center()
	if _agents.has(unit):
		NavigationServer2D.agent_set_position(_agents[unit].rid, center)
		_agents[unit].elapsed = REPATH_INTERVAL
	_mesh_dirty = true
	update_occupied_tiles()
	_rebuild_mesh()
	return true


func _get_attack_path(unit: BattleUnit, target: BattleUnit) -> PackedVector2Array:
	var empty := PackedVector2Array()
	if not navigation_map.is_valid() or not _is_live(target):
		return empty
	_rebuild_mesh()
	if NavigationServer2D.map_get_iteration_id(navigation_map) == 0:
		return empty
	var origin := unit.get_battle_center()
	if unit.detect_range.is_unit_in_range(target, unit.global_position):
		return PackedVector2Array([origin])
	var target_center := target.get_battle_center()
	var half_size := _body_size(target) * 0.5
	var attack_radius := unit.stats.get_attack_radius(unit.detect_range.base_range_size)
	var melee := unit.stats.is_melee()
	var target_radius := _avoidance_radius(target)
	var center_offset := _center_offset(unit)
	var base_angle := target_center.angle_to_point(origin)
	var best := empty
	var best_score := INF
	var origin_slack := _mesh_origin_slack(origin)
	# The sampling ring turns with the chaser. A narrow opening can fall
	# between samples on the next tick and send it back around the formation.
	# Recheck the previous endpoint first, including range, clearance and route.
	var agent: Dictionary = _agents.get(unit, {})
	var previous: PackedVector2Array = agent.path if agent.get("target") == target else empty
	for sample in range(0 if previous.is_empty() else -1, 16):
		var goal: Vector2
		if sample == -1:
			goal = previous[-1]
		else:
			var direction := Vector2.from_angle(base_angle + TAU * sample / 16.0)
			var edge := target_radius if melee else minf(half_size.x / maxf(absf(direction.x), 0.001), half_size.y / maxf(absf(direction.y), 0.001))
			goal = target_center + direction * (edge + attack_radius - (UnitStats.MELEE_CONTACT_GAP * 0.5 if melee else 8.0))
		# Even a perfectly straight route to this sample cannot improve the
		# current path. Avoid its collision scans and navigation-server query.
		if origin.distance_to(goal) > best_score + origin_slack + 0.001:
			continue
		if not unit.detect_range.is_unit_in_range(target, goal - center_offset) or not _can_approach(unit, goal):
			continue
		var path: PackedVector2Array
		if _has_clear_approach(unit, origin, goal):
			path = PackedVector2Array([origin, goal])
		else:
			# The shared mesh is padded for the largest mover. A smaller animal
			# may safely finish outside that padding, after a body-checked approach.
			var mesh_goal := NavigationServer2D.map_get_closest_point(navigation_map, goal)
			if not _has_clear_approach(unit, mesh_goal, goal):
				continue
			path = NavigationServer2D.map_get_path(navigation_map, origin, mesh_goal, true)
			if path.is_empty() or path[-1].distance_to(mesh_goal) > 2.0:
				continue
			path.append(goal)
		var score := _path_length(path)
		if score < best_score:
			best = path
			best_score = score
	return best


func _has_clear_approach(unit: BattleUnit, from: Vector2, to: Vector2) -> bool:
	# This final/direct segment uses continuous body clearance, never grid cells.
	if not _can_approach(unit, from) or not _can_approach(unit, to):
		return false
	var radius := _avoidance_radius(unit)
	for other: BattleUnit in _agents:
		if other == unit or not _is_live(other):
			continue
		var clearance := radius + _avoidance_radius(other) + 1.0
		var other_center := other.get_battle_center()
		var nearest := Geometry2D.get_closest_point_to_segment(other_center, from, to)
		if nearest.distance_squared_to(other_center) < clearance * clearance:
			return false
		if other.has_meta("synergy_jump_target"):
			for key in ["synergy_jump_origin", "synergy_jump_target"]:
				var reserved := Vector2(other.get_meta(key))
				nearest = Geometry2D.get_closest_point_to_segment(reserved, from, to)
				if nearest.distance_squared_to(reserved) < clearance * clearance:
					return false
	return true


func _on_safe_velocity(safe_velocity: Vector2, unit: BattleUnit) -> void:
	# A callback already queued when the menu opened must not move a piece.
	if not can_process(): return
	if not _is_live(unit) or not _agents.has(unit) or not unit.unit_ai.enabled or unit.stats.stationary:
		return
	var target: BattleUnit = _agents[unit].target as BattleUnit if is_instance_valid(_agents[unit].target) else null
	if not _is_live(target) or unit.detect_range.is_unit_in_range(target, unit.global_position):
		return
	var before := unit.get_battle_center()
	var center := before
	var movement := safe_velocity.limit_length(get_move_speed(unit)) * get_physics_process_delta_time()
	# RVO computes avoidance velocity, not physical collision. Sweep in small
	# increments as a final guard against crossing a body or the arena edge.
	var steps := maxi(1, ceili(movement.length() / 3.0))
	var step := movement / steps
	for index in steps:
		var next := center + step
		if _can_occupy(unit, next):
			center = next
		elif _can_occupy(unit, center + Vector2(step.x, 0)):
			center.x += step.x
		elif _can_occupy(unit, center + Vector2(0, step.y)):
			center.y += step.y
	unit.global_position += center - before
	NavigationServer2D.agent_set_position(_agents[unit].rid, center)
	if center.distance_squared_to(before) > 0.001:
		# RVO separation can push backward for several frames, beyond the travel
		# threshold. Only route-aligned travel can choose the walking direction;
		# keep the physical correction, but do not accumulate it into a turn.
		# A real backward detour has a backward desired velocity and still turns.
		var direction := Vector2.ZERO
		var travel: Vector2 = center - _agents[unit].facing_origin
		var desired: Vector2 = _agents[unit].desired_velocity
		if (center - before).dot(desired) <= 0.0 or travel.dot(desired) <= 0.0:
			_agents[unit].facing_origin = center
		elif travel.length_squared() >= FACING_TRAVEL_DISTANCE * FACING_TRAVEL_DISTANCE:
			direction = travel
			_agents[unit].facing_origin = center
		unit.skin.play_action(&"walk", direction)
	else:
		unit.skin.play_action(&"idle")


func _can_occupy(unit: BattleUnit, center: Vector2, approach_clearance := false) -> bool:
	var size := _body_size(unit)
	var body := Rect2(center - size * 0.5, size).grow(-0.1)
	var radius := _avoidance_radius(unit)
	var bounds_body := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0) if unit.stats.footprint == Vector2i.ONE else body
	if not walkable_bounds.encloses(bounds_body):
		return false
	for other: BattleUnit in _agents:
		if other == unit or not _is_live(other):
			continue
		if _coffin_pair(unit, other):
			continue
		# Approach points also need room for RVO's circle. Fold that stricter
		# test into the same live-body pass instead of scanning the team twice.
		if approach_clearance or (unit.stats.footprint == Vector2i.ONE and other.stats.footprint == Vector2i.ONE):
			var combined_radius := radius + _avoidance_radius(other) + (1.0 if approach_clearance else -0.2)
			if center.distance_squared_to(other.get_battle_center()) < combined_radius * combined_radius:
				return false
		if body.intersects(_body_rect(other).grow(-0.1)):
			return false
		if other.has_meta("synergy_jump_target"):
			var other_size := _body_size(other)
			for key in ["synergy_jump_origin", "synergy_jump_target"]:
				var reserved := Rect2(Vector2(other.get_meta(key)) - other_size * 0.5, other_size).grow(-0.1)
				if body.intersects(reserved):
					return false
	return true


func _can_approach(unit: BattleUnit, center: Vector2) -> bool:
	return _can_occupy(unit, center, true)


func _coffin_pair(first: BattleUnit, second: BattleUnit) -> bool:
	for pair: Array in [[first, second], [second, first]]:
		var host = pair[0].get_meta("coffin_host") if pair[0].has_meta("coffin_host") else null
		if host is WeakRef and host.get_ref() == pair[1]:
			return true
	return false


func _avoidance_radius(unit: BattleUnit) -> float:
	return unit.stats.get_body_radius()


func _largest_moving_radius() -> float:
	var radius := BODY_RADIUS
	for unit: BattleUnit in _agents.keys():
		if _is_live(unit) and not unit.stats.stationary and unit.can_auto_attack():
			radius = maxf(radius, _avoidance_radius(unit))
	return radius


func _avoidance_outline(unit: BattleUnit) -> PackedVector2Array:
	var points := PackedVector2Array()
	# Enclose the RVO circle, including the space between polygon vertices.
	var radius := (_avoidance_radius(unit) + 1.0) / cos(PI / 24.0)
	for index in 24:
		points.append(unit.get_battle_center() + Vector2.from_angle(TAU * index / 24.0) * radius)
	return points


func _body_size(unit: BattleUnit) -> Vector2:
	return (unit.get_node("CollisionShape2D").shape as RectangleShape2D).size


func get_move_speed(unit: BattleUnit) -> float:
	if not unit.can_act() or (unit.effects and unit.effects.strongest("movement_locked")>0): return 0.0
	var bonus: float = unit.effects.strongest("move_speed_bonus") if unit.effects else 0.0
	var terrain_multiplier := 1.0
	if is_instance_valid(unit.battlefield_terrain) and unit.battlefield_terrain.in_quicksand(unit):
		terrain_multiplier = preload("res://data/campaign/battlefield_terrain_rules.gd").SAND_MOVE_MULTIPLIER
	var synergy := unit.get_synergy()
	var evolution_speed: float = synergy.movement_speed_multiplier(unit) if synergy else 1.0
	return MOVE_SPEED * unit.get_movement_slow_multiplier() * (1.0+bonus) * terrain_multiplier * evolution_speed

func move_actor_towards_point(actor: BattleUnit, point: Vector2, distance: float) -> float:
	if not _is_live(actor) or distance <= 0 or not navigation_map.is_valid(): return 0.0
	_rebuild_mesh()
	var start := actor.get_battle_center()
	var goal := walkable_bounds.get_center() + (point-walkable_bounds.get_center())
	goal.x = clampf(goal.x,walkable_bounds.position.x+actor.stats.get_body_radius(),walkable_bounds.end.x-actor.stats.get_body_radius())
	goal.y = clampf(goal.y,walkable_bounds.position.y+actor.stats.get_body_radius(),walkable_bounds.end.y-actor.stats.get_body_radius())
	var path := NavigationServer2D.map_get_path(navigation_map,start,goal,true)
	if path.is_empty(): return 0.0
	stop_unit(actor)
	var center := start
	var budget := distance
	for waypoint: Vector2 in path:
		while budget > 0.001 and center.distance_to(waypoint)>0.5:
			var step := minf(3.0,minf(budget,center.distance_to(waypoint)))
			var next := center.move_toward(waypoint,step)
			if not _can_occupy(actor,next):
				actor.global_position = center-_center_offset(actor)
				return start.distance_to(center)
			center = next
			budget -= step
	actor.global_position = center-_center_offset(actor)
	if start.distance_to(center)>0.1 and actor.skin.current_action != &"attack": actor.skin.face_direction(center-start)
	return start.distance_to(center)


func _body_rect(unit: BattleUnit) -> Rect2:
	var size := _body_size(unit)
	return Rect2(unit.get_battle_center() - size * 0.5, size)


func _center_offset(unit: BattleUnit) -> Vector2:
	return Vector2(unit.stats.footprint - Vector2i.ONE) * Arena.HALF_CELL_SIZE


func _rect_outline(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _path_length(path: PackedVector2Array) -> float:
	var length := 0.0
	for index in range(1, path.size()):
		length += path[index - 1].distance_to(path[index])
	return length


func _is_live(unit: BattleUnit) -> bool:
	return is_instance_valid(unit) and unit.is_inside_tree() and not unit.combat_finished and not unit.is_dying and not unit.is_queued_for_deletion()
