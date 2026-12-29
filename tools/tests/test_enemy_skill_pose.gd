extends SceneTree
## Exercises the production UnitSprite with an isolated eight-pose skill fixture.
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(OS.get_user_data_dir().contains("enemy_skill_pose"), "test requires isolated player data")
	if not failures.is_empty():
		_finish()
		return
	var skin = load("res://custom_nodes/unit_sprite.gd").new()
	for method in ["begin_enemy_skill_pose", "release_enemy_skill_pose", "end_enemy_skill_pose"]:
		_check(skin.has_method(method), "UnitSprite exposes " + method)
	if not failures.is_empty():
		skin.free()
		_finish()
		return
	Engine.max_fps = 120
	var stats = load("res://data/enemies/goblin_raider.tres").duplicate()
	var animations: SpriteFrames = stats.get_sprite_frames().duplicate()
	var poses := _add_skill(animations, &"skill_pull_left")
	_add_skill(animations, &"skill_王杖重击_right")
	stats.sprite_frames = animations
	skin.self_modulate = Color(0.78, 0.92, 0.81, 0.75)
	root.add_child(skin)
	skin.configure(stats)
	var body_tint: Color = skin.self_modulate
	var impacts: Array[int] = []
	skin.impact.connect(func(): impacts.append(skin.frame))
	_check(skin.begin_enemy_skill_pose("missing", Vector2.LEFT, 0.12) == 0, "missing art does not replace the base pose")
	_check(skin.begin_enemy_skill_pose("pull", Vector2.RIGHT, 0.12) == 0, "a missing direction is not silently mirrored")
	skin.play_action(&"attack", Vector2.RIGHT, 0.45)
	var original_frame: int = skin.frame
	var token: int = skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.12)
	var layer := skin.get_node_or_null("EnemySkillPose") as Sprite2D
	_check(token > 0 and layer != null and layer.is_visible_in_tree(), "an authored native skill starts an independent body layer")
	if not layer:
		skin.queue_free()
		_finish()
		return
	_check(layer.texture == poses[0], "starts at skill pose zero")
	_check(skin.animation == &"attack_right" and skin.facing == &"right" and skin.frame == original_frame,
		"opposite skill facing does not restart or re-aim an ordinary attack")
	_check(skin.self_modulate == body_tint and layer.self_modulate == body_tint,
		"the visual layer preserves the original tint and does not hide it from other effects")
	var skill_scale: float = stats.get_sprite_scale(layer.texture)
	_check(layer.offset.is_equal_approx(stats.get_sprite_offset(layer.texture))
		and is_equal_approx(layer.scale.x * skin.scale.x, skill_scale),
		"authored skill texture uses its real scale and baseline")
	await create_timer(0.18).timeout
	_check(layer.texture == poses[3], "elapsed windup cannot display release until its actual controller callback")
	skin.release_enemy_skill_pose(token, true)
	_check(layer.texture == poses[4], "the real release forces authored exposure four immediately")
	await create_timer(0.38).timeout
	_check(layer.texture == poses[4] and layer.is_visible_in_tree(), "sustained action holds its release pose until channel end")
	var expected: int = animations.get_meta("impact_frames", {}).get("attack_right", 2)
	_check(impacts == [expected] and skin.current_action == &"idle",
		"the concurrent ordinary strike still lands once and finishes independently")
	skin.end_enemy_skill_pose(token)
	await create_timer(0.12).timeout
	_check(layer.is_visible_in_tree() and layer.texture in poses.slice(5, 8), "channel end plays its authored recovery exposures")
	await create_timer(0.20).timeout
	_check(not layer.is_visible_in_tree() and skin.self_modulate == body_tint, "finished recovery restores the ordinary body and tint")

	var older: int = skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.32)
	_check(skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.0, true) == 0, "a reactive flash cannot overwrite an active warning")
	var latest: int = skin.begin_enemy_skill_pose("王杖重击", Vector2.ZERO, 0.32)
	_check(latest > older, "a new active warning owns a fresh token and can use its exact Chinese key")
	var new_texture := layer.texture
	skin.release_enemy_skill_pose(older)
	skin.end_enemy_skill_pose(older, true)
	_check(layer.is_visible_in_tree() and layer.texture == new_texture, "stale callbacks cannot release or clear the current pose")
	skin.end_enemy_skill_pose(latest, true)
	_check(not layer.is_visible_in_tree() and impacts.size() == 1, "interruption clears the visual layer without a basic impact")

	var next: int = skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.2)
	skin.release_enemy_skill_pose(next)
	skin.configure(stats)
	_check(not layer.is_visible_in_tree(), "reconfigure clears an active recovery")
	var frozen_token: int = skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.2)
	_check(frozen_token > next, "reused actor does not accept tokens from the earlier configuration")
	skin.freeze(true)
	_check(not layer.is_visible_in_tree() and skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.2) == 0,
		"freezing cleans up the overlay and keeps frozen combat actors silent")
	skin.configure(stats)
	skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.2)
	skin.play_action(&"death", Vector2.RIGHT)
	_check(not layer.is_visible_in_tree() and skin.current_action == &"death"
		and skin.begin_enemy_skill_pose("pull", Vector2.LEFT, 0.2) == 0, "death shows and retains the real corpse animation")
	skin.queue_free()
	await process_frame
	_finish()


func _add_skill(animations: SpriteFrames, name: StringName) -> Array[Texture2D]:
	animations.add_animation(name)
	animations.set_animation_speed(name, 10.0)
	animations.set_animation_loop(name, false)
	var poses: Array[Texture2D] = []
	for index in range(8):
		var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		image.fill(Color.from_hsv(float(index) / 8.0, 0.7, 0.8))
		var tex := ImageTexture.create_from_image(image)
		tex.set_meta("v13_anchor", Vector2(0.5, 0.75))
		tex.set_meta("v13_draw_scale", 1.2)
		animations.add_frame(name, tex)
		poses.append(tex)
	return poses


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _finish() -> void:
	print("ENEMY SKILL POSE: ", JSON.stringify({"passed": failures.is_empty(), "failures": failures}))
	quit(0 if failures.is_empty() else 1)
