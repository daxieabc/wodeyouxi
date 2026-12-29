extends SceneTree
## Headless regression of production BattleUnit, UnitSprite and projectile paths.
var FX
var PROFILES
var UNIT
var failures: Array[String] = []
var emitted: Dictionary = {}
var legacy_count := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "test uses isolated user data")
	if not failures.is_empty():
		finish()
		return
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	node_added.connect(observe)
	var cat = make_unit("orange_cat", Vector2(200, 200))
	var enemy = make_unit("cow", Vector2(240, 200), true)
	await process_frame
	await _real_attack(cat, enemy)
	await _real_ranged_attack(enemy)
	await _real_animal_skill(enemy)
	_battle_statuses(enemy)
	check(emitted.is_empty() and legacy_count == 0, "combat never instantiates the retired painters")
	check(get_nodes_in_group("battle_attack_effects").is_empty(), "combat leaves no retired effect nodes")
	cat.queue_free()
	enemy.queue_free()
	await process_frame
	finish()


func make_unit(id: String, at: Vector2, enemy := false):
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/" + id + ".tres").duplicate()
	unit.stats.team = 1 if enemy else 0
	unit.stats.max_health.assign([1000, 1000, 1000])
	unit.stats.attack_damage.assign([10, 10, 10])
	unit.stats.armor = 0
	unit.stats.magic_resist = 0
	root.add_child(unit)
	unit.stats.health = 1000
	unit.position = at
	unit.add_to_group("enemy_units" if enemy else "player_units")
	unit.collision_layer = 0
	unit.hurt_box.collision_layer = 0
	unit.hurt_box.collision_mask = 0
	return unit


func observe(node: Node) -> void:
	var script: Script = node.get_script()
	if script == FX:
		emitted[node.kind] = int(emitted.get(node.kind, 0)) + 1
	elif script and script.resource_path.get_file() == "attack_visual.gd":
		legacy_count += 1


func _real_attack(cat, enemy) -> void:
	var before: int = enemy.stats.health
	var state = _play_attack(cat, enemy)
	check(cat.skin.current_action == &"attack", "normal melee body action started")
	await create_timer(0.35).timeout
	state.exit()
	check(enemy.stats.health == before - 10, "one real attack animation deals exactly one melee hit")


func _real_ranged_attack(enemy) -> void:
	var mouse = make_unit("mouse", Vector2(200, 450))
	enemy.position = Vector2(360, 450)
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	var before: int = enemy.stats.health
	var state = _play_attack(mouse, enemy)
	var projectiles := get_nodes_in_group("battle_projectiles")
	for attempt in 40:
		if not projectiles.is_empty():
			break
		await physics_frame
		projectiles = get_nodes_in_group("battle_projectiles")
	check(projectiles.size() == 1, "one real ranged strike fires one physical projectile")
	check(enemy.stats.health == before, "ranged damage waits for the physical contact")
	if projectiles.size() == 1:
		var projectile = projectiles[0]
		var start: Vector2 = projectile.global_position
		var art_count := 0
		for child in projectile.get_children():
			if child is Sprite2D or child is AnimatedSprite2D or child is Polygon2D or child is Line2D:
				art_count += 1
				check(child.is_visible_in_tree(), "the physical projectile carries its own visible artwork")
		check(art_count > 0 and projectile.visibility_notifier.visible, "flight notifier stays active")
		await physics_frame
		await physics_frame
		check(is_instance_valid(projectile) and projectile.global_position.distance_to(start) > 0.0,
			"the visible projectile travels before collision")
	await create_timer(0.65).timeout
	state.exit()
	check(enemy.stats.health == before - 10, "physical contact deals exactly one ranged hit")
	check(get_nodes_in_group("battle_projectiles").is_empty(), "collision removes the projectile")
	enemy.hurt_box.collision_layer = 0
	enemy.hurt_box.collision_mask = 0
	mouse.queue_free()
	await process_frame


func _play_attack(actor, target):
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, target)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack", Vector2.RIGHT, 0.22)
	return state


func _real_animal_skill(enemy) -> void:
	var frog = make_unit("frog", Vector2(300, 450))
	var service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.prepare_team([frog], [enemy], "animal_combat_fx_removal")
	var context: Dictionary = service.start_skill(frog)
	check(not context.is_empty(), "a real animal skill prepares")
	if not context.is_empty():
		var before: int = enemy.stats.health
		check(service.resolve_skill(frog, context), "the animal skill resolves")
		check(enemy.stats.health < before and enemy.effects.debuffs.has("animal_frog"),
			"resolution applies damage and the real slow")
	service.stop()
	service.queue_free()
	frog.queue_free()
	await process_frame


func _battle_statuses(enemy) -> void:
	enemy.effects.cleanse()
	var original: Material = enemy.skin.material
	var before: int = enemy.stats.health
	check(enemy.effects.add_shield("qa_guard", 30, 0.5), "combat accepts a real shield")
	enemy._on_hurt(10)
	check(enemy.stats.health == before and enemy.effects.shield_total() == 20, "shield absorbs damage")
	enemy.effects.tick(0.6)
	check(enemy.effects.shield_total() == 0, "shield still expires")

	enemy.stats.armor = 30
	enemy.stats.magic_resist = 50
	enemy.effects.add_debuff("enemy_sunder", {"armor_reduction": 0.20}, 0.1)
	enemy.effects.add_debuff("animal_orca", {"magic_resist_reduction": 0.18}, 4.0)
	enemy.effects.add_debuff("enemy_blight", {"healing_reduction": 0.30}, 4.0)
	check(is_equal_approx(enemy.get_resistance(), 24.0) and is_equal_approx(enemy.get_resistance(true), 41.0),
		"armor and magic resistance reductions still affect combat")
	enemy.stats.health = 500
	check(enemy.heal(100) == 70, "healing reduction still affects accepted healing")
	check(enemy.skin.material == original and _body_shader_mask(enemy.skin) == 0,
		"active debuffs leave the existing sprite material untouched")
	enemy.effects.tick(0.2)
	check(is_equal_approx(enemy.get_resistance(), 30.0), "armor reduction expires independently")
	check(enemy.effects.cleanse() and is_equal_approx(enemy.get_resistance(true), 50.0)
		and enemy.heal(100) == 100, "cleansing removes the remaining debuffs")


func _body_shader_mask(skin) -> int:
	if skin.material is ShaderMaterial:
		var parameter: Variant = skin.material.get_shader_parameter("body_status_mask")
		if parameter != null:
			return int(parameter)
	return 0


func finish() -> void:
	print(JSON.stringify({"passed": failures.is_empty(), "failures": failures}))
	quit(0 if failures.is_empty() else 1)
