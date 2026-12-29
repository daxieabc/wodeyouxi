extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("animal_combat_fx"))
	var stats = load("res://data/units/manatee.tres").duplicate()
	var rows: Array = []
	var errors: Array = []
	var phase := "after" if "--after" in OS.get_cmdline_user_args() else "before"
	var prior: Dictionary = {}
	if phase == "after":
		prior = JSON.parse_string(FileAccess.get_file_as_string("res://tools/tests/fixtures/manatee_geometry_before.json"))
		assert(prior.get("passed", false))
	for tier in [1,2,3]:
		stats.tier = tier
		var frames: SpriteFrames = stats.get_sprite_frames()
		assert(frames != null)
		for direction in ["down","down_right","right","up_right","up","up_left","left","down_left"]:
			var tex := frames.get_frame_texture(StringName("idle_"+direction),0)
			var scale: float = stats.get_sprite_scale(tex)
			var offset: Vector2 = stats.get_sprite_offset(tex)
			# Existing 60-world-unit body; the texture drawing multiplier alone is not world scale.
			var expected := 60.0 / (196.0 if tier == 3 else 131.0)
			if not is_equal_approx(scale, expected):
				errors.append("tier %d %s world scale %f != %f" % [tier, direction, scale, expected])
			if is_nan(offset.x) or is_nan(offset.y):
				errors.append("nonfinite offset")
			if phase == "after":
				var old: Dictionary = prior.rows[rows.size()]
				if not is_equal_approx(scale, float(old.scale)):
					errors.append("existing scale changed")
				if direction != "up" and not offset.is_equal_approx(Vector2(old.offset[0], old.offset[1])):
					errors.append("unrelated idle offset changed")
				if direction == "up" and not tex.get_meta("v13_anchor").is_equal_approx(Vector2(0.5,0.875)):
					errors.append("restored rear standing needs canonical anchor")
			rows.append({"tier":tier,"direction":direction,"scale":scale,"offset":[offset.x,offset.y],"explicit_scale":tex.has_meta("v13_draw_scale"),"explicit_anchor":tex.has_meta("v13_anchor"),"animation_count":frames.get_animation_names().size()})
	var out := "res://artifacts/animal_combat_animation_20261102/reviews/manatee_geometry_"+phase+".json"
	FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"passed":errors.is_empty(),"phase":phase,"rows":rows,"errors":errors},"\t"))
	print("MANATEE_GEOMETRY ",phase," ","PASS" if errors.is_empty() else "FAIL", " 24 original idle geometry cases ", errors)
	quit(0 if errors.is_empty() else 1)
