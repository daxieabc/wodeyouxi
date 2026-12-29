class_name SaveGame
extends Resource

const SAVE_PATH := "user://savegame.tres"
const CHECKPOINT_HEADER := "; Animal Expedition checkpoint v1\n"
const CHECKSUM_TAG := "\n; SHA256 "

static var last_load_status := "empty"
# Only digests of successfully parsed or locally serialized checkpoints qualify.
# Checking the bytes again avoids loading the entire map/army graph every save.
static var _validated_checkpoints: Dictionary = {}
@export var saved_at: int = 0
@export var storage_schema := 0
@export var gold: int
@export var hp: int
@export var max_hp: int
# Deprecated potion fields remain readable for pre-v0.9 saves, then are cleared.
@export var pending_battle_damage_bonus: int
@export var pending_battle_health_bonus: int
@export var run_finished := false
@export var xp: int
@export var level: int
@export var character_name: String
@export_multiline var description: String
@export var portrait: Texture

@export var current_units: Array[Dictionary]
@export var bench_items: Array[Dictionary]
@export var map_data: Array[Array]
@export var map_annotations: Dictionary = {}
@export var last_room: Room
@export var floors_climbed: int
@export var was_on_map: bool
# Missing properties in old saves default to the first chapter.
@export_range(0, 2) var chapter_index := 0
@export var chapter_complete_pending := false
# A teaching battle keeps the untouched expedition opening in this resource.
# Leaving during the lesson restarts that lesson, never its temporary inventory.
@export var tutorial_pending := false
@export var design_version := ""
@export var hero_id := ""
@export var candidate_ids: Array[String] = []
@export var starting_resources_granted := false
@export var training_by_id: Dictionary = {}
@export var animal_health_bonus := 0.0
@export var apothecary_bonuses: Dictionary = {}
@export var potions: Array[Dictionary] = []
@export var blessings: Array[String] = []
@export var chapter_blessing_choices: Dictionary = {}
@export var free_rerolls := 0
@export var animal_free_refresh := false
@export var animal_refresh_shop := ""
@export var recruit_state: Dictionary = {}
@export var interest_floor := -2 # Older saves did not record interest progress.
@export var last_interest := 0
@export var interest_total := 0
@export var difficulty_level := 0
@export var run_id := ""
@export var room_passive_claims: Dictionary = {}
@export var animal_utility_state: Dictionary = {}
@export var run_records: Dictionary = {}
@export var event_progress: Dictionary = {}
@export var guidance_state: Dictionary = {}
@export var potion_loot_misses := 0
@export var pending_run_end: Dictionary = {}
@export var balance_version := 0
@export var specialty_balance_version := 0

const SPECIALTY_BALANCE_VERSION := 63


func capture_player() -> void:
	_clear_legacy_consumables()
	difficulty_level = PlayerStats.difficulty_level
	run_id = PlayerStats.run_id
	room_passive_claims = PlayerStats.room_passive_claims.duplicate(true)
	animal_utility_state = PlayerStats.animal_utility_state.duplicate(true)
	run_records = PlayerStats.run_records.duplicate(true)
	event_progress = PlayerStats.event_progress.duplicate(true)
	guidance_state = PlayerStats.guidance_state.duplicate(true)
	balance_version = PlayerStats.balance_version
	specialty_balance_version = SPECIALTY_BALANCE_VERSION
	design_version = PlayerStats.design_version
	hero_id = PlayerStats.hero_id
	candidate_ids = PlayerStats.candidate_ids.duplicate()
	starting_resources_granted = PlayerStats.starting_resources_granted
	training_by_id = PlayerStats.training_by_id.duplicate(true)
	animal_health_bonus = PlayerStats.animal_health_bonus
	apothecary_bonuses = PlayerStats.apothecary_bonuses.duplicate(true)
	blessings = PlayerStats.blessings.duplicate()
	chapter_blessing_choices = PlayerStats.chapter_blessing_choices.duplicate(true)
	free_rerolls = PlayerStats.free_rerolls
	animal_free_refresh = PlayerStats.animal_free_refresh
	animal_refresh_shop = PlayerStats.animal_refresh_shop
	recruit_state = PlayerStats.recruit_state.duplicate(true)
	interest_floor = PlayerStats.interest_floor
	last_interest = PlayerStats.last_interest
	interest_total = PlayerStats.interest_total
	gold = PlayerStats.gold
	hp = PlayerStats.hp
	max_hp = PlayerStats.max_hp
	xp = PlayerStats.xp
	level = PlayerStats.level
	character_name = PlayerStats.character_name
	description = PlayerStats.description
	portrait = PlayerStats.portrait
	current_units = PlayerStats.current_units_info
	bench_items = PlayerStats.bench_items_info
	run_finished = PlayerStats.run_finished


func restore_player() -> void:
	# A retired potion-only reward belonged to an already settled victory.
	if last_room and not last_room.pending_potion.is_empty() and last_room.pending_equipment == null:
		was_on_map = true
	_clear_legacy_consumables()
	PlayerStats.difficulty_level = clampi(difficulty_level,0,5)
	PlayerStats.run_id = run_id if not run_id.is_empty() else Crypto.new().generate_random_bytes(16).hex_encode()
	PlayerStats.room_passive_claims = room_passive_claims.duplicate(true)
	PlayerStats.animal_utility_state = animal_utility_state.duplicate(true)
	PlayerStats.run_records = run_records.duplicate(true)
	PlayerStats.event_progress = event_progress.duplicate(true)
	PlayerStats.guidance_state = guidance_state.duplicate(true)
	# Existing expeditions start the new charge rule with one available use.
	PlayerStats.balance_version = 5
	PlayerStats.design_version = design_version
	# Early saves used display professions before stable leader IDs existed.
	# Resolve the identity in memory; keep the stored resource and run stats intact.
	var restored_hero_id := hero_id
	if restored_hero_id not in ["warrior", "ranger", "wizard", "priest"]:
		restored_hero_id = {"战士": "warrior", "马洛": "warrior", "游侠": "ranger", "弓箭手": "ranger", "薇拉": "ranger", "法师": "wizard", "秘术师": "wizard", "诺亚": "wizard", "牧师": "priest", "艾琳": "priest"}.get(character_name, "warrior")
	PlayerStats.hero_id = restored_hero_id
	PlayerStats.candidate_ids = candidate_ids.duplicate()
	PlayerStats.starting_resources_granted = starting_resources_granted
	PlayerStats.training_by_id = training_by_id.duplicate(true)
	PlayerStats.animal_health_bonus = maxf(0.0,animal_health_bonus)
	PlayerStats.apothecary_bonuses = apothecary_bonuses.duplicate(true)
	PlayerStats.blessings = blessings.duplicate()
	PlayerStats.chapter_blessing_choices = chapter_blessing_choices.duplicate(true)
	PlayerStats.free_rerolls = free_rerolls
	PlayerStats.animal_free_refresh = animal_free_refresh
	PlayerStats.animal_refresh_shop = animal_refresh_shop
	PlayerStats.recruit_state = recruit_state.duplicate(true)
	PlayerStats.interest_floor = interest_floor if interest_floor >= -1 else chapter_index * MapGenerator.FLOORS + floors_climbed - 1
	PlayerStats.last_interest = last_interest
	PlayerStats.interest_total = interest_total
	# Restore the debit lock before wallet signals or the room UI can recruit.
	PlayerStats.gambling_active = last_room != null and last_room.type == Room.Type.SHOP and not last_room.expedition_completed and last_room.blackjack.get("phase","") == "playing"
	PlayerStats.character_name = character_name
	PlayerStats.description = description
	PlayerStats.portrait = portrait
	# Display names and art follow the current roster without resetting run stats.
	if restored_hero_id in ["warrior", "ranger", "wizard", "priest"]:
		var current_leader = load("res://data/character/%s.tres" % restored_hero_id)
		PlayerStats.portrait = current_leader.portrait
		PlayerStats.character_name = current_leader.character_name
	elif character_name == "弓箭手":
		PlayerStats.character_name = "游侠"
	PlayerStats.max_hp = preload("res://custom_nodes/morale_rules.gd").MAXIMUM
	PlayerStats.hp = hp
	PlayerStats.gold = gold
	PlayerStats.restore_progression(level, xp)
	PlayerStats.current_units_info = current_units
	PlayerStats.bench_items_info = bench_items
	PlayerStats.run_finished = run_finished
	# The ledger migrates only after the complete saved party is restored.
	# Existing animals above the new cap are retained, never silently removed.
	load("res://custom_nodes/recruit_inventory.gd").ensure_inventory()
	if balance_version < 5:
		_migrate_balance()
	# Saved UnitStats are subresources: even unchanged animal IDs can still
	# contain retired image references. Refresh visuals once when loading a run.
	for info in PlayerStats.current_units_info:
		if info.get("state") is UnitStats:
			preload("res://data/roster/animal_replacements.gd").refresh_saved_visuals(info.state)
	preload("res://custom_nodes/equipment_catalog.gd").migrate_player_inventory()
	_normalize_equipment_slots()
	for floor_rooms in map_data:
		for room in floor_rooms:
			if room:
				preload("res://data/roster/animal_replacements.gd").migrate_room(room)
				preload("res://custom_nodes/equipment_catalog.gd").migrate_room(room)
	if last_room:
		preload("res://data/roster/animal_replacements.gd").migrate_room(last_room)
		preload("res://custom_nodes/equipment_catalog.gd").migrate_room(last_room)


func _normalize_equipment_slots() -> void:
	# Old versions allowed a fixed number of slots regardless of star level.
	# Restore every physical item; excess items become ordinary storage records
	# and the production Arena expands storage before placing these records.
	for info: Dictionary in PlayerStats.current_units_info:
		var stats := info.get("state") as UnitStats
		if not stats: continue
		var retained: Array[Item] = []
		for item in info.get("items", []):
			if not item is Item: continue
			if retained.size() < ItemHandler.get_item_limit(stats):
				retained.append(item)
			else:
				PlayerStats.bench_items_info.append({"item": item})
		info.items = retained

func _migrate_balance() -> void:
	# Rebase saved resources without carrying temporary battle modifiers forward.
	for info in PlayerStats.current_units_info:
		if info.get("state") is UnitStats:
			info.state = preload("res://data/roster/animal_passive_rules.gd").rebase_saved_stats(info.state)
	for floor_rooms in map_data:
		for room in floor_rooms:
			if room: preload("res://data/campaign/chapter_data.gd").migrate_room_encounter(room,chapter_index)
	if last_room: preload("res://data/campaign/chapter_data.gd").migrate_room_encounter(last_room,chapter_index)


func save_data(path: String = SAVE_PATH) -> Error:
	saved_at = int(Time.get_unix_time_from_system())
	storage_schema = 1
	var temporary := path + ".pending.tres"
	var backup := path + ".backup.tres"
	var error := ResourceSaver.save(self, temporary)
	if error != OK: return error
	var payload := FileAccess.get_file_as_string(temporary)
	var handle := FileAccess.open(temporary, FileAccess.WRITE)
	if not handle: return FileAccess.get_open_error()
	# Comments keep this a native .tres resource while detecting even parseable
	# truncation. A leading version marker distinguishes new data from old saves.
	var checkpoint := CHECKPOINT_HEADER + payload + CHECKSUM_TAG + payload.sha256_text() + "\n"
	handle.store_string(checkpoint)
	handle.flush()
	error = handle.get_error()
	handle.close()
	if error != OK: return error
	# ResourceSaver just serialized this live graph successfully. Verify the
	# exact bytes on disk, rather than instantiate every room and unit twice.
	if FileAccess.get_file_as_bytes(temporary) != checkpoint.to_utf8_buffer(): return ERR_FILE_CORRUPT
	# Preserve a known-good backup, including when the primary was corrupted.
	if _valid_backup_source(path):
		error = DirAccess.copy_absolute(path, backup + ".pending.tres")
		if error != OK: return error
		error = DirAccess.rename_absolute(backup + ".pending.tres", backup)
		if error != OK: return error
	error = DirAccess.rename_absolute(temporary, path)
	if error == OK:
		_validated_checkpoints[ProjectSettings.globalize_path(path)] = checkpoint.sha256_text()
	return error


static func _valid_backup_source(path: String) -> bool:
	if not FileAccess.file_exists(path): return false
	var key := ProjectSettings.globalize_path(path)
	if _validated_checkpoints.has(key):
		var content := FileAccess.get_file_as_string(path)
		if content.sha256_text() == _validated_checkpoints[key]: return true
	# Unknown files (including legacy saves and externally changed files) still
	# receive the complete parser/schema validation before replacing a backup.
	return _read_file(path) != null


static func load_data(path: String = SAVE_PATH) -> SaveGame:
	last_load_status = "empty"
	var saved := _read_file(path)
	if saved:
		if saved.storage_schema > 1:
			last_load_status = "unsupported"
			return null
		# A valid terminal primary is authoritative; never revive its older backup.
		last_load_status = "ready" if saved.is_resumable() else "finished"
		return saved if saved.is_resumable() else null
	saved = _read_file(path + ".backup.tres")
	if saved and saved.storage_schema <= 1 and saved.is_resumable():
		last_load_status = "recovered"
		return saved
	if has_files(path): last_load_status = "corrupt"
	return null

func is_resumable() -> bool:
	return not pending_run_end.is_empty() or (hp > 0 and not run_finished)

static func _read_file(path: String) -> SaveGame:
	if not FileAccess.file_exists(path): return null
	var content := FileAccess.get_file_as_string(path)
	var checkpoint_digest := content.sha256_text()
	var verified := false
	if content.begins_with(CHECKPOINT_HEADER):
		var boundary := content.rfind(CHECKSUM_TAG)
		if boundary < CHECKPOINT_HEADER.length(): return null
		var payload := content.substr(CHECKPOINT_HEADER.length(), boundary - CHECKPOINT_HEADER.length())
		if payload.sha256_text() != content.substr(boundary + CHECKSUM_TAG.length()).strip_edges(): return null
		content = payload
		verified = true
	if not content.begins_with("[gd_resource") or not content.contains("[resource]"): return null
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as SaveGame
	if not saved: return null
	# Legacy resources have no checksum; require the actual campaign structure,
	# not just a parseable prefix whose omitted fields take zero/empty defaults.
	if not verified and (saved.storage_schema > 0 or saved.character_name.is_empty() or saved.map_data.is_empty()): return null
	_validated_checkpoints[ProjectSettings.globalize_path(path)] = checkpoint_digest
	return saved

static func has_files(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".backup.tres")

static func delete_data(path: String = SAVE_PATH) -> Error:
	# Keep the authoritative primary until every fallback has been removed.
	for suffix in [".backup.tres", ".pending.tres", ".backup.tres.pending.tres", ""]:
		_validated_checkpoints.erase(ProjectSettings.globalize_path(path + suffix))
		if FileAccess.file_exists(path + suffix):
			var error := DirAccess.remove_absolute(path + suffix)
			if error != OK: return error
	return OK


func _clear_legacy_consumables() -> void:
	potions.clear()
	potion_loot_misses = 0
	pending_battle_damage_bonus = 0
	pending_battle_health_bonus = 0
