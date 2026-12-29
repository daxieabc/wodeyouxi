extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, note: String) -> void:
	if not ok: failures.append(note)
func _run() -> void:
	check(OS.get_user_data_dir().contains("motion_repair_20261101"), "isolated user data")
	if not failures.is_empty(): finish(); return
	var stats = load("res://data/units/frog.tres").duplicate()
	var sprite = load("res://custom_nodes/unit_sprite.gd").new()
	root.add_child(sprite)
	sprite.configure(stats)
	sprite.sprite_frames = sprite.sprite_frames.duplicate() as SpriteFrames
	var clip := &"walk_up"
	var texture = sprite.sprite_frames.get_frame_texture(clip, 5).duplicate()
	texture.set_meta("authored_walk_lift", 10.0)
	sprite.sprite_frames.set_frame(clip, 5, texture)
	sprite.play_action(&"walk", Vector2.UP)
	sprite.set_frame_and_progress(5, 0.0)
	sprite.pause()
	sprite._on_frame_changed()
	var resting: Vector2 = stats.get_sprite_offset(texture)
	check(sprite.offset.is_equal_approx(resting + Vector2(0, -10)), "authored height lifts the rendered frame")
	check(sprite.position == Vector2.ZERO, "ground/navigation position stays fixed")
	sprite.freeze(false)
	check(sprite.offset.is_equal_approx(resting + Vector2(0, -10)), "pause retains the airborne pose")
	sprite.frozen = false
	sprite.play_action(&"idle", Vector2.UP)
	var idle = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	check(sprite.offset.is_equal_approx(stats.get_sprite_offset(idle)), "idle returns to ground without residual offset")
	sprite.queue_free()
	await process_frame
	finish()
func finish() -> void:
	print(JSON.stringify({"passed":failures.is_empty(), "failures":failures}))
	quit(0 if failures.is_empty() else 1)
