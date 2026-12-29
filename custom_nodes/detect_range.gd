class_name DetectRange
extends Area2D

@export var col_shape: CollisionShape2D
@export var base_range_size: float
@export var stats: UnitStats:
	set(value):
		stats = value
		collision_layer = 4 * stats.get_team_collision_layer()
		collision_mask = stats.get_team_collision_mask()
		
		var shape := CircleShape2D.new()
		shape.radius = stats.get_attack_radius(base_range_size)
		col_shape.shape = shape


func is_unit_in_range(unit: BattleUnit, from_position: Vector2) -> bool:
	if not is_instance_valid(unit) or unit.is_dying or unit.is_queued_for_deletion():
		return false
	from_position += position
	var radius := stats.get_attack_radius(base_range_size)
	if stats.is_melee():
		# Match the circular clearance used by avoidance, including large bosses.
		var contact_distance := radius + unit.stats.get_body_radius()
		return from_position.distance_squared_to(unit.get_battle_center()) <= contact_distance * contact_distance + 0.001
	# Ranged attacks retain their existing circle-versus-hurtbox reach.
	var body := unit.get_node("CollisionShape2D") as CollisionShape2D
	var rectangle := body.shape as RectangleShape2D
	var half_size := rectangle.size * 0.5
	var local_point := body.to_local(from_position)
	var nearest := body.to_global(local_point.clamp(-half_size, half_size))
	return from_position.distance_squared_to(nearest) <= radius * radius + 0.001
