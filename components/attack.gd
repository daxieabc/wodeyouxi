class_name Attack
extends Node

@export var parent: Node2D
@export var anchor: Node2D
@export var spawn_point: Node2D
@export var spawner: SceneSpawner


func attack(target: Vector2) -> Node2D:
	var angle := parent.global_position.direction_to(target).angle()
	anchor.rotation = angle
	var attack_scene := spawner.spawn_scene(get_tree().root) as Node2D
	attack_scene.global_position = spawn_point.global_position
	attack_scene.rotation = angle
	if attack_scene is Projectile and parent is BattleUnit:
		attack_scene.hitbox.source = parent.combat_source()
		var body: Rect2 = parent.skin.rest_body_rect
		var center: Vector2 = parent.skin.global_position + body.get_center() + parent.skin.body_motion_offset()
		var origin := center + Vector2.from_angle(angle) * body.size * 0.45
		attack_scene.show_release(origin, target, GameSettings.values.get("reduce_motion", false))
	
	return attack_scene
