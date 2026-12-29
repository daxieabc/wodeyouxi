extends RefCounted
## Independent player profiles, each with one resumable expedition.

const PROFILES = preload("res://custom_nodes/save_profiles.gd")
const HERO = preload("res://custom_nodes/hero_progression.gd")
const DIFFICULTY = preload("res://custom_nodes/difficulty_progress.gd")
const COUNT := PROFILES.COUNT
static var active_slot: int:
	get: return PROFILES.active_slot
	set(value): PROFILES.active_slot = value
static var directory: String:
	get: return PROFILES.directory
	set(value): PROFILES.directory = value

static func path_for(slot: int) -> String:
	return PROFILES.file_for(slot, "savegame.tres")

static func selected() -> int:
	return PROFILES.selected()

static func select(slot: int) -> Error:
	return PROFILES.select(slot)

static func current_path() -> String:
	return path_for(selected())

static func summary(slot: int) -> Dictionary:
	var result := profile_summary(slot)
	var saved := SaveGame.load_data(path_for(slot))
	result.saved = saved
	result.status = SaveGame.last_load_status
	result.has_run = SaveGame.has_files(path_for(slot))
	result.pending_settlement = saved != null and not saved.pending_run_end.is_empty()
	return result

static func profile_summary(slot: int) -> Dictionary:
	# The profile shelf never needs to deserialize an expedition or its units.
	var error := PROFILES.ensure_migrated()
	var result := {"slot": slot, "occupied": PROFILES.has_profile(slot), "error": error}
	result.name = PROFILES.profile_name(slot)
	var hero_path := PROFILES.file_for(slot, "hero_progression.cfg")
	var profile := HERO._read(hero_path)
	result.unlocked_count = HERO._shared_ids(profile).size()
	if result.error == OK: result.error = profile.get_meta("storage_error", OK)
	result.coins = int(profile.get_value("collection", "coins", 0))
	result.copy_total = 0
	for amount in profile.get_value("collection", "copies", {}).values(): result.copy_total += int(amount)
	result.difficulty = DIFFICULTY.get_unlocked_level(PROFILES.file_for(slot, "expedition_progress.cfg"))
	return result

static func create_profile(slot: int, display_name := "") -> Error:
	return PROFILES.create_profile(slot, display_name)

static func rename_profile(slot: int, display_name: String) -> Error:
	return PROFILES.rename_profile(slot, display_name)

static func delete_profile(slot: int) -> Error:
	return PROFILES.delete_profile(slot)
