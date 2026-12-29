extends RefCounted
## Shared text for species information and evolution previews.
const PROGRESSION := preload("res://custom_nodes/hero_progression.gd")
const SPECIES := preload("res://data/roster/animal_species.gd")
const EVOLUTIONS := preload("res://data/roster/evolutions.gd")
const PREVIEW_RULE_TEXT := "招募池内可搭配的族群。上阵时按不同动物计数，全队受益。"

static func compact(stats: UnitStats, unlocked_ids: Variant = null) -> String:
	var unlocked: Array[String] = PROGRESSION.get_unlocked_ids() if unlocked_ids == null else unlocked_ids
	if PROGRESSION.REPLACEMENTS.canonical_id(stats.get_unit_id()) not in unlocked:
		return GameLocale.text("族群待解锁")
	var species: PackedStringArray = []
	for trait_data: Trait in stats.traits:
		if trait_data.kind == "species":
			species.append(GameLocale.text(display_name(trait_data, unlocked)))
	return GameLocale.text("族群") + " · " + "/".join(species)

static func is_known(trait_data: Trait, unlocked_ids: Variant = null) -> bool:
	var unlocked: Array = PROGRESSION.get_unlocked_ids() if unlocked_ids == null else unlocked_ids
	return trait_data.required_ids.any(func(id): return id in unlocked)

static func display_name(trait_data: Trait, unlocked_ids: Variant = null) -> String:
	return trait_data.name if is_known(trait_data, unlocked_ids) else "未知族群"

static func details(stats: UnitStats, compact_rules := false, reveal_all := false, unlocked_ids: Variant = null, include_evolution := true) -> String:
	var unlocked: Array[String] = PROGRESSION.get_unlocked_ids() if unlocked_ids == null else unlocked_ids
	if not reveal_all and PROGRESSION.REPLACEMENTS.canonical_id(stats.get_unit_id()) not in unlocked:
		return GameLocale.text("族群待解锁")
	var lines: PackedStringArray = []
	for trait_data: Trait in stats.traits:
		if trait_data.kind != "species": continue
		var effect := trait_data.description if reveal_all else description(trait_data, unlocked)
		if compact_rules: effect = effect.get_slice("\n", 0)
		var species_name := trait_data.name if reveal_all else display_name(trait_data, unlocked)
		lines.append("%s · %s\n%s" % [GameLocale.text("族群"), GameLocale.text(species_name), GameLocale.text(effect)])
	if compact_rules: lines.append(GameLocale.text(SPECIES.RULE_TEXT))
	if include_evolution:
		var preview := evolution_details(stats)
		if not preview.is_empty(): lines.append(preview)
	return "\n\n".join(lines)

static func description(trait_data: Trait, unlocked_ids: Variant = null) -> String:
	if is_known(trait_data, unlocked_ids): return trait_data.description
	return "解锁任一成员后揭晓此族群。"

static func evolution_source(id: String, include_heading := true) -> String:
	var options := EVOLUTIONS.branches(id)
	if options.size() != 2: return ""
	var names := "%s / %s" % [options[0].name, options[1].name]
	return GameLocale.text("三星进化") + " · " + names if include_heading else names

static func evolution_details(stats: UnitStats) -> String:
	if not stats or stats.team != UnitStats.Team.PLAYER: return ""
	if stats.tier == 3 and stats.evolution_branch in [0, 1]:
		var options := EVOLUTIONS.branches(stats.get_unit_id())
		if options.size() != 2: return ""
		var path: Dictionary = options[stats.evolution_branch]
		return "%s · %s\n%s" % [GameLocale.text("三星进化"), path.name, path.description]
	return evolution_source(stats.get_unit_id())
