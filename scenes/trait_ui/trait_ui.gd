class_name TraitUI
extends PanelContainer
signal hover_requested(chip: Control)
signal tracking_requested(trait_data: Trait)
const PROGRESSION := preload("res://custom_nodes/hero_progression.gd")
const TEXT := preload("res://scenes/traits/link_text.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const LEAF := preload("res://scenes/arena/forest_leaf_sidebar_style.gd")
const UNIT_INFO := preload("res://scenes/ui/compact_unit_info.gd")
const SEGMENT_HEIGHT := 7.0
const ACTIVE_FACE := [Color("2c5548"), Color("70442d"), Color("34485b")]
const GOLD := Color("ffda77")
const IVORY := Color("fff9db")
const SLOT_INK := Color("192f30")
const BAR_WIDTH := 72.0
const SPECIES_COLORS: Dictionary[String, Color] = {
	"species_feline": Color("9b4d74"),
	"species_canine": Color("b05a36"),
	"species_bird": Color("3f846d"),
	"species_bear": Color("b2852d"),
	"species_glires": Color("90704d"),
	"species_ungulate": Color("546cab"),
	"species_giant": Color("677881"),
	"species_primate": Color("a44f49"),
	"species_herpetile": Color("71883b"),
	"species_marine": Color("427b9b"),
	"species_rare": Color("795c9d"),
}
var chapter_index := 0
@export var trait_data: Trait
var active := false
var level := 0
var _glint: Tween
var _sweep := 1.0
var unique_units := 0
var filled_slots := 0
var trait_icon: TextureRect
var trait_label: Label
var active_units_label: Label
var ranks: Label
var _progress: Control
var _inactive_icon_material := ShaderMaterial.new()
var _hovered := false
var _known := false
var _slot_count := 0
var tracked := false

func _ready() -> void:
	gui_input.connect(_on_tracking_input)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func():
		_hovered = true
		if trait_data: update(unique_units)
		hover_requested.emit(self))
	mouse_exited.connect(func():
		_hovered = false
		if trait_data: update(unique_units))
	GameLocale.language_changed.connect(func(_language: String):
		if trait_data: update(unique_units))
	var content := Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	trait_icon = TextureRect.new()
	trait_icon.name = "SpeciesBadge"
	trait_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trait_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trait_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inactive_icon_material.shader = preload("res://scenes/trait_ui/trait_desaturate.gdshader")
	trait_icon.draw.connect(_draw_active_mark)
	content.add_child(trait_icon)
	_progress = Control.new()
	_progress.name = "SpeciesProgress"
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.draw.connect(_draw_progress)
	content.add_child(_progress)
	trait_label = _label(content, 16)
	active_units_label = _label(content, 16)
	active_units_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ranks = _label(content, 16)
	ranks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resized.connect(_layout_content)
	_layout_content()

func _draw() -> void:
	var colors := LEAF.colors(chapter_index)
	if active:
		draw_rect(Rect2(4, 1, size.x - 8, 1), Color(IVORY, 0.23))
		draw_rect(Rect2(4, size.y - 3, size.x - 8, 2), Color(SLOT_INK, 0.35))
		if _sweep < 1.0 and not GameSettings.values.reduce_motion:
			# Keep the passing light inside the ribbon, behind the text.
			var x := roundf(lerpf(12.0, size.x + 16.0, _sweep))
			for row in 8:
				var left := x - 2 * row
				var start := maxf(36, left)
				var end := minf(size.x - 3, left + 22)
				if end > start:
					draw_rect(Rect2(start, 2 + row * 4, end - start, 4), Color(GOLD, 0.24))
		draw_rect(Rect2(3, 3, 30, 30), GOLD)
		draw_rect(Rect2(4, 4, 28, 28), IVORY)
	else:
		if _hovered or tracked:
			draw_rect(Rect2(Vector2.ZERO, size), colors.badge if _hovered else Color(colors.track, 0.5))
		draw_rect(Rect2(1, 2, 32, 32), colors.badge)
	if tracked:
		draw_rect(Rect2(0, 3, 2, size.y - 6), GOLD if active else colors.accent)

func _draw_active_mark() -> void:
	if not active: return
	# A check on the badge stays distinct from the tracking star.
	trait_icon.draw_rect(Rect2(17, 16, 14, 14), SLOT_INK)
	for point in [Vector2(19, 22), Vector2(21, 24), Vector2(23, 23), Vector2(25, 21), Vector2(27, 19)]:
		trait_icon.draw_rect(Rect2(point, Vector2(3, 3)), GOLD)

func play_activation() -> void:
	if not active or not is_visible_in_tree() or GameSettings.values.reduce_motion: return
	if _glint and _glint.is_valid(): _glint.kill()
	_glint = create_tween().set_ignore_time_scale(true)
	_glint.tween_method(_set_sweep, 0.0, 1.0, 0.52)

func _set_sweep(value: float) -> void:
	_sweep = value
	queue_redraw()

func _draw_progress() -> void:
	if _slot_count == 0 or _progress.size.x <= 0.0: return
	var colors := LEAF.colors(chapter_index)
	var tint: Color = SPECIES_COLORS.get(trait_data.link_id, colors.accent)
	# One cell per distinct animal. Wider breaks show the actual level thresholds.
	var step := _progress.size.x / _slot_count
	for index in _slot_count:
		var start := roundf(index * step)
		var gap := 4 if index + 1 in trait_data.unit_requirements else 2
		if index == _slot_count - 1: gap = 0
		var width := maxf(1, roundf((index + 1) * step) - start - gap)
		var cell := Rect2(start, 0, width, SEGMENT_HEIGHT)
		if not active:
			_progress.draw_rect(cell, tint if index < filled_slots else colors.edge)
			continue
		_progress.draw_rect(cell, SLOT_INK)
		if index < filled_slots:
			_progress.draw_rect(Rect2(start, 1, width, SEGMENT_HEIGHT - 2), GOLD)
			_progress.draw_rect(Rect2(start, 1, width, 1), IVORY)
		else:
			_progress.draw_rect(Rect2(start, 1, width, SEGMENT_HEIGHT - 2), Color(IVORY, 0.2))

func update(count: int) -> void:
	unique_units = count
	var unlocked := PROGRESSION.get_unlocked_ids()
	_known = TEXT.is_known(trait_data, unlocked)
	_slot_count = int(trait_data.unit_requirements.max()) if _known and not trait_data.unit_requirements.is_empty() else 0
	filled_slots = clampi(count, 0, _slot_count)
	trait_label.text = TEXT.display_name(trait_data, unlocked)
	active_units_label.text = "%d/%d" % [filled_slots, _slot_count] if _known else "?/?"
	level = trait_data.get_level(unique_units) if _known else 0
	active = level > 0
	ranks.text = GameLocale.format("%d级", [level]) if active else ""
	if not _known:
		ranks.text = GameLocale.text("未解锁")
	if tracked:
		ranks.text = ("★ " + ranks.text).strip_edges()
	trait_icon.texture = UNIT_INFO.trait_icon(trait_data, unlocked)
	trait_icon.material = null if active else _inactive_icon_material
	trait_icon.queue_redraw()
	_layout_content()
	_style_row()
	queue_redraw()

func _style_row() -> void:
	custom_minimum_size.y = 36
	var colors := LEAF.colors(chapter_index)
	if active:
		var face: Color = ACTIVE_FACE[chapter_index]
		var border := GOLD if level == trait_data.unit_requirements.size() else SLOT_INK
		add_theme_stylebox_override("panel", STONE.face(face.lightened(0.10) if _hovered else face, border))
	else:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	STONE.mark_label(trait_label, IVORY if active else colors.ink)
	STONE.mark_label(active_units_label, IVORY if active else colors.muted)
	if active:
		var full := level == trait_data.unit_requirements.size()
		ranks.add_theme_stylebox_override("normal", STONE.face(GOLD if full else Color("ffefbe"), SLOT_INK))
		STONE.mark_label(ranks, SLOT_INK)
	else:
		ranks.remove_theme_stylebox_override("normal")
		STONE.mark_label(ranks, colors.muted)

func _layout_content() -> void:
	trait_icon.position = Vector2(4, 4)
	trait_icon.size = Vector2(28, 28)
	var name_x := 42.0
	# Count and segments share a line. Reserve a separate plaque for rank,
	# allowing for longer translated levels and the optional tracking star.
	var width := size.x - name_x - 5
	var text_width := ceilf(ranks.get_theme_font("font").get_string_size(ranks.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	var rank_width := minf(maxf(36, text_width + 10), maxf(0, width - 42))
	var track_width := minf(BAR_WIDTH, maxf(0, width - rank_width - 38))
	var rank_x := size.x - rank_width - 5
	trait_label.position = Vector2(name_x, 0)
	trait_label.size = Vector2(maxf(0, width - (rank_width + 2 if not ranks.text.is_empty() else 0)), 20)
	_progress.position = Vector2(name_x, 22)
	_progress.size = Vector2(track_width, SEGMENT_HEIGHT)
	_progress.queue_redraw()
	active_units_label.position = Vector2(name_x + track_width + 2, 15)
	active_units_label.size = Vector2(30, 20)
	ranks.position = Vector2(rank_x, 6)
	ranks.size = Vector2(rank_width, 24)

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index,0,2)
	if is_node_ready() and trait_data: update(unique_units)

func _on_tracking_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and trait_data:
		tracking_requested.emit(trait_data)
		accept_event()

func _label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", MapArt.map_font())
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
