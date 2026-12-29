extends RefCounted
## Read-only recruit pool shown next to the preset slots.
const STYLE = preload("res://scenes/roster_selector/roster_style.gd")
const BOARD = preload("res://scenes/roster_selector/roster_board.gd")
const RULES = preload("res://scenes/roster_selector/roster_rules.gd")
const REPLACEMENTS = preload("res://data/roster/animal_replacements.gd")
const WIDTH := 748
const COLUMNS := 6

static func build(view: Control, parent: Control, ids: Array, at: Vector2) -> int:
	var entries := {}
	for entry: Dictionary in RULES.animals():
		entries[entry.id] = entry
	var unlocked := RULES.PROGRESSION.get_unlocked_ids(view.hero_id)
	var groups: Array[Dictionary] = []
	for index in RULES.QUOTAS.size():
		groups.append({})
	var hidden := 0
	for saved_id: Variant in ids:
		var id := REPLACEMENTS.canonical_id(saved_id) if saved_id is String else ""
		if id not in unlocked or not entries.has(id):
			hidden += 1
			continue
		var copies := groups[int(entries[id].cost) - 1]
		copies[id] = int(copies.get(id, 0)) + 1
	var preview := BOARD.panel(parent, "PresetPreview", at, Vector2(WIDTH, 366), STYLE.PAPER.lightened(0.30))
	for index in groups.size():
		var fill: Color = STYLE.PORTRAIT_PAPER[index].lerp(STYLE.PAPER, 0.38)
		var edge: Color = STYLE.COST_INK[index].lerp(STYLE.EDGE, 0.6)
		var lane := BOARD.panel(preview, "Cost%d" % (index + 1), Vector2(8, 7 + index * 72), Vector2(WIDTH - 16, 64), fill, edge)
		var cost: Label = view._label(lane, "%d费" % (index + 1), Vector2(8, 0), Vector2(56, 64), 16)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var column := 0
		for id: String in groups[index]:
			var copies: int = groups[index][id]
			if column >= COLUMNS:
				hidden += copies
				continue
			_member(view, lane, entries[id], copies, column)
			column += 1
	return hidden

static func _member(view: Control, lane: Panel, entry: Dictionary, copies: int, column: int) -> void:
	var tile := Control.new()
	tile.name = entry.id
	tile.position = Vector2(76 + column * 108, 0)
	tile.size = Vector2(102, 64)
	tile.tooltip_text = entry.name
	lane.add_child(tile)
	BOARD.portrait(tile, entry.id, Vector2(30, 2), Vector2(42, 40))
	var title: Label = view._label(tile, entry.name, Vector2(2, 40), Vector2(98, 22), 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if copies > 1:
		var count: Label = view._label(tile, "×%d" % copies, Vector2(72, 3), Vector2(28, 20), 16)
		count.name = "Copies"
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.add_theme_color_override("font_color", STYLE.MUTED)
