@tool
class_name Projectile
extends Node2D

const CRUISE_TAIL := 16.0

@export var speed: int

var hitbox: HitBox : set = set_hitbox
var visibility_notifier: VisibleOnScreenNotifier2D : set = set_visibility_notifier
var target: Vector2 : set = set_target
var direction: Vector2
var _tail_angle := 0.0
var _tail_length := 0.0
var _tail_color := Color("ffbd6b")


## The scene art rides the real hitbox. Only the short paint stroke behind it
## bridges the gap from the shooter's silhouette to the fixed attack marker.
func show_release(origin: Vector2, aim: Vector2, reduced_motion: bool) -> void:
	var flight := global_position.direction_to(aim)
	if flight.is_zero_approx(): return
	_tail_angle = angle_difference(global_rotation, flight.angle())
	for child in get_children():
		if child is Sprite2D or child is AnimatedSprite2D or child is Polygon2D or child is Line2D:
			# Large casters can launch off-axis. Preserve the authored rotation
			# of the fireball and never turn the collision shape or notifier.
			child.rotation += _tail_angle
			if child is Polygon2D:
				_tail_color = child.color
	if reduced_motion: return
	_tail_length = clampf((global_position - origin).dot(flight), CRUISE_TAIL, 40.0)
	queue_redraw()


func _draw() -> void:
	if _tail_length <= 0.0: return
	draw_set_transform(Vector2.ZERO, _tail_angle)
	var length := roundf(_tail_length)
	var core := roundf(length * 0.72)
	draw_rect(Rect2(-length, -1, length, 2), Color(_tail_color, 0.36))
	draw_rect(Rect2(-core, -1, core, 2), Color(_tail_color, 0.65))


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		add_to_group("battle_projectiles")
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func _physics_process(delta: float) -> void:
	if not target:
		return
	
	global_position += direction * speed * delta
	if _tail_length > CRUISE_TAIL:
		_tail_length = move_toward(_tail_length, CRUISE_TAIL, speed * delta * 0.6)
		queue_redraw()


func _get_configuration_warnings() -> PackedStringArray:
	if not hitbox or not visibility_notifier:
		return ["Projectiles need to have HitBox and VisibleOnScreenNotifier2D children nodes!"]
	else:
		return []


func set_hitbox(value: HitBox) -> void:
	hitbox = value
	update_configuration_warnings()


func set_visibility_notifier(value: VisibleOnScreenNotifier2D) -> void:
	visibility_notifier = value
	update_configuration_warnings()


func set_target(value: Vector2) -> void:
	target = value
	direction = global_position.direction_to(target)


func _on_child_entered_tree(child: Node) -> void:
	if not hitbox and child is HitBox:
		hitbox = child as HitBox
		hitbox.hit.connect(queue_free)
	
	if not visibility_notifier and child is VisibleOnScreenNotifier2D:
		visibility_notifier = child as VisibleOnScreenNotifier2D
		visibility_notifier.screen_exited.connect(queue_free)


func _on_child_exiting_tree(child: Node) -> void:
	if not Engine.is_editor_hint():
		return
	
	if child == hitbox:
		hitbox.hit.disconnect(queue_free)
		hitbox = null
	
	if child == visibility_notifier:
		visibility_notifier.screen_exited.disconnect(queue_free)
		visibility_notifier = null
	
