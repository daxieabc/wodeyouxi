extends RefCounted
## Animals and expedition coins belong to the profile. Current rosters only;
## retired animal identities are not migrated or substituted.
## This profile is deliberately independent of a current expedition save.

const HERO_IDS := ["warrior", "ranger", "wizard", "priest"]
const HERO_NAMES := {"warrior": "马洛", "ranger": "薇拉", "wizard": "诺亚", "priest": "艾琳"}
const MAX_LEVEL := 7
const MAX_XP := 1050
const MAX_COPIES := 3
const REPLACEMENTS = preload("res://data/roster/animal_replacements.gd")
const ADDITIONAL_STARTERS := ["ostrich", "manatee"]
const STARTER_IDS := ["orange_cat", "mouse", "rabbit", "duck", "turtle", "black_bear", "crow", "macaque", "deer", "crab", "panda", "wolf", "owl", "parrot", "capybara", "dolphin", "lion", "brown_bear", "cow", "arctic_fox", "tiger", "elephant", "golden_monkey", "beagle", "corgi", "squirrel", "goat", "zebra", "pig", "sheep", "frog", "gecko", "otter", "hedgehog", "meerkat", "calico_cat", "penguin", "sloth"]
const COLLECTION_IDS: Array[String] = ["ragdoll", "snow_leopard", "black_cat", "shiba", "fennec", "husky", "rooster", "ostrich", "red_crowned_crane", "polar_bear", "chinchilla", "beaver", "lop_rabbit", "alpaca", "rhino", "hippo", "giraffe", "gorilla", "crocodile", "seal", "manatee", "orca", "blue_whale", "red_panda", "raccoon", "koala", "kangaroo"]

const PROFILES = preload("res://custom_nodes/save_profiles.gd")
# Explicit overrides remain available for isolated component regressions.
static var _profile_override := ""
static var profile_path: String:
	get: return _profile_override if not _profile_override.is_empty() else PROFILES.current_file("hero_progression.cfg")
	set(value): _profile_override = value

static func _read(path := "") -> ConfigFile:
	var config := ConfigFile.new()
	var source := profile_path if path.is_empty() else path
	var error := _load_checked(config, source)
	if error != OK and FileAccess.file_exists(source + ".backup"):
		config = ConfigFile.new()
		error = _load_checked(config, source + ".backup")
	if error != OK: config.clear()
	config.set_meta("storage_error", error if error != OK and (FileAccess.file_exists(source) or FileAccess.file_exists(source + ".backup")) else OK)
	if error != OK and config.get_meta("storage_error", OK) == OK:
		# Initialize only an absent profile; never overwrite an unreadable save.
		var starters := get_starter_ids()
		var copies := {}
		for id: String in starters: copies[id] = 1
		config.set_value("collection", "unlocked_ids", starters)
		config.set_value("collection", "copies", copies)
		config.set_value("collection", "coins", 0)
		config.set_value("collection", "pending", {})
		config.set_value("settlements", "receipts", {})
		config.set_value("meta", "version", 4)
	if not config.has_section("onboarding"):
		# The marker is created only for a new, empty profile. Existing profiles,
		# including ones with no old hero file, keep their original four leaders.
		var metadata := ConfigFile.new()
		var metadata_path := source.get_base_dir().path_join(source.get_file().replace("hero_progression", "profile"))
		var is_new := metadata.load(metadata_path) == OK and int(metadata.get_value("profile", "onboarding_version", 0)) == 1
		config.set_value("onboarding", "unlocked_heroes", ["warrior"] if is_new else HERO_IDS.duplicate())
		config.set_value("onboarding", "tutorial", {"eligible": is_new, "run_id": "", "choice": "pending" if is_new else "legacy"})
		if is_new: config.set_value("collection", "free_searches", 1)
	return config

static func _checksum(config: ConfigFile) -> String:
	var payload := ConfigFile.new()
	for section in config.get_sections():
		for key in config.get_section_keys(section):
			if section == "meta" and key == "integrity": continue
			payload.set_value(section, key, config.get_value(section, key))
	return payload.encode_to_text().sha256_text()

static func _valid(config: ConfigFile) -> bool:
	var version = config.get_value("meta", "version", 0)
	if not version is int or version != 4: return false
	var receipts = config.get_value("settlements", "receipts", {})
	if not receipts is Dictionary: return false
	for receipt in receipts.values():
		if not receipt is Dictionary: return false
	var unlocked = config.get_value("collection", "unlocked_ids", [])
	if not unlocked is Array and not unlocked is PackedStringArray: return false
	for id in unlocked:
		if not id is String: return false
	if config.has_section("onboarding"):
		var heroes = config.get_value("onboarding", "unlocked_heroes")
		var tutorial = config.get_value("onboarding", "tutorial")
		if not heroes is Array or heroes.is_empty() or heroes[0] != "warrior": return false
		# Leader access is always an ordered prefix, so edited/corrupt state cannot
		# jump the ranger -> wizard -> priest dependency chain.
		if heroes.size() > HERO_IDS.size() or heroes != HERO_IDS.slice(0, heroes.size()): return false
		if not tutorial is Dictionary or not tutorial.get("eligible") is bool or not tutorial.get("run_id") is String: return false
		if tutorial.get("choice") not in ["pending", "started", "skipped", "completed", "legacy"]: return false
		if tutorial.has("done_topics") and not _valid_journey_topics(tutorial.done_topics): return false
	# Version 4 is written as one checked envelope: missing receipts/pending data
	# cannot silently become an empty wallet or turn into a repeatable reward.
	for key in ["copies", "coins", "pending", "unlocked_ids"]:
		if not config.has_section_key("collection", key): return false
	if not config.has_section_key("settlements", "receipts"): return false
	var coins = config.get_value("collection", "coins")
	var copies = config.get_value("collection", "copies")
	var pending = config.get_value("collection", "pending")
	if not coins is int or coins < 0 or not copies is Dictionary or not pending is Dictionary: return false
	var discoveries = config.get_value("collection", "evolutions", {})
	if not discoveries is Dictionary: return false
	for id in discoveries:
		if not id is String or (id not in STARTER_IDS and id not in COLLECTION_IDS): return false
		if not discoveries[id] is int or discoveries[id] not in [1, 2, 3]: return false
	var free_searches = config.get_value("collection", "free_searches", 0)
	if not free_searches is int or free_searches < 0 or free_searches > 1: return false
	if copies.size() != unlocked.size(): return false
	for id in STARTER_IDS:
		if id not in unlocked: return false
	for id in unlocked:
		if unlock_source(id).is_empty() or not copies.get(id) is int: return false
		if copies[id] < 1 or copies[id] > MAX_COPIES: return false
	if not pending.is_empty():
		if not pending.get("token") is String or pending.token.is_empty(): return false
		if pending.get("mode") not in ["new", "owned"] or not pending.get("price") is int: return false
		var offers = pending.get("offers")
		if not offers is Array or offers.is_empty() or offers.size() > 3: return false
		var seen := {}
		for id in offers:
			if not id is String or unlock_source(id).is_empty() or seen.has(id): return false
			seen[id] = true
	return config.get_value("meta", "integrity", "") == _checksum(config)

static func _load_checked(config: ConfigFile, path: String) -> Error:
	var error := config.load(path)
	if error != OK: return error
	return OK if _valid(config) else ERR_FILE_CORRUPT

static func _save(config: ConfigFile) -> Error:
	var read_error: int = config.get_meta("storage_error", OK)
	if read_error != OK: return read_error
	config.set_value("meta", "integrity", _checksum(config))
	if not _valid(config): return ERR_FILE_CORRUPT
	var path := profile_path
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

static func get_copy_count(id: String) -> int:
	var config := _read()
	return clampi(int(config.get_value("collection", "copies", {}).get(REPLACEMENTS.canonical_id(id), 0)), 0, MAX_COPIES)

static func get_coins() -> int:
	return maxi(0, int(_read().get_value("collection", "coins", 0)))

static func get_unlocked_hero_ids(path := "") -> Array[String]:
	var result: Array[String] = []
	result.assign(_read(path).get_value("onboarding", "unlocked_heroes", HERO_IDS))
	return result

static func is_hero_unlocked(hero_id: String) -> bool:
	return hero_id in get_unlocked_hero_ids()

static func hero_unlock_requirement(hero_id: String) -> String:
	var index := HERO_IDS.find(hero_id)
	if index <= 0: return "初始开放"
	return "使用%s结束一次远征后解锁（胜负均可）" % HERO_NAMES[HERO_IDS[index - 1]]

static func begin_first_game(run_id: String) -> Error:
	if run_id.is_empty(): return ERR_INVALID_PARAMETER
	var config := _read()
	var tutorial: Dictionary = config.get_value("onboarding", "tutorial", {})
	if not tutorial.get("eligible", false) or not str(tutorial.get("run_id", "")).is_empty(): return OK
	tutorial["run_id"] = run_id
	config.set_value("onboarding", "tutorial", tutorial)
	return _save(config)

static func get_tutorial_state(run_id: String) -> Dictionary:
	var tutorial: Dictionary = _read().get_value("onboarding", "tutorial", {})
	if run_id.is_empty() or tutorial.get("run_id", "") != run_id or not tutorial.get("eligible", false): return {}
	return tutorial.duplicate(true)

static func get_journey_guide_state(run_id: String = "") -> Dictionary:
	var tutorial: Dictionary = _read().get_value("onboarding", "tutorial", {})
	if not tutorial.get("eligible", false) or tutorial.get("run_id", "") != run_id: return {}
	var result := tutorial.duplicate(true)
	result["done_topics"] = result.get("done_topics", []).duplicate()
	return result

static func choose_journey_guide(enabled: bool) -> Error:
	# Only the explicit pre-run choice may opt a new profile into guidance.
	var config := _read()
	var error: int = config.get_meta("storage_error", OK)
	if error != OK: return error
	var tutorial: Dictionary = config.get_value("onboarding", "tutorial", {})
	if not tutorial.get("eligible", false) or not str(tutorial.get("run_id", "")).is_empty(): return ERR_UNAUTHORIZED
	var choice := "started" if enabled else "skipped"
	if tutorial.get("choice") == choice: return OK
	if tutorial.get("choice") != "pending": return ERR_UNAUTHORIZED
	tutorial["choice"] = choice
	config.set_value("onboarding", "tutorial", tutorial)
	return _save(config)

static func _valid_journey_topic(topic: String) -> bool:
	if topic.is_empty() or topic.length() > 64: return false
	for index in topic.length():
		var character := topic.unicode_at(index)
		if character >= 97 and character <= 122: continue
		if index > 0 and (character == 95 or (character >= 48 and character <= 57)): continue
		return false
	return true

static func _valid_journey_topics(value: Variant) -> bool:
	if not value is Array: return false
	for topic in value:
		if not topic is String or not _valid_journey_topic(topic): return false
	return true

static func update_journey_guide(run_id: String, topic: String, action: String) -> Error:
	if not _valid_journey_topic(topic) or action not in ["start", "seen", "skip"]: return ERR_INVALID_PARAMETER
	var config := _read()
	var tutorial: Dictionary = config.get_value("onboarding", "tutorial", {})
	if not tutorial.get("eligible", false) or tutorial.get("run_id", "") != run_id: return ERR_UNAUTHORIZED
	if tutorial.get("choice") in ["skipped", "completed"]: return OK
	if tutorial.get("choice") != "started": return ERR_UNAUTHORIZED
	match action:
		"start":
			return OK
		"seen":
			var done: Array = tutorial.get("done_topics", []).duplicate()
			if topic in done: return OK
			done.append(topic)
			tutorial["done_topics"] = done
		"skip":
			tutorial["choice"] = "skipped"
	config.set_value("onboarding", "tutorial", tutorial)
	return _save(config)

static func update_tutorial_state(run_id: String, changes: Dictionary) -> Error:
	if changes.has("done_topics") and not _valid_journey_topics(changes.done_topics): return ERR_INVALID_PARAMETER
	var config := _read()
	var tutorial: Dictionary = config.get_value("onboarding", "tutorial", {})
	if run_id.is_empty() or tutorial.get("run_id", "") != run_id or not tutorial.get("eligible", false): return ERR_UNAUTHORIZED
	# Terminal decisions survive stale run checkpoints and delayed callbacks.
	if tutorial.get("choice") in ["skipped", "completed"]: return OK
	for key: String in ["choice", "basics_done", "lessons_seen", "lesson"]:
		if changes.has(key): tutorial[key] = changes[key]
	if changes.has("done_topics"):
		var done: Array = tutorial.get("done_topics", []).duplicate()
		for topic: String in changes.done_topics:
			if topic not in done: done.append(topic)
		tutorial["done_topics"] = done
	config.set_value("onboarding", "tutorial", tutorial)
	return _save(config)

static func coins_for_run(summary: Dictionary) -> int:
	return int(coin_breakdown(summary).total)

static func coin_breakdown(summary: Dictionary) -> Dictionary:
	# Counters come from unique room receipts. Gold, sales, interest and the
	# profile wallet have no part in this award, including at abandonment.
	var rooms := _reward_count(summary.get("rooms_cleared", 0), 45)
	var battles := _reward_count(summary.get("battle_wins", 0), rooms)
	var bosses := _reward_count(summary.get("boss_wins", 0), mini(3, battles))
	var elites := _reward_count(summary.get("elite_wins", 0), battles - bosses)
	var difficulty := _reward_count(summary.get("difficulty_level", 0), 5)
	# Missing HP is compatible with summaries whose completed flag already
	# included survival. New production summaries always include actual HP.
	var completed = summary.get("completed", false)
	var living := _reward_count(summary.get("hp", 1), 1000000) > 0
	var completion := 60 if completed is bool and completed and bosses == 3 and living else 0
	var base := rooms * 2 + battles * 4 + elites * 8 + bosses * 26 + completion
	var bonus := floori(float(base * difficulty) / 10.0)
	return {
		"version": 60,
		"room_count": rooms, "battle_count": battles, "elite_count": elites, "boss_count": bosses,
		"rooms": rooms * 2, "battles": battles * 4, "elites": elites * 8, "bosses": bosses * 26,
		"completion": completion, "base": base,
		"difficulty_level": difficulty, "difficulty_percent": difficulty * 10,
		"difficulty_bonus": bonus, "total": base + bonus,
	}

static func _reward_count(value: Variant, maximum: int) -> int:
	if value is int: return clampi(value, 0, maximum)
	if value is float and is_finite(value): return int(clampf(value, 0.0, float(maximum)))
	return 0

static func experience_needed(level: int) -> int:
	return 0 if level >= MAX_LEVEL else 100 + (maxi(1, level) - 1) * 30

static func level_for_xp(total_xp: int) -> int:
	var remaining := clampi(total_xp, 0, MAX_XP)
	var level := 1
	while level < MAX_LEVEL and remaining >= experience_needed(level):
		remaining -= experience_needed(level)
		level += 1
	return level

static func get_starter_ids(_hero_id := "") -> Array[String]:
	var result: Array[String] = []
	result.assign(STARTER_IDS)
	result.append_array(ADDITIONAL_STARTERS)
	return result

static func get_unlocked_ids(_hero_id := "", path := "") -> Array[String]:
	return _shared_ids(_read(path))

static func _shared_ids(config: ConfigFile) -> Array[String]:
	var result: Array[String] = []
	for id: String in config.get_value("collection", "unlocked_ids", []):
		if not unlock_source(id).is_empty() and id not in result: result.append(id)
	return result



static func unlock_source(animal_id: String) -> Dictionary:
	if animal_id in STARTER_IDS: return {"hero_id":"", "level":1}
	if animal_id in COLLECTION_IDS: return {"hero_id":"collection", "level":0}
	return {}

static func total_animals() -> int:
	return STARTER_IDS.size() + COLLECTION_IDS.size()

static func unlock_requirement(animal_id: String) -> String:
	var source := unlock_source(animal_id)
	if source.is_empty(): return "未收录"
	if source.hero_id.is_empty(): return "初始开放"
	return "伙伴招募"

static func unlock_level(_hero_id: String, animal_id: String) -> int:
	return int(unlock_source(animal_id).get("level", -1))

static func is_unlocked(_hero_id: String, animal_id: String) -> bool:
	return REPLACEMENTS.canonical_id(animal_id) in get_unlocked_ids()

static func get_summary(hero_id: String, path := "") -> Dictionary:
	var config := _read(path)
	var total := clampi(int(config.get_value(hero_id, "total_xp", 0)), 0, MAX_XP) if hero_id in HERO_IDS else 0
	return _summary_for_total(hero_id, total, config)

static func _summary_for_total(hero_id: String, total: int, config: ConfigFile) -> Dictionary:
	var level := level_for_xp(total)
	var consumed := 0
	for previous_level in range(1, level):
		consumed += experience_needed(previous_level)
	var next_unlocks: Array[String] = []
	var shared := _shared_ids(config)
	return {
		"hero_id": hero_id, "level": level, "total_xp": total,
		"xp_in_level": 0 if level == MAX_LEVEL else total - consumed,
		"xp_to_next": experience_needed(level), "max_level": MAX_LEVEL,
		"unlocked_count": shared.size(), "next_unlocks": next_unlocks,
	}

static func experience_breakdown(summary: Dictionary) -> Dictionary:
	var rooms := clampi(int(summary.get("rooms_cleared", 0)), 0, 45)
	var battles := clampi(int(summary.get("battle_wins", 0)), 0, rooms)
	var elites := clampi(int(summary.get("elite_wins", 0)), 0, battles)
	var bosses := clampi(int(summary.get("boss_wins", 0)), 0, mini(3, battles))
	var complete := bool(summary.get("completed", false)) and bosses == 3
	return {"rooms": rooms * 12, "battles": battles * 8, "elites": elites * 15, "bosses": bosses * 80, "completion": 100 if complete else 0}

static func experience_for_run(summary: Dictionary) -> int:
	var result := 0
	for value: int in experience_breakdown(summary).values():
		result += value
	return result

static func record_run(hero_id: String, run_id: String, summary: Dictionary) -> Dictionary:
	if hero_id not in HERO_IDS or run_id.is_empty():
		return {"ok": false, "error": "缺少有效的领队或远征编号。", "xp_earned": 0}
	var config := _read()
	if config.get_meta("storage_error", OK) != OK:
		return {"ok": false, "error": "档案读取失败，请重试。", "xp_earned": 0}
	# Retain receipts rather than forgetting old IDs: restoring an old save must
	# never grant a second reward, even after many subsequent expeditions.
	var receipts: Dictionary = config.get_value("settlements", "receipts", {})
	if receipts.has(run_id):
		var receipt: Dictionary = receipts[run_id].duplicate(true)
		receipt["duplicate"] = true
		# Old terminal checkpoints may replay a 17-level receipt after migration.
		# Keep the award receipt while presenting the current cap and shared count.
		var owner := str(receipt.get("hero_id", hero_id))
		var recorded_total := clampi(int(receipt.get("total_xp", config.get_value(owner, "total_xp", 0))), 0, MAX_XP)
		receipt["summary"] = _summary_for_total(owner, recorded_total, config)
		receipt["total_xp"] = recorded_total
		receipt["before_level"] = mini(MAX_LEVEL, int(receipt.get("before_level", 1)))
		receipt["after_level"] = level_for_xp(recorded_total)
		receipt["level_before"] = receipt.before_level
		receipt["level_after"] = receipt.after_level
		receipt["coins_earned"] = receipt.get("coins_earned", 0)
		receipt["coins_total"] = int(config.get_value("collection", "coins", 0))
		return receipt
	var before := _summary_for_total(hero_id, clampi(int(config.get_value(hero_id, "total_xp", 0)), 0, MAX_XP), config)
	var earned := 0 # Compatibility receipt field; leader progression is retired.
	var new_total := int(before.total_xp) + earned
	var after_level := level_for_xp(new_total)
	var new_unlocks: Array[String] = []
	var unlocked_heroes: Array = config.get_value("onboarding", "unlocked_heroes", HERO_IDS.duplicate())
	var new_hero_unlocks: Array[String] = []
	var hero_index := HERO_IDS.find(hero_id)
	if hero_id in unlocked_heroes and hero_index + 1 < HERO_IDS.size():
		var next_hero: String = HERO_IDS[hero_index + 1]
		if next_hero not in unlocked_heroes:
			unlocked_heroes.append(next_hero)
			new_hero_unlocks.append(next_hero)
	config.set_value("onboarding", "unlocked_heroes", unlocked_heroes)
	# Campaign settlement is independent of the fixed teaching course. Only
	# completing the course's final layer may remove its main-menu entry.
	var old_ids := _shared_ids(config)
	var coin_sources := coin_breakdown(summary)
	var coins_earned := int(coin_sources.total)
	var coins_total := maxi(0, int(config.get_value("collection", "coins", 0))) + coins_earned
	config.set_value("collection", "coins", coins_total)
	var shared := _shared_ids(config)
	for id: String in shared:
		if id not in old_ids:
			new_unlocks.append(id)
	var result := {
		"ok": true, "error": "", "duplicate": false, "hero_id": hero_id, "run_id": run_id,
		"xp_earned": earned, "total_xp": new_total,
		"coins_earned": coins_earned, "coins_total": coins_total, "coin_breakdown": coin_sources,
		"level_before": before.level, "level_after": after_level,
		"gained_xp": earned, "before_level": before.level, "after_level": after_level,
		"new_unlocks": new_unlocks, "breakdown": experience_breakdown(summary),
		"new_hero_unlocks": new_hero_unlocks,
		"summary": _summary_for_total(hero_id, new_total, config),
	}
	receipts[run_id] = result.duplicate(true)
	config.set_value("settlements", "receipts", receipts)
	config.set_value("collection", "unlocked_ids", shared)
	var error := _save(config)
	if error != OK:
		return {"ok": false, "error": "远征奖励保存失败：" + error_string(error), "xp_earned": 0}
	return result
