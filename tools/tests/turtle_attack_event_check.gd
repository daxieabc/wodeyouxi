extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production actors and AutoAttackState only; no playable testing mode.
var observed_actor: Node
var receipts: Array[Dictionary] = []
var coverage: Array[Dictionary] = []

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA user data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		for direction in 8:
			await verify_attack(tier, direction)
	var report := {"animal":"turtle", "action":"attack", "passed":failures.is_empty(), "failures":failures, "coverage":coverage, "user_data_dir":OS.get_user_data_dir(), "skill_body":"Not installed or validated by this attack-only fixture."}
	var output := FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/turtle_attack_event_validation.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t"))
	output.close()
	finish()

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() == FX:
		receipts.append({"kind":node.kind, "family":node.effect_key, "facing":str(node.facing), "source":node.source_id, "target":node.target_id, "frame":observed_actor.skin.frame, "clip":str(observed_actor.skin.animation)})

func verify_attack(tier: int, direction_index: int) -> void:
	var animal = make_unit("turtle",Vector2(400,450))
	animal.stats.tier = tier
	animal.skin.configure(animal.stats)
	observed_actor = animal
	var direction: String = animal.skin.DIRECTIONS[direction_index]
	var aim := Vector2.RIGHT.rotated(direction_index * PI / 4.0)
	var enemy = make_unit("goat",Vector2.ZERO,true)
	enemy.position = animal.get_battle_center() + aim * 40.0 - Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	await process_frame
	check(animal.detect_range.is_unit_in_range(enemy,animal.global_position), "tier%d %s: real target inside melee range" % [tier,direction])
	emitted.clear()
	receipts.clear()
	legacy_count = 0
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var expected_damage: int = roundi(animal.get_basic_attack_damage())
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(animal,enemy)
	state.enter()
	animal.attack_timer.stop()
	animal.skin.play_action(&"attack",aim,.28)
	check(animal.skin.animation == StringName("attack_"+direction), "tier%d %s: new directional body selected" % [tier,direction])
	await create_timer(.40).timeout
	state.exit()
	node_added.disconnect(observe)
	check(enemy.stats.health == before-expected_damage, "tier%d %s: exactly one real damage packet" % [tier,direction])
	check(int(emitted.get("release",0)) == 1 and int(emitted.get("impact",0)) == 1, "tier%d %s: one release and one hit effect" % [tier,direction])
	var releases: Array = receipts.filter(func(r):return r.kind == "release")
	var impacts: Array = receipts.filter(func(r):return r.kind == "impact")
	check(releases.size() == 1 and releases[0].family == "small_bite" and releases[0].frame == 4 and releases[0].clip == "attack_"+direction and releases[0].facing == direction, "tier%d %s: small bite bound to frame4 and actual direction" % [tier,direction])
	check(impacts.size() == 1 and impacts[0].family == "blunt_hit" and impacts[0].frame == 4 and impacts[0].target == enemy.get_instance_id(), "tier%d %s: blunt hit belongs to actual victim at contact" % [tier,direction])
	check(get_nodes_in_group("battle_projectiles").is_empty(), "tier%d %s: no spurious ranged projectile" % [tier,direction])
	check(legacy_count == 0, "tier%d %s: no duplicate legacy effects" % [tier,direction])
	coverage.append({"tier":tier, "direction":direction, "damage":before-enemy.stats.health, "expected_damage":expected_damage, "receipts":receipts.duplicate(true)})
	animal.queue_free()
	enemy.queue_free()
	await process_frame
	await process_frame
