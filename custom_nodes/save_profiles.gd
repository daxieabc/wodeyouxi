extends RefCounted
## Profile paths have no gameplay dependencies, so every progression reader can
## resolve the remembered profile before a menu or expedition has been created.

const COUNT := 10
const MAX_NAME_LENGTH := 12
const SCHEMA := 2
const LEGACY_SLOT_COUNT := 3
const META_FILES := ["hero_progression.cfg", "expedition_progress.cfg", "animal_roster_preset.json"]
# Discoveries are profile-local even when importing older shared collections.
const LOCAL_FILES := ["enemy_discovery.cfg"]
const RUN_SUFFIXES := [".backup.tres", ".pending.tres", ".backup.tres.pending.tres", ""]
static var active_slot := -1
static var directory := "user://":
	set(value):
		if directory != value:
			active_slot = -1
			_migrated_directory = ""
		directory = value
static var _migrated_directory := ""

static func file_for(slot: int, filename: String) -> String:
	slot = clampi(slot, 0, COUNT - 1)
	if slot == 0: return directory.path_join(filename)
	return directory.path_join("%s_slot%d.%s" % [filename.get_basename(), slot + 1, filename.get_extension()])

static func selected() -> int:
	if active_slot < 0:
		var config := ConfigFile.new()
		config.load(directory.path_join("save_slots.cfg"))
		active_slot = clampi(int(config.get_value("slots", "selected", 0)), 0, COUNT - 1)
	return active_slot

static func current_file(filename: String) -> String:
	ensure_migrated()
	return file_for(selected(), filename)

static func _write_selection(config: ConfigFile) -> Error:
	var path := directory.path_join("save_slots.cfg")
	var error := config.save(path + ".pending")
	if error != OK: return error
	return DirAccess.rename_absolute(path + ".pending", path)

static func ensure_migrated() -> Error:
	if _migrated_directory == directory: return OK
	var config := ConfigFile.new()
	var error := config.load(directory.path_join("save_slots.cfg"))
	if error != OK and error != ERR_FILE_NOT_FOUND: return error
	var version := int(config.get_value("slots", "version", 0))
	if version > SCHEMA: return ERR_FILE_UNRECOGNIZED
	if version < SCHEMA:
		# Profile 1 keeps the original filenames and original bytes. Only slots
		# with a pre-existing expedition inherit a one-time copy of old shared
		# progress, so their party remains usable. Empty slots always start fresh.
		for slot in range(1, LEGACY_SLOT_COUNT):
			var run_path := file_for(slot, "savegame.tres")
			if not FileAccess.file_exists(run_path) and not FileAccess.file_exists(run_path + ".backup.tres"):
				continue
			for filename: String in META_FILES:
				var source := file_for(0, filename)
				var target := file_for(slot, filename)
				if not FileAccess.file_exists(source) or FileAccess.file_exists(target): continue
				error = DirAccess.copy_absolute(source, target + ".migration")
				if error != OK: return error
				error = DirAccess.rename_absolute(target + ".migration", target)
				if error != OK: return error
		config.set_value("slots", "version", SCHEMA)
		error = _write_selection(config)
		if error != OK: return error
	_migrated_directory = directory
	return OK

static func select(slot: int) -> Error:
	var error := ensure_migrated()
	if error != OK: return error
	var config := ConfigFile.new()
	error = config.load(directory.path_join("save_slots.cfg"))
	if error != OK: return error
	var chosen := clampi(slot, 0, COUNT - 1)
	config.set_value("slots", "selected", chosen)
	error = _write_selection(config)
	if error == OK: active_slot = chosen
	return error

static func has_profile(slot: int) -> bool:
	for filename: String in META_FILES + LOCAL_FILES + ["profile.cfg"]:
		if FileAccess.file_exists(file_for(slot, filename)) or FileAccess.file_exists(file_for(slot, filename) + ".backup"): return true
	for suffix: String in RUN_SUFFIXES:
		if FileAccess.file_exists(file_for(slot, "savegame.tres") + suffix): return true
	return false

static func name_error(value: String) -> String:
	var clean := value.strip_edges()
	if clean.is_empty(): return "请输入档案名字"
	if clean.length() > MAX_NAME_LENGTH: return "名字最多12个字符"
	for index in clean.length():
		if clean.unicode_at(index) < 32 or clean.unicode_at(index) == 127:
			return "名字不能包含换行"
	return ""

static func profile_name(slot: int) -> String:
	var config := ConfigFile.new()
	if config.load(file_for(slot, "profile.cfg")) == OK:
		var value := str(config.get_value("profile", "name", "")).strip_edges()
		if name_error(value).is_empty(): return value
	# Legacy profiles get a stable numeric name without rewriting their files.
	return str(clampi(slot, 0, COUNT - 1) + 1)

static func create_profile(slot: int, display_name := "") -> Error:
	if slot < 0 or slot >= COUNT: return ERR_INVALID_PARAMETER
	if not display_name.is_empty() and not name_error(display_name).is_empty(): return ERR_INVALID_PARAMETER
	var error := ensure_migrated()
	if error != OK: return error
	if not display_name.is_empty() and has_profile(slot): return ERR_ALREADY_EXISTS
	var existing_profile := has_profile(slot)
	var path := file_for(slot, "profile.cfg")
	if FileAccess.file_exists(path): return OK
	var config := ConfigFile.new()
	config.set_value("profile", "created_at", int(Time.get_unix_time_from_system()))
	config.set_value("profile", "name", display_name.strip_edges() if not display_name.is_empty() else str(slot + 1))
	# Only genuinely empty slots use sequential leaders and first-game guidance.
	# Adding a name to an older, unnamed profile must retain its full access.
	if not existing_profile: config.set_value("profile", "onboarding_version", 1)
	error = config.save(path + ".pending")
	if error != OK: return error
	return DirAccess.rename_absolute(path + ".pending", path)

static func rename_profile(slot: int, display_name: String) -> Error:
	if slot < 0 or slot >= COUNT or not name_error(display_name).is_empty(): return ERR_INVALID_PARAMETER
	var error := ensure_migrated()
	if error != OK: return error
	if not has_profile(slot): return ERR_DOES_NOT_EXIST
	var path := file_for(slot, "profile.cfg")
	var config := ConfigFile.new()
	error = config.load(path)
	if error != OK and error != ERR_FILE_NOT_FOUND: return error
	# Preserve creation time and other metadata, including legacy profiles whose
	# display name previously came from their slot number.
	config.set_value("profile", "name", display_name.strip_edges())
	error = config.save(path + ".pending")
	if error != OK: return error
	return DirAccess.rename_absolute(path + ".pending", path)

static func delete_profile(slot: int) -> Error:
	if slot < 0 or slot >= COUNT: return ERR_INVALID_PARAMETER
	# Commit migration before deleting anything: a reset profile must never
	# re-import the old shared collection on the next launch.
	var error := ensure_migrated()
	if error != OK: return error
	var paths: Array[String] = []
	for suffix: String in RUN_SUFFIXES:
		paths.append(file_for(slot, "savegame.tres") + suffix)
	for filename: String in META_FILES + LOCAL_FILES + ["profile.cfg"]:
		for suffix: String in [".migration", ".pending", ".backup.pending", ".backup", ""]:
			paths.append(file_for(slot, filename) + suffix)
	for path: String in paths:
		if not FileAccess.file_exists(path): continue
		error = DirAccess.remove_absolute(path)
		if error != OK: return error
	return OK
