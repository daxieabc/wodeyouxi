extends SceneTree
## Exercise the real attack marker, independent flight direction and authored art.

const PROJECTILES := "res://scenes/_projectiles/"
var failures: Array[String] = []
var shots := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var settings = root.get_node("GameSettings")
	var original: bool = settings.values.get("reduce_motion", false)
	var caster = load("res://scenes/battle_unit/battle_unit.tscn").instantiate()
	caster.stats = load("res://data/units/crow.tres").duplicate()
	root.add_child(caster)
	caster.position = Vector2(450, 360)
	var anchor = caster.ranged_attack.anchor
	for file in ResourceLoader.list_directory(PROJECTILES):
		if not file.ends_with(".tscn"): continue
		var scene: PackedScene = load(PROJECTILES + file)
		caster.ranged_attack.spawner.scene = scene
		var reference := scene.instantiate()
		for i in 8:
			var aim := Vector2.from_angle(i * PI / 4.0)
			settings.values.reduce_motion = false
			anchor.position = Vector2.ZERO
			_check_shot(caster, reference, aim, false)
			# The same offset as a 2x2 caster. Geometry and travel headings differ.
			settings.values.reduce_motion = true
			anchor.position = Vector2(32, 32)
			_check_shot(caster, reference, aim, true)
		reference.free()
	settings.values.reduce_motion = original
	caster.free()
	if shots == 0 or not get_nodes_in_group("battle_projectiles").is_empty():
		failures.append("Expected nonempty coverage and no surviving projectiles")
	print(JSON.stringify({"shots": shots, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _check_shot(caster, reference: Node, aim: Vector2, reduced: bool) -> void:
	shots += 1
	var target: Vector2 = caster.global_position + aim * 210.0
	var shot = caster.ranged_attack.attack(target)
	shot.target = target
	var start: Vector2 = caster.ranged_attack.anchor.global_position + aim * 48.0
	var flight := start.direction_to(target)
	var ok: bool = shot.global_position.is_equal_approx(start) and shot.speed == reference.speed
	ok = ok and shot.hitbox.global_position.is_equal_approx(start) and shot.visibility_notifier.is_visible_in_tree()
	ok = ok and is_zero_approx(angle_difference(shot.hitbox.global_rotation, aim.angle()))
	ok = ok and shot.hitbox.source.actor.get_ref() == caster
	ok = ok and (shot._tail_length == 0.0 if reduced else shot._tail_length > 0.0)
	var parts := 0
	for art in reference.get_children():
		if art is Polygon2D or art is Sprite2D or art is AnimatedSprite2D or art is Line2D:
			var live = shot.get_child(art.get_index())
			parts += 1
			ok = ok and live.is_visible_in_tree()
			ok = ok and absf(angle_difference(live.global_rotation, flight.angle() + art.rotation)) < 0.0001
	shot._physics_process(1.0 / 60.0)
	var expected: Vector2 = start + flight * reference.speed / 60.0
	ok = ok and shot.global_position.is_equal_approx(expected)
	if not ok or parts == 0:
		failures.append("%s aim %s reduced %s" % [shot.scene_file_path, aim, reduced])
	shot.free()
