extends RefCounted
## One source for playable passive rules, descriptions and save-stat rebasing.

const PATH := "res://data/roster/animal_passives.json"
const UTILITIES := preload("res://data/roster/animal_utility_rules.gd")
static var _entries: Dictionary = {}

static func get_entries() -> Dictionary:
	if _entries.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if not parsed is Array:
			push_error("Animal passive catalog is missing or malformed")
			return {}
		for entry: Dictionary in parsed:
			# Inspection and exports share the same economic rules as settlement.
			entry.passives.append_array(UTILITIES.get_traits(str(entry.id)))
			_entries[str(entry.id)] = entry
	return _entries.duplicate(true)

static func get_entry(id: String) -> Dictionary:
	if _entries.is_empty(): get_entries()
	return _entries.get(id, {}).duplicate(true)

static func get_passives(id: String) -> Array:
	return get_entry(id).get("passives", [])

static func can_attack(id: String) -> bool:
	return bool(get_entry(id).get("can_attack", true))

static func uses_ability_power(id: String) -> bool:
	return bool(get_entry(id).get("uses_ability_power", true))

static func description_for(id: String, tier := 0) -> String:
	var entry := get_entry(id)
	if entry.is_empty(): return ""
	var lines: PackedStringArray = [str(entry.role)]
	for passive: Dictionary in entry.passives:
		var kind := "主动" if passive.get("kind","")=="active" else "特性" if passive.get("kind","")=="utility" else "被动"
		var timing := " · %d法力" % int(passive.mana) if passive.get("kind","")=="active" else ""
		lines.append("%s · %s%s：%s" % [kind,passive.name,timing,passive.description])
	if tier > 0:
		# Translate the original catalog phrases before resolving their star values.
		for index in lines.size(): lines[index] = GameLocale.text(lines[index])
		var values := RegEx.new()
		values.compile("([0-9]+(?:\\.[0-9]+)?)\\s*[/／]\\s*([0-9]+(?:\\.[0-9]+)?)\\s*[/／]\\s*([0-9]+(?:\\.[0-9]+)?)")
		for index in lines.size():
			var matches := values.search_all(lines[index])
			matches.reverse()
			for found in matches:
				lines[index] = lines[index].left(found.get_start()) + found.get_string(clampi(tier,1,3)) + lines[index].substr(found.get_end())
	return "\n".join(lines)

static func rebase_saved_stats(old: UnitStats) -> UnitStats:
	if not old or old.team != UnitStats.Team.PLAYER:
		return old
	var id := preload("res://data/roster/animal_replacements.gd").canonical_id(old.get_unit_id())
	if get_entry(id).is_empty(): return old
	var current := load("res://data/units/%s.tres" % id) as UnitStats
	if not current: return old
	var rebased := current.duplicate() as UnitStats
	rebased.tier = old.tier
	rebased.permanent_attack = old.permanent_attack
	rebased.permanent_health = old.permanent_health
	rebased.permanent_healing = old.permanent_healing
	rebased.permanent_power = old.permanent_power
	rebased.personal_training = old.personal_training.duplicate(true)
	return rebased
