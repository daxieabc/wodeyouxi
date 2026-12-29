extends RefCounted
## Shared support trait values and explanations for runtime and inspection.

const PATH := "res://data/roster/animal_utilities.json"
static var _entries: Dictionary = {}

static func get_entries() -> Dictionary:
	if _entries.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if not parsed is Array: return {}
		for entry: Dictionary in parsed: _entries[str(entry.id)] = entry
	return _entries.duplicate(true)

static func get_entry(id: String) -> Dictionary:
	if _entries.is_empty(): get_entries()
	return _entries.get(id, {}).duplicate(true)

static func get_traits(id: String) -> Array:
	return get_entry(id).get("traits", [])

static func value_for(id: String, tier: int) -> int:
	var traits := get_traits(id)
	return int(traits[0].values[clampi(tier, 1, 3) - 1]) if not traits.is_empty() else 0

static func sale_bonus(_id: String, _tier: int) -> int:
	return 0

static func description_for(id: String, tier := 0) -> String:
	var lines: PackedStringArray = []
	var values := RegEx.new()
	values.compile("([0-9]+(?:\\.[0-9]+)?)\\s*[/／]\\s*([0-9]+(?:\\.[0-9]+)?)\\s*[/／]\\s*([0-9]+(?:\\.[0-9]+)?)")
	for entry: Dictionary in get_traits(id):
		var line := GameLocale.text("特性 · %s：%s" % [entry.name, entry.description])
		if tier > 0:
			var matches := values.search_all(line)
			matches.reverse()
			for found in matches:
				line = line.left(found.get_start()) + found.get_string(clampi(tier, 1, 3)) + line.substr(found.get_end())
		lines.append(line)
	return "\n".join(lines)
