extends RefCounted
## Course completion belongs to the selected profile, independently of its run.
const HERO = preload("res://custom_nodes/hero_progression.gd")
const STAGE_COUNT := 3

static func state() -> Dictionary:
	var config := HERO._read()
	var result := _tutorial(config)
	result["storage_error"] = config.get_meta("storage_error", OK)
	return result

static func needs_course() -> bool:
	var tutorial := state()
	return tutorial.storage_error == OK and tutorial.get("eligible", false) and tutorial.get("choice", "") in ["pending", "started"]

static func needs_choice() -> bool:
	var tutorial := state()
	return tutorial.storage_error == OK and tutorial.get("eligible", false) and tutorial.get("choice", "") == "pending"

static func begin() -> Error:
	var config := HERO._read()
	var error: int = config.get_meta("storage_error", OK)
	if error != OK: return error
	var tutorial := _tutorial(config)
	if not tutorial.get("eligible", false) or tutorial.get("choice", "") not in ["pending", "started"]: return ERR_UNAUTHORIZED
	tutorial["choice"] = "started"
	config.set_value("onboarding", "tutorial", tutorial)
	return HERO._save(config)

static func stage_index() -> int:
	return clampi(int(state().get("course_stage", 0)), 0, STAGE_COUNT - 1)

static func complete_stage(expected_stage: int) -> Error:
	var config := HERO._read()
	var error: int = config.get_meta("storage_error", OK)
	if error != OK: return error
	if expected_stage < 0 or expected_stage >= STAGE_COUNT: return ERR_INVALID_PARAMETER
	var tutorial := _tutorial(config)
	if not tutorial.get("eligible", false): return ERR_UNAUTHORIZED
	if tutorial.get("choice", "") == "completed": return OK
	if tutorial.get("choice", "") != "started": return ERR_UNAUTHORIZED
	var current := clampi(int(tutorial.course_stage), 0, STAGE_COUNT - 1)
	if expected_stage < current: return OK
	if expected_stage != current: return ERR_INVALID_PARAMETER
	if current == STAGE_COUNT - 1:
		tutorial["choice"] = "completed"
	else:
		tutorial["course_stage"] = current + 1
	config.set_value("onboarding", "tutorial", tutorial)
	return HERO._save(config)

static func checkpoint() -> Error:
	# A pause/save action must exercise the real checked profile write, even if
	# the current lesson has not advanced since entry.
	return HERO._save(HERO._read())

static func _tutorial(config: ConfigFile) -> Dictionary:
	var tutorial: Dictionary = config.get_value("onboarding", "tutorial", {}).duplicate(true)
	tutorial["course_stage"] = tutorial.get("course_stage", 0)
	return tutorial
