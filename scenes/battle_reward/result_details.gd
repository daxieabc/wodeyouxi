extends VBoxContainer
## Compact, data-backed receipts. Explanations live on each icon, not in a wall of text.
const STYLE := preload("res://scenes/arena/sidebar_style.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const INK := Color("363744")
var palette := {"accent":Color("396957"),"strip":Color("e1e3cf"),"edge":Color("c6cbb8"),"ink":Color("69776a")}

func set_palette(colors: Dictionary) -> void:
	palette = colors.duplicate()
	for control in find_children("*","Control",true,false):
		if control is ReceiptTile: _style_tile(control)
		elif control.has_meta("chapter_ink"):
			control.add_theme_color_override("font_color",palette[str(control.get_meta("chapter_ink"))])

func _style_tile(card: Panel) -> void:
	var style := STYLE.style(palette.strip,palette.edge,5)
	style.set_border_width_all(1)
	card.add_theme_stylebox_override("panel",style)

class ReceiptTile extends Panel:
	func _make_custom_tooltip(for_text: String) -> Object:
		var label := Label.new()
		label.custom_minimum_size.x = 260
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.text = for_text
		label.add_theme_font_size_override("font_size", 16)
		return label

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func rebuild(ledger: Node, restored: Dictionary) -> void:
	_clear(self)
	add_theme_constant_override("separation", 5)
	if ledger:
		var fallen: Array = ledger.get_casualties()
		if not fallen.is_empty():
			fallen.sort_custom(func(a, b): return a.get("death_order", 0) < b.get("death_order", 0))
			var grid := _grid("Casualties", "阵亡", fallen.size())
			for record: Dictionary in fallen:
				var card := _portrait(grid, record)
				var text := GameLocale.format("%s · %d星", [GameLocale.text(record.name), record.tier])
				if record.has("death_time"): text += "  ·  " + _seconds(record.death_time)
				for source: Dictionary in ledger.get_damage_sources(record.id, 1):
					text += "\n" + GameLocale.format("主要承伤：%s（%s）%d", [GameLocale.text(source.name), GameLocale.text(source.kind), source.amount])
				card.tooltip_text = text
		var growth: Array = ledger.get_growth_records()
		if not growth.is_empty():
			var section := _section("Growth", "永久成长", growth.size())
			# A long casualty list must never push the first gain off screen.
			move_child(section, 0)
			for record: Dictionary in growth:
				var row := Control.new()
				row.custom_minimum_size = Vector2(204, 54)
				section.add_child(row)
				var card := _portrait(row, record)
				var lines: PackedStringArray = []
				if record.permanent_attack > 0: lines.append(GameLocale.format("攻击 +%d", record.permanent_attack))
				if record.permanent_health > 0: lines.append(GameLocale.format("生命 +%d", record.permanent_health))
				if record.get("permanent_healing", 0) > 0: lines.append(GameLocale.format("基础治疗 +%d", record.permanent_healing))
				if record.get("permanent_power", 0) > 0: lines.append(GameLocale.format("法强 +%d", record.permanent_power))
				var gain := STYLE.label(row, "\n".join(lines), Vector2(54, 0), Vector2(150, 54), palette.accent, 17)
				gain.set_meta("chapter_ink","accent")
				gain.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				card.tooltip_text = GameLocale.format("%s · %d星", [GameLocale.text(record.name), record.tier])
	if not restored.is_empty():
		var section := _section("RestoredCasualties", "阵亡记录", restored.size())
		for record: Dictionary in restored.values():
			# Persisted records retain the fallen animals, not a separate HP bill.
			var row := Label.new()
			row.text = GameLocale.format("%s · %d星", [GameLocale.text(record.get("name", "")), record.get("tier", 1)])
			row.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			row.add_theme_font_size_override("font_size", 14)
			row.add_theme_color_override("font_color", Color("936257"))
			section.add_child(row)
			FIT.bind(row, Vector2(204, 24), 14)

# Stop the first viewport at a complete row, including the next section's
# title only when a record fits beneath it. Both types of tile are 54px.
func complete_rows_height(budget: float) -> float:
	var gap := get_theme_constant("separation")
	var used := 0.0
	for section: VBoxContainer in get_children():
		var required := section.get_combined_minimum_size().y
		var start := used + gap if used > 0 else 0.0
		if start + required <= budget:
			used = start + required
			continue
		var header: float = section.get_child(0).get_combined_minimum_size().y
		var rows := floori((budget - start - header) / (54 + gap))
		if rows > 0: used = start + header + rows * (54 + gap)
		break
	return used if used > 0 else budget

# Equipment is never part of the scrolling casualty/growth list.
func rebuild_loot(container: HBoxContainer, loot: Dictionary, pending: Array[String]) -> void:
	_clear(container)
	container.visible = not loot.is_empty()
	if loot.is_empty(): return
	var heading := Label.new()
	heading.custom_minimum_size = Vector2(112, 54)
	heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	heading.text = GameLocale.text("装备")
	if loot.size() > 1: heading.text += " · %d" % loot.size()
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", palette.ink)
	heading.add_theme_font_size_override("font_size", 16)
	heading.clip_text = true
	container.add_child(heading)
	FIT.bind(heading, Vector2(112, 54), 16)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if loot.size() > 4:
		var scroller := ScrollContainer.new()
		scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroller.custom_minimum_size = Vector2(208, 54 + scroller.get_h_scroll_bar().get_combined_minimum_size().y)
		container.add_child(scroller)
		scroller.add_child(row)
	else:
		container.add_child(row)
	for receipt: String in loot:
		var item: Item = loot[receipt]
		var card := _tile(row)
		card.set_meta("item_id", item.id)
		icon(card, item.sprite_texture, Vector2(5, 3), Vector2(36, 36))
		var scope := "全队" if item.is_global() else "单体"
		if GameLocale.uses_wide_layout(): scope = "全体" if item.is_global() else "个人"
		STYLE.label(card, scope, Vector2(1, 37), Vector2(44, 16), palette.accent, 12).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.tooltip_text = GameLocale.text(item.name) + "\n" + GameLocale.text(item.description)
		if item.is_global(): card.tooltip_text += "\n" + GameLocale.text("需上阵伙伴穿戴")
		if receipt in pending: card.tooltip_text += "\n" + GameLocale.text("继续时自动收取")

func _seconds(value: float) -> String:
	return (GameLocale.text("%.1f秒") % value).replace(".0", "")

func rebuild_review(panel: Control, ledger: Node) -> void:
	_clear(panel)
	panel.size.y = 0
	var report: Dictionary = ledger.battle_summary() if ledger else {}
	panel.visible = not report.is_empty()
	if report.is_empty(): return
	_review_line(panel, "Duration", "用时", _seconds(report.duration))
	var first: Dictionary = report.first
	if not first.is_empty():
		_review_line(panel, "FirstLoss", "首位阵亡", GameLocale.text(first.name) + " · " + _seconds(first.time))
		if report.front_remaining < report.front_count:
			if report.front_remaining > 0:
				_review_line(panel, "Front", "前排", GameLocale.text("存活 %d/%d") % [report.front_remaining, report.front_count])
			else:
				_review_line(panel, "Front", "前排全灭", _seconds(report.front_time))
	var leader: Dictionary = report.leader
	if not leader.has("cast_time"): return
	var result := _seconds(leader.cast_time)
	if leader.get("hero_id", "") == "wizard":
		# A lethal Starfall can open the receipt before the live report updates.
		# Keep the number of allies alive in the expanded readout.
		result += " · ×%d · %s %d" % [leader.affected, GameLocale.text("伤害"), leader.damage]
	elif leader.has("alive") and not first.is_empty():
		result += " · " + GameLocale.text("存活 %d") % int(leader.alive)
	if leader.get("hero_id", "") != "wizard":
		result += " · " + GameLocale.text("目标 %d") % int(leader.affected)
	_review_line(panel, "Leader", str(leader.skill), result)
	var details := LINKS.cast_details(leader)
	var badge := LINKS.cast_badge(leader)
	var title := panel.get_node("LeaderLabel") as Label
	if badge:
		var crest := icon(panel, badge, title.position, Vector2(20, 20))
		crest.name = "LinkCrest"
		crest.tooltip_text = details
		crest.mouse_filter = Control.MOUSE_FILTER_PASS
		title.position.x += 22
		title.size.x -= 22
		title.get_node("LocalizedLayout").bounds.x = 74.0
	for part: Control in [title, panel.get_node("Leader")]:
		part.mouse_filter = Control.MOUSE_FILTER_PASS
		part.tooltip_text = details

func _review_line(panel: Control, key: String, title: String, value: String) -> void:
	var y := panel.size.y
	var label := STYLE.label(panel, GameLocale.text(title), Vector2(6, y), Vector2(96, 21), palette.accent, 16)
	label.name = key + "Label"
	var detail := STYLE.label(panel, value, Vector2(106, y), Vector2(224, 21), palette.ink, 16)
	detail.name = key
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for line in [label,detail]:
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		line.clip_text = true
	panel.size.y += 21

func _section(id: String, title: String, count: int) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = id
	section.add_theme_constant_override("separation", 5)
	add_child(section)
	var heading := Label.new()
	heading.text = GameLocale.text(title)
	if count > 1: heading.text += " · %d" % count
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", palette.ink)
	heading.set_meta("chapter_ink","ink")
	section.add_child(heading)
	return section

func _grid(id: String, title: String, count: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	_section(id, title, count).add_child(grid)
	return grid

func _tile(parent: Node) -> Panel:
	var card := ReceiptTile.new()
	card.custom_minimum_size = Vector2(46, 54)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_tile(card)
	parent.add_child(card)
	return card

func _portrait(parent: Node, record: Dictionary, show_tier := true) -> Panel:
	var card := _tile(parent)
	if not parent is Container: card.size = Vector2(46, 54)
	icon(card, record.get("portrait"), Vector2(4, 0 if show_tier else 8), Vector2(38, 38))
	if show_tier:
		var stars := STYLE.label(card, "★".repeat(int(record.tier)), Vector2(0, 33), Vector2(46, 15), Color("927043"), 12)
		stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return card

static func icon(parent: Node, texture: Texture2D, at: Vector2, dimensions: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture = texture
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.position = at
	picture.size = dimensions
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture
