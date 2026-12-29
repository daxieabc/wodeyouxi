extends SceneTree
## Direct regression for the real UnitSprite and bestiary specimen components.
const OUT := "res://artifacts/dolphin_rear_reference_fix_20261109"
const CURRENT_STANDING := "res://assets/animals/dolphin/standing_walkonly_8dir_v1.png"
var failures: Array[String] = []
var coverage: Array[Dictionary] = []
var phase := "before"

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _current_rear(sprite: AnimatedSprite2D, label: String) -> void:
	_check(sprite.animation == &"idle_up", label + ": faces rear")
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame) as AtlasTexture
	_check(texture != null, label + ": atlas frame exists")
	if texture:
		_check(texture.atlas.resource_path == CURRENT_STANDING, label + ": uses current rear artwork")
		_check(texture.region == Rect2(512, 0, 128, 128), label + ": uses rear standing cell")

func _run() -> void:
	_check(OS.get_user_data_dir().contains("dolphin_rear_reference_fix_20261109"), "isolated user data")
	if not failures.is_empty():
		quit(2)
		return
	phase = "after" if "--after" in OS.get_cmdline_user_args() else "before"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Engine.max_fps = 120
	var native_script = load("res://custom_nodes/unit_sprite.gd")
	var specimen_script = load("res://scenes/bestiary/specimen_sprite.gd")
	for tier in [1, 2, 3]:
		var stats = load("res://data/units/dolphin.tres").duplicate()
		stats.tier = tier
		var sprite = native_script.new()
		root.add_child(sprite)
		sprite.configure(stats)
		sprite.play_action(&"idle", Vector2.UP)
		_current_rear(sprite, "tier %d initial idle" % tier)
		var initial: AtlasTexture = sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
		initial.get_image().save_png(OUT.path_join("%s_tier%d_idle_up.png" % [phase, tier]))
		var impacts: Array[int] = []
		var frames := {}
		sprite.impact.connect(func(): impacts.append(sprite.frame))
		sprite.frame_changed.connect(func():
			if sprite.current_action == &"attack": frames[sprite.frame] = true)
		sprite.play_action(&"attack", Vector2.UP, 0.5)
		frames[sprite.frame] = true
		for tick in 100:
			await create_timer(0.015).timeout
			if sprite.current_action == &"idle": break
		_check(frames.size() == 8, "tier %d plays all 8 reviewed attack frames" % tier)
		_check(impacts == [4], "tier %d preserves single contact at frame 4" % tier)
		_current_rear(sprite, "tier %d attack recovery" % tier)
		var last_attack: Texture2D = sprite.sprite_frames.get_frame_texture(&"attack_up", 7)
		last_attack.get_image().save_png(OUT.path_join("%s_tier%d_attack_last.png" % [phase, tier]))
		_check(sprite.scale.is_equal_approx(Vector2.ONE * stats.get_sprite_scale(last_attack)), "tier %d attack to idle scale stays consistent" % tier)
		_check(sprite.offset.is_equal_approx(stats.get_sprite_offset(last_attack)), "tier %d attack to idle anchor stays consistent" % tier)
		var specimen = specimen_script.new()
		root.add_child(specimen)
		specimen.configure_preview(stats, true)
		specimen.facing = &"up"
		specimen.preview_action(&"idle")
		_current_rear(specimen, "tier %d bestiary idle" % tier)
		specimen.preview_action(&"walk")
		_check(specimen.animation == &"walk_up" and specimen.sprite_frames.get_frame_count(&"walk_up") == 16, "tier %d bestiary keeps current walk" % tier)
		specimen.preview_action(&"attack")
		_check(specimen.animation == &"attack_up" and specimen.sprite_frames.get_frame_count(&"attack_up") == 8, "tier %d bestiary keeps current attack" % tier)
		_check(specimen.standing_attacks.is_empty(), "tier %d no missing-attack fallback" % tier)
		specimen.preview_action(&"idle")
		_current_rear(specimen, "tier %d bestiary switches back to idle" % tier)
		coverage.append({"tier": tier, "initial_idle_atlas": initial.atlas.resource_path,
			"initial_idle_region": str(initial.region), "native_attack_frames": frames.keys(),
			"contact_frames": impacts, "native_recovery_clip": String(sprite.animation),
			"bestiary_recovery_clip": String(specimen.animation)})
		specimen.queue_free()
		sprite.queue_free()
		await process_frame
	var result := {"phase": phase, "passed": failures.is_empty(), "coverage": coverage,
		"failures": failures, "user_data_dir": OS.get_user_data_dir()}
	FileAccess.open(OUT.path_join(phase + "_check.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
