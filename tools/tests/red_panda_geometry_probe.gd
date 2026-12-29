extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("animal_combat_fx_red_panda_qa"))
	var phase := "after" if "--after" in OS.get_cmdline_user_args() else "before"
	var stats = load("res://data/units/red_panda.tres").duplicate()
	var rows: Array = []
	var errors: Array = []
	for tier in [1, 2, 3]:
		stats.tier = tier
		var frames: SpriteFrames = stats.get_sprite_frames()
		for direction in ["down", "down_right", "right", "up_right", "up", "up_left", "left", "down_left"]:
			var name := StringName("idle_" + direction)
			var texture := frames.get_frame_texture(name, 0)
			var draw_scale: float = stats.get_sprite_scale(texture)
			var offset: Vector2 = stats.get_sprite_offset(texture)
			if not is_finite(draw_scale) or draw_scale <= 0 or not offset.is_finite():
				errors.append("invalid geometry: tier %s %s" % [tier, direction])
			var atlas_path: String = texture.atlas.resource_path if texture is AtlasTexture else texture.resource_path
			var row := {
				"tier": tier, "direction": direction, "scale": draw_scale,
				"offset": [offset.x, offset.y], "texture": atlas_path,
				"frame_count": frames.get_frame_count(name),
				"explicit_scale": texture.has_meta("v13_draw_scale"),
				"explicit_anchor": texture.has_meta("v13_anchor"),
			}
			if texture.has_meta("v13_anchor"):
				var anchor: Vector2 = texture.get_meta("v13_anchor")
				row["anchor"] = [anchor.x, anchor.y]
			rows.append(row)
	if phase == "after":
		var baseline = JSON.parse_string(FileAccess.get_file_as_string("res://tools/tests/fixtures/red_panda_geometry_before.json"))
		assert(baseline.passed and baseline.rows.size() == rows.size())
		for i in rows.size():
			var old: Dictionary = baseline.rows[i]
			var current: Dictionary = rows[i]
			assert(old.tier == current.tier and old.direction == current.direction)
			if not is_equal_approx(old.scale, current.scale):
				errors.append("world scale changed: %s" % current)
			if current.direction == "up":
				if current.frame_count != 1 or current.anchor != [0.5, 0.875]:
					errors.append("rear must use approved canonical standing: %s" % current)
				if abs(current.offset[0]) > 0.00001 or abs(current.offset[1] - (-48.0 + 16.0 / current.scale)) > 0.00001:
					errors.append("rear canonical standing offset mismatch: %s" % current)
			# The baseline JSON rounds the binary float by a few ulps; compare
			# coordinates numerically rather than exact Array equality.
			elif not Vector2(old.offset[0], old.offset[1]).is_equal_approx(Vector2(current.offset[0], current.offset[1])) or old.texture != current.texture or old.frame_count != current.frame_count:
				errors.append("unrelated idle geometry changed: %s" % current)
	var target := "res://artifacts/animal_combat_animation_20261102/reviews/red_panda_geometry_%s.json" % phase
	assert(phase == "after" or not FileAccess.file_exists(target), "Preserve the original geometry baseline")
	FileAccess.open(target, FileAccess.WRITE).store_string(JSON.stringify({
		"passed": errors.is_empty(), "phase": phase, "rows": rows, "errors": errors,
		"note": "Actual installed idle geometry; after mode compares original world scale and unrelated idle clips.",
	}, "\t"))
	print("RED_PANDA_GEOMETRY_", phase.to_upper(), " ", "PASS" if errors.is_empty() else "FAIL", errors)
	quit(0 if errors.is_empty() else 1)
