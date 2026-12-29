extends RefCounted
## Read-only ten-animal preview; locked identities never load their resources.
const STYLE = preload("res://scenes/roster_selector/roster_style.gd")
const TYPOGRAPHY = preload("res://scenes/ui/pixel_typography.gd")
const TEAMS = preload("res://scenes/roster_selector/roster_recommendations.gd")
const LINKS = preload("res://data/roster/leader_links.gd")
const SPECIES = preload("res://data/roster/animal_species.gd")
const TRAIT_TEXT = preload("res://scenes/traits/link_text.gd")
const PASSIVES = preload("res://data/roster/animal_passive_rules.gd")

static func build(view: Control, parent: Control, team: Dictionary) -> void:
	var missing := TEAMS.missing_ids(team)
	var locked := not missing.is_empty()
	var heading: Label = view._label(parent, team.name, Vector2.ZERO, Vector2(520, 38), 24)
	heading.name = "TeamName"
	var count: Label = view._label(parent, "已解锁 %d/%d" % [team.ids.size() - missing.size(), team.ids.size()], Vector2(550, 5), Vector2(218, 28), 16)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.add_theme_color_override("font_color", STYLE.MUTED)
	var description: Label = view._label(parent, "解锁全部成员后显示阵容说明和族群搭配。" if locked else team.description, Vector2(0, 40), Vector2(768, 64), 16)
	description.name = "TeamDescription"
	var core: Array = TEAMS.RULES.link_pair(view.hero_id, team.ids) if not locked else []
	for index in team.ids.size():
		var tile := _member(view, parent, team.ids[index], index, team.ids[index] in missing)
		if locked: continue
		var primary: bool = team.ids[index] in core
		preload("res://scenes/roster_selector/roster_board.gd").role_mark(tile, Vector2(6, 6), primary)
		tile.tooltip_text = GameLocale.text("领队核心" if primary else "扩充位") + " · " + GameLocale.text(tile.tooltip_text)
	var synergy_panel := Panel.new()
	synergy_panel.name = "FormationSynergies"
	synergy_panel.position = Vector2(0, 348)
	synergy_panel.size = Vector2(768, 60)
	synergy_panel.add_theme_stylebox_override("panel", STYLE.surface(STYLE.SOFT, STYLE.EDGE))
	parent.add_child(synergy_panel)
	var caption: Label = view._label(synergy_panel, "族群搭配", Vector2(12, 4), Vector2(98, 52), 16)
	caption.add_theme_color_override("font_color", STYLE.MUTED)
	var effects := "—" if locked else TEAMS.synergies(team)
	if not locked and LINKS.count_deployed(view.hero_id, team.ids) >= LINKS.REQUIRED:
		effects += "\n" + LINKS.detail(view.hero_id)
	var summary: Label = view._label(synergy_panel, effects, Vector2(120, 4), Vector2(634, 52), 16)
	summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	# Leave room for two full font lines, including the English formation names.
	summary.add_theme_constant_override("line_spacing", 5 if effects.contains("\n") else 0)
	summary.name = "SynergySummary"
	if not locked:
		synergy_panel.tooltip_text = _synergy_tooltip(team.ids)

static func _member(view: Control, parent: Control, id: String, index: int, locked: bool) -> Panel:
	var stats: UnitStats = null if locked else UnitStats.get_template(id)
	var tile := Panel.new()
	tile.name = "Member%d" % index
	tile.position = Vector2((index % 5) * 154, 110 + (index / 5) * 118)
	tile.size = Vector2(144, 112)
	var fill: Color = STYLE.SOFT if locked else STYLE.PORTRAIT_PAPER[clampi(stats.gold_cost - 1, 0, 4)]
	tile.add_theme_stylebox_override("panel", STYLE.surface(fill, STYLE.EDGE))
	parent.add_child(tile)
	if locked:
		var unknown := preload("res://scenes/bestiary/unknown_portrait.gd").new()
		unknown.position = Vector2(39, 5)
		unknown.size = Vector2(66, 66)
		unknown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(unknown)
		tile.tooltip_text = "通过伙伴招募解锁"
	else:
		var icon := TextureRect.new()
		icon.position = Vector2(39, 5)
		icon.size = Vector2(66, 66)
		icon.texture = stats.get_portrait(1)
		icon.material = preload("res://assets/shaders/expedition_icon.tres")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(icon)
		var cost: Label = view._label(tile, "%d费" % stats.gold_cost, Vector2(101, 5), Vector2(38, 22), 13)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost.add_theme_color_override("font_color", STYLE.MUTED)
		tile.tooltip_text = "%s\n%s\n%s" % [stats.name, PASSIVES.get_entry(id).get("role", ""), PASSIVES.description_for(id, 1)]
		var evolution := TRAIT_TEXT.evolution_source(id)
		if not evolution.is_empty(): tile.tooltip_text += "\n\n" + evolution
	var title: Label = view._label(tile, "未解锁动物" if locked else stats.name, Vector2(5, 78 if locked else 70), Vector2(134, 25), 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if locked:
		return tile
	var species: String = SPECIES.get_species_for(id).get("name", "")
	var compact := GameLocale.uses_wide_layout()
	var family: Label = view._label(tile, species, Vector2(5, 91), Vector2(134, 20), 12 if compact else 16)
	family.name = "SpeciesLabel"
	if compact:
		family.add_theme_font_override("font", TYPOGRAPHY.NATIVE_COMPACT_FONT)
	family.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	family.add_theme_color_override("font_color", STYLE.MUTED)
	return tile

static func _synergy_tooltip(ids: Array) -> String:
	var lines := PackedStringArray([GameLocale.text(TRAIT_TEXT.PREVIEW_RULE_TEXT)])
	for species: Dictionary in SPECIES.active_species_for_ids(ids):
		lines.append("%s · %d/%d\n%s" % [species.name, species.count, species.thresholds[species.level - 1], species.description])
	return "\n\n".join(lines)
