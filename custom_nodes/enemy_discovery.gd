extends RefCounted
## The bestiary records encounters per archive, independently of its current run.
## No map generation, catalogue lookup or global PlayerStats history is evidence.

const PROFILES = preload("res://custom_nodes/save_profiles.gd")
const CATALOG = preload("res://data/enemies/enemy_catalog.gd")
const FILENAME := "enemy_discovery.cfg"
const VERSION := 1
static var _enemy_ids: Dictionary = {}

static func discovered_ids() -> Array[String]:
	return _ids(_read())

static func has_discovered(id: String) -> bool:
	return id in discovered_ids()

static func record_encounter(battle: BattleStats) -> Error:
	var ids: Array = []
	if battle:
		for stats: UnitStats in battle.enemies:
			if stats: ids.append(stats.get_unit_id())
	return record_ids(ids)

static func record_ids(encountered: Array) -> Error:
	var config := _read()
	var error: Error = config.get_meta("storage_error", OK)
	if error != OK: return error
	var ids := _ids(config)
	var original := ids.duplicate()
	for id in encountered:
		if id is String and _known(id) and id not in ids: ids.append(id)
	ids.sort()
	if ids == original: return OK
	config.set_value("enemies", "ids", ids)
	return _save(config)

static func _known(id: String) -> bool:
	if _enemy_ids.is_empty():
		for chapter in 3:
			for enemy: String in CATALOG.ids_for_chapter(chapter): _enemy_ids[enemy] = true
	return _enemy_ids.has(id)

static func _ids(config: ConfigFile) -> Array[String]:
	var result: Array[String] = []
	for id in config.get_value("enemies", "ids", []):
		if id is String and _known(id) and id not in result: result.append(id)
	result.sort()
	return result

static func _checksum(config: ConfigFile) -> String:
	return (str(config.get_value("meta", "version", 0)) + "\n" + JSON.stringify(config.get_value("enemies", "ids", []))).sha256_text()

static func _load_checked(config: ConfigFile, path: String) -> Error:
	var error := config.load(path)
	if error != OK: return error
	if config.get_value("meta", "version", 0) != VERSION: return ERR_FILE_UNRECOGNIZED
	if not config.has_section_key("enemies", "ids"): return ERR_FILE_CORRUPT
	var ids = config.get_value("enemies", "ids")
	if not ids is Array and not ids is PackedStringArray: return ERR_FILE_CORRUPT
	var seen := {}
	for id in ids:
		if not id is String or id.is_empty() or seen.has(id): return ERR_FILE_CORRUPT
		seen[id] = true
	return OK if config.get_value("meta", "integrity", "") == _checksum(config) else ERR_FILE_CORRUPT

static func _read() -> ConfigFile:
	var config := ConfigFile.new()
	var path := PROFILES.current_file(FILENAME)
	var error := _load_checked(config, path)
	if error == OK: return config
	var exists := FileAccess.file_exists(path) or FileAccess.file_exists(path + ".backup")
	config = ConfigFile.new()
	var backup_error := _load_checked(config, path + ".backup")
	if backup_error == OK: return config
	config.clear()
	config.set_value("meta", "version", VERSION)
	config.set_value("enemies", "ids", [])
	if exists:
		config.set_meta("storage_error", error if error != ERR_FILE_NOT_FOUND else backup_error)
		return config
	# A legacy expedition is read from this archive's disk path, never from the
	# previous archive still held in PlayerStats while the menu switches slots.
	var legacy_ids := _legacy_encounters()
	config.set_value("enemies", "ids", legacy_ids)
	if not legacy_ids.is_empty():
		var migration_error := _save(config)
		if migration_error != OK: config.set_meta("storage_error", migration_error)
	return config

static func _save(config: ConfigFile) -> Error:
	var read_error: Error = config.get_meta("storage_error", OK)
	if read_error != OK: return read_error
	config.set_value("meta", "integrity", _checksum(config))
	var path := PROFILES.current_file(FILENAME)
	var error := config.save(path + ".pending")
	if error != OK: return error
	var verified := ConfigFile.new()
	error = _load_checked(verified, path + ".pending")
	if error != OK: return error
	var previous := ConfigFile.new()
	if _load_checked(previous, path) == OK:
		error = DirAccess.copy_absolute(path, path + ".backup.pending")
		if error != OK: return error
		error = DirAccess.rename_absolute(path + ".backup.pending", path + ".backup")
		if error != OK: return error
	return DirAccess.rename_absolute(path + ".pending", path)

static func _append_snapshot(ids: Array[String], snapshots: Variant) -> void:
	if not snapshots is Array: return
	for snapshot in snapshots:
		if not snapshot is Dictionary: continue
		var id := str(snapshot.get("id", ""))
		if _known(id) and id not in ids: ids.append(id)

static func _legacy_encounters() -> Array[String]:
	var ids: Array[String] = []
	var path := PROFILES.current_file("savegame.tres")
	# Unlike load_data, this also accepts a valid finished checkpoint: its combat
	# receipts remain evidence, but it must not revive an older backup run.
	var saved := SaveGame._read_file(path)
	if not saved: saved = SaveGame._read_file(path + ".backup.tres")
	if not saved or saved.storage_schema > 1: return ids
	for record in saved.run_records.values():
		if record is Dictionary and record.get("fought", false):
			_append_snapshot(ids, record.get("enemies", []))
	for rooms in saved.map_data:
		for room in rooms:
			if not room is Room: continue
			# Read only explicit completed receipts, not the generated battle_stats.
			for receipt: Dictionary in room.battle_history:
				_append_snapshot(ids, receipt.get("enemies", []))
	var current := saved.last_room
	if current:
		for receipt: Dictionary in current.battle_history:
			_append_snapshot(ids, receipt.get("enemies", []))
		var combat := current.type in [Room.Type.MONSTER, Room.Type.ELITE, Room.Type.BOSS]
		combat = combat or (current.type == Room.Type.EVENT and current.event_choice == "fight")
		if not saved.was_on_map and combat and current.battle_stats:
			for stats: UnitStats in current.battle_stats.enemies:
				if stats and _known(stats.get_unit_id()) and stats.get_unit_id() not in ids:
					ids.append(stats.get_unit_id())
	ids.sort()
	return ids
