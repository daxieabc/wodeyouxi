extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production combat components. Run headless with --fixed-fps 60 and isolated user data.

var releases := 0
var checks := 0


func _run() -> void:
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	var settings = root.get_node("GameSettings")
	var old_reduced: bool = settings.values.reduce_motion
	for pace in [1.5, 3.0]:
		Engine.time_scale = pace
		# The current process delta was calculated using the previous time scale.
		# Begin every case at the same point in a fresh, fixed-rate frame.
		await process_frame
		await process_frame
		for id in ["orange_cat", "goat", "elephant"]:
			settings.values.reduce_motion = false
			var normal := await _swing(id, false)
			var kill := await _swing(id, true)
			settings.values.reduce_motion = true
			var reduced := await _swing(id, true)
			print("%s %.1fx frames to contact (ordinary, lethal, reduced) %d %d %d" % [id, pace, normal, kill, reduced])
			check(normal == kill and kill == reduced, "%s %.1fx: motion cannot change the release deadline" % [id, pace])
	Engine.time_scale = 1.0
	settings.values.reduce_motion = false
	await _focus_fire()
	await _interrupt()
	settings.values.reduce_motion = old_reduced
	print("MELEE CONTACT ", JSON.stringify({"attacks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)


func _swing(id: String, lethal: bool) -> int:
	var attacker = make_unit(id, Vector2(200, 200))
	var target = make_unit("goat", Vector2(246, 200), true)
	var reduced: bool = root.get_node("GameSettings").values.reduce_motion
	var start: Vector2 = attacker.get_battle_center()
	var end: Vector2 = target.get_battle_center()
	target.stats.health = 1 if lethal else 1000
	var expected: int = 0 if lethal else 990
	var weight := ["orange_cat", "goat", "elephant"].find(id)
	check(attacker.skin.impact_weight() == weight, id + ": has the expected contact weight")
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(attacker, target)
	state.enter()
	attacker.attack_timer.stop()
	releases = 0
	attacker.skin.impact.connect(func(): releases += 1)
	state._attack()
	var gap: float = attacker.get_attack_interval()
	var ticks := 0
	while releases == 0 and ticks < 40:
		ticks += 1
		await process_frame
	check(releases == 1 and target.stats.health == expected, id + ": one packet on the authored release frame")
	check(attacker.skin.frame == 4 and attacker.skin.current_action == &"attack", id + ": fifth pose reaches contact")
	check(is_equal_approx(attacker.get_attack_interval(), gap), id + ": attack interval unchanged")
	check((attacker.skin.speed_scale == 0.0) == (not reduced), id + ": local hold follows reduced motion")
	var push: Vector2 = target.skin.body_motion_offset()
	check(push.is_zero_approx() if reduced else push.x > 0.0, id + ": body reacts along the incoming direction")
	check(attacker.get_battle_center() == start and target.get_battle_center() == end, id + ": no movement of collision centers")
	state.exit()
	attacker.skin.play_action(&"idle", Vector2.LEFT)
	attacker.skin.play_action(&"walk", Vector2.LEFT)
	check(attacker.skin.current_action == &"attack" and attacker.skin.facing == &"right", id + ": AI retarget does not cut the contact frame")
	var saw_recovery := false
	for step in 35:
		await process_frame
		if attacker.skin.current_action != &"attack": break
		if attacker.skin.frame > 4: saw_recovery = true
	check(saw_recovery and attacker.skin.current_action == &"idle" and attacker.skin.facing == &"left", id + ": recovery finishes facing the next target")
	check(releases == 1, id + ": no duplicate release while recovering")
	attacker.queue_free()
	if is_instance_valid(target): target.queue_free()
	await process_frame
	checks += 1
	return ticks


func _focus_fire() -> void:
	var actor = make_unit("goat", Vector2(220, 220))
	var enemy = make_unit("elephant", Vector2(178, 220), true)
	var packet: Dictionary = enemy.combat_source()
	packet.normal_attack = true
	var before: Vector2 = actor.skin.offset
	for flag in ["dot", "reflected", "transfer", "terrain", "leader_skill"]:
		packet[flag] = true
		actor._on_hurt(1, packet)
		packet.erase(flag)
		check(actor.skin.body_motion_offset().is_zero_approx(), flag + ": no false knockback")
	actor.effects.add_shield("contact", 10, 1.0)
	var health: int = actor.stats.health
	actor._on_hurt(10, packet)
	var blocked: float = actor.skin.body_motion_offset().length()
	check(actor.stats.health == health and blocked > 0, "shield has a light contact and no health loss")
	actor._on_hurt(10, packet)
	var peak: Vector2 = actor.skin.body_motion_offset()
	check(peak.x > blocked, "direct hit is stronger than a block")
	enemy.position.x += 85
	for i in 10: actor._on_hurt(1, packet)
	check(actor.skin.body_motion_offset() == peak, "simultaneous hits cannot stack or reverse the impulse")
	await create_timer(.28).timeout
	check(actor.skin.body_motion_offset().is_zero_approx() and actor.skin.offset.is_equal_approx(before), "recoil settles without drift")
	actor.queue_free()
	enemy.queue_free()
	await process_frame


func _interrupt() -> void:
	var actor = make_unit("elephant", Vector2(200,200))
	var target = make_unit("goat", Vector2(246,200), true)
	for action in ["cast", "attack", "freeze", "death"]:
		var state = _play_attack(actor, target)
		actor.skin.set_frame_and_progress(4, 0.0)
		state.exit()
		check(actor.skin.speed_scale == 0.0, "confirmed contact before " + action)
		match action:
			"cast":
				actor.skin.play_cast(Vector2.LEFT, .25)
				check(actor.skin.current_action == &"cast" and actor.skin.speed_scale > 0, "skills can start immediately")
			"attack":
				actor.skin.play_action(&"attack", Vector2.LEFT, .22)
				check(actor.skin.frame == 0 and actor.skin.speed_scale > 0, "next attack starts on time")
			"freeze":
				actor.skin.face_direction(Vector2.DOWN)
				actor.skin.freeze(true)
				check(actor.skin.frozen and actor.skin.current_action == &"idle" and actor.skin.facing == &"down", "review clears contact and faces the viewer")
				actor.skin.configure(actor.stats)
			"death":
				actor.skin.play_action(&"death")
				check(actor.skin.death_locked and actor.skin.speed_scale > 0, "death overrides contact")
	actor.queue_free()
	target.queue_free()
	await process_frame
