extends "res://tools/tests/dolphin_combat_body_check.gd"
## Reuse the existing native checks only for the repaired rear view.
func _run() -> void:
	check(OS.get_user_data_dir().contains("dolphin_rear_reference_fix_20261109"), "isolated rear-repair QA")
	if not failures.is_empty():
		finish()
		return
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	var player_stats = root.get_node("PlayerStats")
	player_stats.hero_id = ""
	player_stats.design_version = "expedition_v0.3"
	player_stats.blessings.clear()
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		await verify_attack(tier, 6)
		await verify_skill(tier, 6)
	check(coverage.size() == 6, "three tiers rear attack and skill only")
	var report := {"passed": failures.is_empty(), "failures": failures, "coverage": coverage,
		"scope": "Native rear attack and skill events after idle reference/anchor repair; existing fixture reused, unrelated edge suites not repeated.",
		"user_data_dir": OS.get_user_data_dir()}
	FileAccess.open("res://artifacts/dolphin_rear_reference_fix_20261109/native_combat.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	finish()
