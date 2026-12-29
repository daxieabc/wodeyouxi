extends Control

const TEXT := Color("f7f8ee")
const GOLD := Color("ffe0a2")
const MINT := Color("e1f3df")
const OUTLINE := Color("111b20")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const LEAF := preload("res://scenes/arena/forest_leaf_sidebar_style.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const METRIC_X := 41.0
var chapter_index := 0
var title_label: Label
var divider: ColorRect
# Add future statistics here; the selector remains a vertical menu.
const METRICS := [
	{"id": "damage", "label": "伤害", "color": GOLD},
	{"id": "healing", "label": "治疗", "color": MINT},
	{"id": "taken", "label": "承伤", "color": Color("f5b6a0")},
	{"id": "absorbed", "label": "护盾", "color": Color("a6daf0")},
]
var metric_button: Button
var metric_menu: Panel
var metric_buttons: Dictionary = {}
var side_buttons: Dictionary = {}
var enemy_side := false
var ledger: Node
var sort_metric := "damage"
var rows: Dictionary = {}
var list: VBoxContainer
var scroll: ScrollContainer
var phase_label: Label
var cast_label: Label
var cast_badge: TextureRect
var total_label: Label
var damage_button: Button
var healing_button: Button
var _dirty := true
var _elapsed := 0.0
var _displayed_metric := ""
var _phase_warning := false
var _receipt: BattleReward
var _last_loss: Control

func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var countdown_size := Vector2(80, 26)
	var title_width := LEAF.WIDTH - LEAF.TITLE_INSET - LEAF.TITLE_RIGHT_INSET - countdown_size.x - 4.0
	title_label = _text(self, "本场战报", Vector2.ZERO, Vector2(title_width, 26), TEXT, 18)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label = _text(self, "", Vector2(140, 0), countdown_size, MINT, 14)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_label = _text(self, "伤害合计 0", Vector2(72, 56), Vector2(116, 24), GOLD, 14)
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	divider = ColorRect.new()
	divider.position = Vector2(0, 84)
	divider.size = Vector2(190, 1)
	divider.color = Color(0.90, 0.96, 0.79, 0.34)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(divider)
	cast_label = _text(self, "", Vector2.ZERO, Vector2(194, 22), TEXT, 16)
	cast_label.name = "LeaderCast"
	cast_label.mouse_filter = Control.MOUSE_FILTER_PASS
	cast_label.clip_text = true
	cast_label.hide()
	cast_badge = TextureRect.new()
	cast_badge.name = "LinkCrest"
	cast_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cast_badge.size = Vector2(22, 22)
	cast_badge.mouse_filter = Control.MOUSE_FILTER_PASS
	# The pixel label clips text and its children. Keep the crest beside it.
	cast_badge.hide()
	add_child(cast_badge)
	_build_side_picker()
	_build_metric_picker()
	scroll = ScrollContainer.new()
	scroll.position = Vector2(0, 92)
	scroll.size = Vector2(190, maxf(144, size.y - 92))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(scroll)
	var scrollbar := scroll.get_v_scroll_bar()
	scrollbar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var thumb := StyleBoxFlat.new()
		thumb.bg_color = Color(0.9, 0.96, 0.79, 0.48)
		thumb.set_content_margin_all(2)
		scrollbar.add_theme_stylebox_override(state, thumb)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	# GUI hit testing follows sibling order, independently of the drawing z-index.
	move_child(metric_menu, -1)
	ledger = get_parent().get_parent().get_node("CombatStatistics")
	_receipt = get_parent().get_parent().get_node_or_null("BattleReward") as BattleReward
	if _receipt:
		_receipt.visibility_changed.connect(_refresh_cast)
	ledger.changed.connect(func(): _dirty = true)
	GameLocale.language_changed.connect(func(_language: String):
		_displayed_metric = ""
		_dirty = true)
	_refresh()
	apply_chapter(chapter_index)

func _draw() -> void:
	LEAF.draw_panel(self, chapter_index)

func show_last_loss(first: Dictionary, formation: Dictionary = {}, previous: Dictionary = {}) -> void:
	if _last_loss:
		_last_loss.dismiss()
		_last_loss = null
	var live := first.is_empty() and formation.is_empty()
	for widget in [title_label, phase_label, total_label, divider, metric_button, scroll, side_buttons[true], side_buttons[false]]:
		widget.visible = live
	cast_label.hide()
	cast_badge.hide()
	metric_menu.hide()
	if live:
		_dirty = true
		return
	_last_loss = preload("res://scenes/arena/retry_first_loss.gd").new()
	_last_loss.name = "RetryFirstLoss"
	add_child(_last_loss)
	_last_loss.setup(self, first, formation, previous)

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index,0,2)
	if not is_node_ready(): return
	var colors := LEAF.colors(chapter_index)
	STONE.sidebar_heading(title_label,chapter_index)
	STONE.mark_label(title_label, colors.ink)
	_style_phase()
	STONE.mark_label(total_label, _value_ink())
	STONE.mark_label(cast_label, colors.ink)
	divider.color = Color(colors.edge, 0.7)
	LEAF.style_scrollbar(scroll, chapter_index)
	metric_menu.add_theme_stylebox_override("panel", STONE.face(colors.paper, colors.edge, 2))
	_style_metric_button(metric_button)
	for button in metric_buttons.values(): _style_metric_button(button)
	for button in side_buttons.values(): _style_metric_button(button)
	for row: Dictionary in rows.values(): _style_row(row)
	_displayed_metric = ""
	_dirty = true
	layout_contents()
	queue_redraw()

func layout_contents() -> void:
	var inset := LEAF.INSET
	var width := maxf(0, size.x - inset * 2)
	var tab_top := LEAF.BODY_TOP
	var metric_top := tab_top + 29.0
	var rule_y := metric_top + 27.0
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.position = Vector2(LEAF.TITLE_INSET, LEAF.TITLE_CENTER_Y - title_label.size.y * 0.5)
	phase_label.position = Vector2(size.x - LEAF.TITLE_RIGHT_INSET - phase_label.size.x,
		LEAF.TITLE_CENTER_Y - phase_label.size.y * 0.5)
	side_buttons[false].position = Vector2(inset, tab_top)
	side_buttons[true].position = Vector2(inset + width - side_buttons[true].size.x, tab_top)
	metric_button.position = Vector2(inset, metric_top)
	total_label.position = Vector2(inset + width - total_label.size.x - 2, metric_top)
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	divider.position = Vector2(inset, rule_y)
	divider.size.x = width
	metric_menu.position = Vector2(inset, rule_y + 4)
	var report_top := rule_y + 8.0
	if cast_label.visible:
		var prefix := 24.0 if cast_badge.visible else 0.0
		cast_badge.position = Vector2(inset, report_top - 3.0)
		cast_label.position = Vector2(inset + prefix, report_top - 3.0)
		cast_label.size.x = width - prefix
		cast_label.get_node("LocalizedLayout").bounds.x = width - prefix
		report_top += 23.0
	scroll.position = Vector2(inset, report_top)
	scroll.size = Vector2(width, maxf(28, size.y - report_top - inset))

func _process(delta: float) -> void:
	if _last_loss: return
	_elapsed += delta
	if _elapsed >= 0.15:
		if _dirty:
			_refresh()
		else:
			_update_phase()
		_elapsed = 0.0

func _update_phase() -> void:
	var caption := ""
	var warning := false
	var arena = get_parent().get_parent()
	var limit := preload("res://custom_nodes/adventure_event_runtime.gd").battle_limit(arena.loot_room)
	if ledger.active:
		var handler := arena.get_node("BattleHandler") as BattleHandler
		var remaining := maxi(0, ceili(limit - handler.elapsed))
		caption = GameLocale.format("%d秒", [remaining])
		var multiplier := handler.battle_speed_multiplier()
		if multiplier > 1.0:
			caption += " ×" + String.num(multiplier)
		warning = remaining <= 10
	if phase_label.text != caption:
		phase_label.text = caption
	if warning != _phase_warning:
		_phase_warning = warning
		phase_label.tooltip_text = "即将达到%d秒战斗时限" % roundi(limit) if warning else ""
		_style_phase()

func _style_phase() -> void:
	var ink: Color = LEAF.colors(chapter_index).muted
	STONE.mark_label(phase_label, STONE.palette(chapter_index).warning if _phase_warning else ink)

func _build_side_picker() -> void:
	var group := ButtonGroup.new()
	for index in 2:
		var button := Button.new()
		button.name = "EnemySide" if index == 1 else "PlayerSide"
		button.text = "敌方" if index == 1 else "我方"
		button.position = Vector2(index * 96, 28)
		button.size = Vector2(94, 24)
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(index == 0)
		_style_metric_button(button)
		button.pressed.connect(func():
			enemy_side = index == 1
			metric_menu.hide()
			scroll.scroll_vertical = 0
			_refresh())
		add_child(button)
		preload("res://scenes/ui/localized_layout.gd").bind(button, Vector2(94, 24), 16)
		side_buttons[index == 1] = button

func _build_metric_picker() -> void:
	metric_button = Button.new()
	metric_button.name = "MetricPicker"
	metric_button.position = Vector2(0, 56)
	metric_button.size = Vector2(72, 24)
	_style_metric_button(metric_button)
	metric_button.tooltip_text = "承伤只计损失的生命，护盾只计抵挡的伤害。"
	metric_button.pressed.connect(func(): metric_menu.visible = not metric_menu.visible)
	add_child(metric_button)
	preload("res://scenes/ui/localized_layout.gd").bind(metric_button, Vector2(72, 24), 16)
	metric_menu = Panel.new()
	metric_menu.name = "MetricMenu"
	metric_menu.position = Vector2(0, 88)
	metric_menu.size = Vector2(138, 12 + METRICS.size() * 30)
	metric_menu.z_index = 25
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color(0.10,0.18,0.13,0.94)
	surface.border_color = Color(0.65,0.78,0.54,0.45)
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(4)
	surface.anti_aliasing = false
	metric_menu.add_theme_stylebox_override("panel", surface)
	add_child(metric_menu)
	for index in METRICS.size():
		var metric: Dictionary = METRICS[index]
		var button := Button.new()
		button.text = metric.label
		button.position = Vector2(6, 6 + index * 30)
		button.size = Vector2(126, 28)
		_style_metric_button(button)
		button.pressed.connect(func():
			sort_metric = metric.id
			metric_menu.hide()
			scroll.scroll_vertical = 0
			_refresh())
		metric_menu.add_child(button)
		preload("res://scenes/ui/localized_layout.gd").bind(button, Vector2(126, 28), 16)
		metric_buttons[metric.id] = button
	damage_button = metric_buttons.damage
	healing_button = metric_buttons.healing
	metric_menu.hide()

func _style_metric_button(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_outline_color", OUTLINE)
	button.add_theme_constant_override("outline_size", 0)
	var colors := LEAF.colors(chapter_index)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, colors.ink)
	button.add_theme_color_override("font_disabled_color", Color(colors.muted, 0.65))
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(colors.track, 0.45) if state.begins_with("hover") else Color.TRANSPARENT
		style.border_color = colors.accent
		style.border_width_bottom = 2 if button.toggle_mode and state in ["pressed", "hover_pressed"] else 0
		style.set_content_margin_all(0)
		button.add_theme_stylebox_override(state, style)

func _input(event: InputEvent) -> void:
	if not metric_menu.visible: return
	if event is InputEventMouseButton and event.pressed:
		# Test the click that arrived, not a newer OS pointer position.
		var point: Vector2 = get_canvas_transform().affine_inverse() * event.position
		if not metric_menu.get_global_rect().has_point(point) and not metric_button.get_global_rect().has_point(point):
			metric_menu.hide()
	elif event.is_action_pressed("pause"):
		metric_menu.hide()

func _refresh_cast() -> void:
	var record: Dictionary = ledger.leader_record
	# The centered receipt already has the cast row. Restore it to the
	# sidebar as soon as the player closes the receipt to inspect the board.
	var display := not enemy_side and not record.is_empty() and not (_receipt and _receipt.visible)
	var badge := LINKS.cast_badge(record)
	if display != cast_label.visible or badge != cast_badge.texture:
		cast_label.visible = display
		cast_badge.texture = badge
		cast_badge.visible = display and badge != null
		layout_contents()
	if not display: return
	var skill := GameLocale.text(record.skill)
	if record.has("cast_time"):
		var second := String.num(record.cast_time, 1).trim_suffix(".0")
		var timing := GameLocale.format("%s秒 · %d名目标", [second, record.affected])
		cast_label.text = timing if GameLocale.uses_wide_layout() else GameLocale.format("%s %s秒 · %d名", [skill, second, record.affected])
		if record.hero_id == "wizard":
			# Small enough for the linked crest, targets and actual damage.
			cast_label.text = "%s ×%d · %s %d" % [skill, record.affected, GameLocale.text("伤害"), record.damage]
		cast_label.tooltip_text = LINKS.cast_details(record)
		cast_badge.tooltip_text = cast_label.tooltip_text
	else:
		cast_label.text = skill + " · " + GameLocale.text("待触发" if ledger.active else "未触发")
		cast_label.tooltip_text = ""

func _refresh() -> void:
	_dirty = false
	_update_phase()
	side_buttons[true].disabled = ledger.enemy_records.is_empty()
	if enemy_side and ledger.enemy_records.is_empty(): enemy_side = false
	_refresh_cast()
	for side: bool in side_buttons:
		side_buttons[side].set_pressed_no_signal(side == enemy_side)
	if _displayed_metric != sort_metric:
		_displayed_metric = sort_metric
		for metric: Dictionary in METRICS:
			var caption := GameLocale.text(metric.label)
			metric_buttons[metric.id].text = ("· " if metric.id == sort_metric else "  ") + caption
			if metric.id == sort_metric:
				metric_button.text = caption + " ▾"
				total_label.add_theme_color_override("font_color", _value_ink())
	var selected_records: Dictionary = ledger.enemy_records if enemy_side else ledger.records
	for id in rows.keys():
		if not selected_records.has(id):
			list.remove_child(rows[id].panel)
			rows[id].panel.queue_free()
			rows.erase(id)
	var sorted: Array = ledger.get_sorted_records(sort_metric, enemy_side)
	var total := 0
	var maximum := 1
	for record: Dictionary in sorted:
		maximum = maxi(maximum, int(record.get(sort_metric, 0)))
	for index in sorted.size():
		var record: Dictionary = sorted[index]
		if not rows.has(record.id):
			_create_row(record)
		var row: Dictionary = rows[record.id]
		if row.panel.get_index() != index:
			list.move_child(row.panel, index)
		var amount := int(record.get(sort_metric, 0))
		row.value.text = str(amount)
		if row.metric != sort_metric:
			row.metric = sort_metric
			row.value.add_theme_color_override("font_color", _value_ink())
			row.bar.color = _bar_ink()
		row.title.text = ("阵亡 · " if record.get("dead", false) else "") + str(record.name)
		# Incoming-source totals can only change with effective health loss.
		# Keep their sorted copy and text until this row's ledger values change.
		var detail_values := [record.name, record.tier, record.damage, record.healing, record.get("taken", 0), record.get("absorbed", 0), record.get("permanent_attack", 0), record.get("permanent_health", 0), record.get("permanent_healing", 0)]
		if row.detail_values != detail_values:
			row.detail_values = detail_values
			var detail := "%s · %d星\n有效伤害 %d · 有效治疗 %d\n实际承伤 %d · 护盾吸收 %d" % detail_values.slice(0, 6)
			if enemy_side:
				detail = "%s\n有效伤害 %d · 有效治疗 %d\n实际承伤 %d · 护盾吸收 %d" % [record.name, record.damage, record.healing, record.taken, record.absorbed]
			for source: Dictionary in ledger.get_damage_sources(record.id, 3, false):
				detail += "\n主要承伤：%s（%s）%d" % [source.name, source.kind, source.amount]
			if record.get("permanent_attack", 0) > 0: detail += "\n本场永久攻击 +%d" % record.permanent_attack
			if record.get("permanent_health", 0) > 0: detail += "\n本场永久生命 +%d" % record.permanent_health
			if record.get("permanent_healing", 0) > 0: detail += "\n" + GameLocale.format("本场永久治疗 +%d", record.permanent_healing)
			if record.get("permanent_power", 0) > 0: detail += "\n本场永久法强 +%d" % record.permanent_power
			row.panel.tooltip_text = detail
		row.bar_ratio = float(amount) / maximum
		_update_bar(row)
		total += amount
	var waiting: bool = sorted.is_empty() and not ledger.active
	self_modulate.a = 0.78 if waiting else 1.0
	total_label.visible = not waiting
	total_label.text = GameLocale.text("合计 %d") % total

func _create_row(record: Dictionary) -> void:
	var panel := Control.new()
	panel.custom_minimum_size = Vector2(178, 32)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(panel)
	var track := ColorRect.new()
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(track)
	var bar := ColorRect.new()
	bar.position = Vector2(0, 30)
	bar.size = Vector2(0, 2)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bar)
	var rule := ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rule)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.texture = record.portrait
	portrait.material = preload("res://assets/shaders/expedition_icon.tres")
	portrait.position = Vector2(0, 1)
	portrait.size = Vector2(26, 26)
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(portrait)
	var title := _text(panel, record.name, Vector2(METRIC_X, 0), Vector2(90, 26), TEXT, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var stars := _text(panel, "★".repeat(record.tier), Vector2(99, 0), Vector2(34, 26), GOLD, 12)
	stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stars.visible = not enemy_side
	var value := _text(panel, "0", Vector2(134, 0), Vector2(44, 26), GOLD, 16)
	var row := {"panel": panel, "portrait": portrait, "title": title, "stars": stars, "value": value,
		"track": track, "bar": bar, "rule": rule, "tier": record.tier, "metric": "", "bar_ratio": 0.0, "detail_values": []}
	rows[record.id] = row
	panel.resized.connect(_layout_row.bind(row))
	_style_row(row)

func _style_row(row: Dictionary) -> void:
	var colors := LEAF.colors(chapter_index)
	row.panel.custom_minimum_size.y = 40
	row.portrait.size = Vector2(28, 24)
	row.title.position = Vector2(METRIC_X, 0)
	row.title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.stars.text = "★%d" % row.tier
	row.stars.position = Vector2(0, 17)
	row.value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.bar.position = Vector2(METRIC_X, 27)
	row.bar.size.y = 4
	row.bar.color = _bar_ink()
	row.track.color = colors.track
	row.rule.color = Color(colors.edge, 0.6)
	STONE.mark_label(row.title, colors.ink)
	STONE.mark_label(row.stars, colors.muted)
	STONE.mark_label(row.value, _value_ink())
	_layout_row(row)

func _layout_row(row: Dictionary) -> void:
	var width := maxf(178, row.panel.size.x)
	# The star now sits below the portrait. Use the full gap before the value.
	var title_width := width - METRIC_X - 48.0
	var layout = row.title.get_node("LocalizedLayout")
	if not is_equal_approx(layout.bounds.x, title_width):
		layout.bounds.x = title_width
		row.title.set_meta("localized_text_bounds", layout.bounds)
		layout._queue_fit()
	row.track.position = row.bar.position
	row.track.size = Vector2(width - METRIC_X - 2, row.bar.size.y)
	row.rule.position = Vector2(0, 40)
	row.rule.size = Vector2(width, 1)
	row.value.position = Vector2(width - 46, 0)
	_update_bar(row)

func _update_bar(row: Dictionary) -> void:
	row.bar.size.x = row.track.size.x * row.bar_ratio

func _bar_ink() -> Color:
	return LEAF.colors(chapter_index).accent

func _value_ink() -> Color:
	return LEAF.colors(chapter_index).ink

func _text(parent: Node, caption: String, at: Vector2, dimensions: Vector2, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", MapArt.map_font())
	preload("res://scenes/arena/battle_text.gd").apply(label, 16 if font_size < 24 else 32)
	var p := STONE.palette(chapter_index)
	label.add_theme_color_override("font_color", p.accent if color == GOLD else p.ink)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.04, 0.9))
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.text = caption
	label.position = at
	parent.add_child(label)
	label.size = dimensions
	preload("res://scenes/ui/localized_layout.gd").bind(label, dimensions, 16 if font_size < 24 else 32)
	return label
