extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("animal_combat_fx"))
	var stats = load("res://data/units/blue_whale.tres").duplicate()
	var rows: Array = []
	var errors: Array = []
	var phase := "after" if "--after" in OS.get_cmdline_user_args() else "before"
	var prior: Dictionary = {}
	if phase == "after":
		prior = JSON.parse_string(FileAccess.get_file_as_string("res://tools/tests/fixtures/blue_whale_geometry_before.json"))
		assert(prior.get("passed", false))
	for tier in [1,2,3]:
		stats.tier = tier
		var frames: SpriteFrames = stats.get_sprite_frames()
		var reference := frames.get_frame_texture(&"idle_down",0)
		for direction in ["down","down_right","right","up_right","up","up_left","left","down_left"]:
			var tex := frames.get_frame_texture(StringName("idle_"+direction),0)
			var scale: float = stats.get_sprite_scale(tex)
			var offset: Vector2 = stats.get_sprite_offset(tex)
			if not is_finite(scale) or scale<=0 or not offset.is_finite(): errors.append("invalid geometry")
			if phase == "after":
				var old: Dictionary = prior.rows[rows.size()]
				if direction != "up":
					if not is_equal_approx(scale,float(old.scale)) or not offset.is_equal_approx(Vector2(old.offset[0],old.offset[1])): errors.append("unrelated idle geometry changed")
				elif not is_equal_approx(scale,stats.get_sprite_scale(reference)) or tex.get_meta("v13_anchor")!=Vector2(.5,.875):
					errors.append("rear standing transition must match current eight-direction geometry")
			rows.append({"tier":tier,"direction":direction,"scale":scale,"offset":[offset.x,offset.y],"explicit_scale":tex.has_meta("v13_draw_scale"),"explicit_anchor":tex.has_meta("v13_anchor"),"animation_count":frames.get_animation_names().size()})
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/reviews/blue_whale_geometry_"+phase+".json",FileAccess.WRITE).store_string(JSON.stringify({"passed":errors.is_empty(),"phase":phase,"rows":rows,"errors":errors},"\t"))
	print("BLUE_WHALE_GEOMETRY ",phase," ","PASS" if errors.is_empty() else "FAIL",errors)
	quit(0 if errors.is_empty() else 1)
