class_name Traits
extends Control
signal targets_changed

const UI := preload("res://scenes/arena/sidebar_style.gd")
const CHIP := preload("res://scenes/trait_ui/trait_ui.tscn")
const ADVICE := preload("res://custom_nodes/formation_advisor.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const LEAF := preload("res://scenes/arena/forest_leaf_sidebar_style.gd")
const ROW_GAP := 3
@export var panel_width := 272.0
var chapter_index := 0
var title_label: Label
var species_container: GridContainer
var current_traits: Dictionary = {}
var scroll: ScrollContainer
var hover_details: CanvasLayer
var target_rows: VBoxContainer
var _counts: Dictionary[Trait, int] = {}
var _shown_levels: Dictionary[String, int] = {}
var _levels_pending := false

func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var title_width := minf(panel_width, LEAF.WIDTH - LEAF.TITLE_INSET - LEAF.TITLE_RIGHT_INSET)
	var title := UI.label(self, "族群加成", Vector2.ZERO, Vector2(title_width, 24), Color("dce6ce"), 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label = title
	_readable(title)
	target_rows = VBoxContainer.new()
	target_rows.name = "FormationTargets"
	target_rows.position = Vector2(0, 29)
	target_rows.size.x = panel_width
	target_rows.add_theme_constant_override("separation", 2)
	add_child(target_rows)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(0, 32)
	scroll.size = Vector2(panel_width, maxf(60, size.y - 32))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var scrollbar := scroll.get_v_scroll_bar()
	scrollbar.value_changed.connect(_scroll_changed)
	scrollbar.changed.connect(queue_redraw)
	scrollbar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var thumb := StyleBoxFlat.new()
		thumb.bg_color = Color(0.9, 0.96, 0.79, 0.48)
		thumb.set_content_margin_all(2)
		scrollbar.add_theme_stylebox_override(state, thumb)
	var sections := VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override("separation", 6)
	scroll.add_child(sections)
	species_container = _section_grid(sections)
	hover_details = preload("res://scenes/traits/trait_hover.gd").new()
	hover_details.name = "TraitHover"
	add_child(hover_details)
	_refresh_targets()
	apply_chapter(chapter_index)

func _draw() -> void:
	LEAF.draw_panel(self, chapter_index, true)
	if not is_instance_valid(scroll): return
	var bar := scroll.get_v_scroll_bar()
	if bar.max_value <= bar.page: return
	var y := scroll.position.y + scroll.size.y + 3
	var x := roundf(size.x * 0.5)
	var direction := 1 if bar.value + bar.page < bar.max_value - 0.5 else -1
	for n in 3:
		draw_rect(Rect2(x - 5 + n * 2, y + direction * n * 2, 10 - n * 4, 2), LEAF.colors(chapter_index).muted)

func _scroll_changed(_value: float) -> void:
	queue_redraw()

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index,0,2)
	if not is_node_ready(): return
	var colors := LEAF.colors(chapter_index)
	species_container.add_theme_constant_override("v_separation", ROW_GAP)
	STONE.sidebar_heading(title_label,chapter_index)
	STONE.mark_label(title_label, colors.ink)
	LEAF.style_scrollbar(scroll, chapter_index)
	for chip in current_traits.values(): chip.apply_chapter(chapter_index)
	var target_fill: Color = colors.track
	for button: Button in target_rows.get_children():
		for state in ["normal","hover","pressed","focus"]:
			button.add_theme_stylebox_override(state, STONE.face(target_fill.lightened(0.08) if state == "hover" else target_fill, colors.edge))
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			button.add_theme_color_override(state, colors.ink)
	layout_contents()
	queue_redraw()

func layout_contents() -> void:
	var inset := LEAF.INSET
	var width := maxf(0, size.x - inset * 2)
	var top := LEAF.BODY_TOP
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.position = Vector2(LEAF.TITLE_INSET, LEAF.TITLE_CENTER_Y - title_label.size.y * 0.5)
	target_rows.position = Vector2(inset, top - 3)
	for button: Button in target_rows.get_children():
		button.custom_minimum_size.x = width
	target_rows.size.x = width
	var scroll_top := top + target_rows.get_child_count() * 25
	scroll.position = Vector2(inset, scroll_top)
	var available := size.y - scroll_top - inset
	var pitch := 36 + ROW_GAP
	if species_container.get_child_count():
		pitch = ceili(species_container.get_child(0).get_combined_minimum_size().y) + ROW_GAP
	var rows := maxi(1, floori((available + ROW_GAP) / pitch))
	scroll.size = Vector2(width, rows * pitch - ROW_GAP)
	scroll.scroll_vertical_custom_step = pitch
	scroll.get_v_scroll_bar().step = pitch

func update_traits(unique_traits: Dictionary[Trait, int], _active_traits: Array[Trait] = []) -> void:
	# Unit-grid exit signals may arrive after this view's children left the tree.
	if not is_instance_valid(species_container) or not species_container.is_inside_tree() or is_queued_for_deletion(): return
	_counts = unique_traits.duplicate()
	var tracked_ids := ADVICE.tracked_ids()
	for trait_data: Trait in current_traits.keys():
		if not unique_traits.has(trait_data):
			var chip: Control = current_traits[trait_data]
			chip.get_parent().remove_child(chip)
			chip.queue_free()
			current_traits.erase(trait_data)
	for trait_data: Trait in unique_traits:
		if trait_data.kind != "species": continue
		if not current_traits.has(trait_data):
			var chip := CHIP.instantiate() as TraitUI
			species_container.add_child(chip)
			chip.trait_data = trait_data
			chip.apply_chapter(chapter_index)
			chip.hover_requested.connect(hover_details.request_show)
			chip.tracking_requested.connect(_toggle_target)
			current_traits[trait_data] = chip
		current_traits[trait_data].tracked = trait_data.link_id in tracked_ids
		current_traits[trait_data].update(unique_traits[trait_data])
	var ordered := species_container.get_children()
	ordered.sort_custom(func(first: TraitUI, second: TraitUI) -> bool:
		if first.filled_slots == second.filled_slots:
			return first.get_index() < second.get_index()
		return first.filled_slots > second.filled_slots)
	for index in ordered.size():
		species_container.move_child(ordered[index], index)
	_refresh_targets()
	# Moving or swapping units removes them before placing them again. Compare
	# only the final levels, even if a whole chip was recreated during the move.
	if not _levels_pending:
		_levels_pending = true
		_commit_levels.call_deferred()

func _commit_levels() -> void:
	_levels_pending = false
	if not is_inside_tree() or is_queued_for_deletion(): return
	var levels: Dictionary[String, int] = {}
	for chip: TraitUI in current_traits.values():
		var id := chip.trait_data.link_id
		levels[id] = chip.level
		if chip.level > _shown_levels.get(id, 0):
			chip.play_activation()
	_shown_levels = levels

func _toggle_target(link: Trait) -> void:
	if not ADVICE.toggle_track(link.link_id):
		TooltipHandler.show_timed_popup("最多追踪两组族群加成，请先取消一组。", 2.0)
		return
	update_traits(_counts)
	targets_changed.emit()

func _refresh_targets() -> void:
	for child in target_rows.get_children():
		target_rows.remove_child(child)
		child.queue_free()
	var deployed: Array = []
	var arena := find_parent("Arena")
	if arena and arena.is_node_ready():
		for unit in arena.arena_unit_grid.get_all_units():
			if Trait._eligible(unit): deployed.append(unit.stats)
	for id: String in ADVICE.tracked_ids():
		var link: Trait = ADVICE.trait_for(id)
		var count: int = ADVICE.member_count(link, ADVICE.unique_ids(deployed))
		var button := Button.new()
		button.custom_minimum_size.y = 23
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 12)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.text = "★ %s  %d/%d" % [link.name, count, link.next_requirement(count)]
		var missing: String = ADVICE.missing_partners(link, deployed)
		button.tooltip_text = "追踪：%s\n还可补入：%s" % [link.name, missing] if not missing.is_empty() else "追踪：%s\n所需伙伴已全部上阵。" % link.name
		button.pressed.connect(_toggle_target.bind(link))
		target_rows.add_child(button)
	if is_node_ready(): apply_chapter(chapter_index)

func _section_grid(parent: Node) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2 if panel_width >= 256 else 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	return grid

func _readable(label: Label) -> void:
	preload("res://scenes/arena/battle_text.gd").apply(label)
	label.add_theme_color_override("font_color", Color("f0f5e9"))
