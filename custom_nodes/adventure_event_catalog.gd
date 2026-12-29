extends RefCounted
## The art key only locates a painting. Event identities and choices belong to this expedition.
const PATH := "res://data/events/adventure_events.json"
static var _by_id: Dictionary = {}

static func _load() -> void:
	if not _by_id.is_empty(): return
	for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(PATH)):
		_by_id[entry.id] = entry

static func entries() -> Array:
	_load()
	return _by_id.values().duplicate(true)

static func get_event(id: String) -> Dictionary:
	_load()
	return _by_id.get(id, {}).duplicate(true)

static func chapters(entry: Dictionary) -> Array:
	return entry.get("chapters", []).map(func(chapter): return int(chapter))
