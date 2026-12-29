extends RefCounted
## Gameplay taxonomy. Each current animal belongs to exactly one species group.
## Definitions never load UnitStats, avoiding the UnitStats.traits getter cycle.
const DATA_PATH := "res://data/roster/animal_species.json"
const BADGES := preload("res://data/roster/species_badges.gd")
const RULE_TEXT := "按上阵的不同动物计数，全队受益；重复动物只计1种。开战锁定，阵亡不取消。"
static var _species: Array[Dictionary] = []
static var _by_animal: Dictionary = {}
static var _traits: Dictionary = {}

static func _ensure_loaded() -> void:
	if not _species.is_empty(): return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Array:
		push_error("Invalid species catalog: " + DATA_PATH)
		return
	for source: Dictionary in parsed:
		var entry: Dictionary = source.duplicate(true)
		_species.append(entry)
		var trait_data := Trait.new()
		trait_data.kind = "species"
		trait_data.link_id = str(entry.id)
		trait_data.name = str(entry.name)
		trait_data.icon = BADGES.for_species(trait_data.link_id)
		trait_data.required_ids.assign(entry.required_ids)
		trait_data.unit_requirements.assign(entry.thresholds)
		trait_data.levels = entry.thresholds.size()
		trait_data.description = str(entry.description) + "\n" + RULE_TEXT
		_traits[entry.id] = trait_data
		for id: String in entry.required_ids: _by_animal[id] = entry

static func has_animal(id: String) -> bool:
	_ensure_loaded()
	return _by_animal.has(id)

static func get_species() -> Array[Dictionary]:
	_ensure_loaded()
	return _species.duplicate(true)

static func get_species_for(id: String) -> Dictionary:
	_ensure_loaded()
	return _by_animal.get(id, {}).duplicate(true)

static func get_trait_for(id: String) -> Trait:
	_ensure_loaded()
	return _traits.get(_by_animal.get(id, {}).get("id", ""))

static func active_species_for_ids(ids: Array) -> Array[Dictionary]:
	_ensure_loaded()
	var present: Dictionary = {}
	for id in ids: present[str(id)] = true
	var result: Array[Dictionary] = []
	for source: Dictionary in _species:
		var count := 0
		for id: String in source.required_ids:
			if present.has(id): count += 1
		var level := 0
		for threshold in source.thresholds:
			if count >= int(threshold): level += 1
		if level == 0: continue
		var entry := source.duplicate(true)
		entry["count"] = count
		entry["level"] = level
		entry["amount"] = float(source.amounts[level - 1])
		result.append(entry)
	return result
