extends "res://tools/tests/meerkat_combat_body_check.gd"
## Exercise actual CastState timer/AnimatedSprite scheduling at varied frame phases.
func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx_meerkat_qa"), "isolated QA data")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	root.get_node("PlayerStats").hero_id = "warrior"
	for fps in [30,60,144]:
		Engine.max_fps = fps
		for phase in 4:
			await create_timer(.007*(phase+1)).timeout
			await verify_skill(1,phase)
	check(coverage.size()==12, "all varied frame-phase native casts checked")
	var suffix := "after" if "--after" in OS.get_cmdline_user_args() else "before"
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/meerkat_cast_timing_regression_"+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify({"passed":failures.is_empty(),"failures":failures,"coverage":coverage,"frame_rates":[30,60,144]},"\t"))
	finish()
