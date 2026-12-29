extends SceneTree
## UnitSprite timing only: no scene substitution, saves, damage or audio.
var failures: Array[String] = []
var impacts := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var sprite = load("res://custom_nodes/unit_sprite.gd").new()
	root.add_child(sprite)
	check(sprite.has_method("play_cast"), "cast poses need release timing aligned to actual skill windup")
	if not sprite.has_method("play_cast"):
		sprite.queue_free()
		quit(1)
		return
	var image := Image.create(8,8,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var texture := ImageTexture.create_from_image(image)
	var frames := SpriteFrames.new()
	frames.clear_all()
	for clip in ["attack_right","cast_down","idle_right","idle_down","walk_right","death_right"]:
		frames.add_animation(clip)
		frames.set_animation_loop(clip, clip.begins_with("idle") or clip.begins_with("walk"))
		frames.set_animation_speed(clip,10.0)
		for index in 4:
			frames.add_frame(clip,texture,2.0 if index == 0 else 1.0)
	frames.set_meta("impact_frames",{"attack_right":2,"cast_down":2})
	sprite.sprite_frames = frames
	sprite.impact.connect(func(): impacts += 1)
	sprite.play_cast(Vector2.RIGHT,.3)
	check(sprite.animation == &"attack_right", "missing dedicated cast deliberately reuses matching attack direction")
	check(is_equal_approx(sprite.speed_scale,1.0), "weighted release frame reaches the target at .3s")
	sprite.play_action(&"idle")
	check(sprite.current_action == &"cast", "normal idle request preserves the small cosmetic recovery")
	await create_timer(.36).timeout
	check(sprite.frame >= 2 and sprite.current_action == &"cast", "pose has reached release and still plays its recovery")
	check(impacts == 0, "casting reused attack artwork must not emit a basic-attack impact")
	await create_timer(.22).timeout
	check(sprite.current_action == &"idle", "cast recovery ends in idle without holding gameplay state")
	# The release may arrive just before the sprite's next update. Catch up a
	# live cast without rewinding recovery or reviving a cancelled/frozen pose.
	sprite.play_cast(Vector2.RIGHT,.3)
	sprite.set_frame_and_progress(1,.95)
	sprite.sync_cast_release()
	check(sprite.frame == 2 and sprite.is_playing() and impacts == 0, "release catches up fallback art without ordinary damage")
	sprite.set_frame_and_progress(3,.25)
	sprite.sync_cast_release()
	check(sprite.frame == 3 and is_equal_approx(sprite.frame_progress,.25), "late release does not rewind recovery")
	sprite.cancel_cast()
	sprite.sync_cast_release()
	check(sprite.current_action == &"idle", "release cannot revive a cancelled cast")
	sprite.play_cast(Vector2.DOWN,.6)
	check(sprite.animation == &"cast_down" and is_equal_approx(sprite.speed_scale,.5), "dedicated cast plays in its facing direction at actual windup")
	sprite.sync_cast_release()
	check(sprite.frame == 2 and impacts == 0, "authored cast respects its weighted release metadata")
	sprite.hold_cast_pose()
	sprite.sync_cast_release()
	check(sprite.frame == 2 and not sprite.is_playing(), "release synchronization preserves movement skill hold")
	sprite.release_cast_pose()
	sprite.play_action(&"walk",Vector2.RIGHT)
	check(sprite.current_action == &"walk", "real movement can immediately interrupt cosmetic recovery")
	sprite.play_cast(Vector2.RIGHT,.3)
	sprite.cancel_cast()
	check(sprite.current_action == &"idle", "cancelled skill cannot retain its casting pose")
	check(sprite.has_method("play_attack_visual"), "commanded extra hits require cosmetic-only attack playback")
	if not sprite.has_method("play_attack_visual"):
		sprite.queue_free()
		await process_frame
		quit(1)
		return
	sprite.play_attack_visual(Vector2.RIGHT,.15)
	check(sprite.animation == &"attack_right" and sprite.frame == 2, "already-resolved extra hit begins at the contact pose")
	await create_timer(.2).timeout
	check(impacts == 0, "commanded extra-hit art must not emit another basic attack")
	check(sprite.current_action == &"idle", "extra-hit recovery finishes normally")
	sprite.play_action(&"attack",Vector2.RIGHT,.5)
	await create_timer(.06).timeout
	sprite.play_attack_visual(Vector2.RIGHT,.15)
	check(sprite.current_action == &"attack", "an extra-hit pose cannot cancel a pending legitimate ordinary hit")
	await create_timer(.3).timeout
	check(impacts == 1, "pending ordinary hit still emits exactly once after a coincident commanded strike")
	sprite.play_cast(Vector2.RIGHT,.3)
	sprite.freeze(true)
	sprite.sync_cast_release()
	check(sprite.current_action == &"idle" and sprite.frozen, "battle completion clears the cast hold before freezing")
	sprite.queue_free()
	print(JSON.stringify({"test":"animal_cast_timing","failures":failures}))
	quit(0 if failures.is_empty() else 1)
