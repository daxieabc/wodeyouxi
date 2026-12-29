extends PanelContainer
## Display-only blessing details, anchored to the header badge.
const PIXELS := preload("res://scenes/bestiary/field_guide_style.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const ICONS := preload("res://scenes/ui/blessing_icons.gd")
const WIDTH := 360.0
const CONTENT_WIDTH := WIDTH - 34.0
const BADGE_SIZE := 43.0
const HEADING_GAP := 10.0
const STATUS_INSET := 8.0
var _palette: Dictionary
var _blessing_id: String
var _live_panel: PanelContainer
var _live_label: Label
var anchor_icon: WeakRef
var pointer_x := 33.0

static func description(definition: Dictionary) -> String:
	return GameLocale.text(definition.get("hover_description", definition.description))

static func plain_text(definition: Dictionary) -> String:
	var lines: PackedStringArray = [GameLocale.text(definition.name)]
	lines.append(GameLocale.text(definition.duration))
	for stat: String in definition.get("hover_stats", []): lines.append(GameLocale.text(stat))
	var status := live_status(definition.id)
	if not status.is_empty():
		lines.append(status)
	lines.append(description(definition))
	return "\n\n".join(lines)

static func live_status(id: String) -> String:
	var ledger: Dictionary = PlayerStats.chapter_blessing_choices.get("_cultivation", {})
	var progress: Dictionary = PlayerStats.chapter_blessing_choices.get("_economy", {})
	match id:
		"familiar_faces":
			var shop: Dictionary = PlayerStats.chapter_blessing_choices.get("_recruit", {})
			var used := int(shop.get("purchases", {}).get(shop.get("room_key",""), 0))
			return GameLocale.format("本店已用%d次 · 累计节省%d金币", [used, int(shop.get("saved", 0))])
		"light_purse": return GameLocale.format("累计获得%d / 20金币", [progress.get("purse_paid", 0)])
		"woodland_cache":
			if progress.get("cache_paid", false): return GameLocale.text("秘藏已领取")
			return GameLocale.format("已获胜%d / 5场", [progress.get("cache_wins", []).size()])
		"scar_journal":
			if PlayerStats.is_max_level(): return GameLocale.text("领队已满级")
			return GameLocale.format("已完成%d / 8场", [progress.get("study_rooms", []).size()])
		"danger_bounty":
			var wins := 0
			for act in ["1", "2"]:
				wins += PlayerStats.chapter_blessing_choices.get(act, {}).get("elite_rewards", []).size()
			return GameLocale.format("精英悬赏已领%d / 3次", [wins])
		"traveling_garden":
			if not ledger.get("garden_granted", false):
				return ""
			var sprouts: Array = ledger.get("sprouts", [])
			if sprouts.is_empty():
				return GameLocale.text("幼苗已全部出售")
			var on_bench := 0
			var sale_value := 0
			for sprout: Dictionary in sprouts:
				if sprout.tile != Vector2i(-1, -1):
					on_bench += 1
					sale_value += int(sprout.value)
			var waiting := sprouts.size() - on_bench
			var lines := PackedStringArray()
			if on_bench > 0:
				lines.append(GameLocale.format("候补席 %d 株 · 总值 %d 金币", [on_bench, sale_value]))
			if waiting > 0:
				lines.append(GameLocale.format("%d 株幼苗等待空位", [waiting]))
			return "\n".join(lines)
		"warm_nest":
			var nests: Array = ledger.get("nests", [])
			var remaining := maxi(0, 2 - int(ledger.get("used", 0)))
			return GameLocale.format("巢中 %d 只 · 剩余 %d 次育成", [nests.size(), remaining])
	return ""

func configure(definition: Dictionary, chapter: int) -> void:
	name = "BlessingHover"
	theme = MapArt.paper_theme()
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	_palette = STONE.sidebar_palette(chapter)
	_blessing_id = definition.id
	var margins := StyleBoxEmpty.new()
	margins.content_margin_left = 15
	margins.content_margin_right = 19
	margins.content_margin_top = 19
	margins.content_margin_bottom = 17
	add_theme_stylebox_override("panel", margins)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	add_child(column)

	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", int(HEADING_GAP))
	column.add_child(heading)
	var badge := TextureRect.new()
	badge.name = "BlessingBadge"
	badge.texture = ICONS.for_definition(definition)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size = Vector2(BADGE_SIZE, BADGE_SIZE)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(badge)
	var heading_text := VBoxContainer.new()
	heading_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading_text.add_theme_constant_override("separation", 2)
	heading.add_child(heading_text)
	var heading_width := CONTENT_WIDTH - BADGE_SIZE - HEADING_GAP
	_text(heading_text, "Title", GameLocale.text(definition.name), 20, _palette.ink, heading_width)
	_text(heading_text, "Duration", GameLocale.text(definition.duration), 14, _palette.key, heading_width)
	_rule(column)

	if _blessing_id in ["traveling_garden", "warm_nest", "familiar_faces", "light_purse", "woodland_cache", "scar_journal", "danger_bounty"]:
		_live_panel = PanelContainer.new()
		_live_panel.name = "BlessingStatus"
		_live_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var status_face := STONE.face(_palette.fill.lightened(0.30), Color(_palette.edge, 0.55))
		status_face.content_margin_left = STATUS_INSET
		status_face.content_margin_right = STATUS_INSET
		status_face.content_margin_top = 4
		status_face.content_margin_bottom = 4
		_live_panel.add_theme_stylebox_override("panel", status_face)
		column.add_child(_live_panel)
		_live_label = _text(_live_panel, "LiveStatus", "", 15, _palette.ink, CONTENT_WIDTH - STATUS_INSET * 2)
		refresh_live_status()

	var stats: Array = definition.get("hover_stats", [])
	if not stats.is_empty():
		var row := HBoxContainer.new()
		row.name = "Highlights"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		column.add_child(row)
		var stat_width := floorf((CONTENT_WIDTH - 8 * (stats.size() - 1)) / stats.size())
		for value: String in stats:
			var stat := _text(row, "Highlight", GameLocale.text(value), 17, _palette.key, stat_width)
			stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rule(column)
	var body := _text(column, "Effect", description(definition), 16, _palette.ink, CONTENT_WIDTH)
	body.add_theme_constant_override("line_spacing", 4)
	resized.connect(queue_redraw)

func refresh_live_status() -> void:
	if not is_instance_valid(_live_label):
		return
	var next := live_status(_blessing_id)
	_live_panel.visible = not next.is_empty()
	if next == _live_label.text:
		return
	_live_label.text = next
	if is_inside_tree():
		reset_size()

func _ready() -> void:
	# Also support native callers, while the battle ribbon uses an instant,
	# display-only canvas card to avoid delayed or sticky tooltips.
	if get_parent() is PopupPanel:
		get_parent().add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	resized.connect(_align_to_icon)
	_align_to_icon.call_deferred()

func _align_to_icon() -> void:
	var popup := get_parent() as PopupPanel
	var icon := anchor_icon.get_ref() as Control if anchor_icon else null
	if not icon or not is_inside_tree() or (popup and not popup.is_embedded()): return
	var anchor := icon.get_global_rect()
	var area := icon.get_viewport_rect()
	var left := clampf(anchor.get_center().x - size.x / 2, 8, maxf(8, area.size.x - size.x - 8))
	var at := Vector2(roundf(left), roundf(anchor.end.y + 4))
	if popup: popup.position = Vector2i(at)
	else: position = at
	pointer_x = clampf(anchor.get_center().x - left, 16, size.x - 16)
	queue_redraw()

func _draw() -> void:
	if _palette.is_empty():
		return
	var bounds := Rect2(0, 8, size.x - 3, size.y - 11)
	draw_colored_polygon(_rim(Rect2(bounds.position + Vector2(3, 3), bounds.size)), Color(0.15, 0.20, 0.21, 0.24))
	draw_colored_polygon(_rim(bounds), _palette.edge)
	draw_colored_polygon(_rim(bounds.grow(-2)), Color("f8f6ed"))
	draw_colored_polygon(_rim(bounds.grow(-3)), _palette.paper)

func _rim(rect: Rect2) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([
		Vector2(a.x + 4, a.y), Vector2(pointer_x - 6, a.y), Vector2(pointer_x, a.y - 6), Vector2(pointer_x + 6, a.y),
		Vector2(b.x - 4, a.y), Vector2(b.x - 4, a.y + 2), Vector2(b.x, a.y + 2),
		Vector2(b.x, b.y - 4), Vector2(b.x - 2, b.y - 4), Vector2(b.x - 2, b.y),
		Vector2(a.x + 4, b.y), Vector2(a.x + 4, b.y - 2), Vector2(a.x, b.y - 2),
		Vector2(a.x, a.y + 4), Vector2(a.x + 4, a.y + 4)])

func _text(parent: Node, node_name: String, value: String, pixels: int, color: Color, width: float) -> Label:
	var label := Label.new()
	label.name = node_name
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Let text measure at its final line width before the card sizes itself.
	label.custom_minimum_size.x = width
	label.size.x = width
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", PIXELS.font_at(pixels))
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.text = value
	parent.add_child(label)
	return label

func _rule(parent: Node) -> void:
	var line := ColorRect.new()
	line.custom_minimum_size.y = 1
	line.color = Color(_palette.edge, 0.52)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
