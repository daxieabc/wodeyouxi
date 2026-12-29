extends RefCounted

const QUOTAS := [5, 5, 6, 4, 3]
const PRESET_SLOTS := 8
const PROFILES = preload("res://custom_nodes/save_profiles.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")
const LINKS = preload("res://data/roster/leader_links.gd")
const DEFAULT_IDS := ["orange_cat", "mouse", "rabbit", "duck", "turtle", "black_bear", "crow", "macaque", "deer", "crab", "panda", "wolf", "owl", "parrot", "capybara", "dolphin", "lion", "brown_bear", "cow", "arctic_fox", "tiger", "elephant", "golden_monkey"]

static var _cost_by_id := {}

static func animals() -> Array:
	return preload("res://data/roster/animal_catalog.gd").get_animals()

static func _costs() -> Dictionary:
	# Counts and validation need only the immutable IDs and prices, never a
	# deep copy of the entire skill and description catalog.
	if _cost_by_id.is_empty():
		for entry: Dictionary in animals(): _cost_by_id[entry.id] = int(entry.cost)
	return _cost_by_id

static func recommended_teams() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/recommended_teams.json"))

static func leader_team(hero_id: String) -> Dictionary:
	var team_id: String = LINKS.LEADERS.get(hero_id, {}).get("team", "")
	if not team_id.is_empty():
		for team: Dictionary in recommended_teams():
			if team.id == team_id: return team
	return {}

static func link_pair(hero_id: String, ids: Array) -> Array[String]:
	# Pick two distinct, affordable partners. Keep the team's published order
	# for ties so the roster note and the ten-member breakdown always agree.
	var costs := _costs()
	var options: Array[String] = []
	for id: String in ids:
		if not costs.has(id) or id in options or not LINKS.matches(hero_id, id): continue
		var index := 0
		while index < options.size() and costs[options[index]] <= costs[id]: index += 1
		options.insert(index, id)
		if options.size() > LINKS.REQUIRED: options.pop_back()
	return options

static func default_ids(hero_id := "") -> Array[String]:
	var result: Array[String] = []
	result.assign(DEFAULT_IDS)
	# An older collection can lack an optional starter. Keep the owned core
	# and fill vacancies by cost rather than adding a locked identity.
	var team := leader_team(hero_id)
	if not team.is_empty():
		var preferred: Array[String] = []
		preferred.assign(team.ids)
		var draft := fit_collection(preferred, true)
		if counts(draft) == QUOTAS: return draft
	return result

static func counts(ids: Array[String]) -> Array[int]:
	var result: Array[int] = [0, 0, 0, 0, 0]
	var costs := _costs()
	for id in ids:
		if costs.has(id): result[costs[id] - 1] += 1
	return result

static func validation_error(ids: Array[String], hero_id := "") -> String:
	if not hero_id.is_empty() and hero_id not in PROGRESSION.HERO_IDS:
		return "领队无效。"
	var available := _costs()
	var unlocked: Array[String] = []
	var copies := {}
	if not hero_id.is_empty():
		# One checked profile for the entire draft, including repeated cards.
		var profile := PROGRESSION._read()
		unlocked = PROGRESSION._shared_ids(profile)
		copies = profile.get_value("collection", "copies", {})
	for id in ids:
		if not available.has(id):
			return "名单包含不存在的动物。"
		if not hero_id.is_empty() and id not in unlocked:
			return "名单包含本档案尚未解锁的动物。"
		if not hero_id.is_empty() and ids.count(id) > int(copies.get(id, 0)):
			return "同名卡数量超出收藏数。"
	var selected_counts := counts(ids)
	for index in QUOTAS.size():
		if selected_counts[index] != QUOTAS[index]:
			return "%d费需%d张，当前%d张。" % [index + 1, QUOTAS[index], selected_counts[index]]
	return ""

static func save_preset(ids: Array[String], hero_id: String, path := "") -> Error:
	# Compatibility entry point for older callers: reuse that leader's slot.
	var slots := list_presets(path)
	var index := -1
	for i in slots.size():
		if slots[i].get("hero_id", "") == hero_id:
			index = i
			break
	if index < 0:
		for i in slots.size():
			if slots[i].is_empty():
				index = i
				break
	if index < 0: return ERR_OUT_OF_MEMORY
	return save_named_preset(ids, hero_id, index, "%s的预设" % PROGRESSION.HERO_NAMES.get(hero_id, hero_id), path)

static func _preset_data(path: String) -> Dictionary:
	if path.is_empty(): path = PROFILES.current_file("animal_roster_preset.json")
	var slots: Array = []
	for index in PRESET_SLOTS: slots.append({})
	if not FileAccess.file_exists(path): return {"version":3, "slots":slots, "last_slot":0}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK: return {}
	var data: Variant = parser.data
	if not data is Dictionary: return {}
	if data.get("version", 1) == 3:
		if not data.get("slots") is Array or data.slots.size() != PRESET_SLOTS: return {}
		for entry: Variant in data.slots:
			if not entry is Dictionary: return {}
			if not entry.is_empty() and (not entry.get("name") is String or not entry.get("candidate_ids") is Array): return {}
		return data
	var last_slot := 0
	if data.get("presets") is Dictionary:
		var index := 0
		for hero: String in PROGRESSION.HERO_IDS:
			if data.presets.get(hero) is Array:
				slots[index] = {"name":"%s的预设" % PROGRESSION.HERO_NAMES[hero], "hero_id":hero, "candidate_ids":data.presets[hero]}
				if hero == data.get("last_hero", ""): last_slot = index
				index += 1
	elif data.get("candidate_ids") is Array:
		var hero := String(data.get("hero_id", "warrior"))
		slots[0] = {"name":"%s的预设" % PROGRESSION.HERO_NAMES.get(hero, hero), "hero_id":hero, "candidate_ids":data.candidate_ids}
	else: return {}
	return {"version":3, "slots":slots, "last_slot":last_slot}

static func list_presets(path := "") -> Array:
	return _preset_data(path).get("slots", [])

static func save_named_preset(ids: Array[String], hero_id: String, slot: int, preset_name: String, path := "") -> Error:
	if slot < 0 or slot >= PRESET_SLOTS or preset_name.strip_edges().is_empty() or preset_name.length() > 24:
		return ERR_INVALID_PARAMETER
	if path.is_empty(): path = PROFILES.current_file("animal_roster_preset.json")
	if not validation_error(ids, hero_id).is_empty() or hero_id not in PROGRESSION.HERO_IDS:
		return ERR_INVALID_DATA
	var data := _preset_data(path)
	if data.is_empty(): return ERR_FILE_CORRUPT
	data.slots[slot] = {"name":preset_name.strip_edges(), "hero_id":hero_id, "candidate_ids":ids, "saved_at":Time.get_datetime_string_from_system()}
	data.last_slot = slot
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK: return error
	return DirAccess.rename_absolute(path + ".tmp", path)

static func load_preset(path := "", hero_id := "") -> Dictionary:
	var data := _preset_data(path)
	if data.is_empty(): return {}
	if not hero_id.is_empty():
		for index in data.slots.size():
			if data.slots[index].get("hero_id", "") == hero_id: return load_named_preset(index, hero_id, path)
		return {}
	return load_named_preset(int(data.get("last_slot", 0)), "", path)

static func load_named_preset(slot: int, hero_id := "", path := "") -> Dictionary:
	var slots := list_presets(path)
	if slot < 0 or slot >= slots.size(): return {}
	var data: Dictionary = slots[slot].duplicate(true)
	if not data.get("candidate_ids") is Array: return {}
	var owner := String(data.get("hero_id", "")) if hero_id.is_empty() else hero_id
	if owner not in PROGRESSION.HERO_IDS: return {}
	var ids: Array[String] = []
	for entry: Variant in data.candidate_ids:
		if not entry is String:
			return {}
		ids.append(preload("res://data/roster/animal_replacements.gd").canonical_id(entry))
	# Reject unknown/locked identities; only repair old repetition counts.
	var unlocked := PROGRESSION.get_unlocked_ids()
	if ids.any(func(id): return id not in unlocked): return {}
	if not validation_error(ids, owner).is_empty():
		ids = fit_collection(ids)
		data.adjusted = true
		if not validation_error(ids, owner).is_empty(): return {}
	data.candidate_ids = ids
	return data

static func fit_collection(ids: Array[String], distinct := false) -> Array[String]:
	var result: Array[String] = []
	var costs := _costs()
	var used := [0, 0, 0, 0, 0]
	var profile := PROGRESSION._read()
	var copies: Dictionary = profile.get_value("collection", "copies", {})
	for id: String in ids + default_ids() + PROGRESSION._shared_ids(profile):
		if not costs.has(id) or (distinct and id in result): continue
		var index: int = costs[id] - 1
		if result.count(id) < int(copies.get(id, 0)) and used[index] < QUOTAS[index]:
			result.append(id)
			used[index] += 1
	return result
