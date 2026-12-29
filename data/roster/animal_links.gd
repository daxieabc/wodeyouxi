extends RefCounted
## Supplies species traits to UnitStats and retains historical pairing definitions.

const DATA_PATH := "res://data/roster/animal_links.json"
const SPECIES := preload("res://data/roster/animal_species.gd")
const UNLOCK_TIER := 3
const RULE_TEXT := "搭档连携：已设置专长的动物各有一名固定搭档；其余动物暂未设置搭档专长。自身达到三星且搭档同时上阵后，获得自己的连携效果；搭档无需三星，双方分别解锁。开战各绑定最高星的一只，重复搭档不叠加，一方阵亡后停止新触发。"
static var _links: Array[Dictionary] = []
static var _by_id: Dictionary = {}

static func _ensure_loaded() -> void:
	if not _links.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Array:
		push_error("Invalid companion-link catalog: " + DATA_PATH)
		return
	for source: Dictionary in parsed:
		var entry: Dictionary = source.duplicate(true)
		_links.append(entry)
		_by_id[str(entry.id)] = entry

static func get_links() -> Array[Dictionary]:
	_ensure_loaded()
	return _links.duplicate(true)

static func get_link(id: String) -> Dictionary:
	_ensure_loaded()
	return _by_id.get(id, {}).duplicate(true)

static func get_description_for(link_id: String, animal_id: String) -> String:
	var link := get_link(link_id)
	if str(link.get("high_id", "")) == animal_id:
		return str(link.get("high_description", ""))
	if str(link.get("low_id", "")) == animal_id:
		return str(link.get("low_description", ""))
	return ""

static func is_unlocked_for_tier(tier: int) -> bool:
	return tier >= UNLOCK_TIER

static func has_animal(id: String) -> bool:
	return SPECIES.has_animal(id)

static func get_traits_for(id: String) -> Array[Trait]:
	var result: Array[Trait] = []
	var species: Trait = SPECIES.get_trait_for(id)
	if species: result.append(species)
	return result

## IDs identify potential pairings only. They contain no star, deployment or life
## state, so callers must check each recipient before claiming an active reward.
static func available_links_for_ids(ids: Array) -> Array[Dictionary]:
	_ensure_loaded()
	var present: Dictionary = {}
	for id in ids:
		present[str(id)] = true
	var result: Array[Dictionary] = []
	for link: Dictionary in _links:
		if link.required_ids.all(func(id): return present.has(str(id))):
			result.append(link.duplicate(true))
	return result

## Kept for existing pairing queries; this does not establish three-star activity.
static func active_links_for_ids(ids: Array) -> Array[Dictionary]:
	return available_links_for_ids(ids)
