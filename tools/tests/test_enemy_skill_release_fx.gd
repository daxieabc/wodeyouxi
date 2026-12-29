extends SceneTree
## The actual counter ability applies its debuff without adding a cosmetic effect.

var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_expect(OS.get_user_data_dir().contains("enemy_visuals_off"), "this check uses isolated profiles")
	if not failures.is_empty():
		_finish()
		return
	var battle_unit := load("res://scenes/battle_unit/battle_unit.tscn") as PackedScene
	var caster = battle_unit.instantiate()
	caster.stats = load("res://data/enemies/goblin_raider.tres")
	root.add_child(caster)
	caster.stats.reset_health()
	var target = battle_unit.instantiate()
	target.stats = load("res://data/units/orange_cat.tres")
	root.add_child(target)
	target.stats.reset_health()
	target.position = Vector2(120, 80)
	var body_material := target.skin.material as ShaderMaterial
	var counter: Node2D = load("res://custom_nodes/enemy_counter_combat.gd").new()
	root.add_child(counter)
	counter._complete_action({
		"actor": weakref(caster), "target": weakref(target), "kind": "sunder", "power": .22,
		"rules": {"duration": 4.0},
	})
	_expect(is_equal_approx(target.effects.strongest("armor_reduction"), 0.22), "the real enemy ability still applies its armor debuff")
	_expect(body_material != null and body_material.shader == preload("res://assets/shaders/animal_pixel_resolve.gdshader")
		and target.skin.material == body_material and get_nodes_in_group("enemy_skill_release_fx").is_empty(),
		"ordinary enemy release creates neither a status shader nor a cosmetic effect")

	counter.queue_free()
	target.queue_free()
	caster.queue_free()
	await process_frame
	_finish()


func _expect(ok: bool, detail: String) -> void:
	if not ok:
		failures.append(detail)
		push_error(detail)


func _finish() -> void:
	print("ENEMY COSMETIC REMOVAL ", JSON.stringify({"failures": failures, "passed": failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)

