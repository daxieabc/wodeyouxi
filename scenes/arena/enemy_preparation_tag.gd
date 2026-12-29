extends Control
## Paper labels read only the spawned enemy's current mechanics.
const RULES := preload("res://data/enemies/enemy_counter_rules.gd")
const CATALOG := preload("res://data/enemies/enemy_catalog.gd")
const PAPER := preload("res://scenes/ui/pixel_style.gd")
const ENEMY_SKILLS = preload("res://scenes/ui/enemy_skill_text.gd")
const CHIP_FONT := preload("res://assets/font/fusion-pixel-12px-proportional-zh_hans.ttf")
const CHIP_SIZE := Vector2(32, 16)
const COMPACT_CHIP_SIZE := Vector2(30, 16)
const GAP := 2.0

var unit: Unit
var tag_titles: Array[String] = []
var _captions: PackedStringArray = []
var _mark := ""
var _battle: BattleStats
var _columns := 1
var _chip_size := CHIP_SIZE
var _font_size := 12
var _details: PanelContainer
var _detail_scroll: ScrollContainer
var _detail_text: Label
var _pointer_position := Vector2.ZERO
var _has_pointer_position := false

static func titles_for(stats: UnitStats) -> Array[String]:
	var result: Array[String] = []
	if not stats or stats.team != UnitStats.Team.ENEMY: return result
	if stats.is_boss:
		result.append("首领")
	else:
		for pool: Array in CATALOG.ELITE_IDS:
			if stats.get_unit_id() in pool:
				result.append("精英")
				break
	var rules := RULES.for_stats(stats)
	for label: String in RULES.mechanism_names(rules):
		if not result.has(label): result.append(label)
	# These mana-driven spells run independently of counter_skills_enabled.
	if stats.ability:
		match stats.ability.resource_path:
			"res://scenes/_abilities/goblin_mending.tscn":
				if not result.has("疗愈"): result.append("疗愈")
			"res://scenes/_abilities/skull_bone_eruption.tscn":
				result.append("骨刺")
	return result

func setup(enemy: Unit, battle: BattleStats = null, mark := "") -> void:
	unit = enemy
	_battle = battle
	_mark = mark
	name = "EnemyTraitTag"
	mouse_filter = Control.MOUSE_FILTER_STOP
	tag_titles = titles_for(unit.stats)
	mouse_entered.connect(_show_details)
	mouse_exited.connect(_hide_details)
	visibility_changed.connect(_hide_details)
	GameLocale.language_changed.connect(_localize_tags.unbind(1))
	_localize_tags()

func _localize_tags() -> void:
	if not is_instance_valid(unit): return
	# The preview arranges neighboring tags by their actual bounds. Measure the
	# translated captions; the source labels still identify elite and boss ranks.
	var visible_titles := tag_titles
	if unit.stats.is_boss:
		# Only one callout plus a crown. The expanded inspector still lists both phases.
		visible_titles = tag_titles.slice(1, 2) if tag_titles.size() > 1 else tag_titles
	_chip_size = COMPACT_CHIP_SIZE if visible_titles.size() > 1 else CHIP_SIZE
	_captions.clear()
	for title: String in visible_titles:
		var caption := GameLocale.text(title)
		_captions.append(caption)
		var padding := 21 if unit.stats.is_boss else 4
		_chip_size.x = maxf(_chip_size.x, CHIP_FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x + padding)
	_columns = maxi(1, mini(floori((unit.stats.footprint.x * 64 + GAP) / (_chip_size.x + GAP)), _captions.size()))
	size = Vector2(_columns * (_chip_size.x + GAP) - GAP, ceili(float(_captions.size()) / _columns) * (_chip_size.y + GAP) - GAP)
	if is_instance_valid(_detail_text): _update_details()
	queue_redraw()

func preferred_position() -> Vector2:
	# rest_body_rect is already scaled to the standing silhouette's world size.
	# Transform through the sprite's parent so its texture scale is not applied twice.
	var head: Vector2 = unit.skin.get_parent().to_global(unit.skin.position + Vector2(0, unit.skin.rest_body_rect.position.y))
	return get_parent().to_local(head) - Vector2(size.x * 0.5, size.y + 5)

func _draw() -> void:
	var baseline := roundf((_chip_size.y + CHIP_FONT.get_ascent(_font_size) - CHIP_FONT.get_descent(_font_size)) * 0.5)
	for index in _captions.size():
		var at := Vector2(index % _columns, index / _columns) * (_chip_size + Vector2.ONE * GAP)
		var rect := Rect2(at, _chip_size)
		var rank := tag_titles[index] in ["精英", "首领"]
		var fill := Color("d7bc91") if rank else Color("ede2c9")
		var edge := Color("916b4f") if rank else Color("a3977d")
		if _mark == "cooperation" or _mark == tag_titles[index]:
			fill = Color("ffce83")
			edge = Color("ad5024")
		var points := PackedVector2Array([at + Vector2(2, 0), at + Vector2(rect.size.x - 3, 0), at + Vector2(rect.size.x, 3), rect.end - Vector2(0, 2), at + Vector2(0, rect.size.y), at + Vector2(0, 3)])
		var shadow := points.duplicate()
		for point in shadow.size(): shadow[point] += Vector2(0, 1)
		draw_colored_polygon(shadow, Color(0.18, 0.13, 0.09, 0.22))
		draw_colored_polygon(points, fill)
		points.append(points[0])
		draw_polyline(points, edge, 1.0, true)
		draw_line(at + Vector2(4, 2), at + Vector2(rect.size.x - 6, 2), Color(1, 1, 0.93, 0.45), 1)
		var offset := 0
		if unit.stats.is_boss:
			preload("res://scenes/ui/boss_crown.gd").paint(self, at + Vector2(3, 3))
			offset = 17
		draw_string(CHIP_FONT, at + Vector2(offset, baseline), _captions[index], HORIZONTAL_ALIGNMENT_CENTER, _chip_size.x - offset, _font_size, Color("514336"))

func _show_details() -> void:
	if not is_visible_in_tree() or not is_instance_valid(unit): return
	if not is_instance_valid(_details):
		_details = PanelContainer.new()
		_details.name = "TraitExplanation"
		_details.mouse_filter = Control.MOUSE_FILTER_STOP
		_details.z_index = 20
		_details.custom_minimum_size.x = 320
		var face := StyleBoxFlat.new()
		face.bg_color = Color("eee4ce")
		face.border_color = Color("9c8566")
		face.set_border_width_all(1)
		face.set_corner_radius_all(2)
		face.set_content_margin_all(10)
		_details.add_theme_stylebox_override("panel", face)
		add_child(_details)
		_detail_scroll = ScrollContainer.new()
		_detail_scroll.name = "DetailScroll"
		_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_detail_scroll.custom_minimum_size = Vector2(280, 340)
		_details.add_child(_detail_scroll)
		_detail_text = Label.new()
		_detail_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_text.custom_minimum_size.x = 280
		_detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_detail_text.add_theme_font_override("font", PAPER.font())
		_detail_text.add_theme_font_size_override("font_size", 14)
		_detail_text.add_theme_color_override("font_color", Color("514336"))
		_update_details()
		_detail_scroll.add_child(_detail_text)
		_detail_text.resized.connect(func(): _fit_details.call_deferred())
	_details.show()
	_fit_details.call_deferred()

func _update_details() -> void:
	_detail_text.text = GameLocale.text(unit.stats.name) + " · " + " / ".join(tag_titles.map(GameLocale.text))
	if not _mark.is_empty():
		_detail_text.text += "\n" + preload("res://scenes/arena/encounter_note.gd").caption(_battle, true)
	var description := ENEMY_SKILLS.description(unit.stats)
	if not description.is_empty(): _detail_text.text += "\n" + description

func _fit_details() -> void:
	if not is_instance_valid(_details): return
	var transform := get_global_transform_with_canvas()
	var canvas_scale := transform.get_scale().abs()
	var viewport := get_viewport_rect()
	var available := maxf(30, (viewport.size.y - 16) / maxf(0.001, canvas_scale.y) - 20)
	_detail_scroll.custom_minimum_size.y = clampf(_detail_text.get_combined_minimum_size().y, 30, minf(340, available))
	_details.reset_size()
	var extent := _details.size * canvas_scale
	var anchor := transform * Vector2(size.x * 0.5, size.y + 6)
	var at := anchor - Vector2(extent.x * 0.5, 0)
	if at.y + extent.y > viewport.end.y - 8:
		at.y = transform.origin.y - extent.y - 6
	at.x = clampf(at.x, viewport.position.x + 8, maxf(viewport.position.x + 8, viewport.end.x - extent.x - 8))
	at.y = clampf(at.y, viewport.position.y + 8, maxf(viewport.position.y + 8, viewport.end.y - extent.y - 8))
	_details.position = transform.affine_inverse() * at

func _process(_delta: float) -> void:
	if is_instance_valid(_details) and _details.visible: _hide_details()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer_position = event.position
		_has_pointer_position = true

func _hide_details() -> void:
	if not is_instance_valid(_details): return
	if is_visible_in_tree() and _details.visible:
		# The merged rectangle includes the small gap, so the pointer can reach
		# the popup and use its scrollbar without closing the explanation.
		var hover_area := get_global_rect().merge(_details.get_global_rect()).grow(3)
		var pointer := get_canvas_transform().affine_inverse() * _pointer_position if _has_pointer_position else get_global_mouse_position()
		if hover_area.has_point(pointer): return
	_details.hide()
