extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("animal_combat_fx"))
	var stats = load("res://data/units/crocodile.tres").duplicate()
	var rows: Array = []
	for tier in [1,2,3]:
		stats.tier = tier
		var frames: SpriteFrames = stats.get_sprite_frames()
		assert(frames != null)
		for direction in ["down","down_right","right","up_right","up","up_left","left","down_left"]:
			var tex := frames.get_frame_texture(StringName("idle_"+direction),0)
			var scale: float = stats.get_sprite_scale(tex)
			var offset: Vector2 = stats.get_sprite_offset(tex)
			assert(is_equal_approx(scale,60.0/102.0))
			assert(offset.is_equal_approx(Vector2(0,-48+16.0/scale)))
			rows.append({"tier":tier,"direction":direction,"scale":scale,"offset":[offset.x,offset.y],"explicit_scale":tex.has_meta("v13_draw_scale"),"explicit_anchor":tex.has_meta("v13_anchor"),"animation_count":frames.get_animation_names().size()})
	var phase := "after" if "--after" in OS.get_cmdline_user_args() else "before"
	var out := "res://artifacts/animal_combat_animation_20261102/reviews/crocodile_geometry_"+phase+".json"
	FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"passed":true,"phase":phase,"rows":rows},"\t"))
	print("CROCODILE_GEOMETRY ",phase," PASS 24 original idle geometry cases")
	quit()
