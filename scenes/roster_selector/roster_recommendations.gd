extends RefCounted
const RULES = preload("res://scenes/roster_selector/roster_rules.gd")
const PROGRESS = preload("res://custom_nodes/hero_progression.gd")
const SPECIES = preload("res://data/roster/animal_species.gd")

static func teams() -> Array:
	return RULES.recommended_teams()

static func missing_ids(team: Dictionary, unlocked: Array[String] = PROGRESS.get_unlocked_ids()) -> Array[String]:
	var result: Array[String] = []
	for id: String in team.ids:
		if id not in unlocked: result.append(id)
	return result

static func draft_for(team: Dictionary) -> Array[String]:
	if not missing_ids(team).is_empty(): return []
	var ids: Array[String] = []
	ids.assign(team.ids)
	var result := RULES.fit_collection(ids, true)
	for id in ids:
		if id not in result: return []
	return result if RULES.validation_error(result, "warrior").is_empty() else []

static func synergies(team: Dictionary) -> String:
	var names: PackedStringArray = []
	for species: Dictionary in SPECIES.active_species_for_ids(team.ids):
		names.append("%s %d" % [GameLocale.text(species.name), species.thresholds[species.level - 1]])
	return " · ".join(names)
