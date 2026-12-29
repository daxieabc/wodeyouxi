extends Control
## Presentation only: Run commits the receipt before opening this screen.
signal restart_requested
signal menu_requested
signal retry_requested

const PIXELS := preload("res://scenes/bestiary/field_guide_style.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const HERO := preload("res://custom_nodes/hero_progression.gd")
const WOOD := preload("res://scenes/roster_selector/roster_style.gd")
const JOURNAL := preload("res://assets/ui/profiles/camp_archive_journal.png")
const INK := Color("394d43")
const MUTED := Color("717565")
const EDGE := Color("a4a58f")
const PALE := Color("e7e4d6")
const ACT_COLORS := [Color("63735a"), Color("907a5c"), Color("606d7b")]
# Noto's visible ink sits below its line-box center; match the other paper menus.

var report: Dictionary
var receipt: Dictionary
var column: Control
var journey_states: Array[String] = []
var recap_button: Button
var _recap_page: Control
var _summary_content: Array[Node] = []

func configure(data: Dictionary, paid_receipt: Dictionary) -> void:
	report = data.duplicate(true)
	receipt = paid_receipt.duplicate(true)

func _ready() -> void:
	name = "Root"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = PIXELS.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preload("res://scenes/ui/expedition_skin.gd").backdrop(self, "expedition_camp")
	var wash := ColorRect.new()
	wash.color = Color(.17, .22, .19, .28)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Control.new()
	panel.name = "Panel"
	panel.position = Vector2(84, 52)
	panel.size = Vector2(1112, 616)
	add_child(panel)
	var board := AtlasTexture.new()
	board.atlas = JOURNAL
	board.region = Rect2(36, 39, 1656, 833)
	board.filter_clip = true
	# The original painting has a transparent strip below its bookmark.
	_art(panel, "Board", board, Rect2(Vector2.ZERO, panel.size + Vector2(0, 32)))
	column = Control.new()
	column.name = "Column"
	column.size = panel.size
	panel.add_child(column)
	_build_header()
	var content_start := column.get_child_count()
	_build_journey()
	_build_rewards()
	if not report.get("recap", {}).is_empty():
		_summary_content = column.get_children().slice(content_start)
		_add_recap_button(report.recap)
	_build_actions()
	refresh_wallet()
	preload("res://scenes/ui/screen_layout.gd").center_fixed_children(self)

func _build_header() -> void:
	var note := str(report.description).strip_edges()
	_label(column, "Title", "远征胜利" if report.victory else "远征结束", Rect2(142, 46 if note.is_empty() else 20, 382, 78), 50, INK)
	if not note.is_empty():
		_label(column, "Description", note, Rect2(144, 94, 380, 76), 16, MUTED, true)
	PIXELS.rule(column, Vector2(540, 42), Vector2(1, 102), EDGE)
	_icon(column, "sword", Rect2(566, 45, 24, 24), INK)
	_label(column, "Leader", report.character_name, Rect2(600, 39, 168, 32), 20, INK)
	var morale := preload("res://scenes/ui/morale_display.gd").attach(column, Rect2(790, 118, 210, 30), false)
	morale.set_value(int(report.hp))
	_label(column, "Difficulty", "难度 N%d" % report.difficulty, Rect2(566, 83, 150, 28), 18, INK)
	_label(column, "Location", "第%d幕 · %s" % [report.chapter + 1, ["森林", "沙漠", "墓地"][report.chapter]], Rect2(760, 83, 248, 28), 18, INK)
	_label(column, "Progress", "抵达第%d层" % report.floor, Rect2(566, 118, 208, 26), 16, MUTED)

func _build_journey() -> void:
	var last_fights: Dictionary = report.get("recap", {}).get("last_fights", {})
	for act in 3:
		var completed: bool = report.victory or act < report.chapter
		var reached: bool = act <= report.chapter or report.victory
		journey_states.append("complete" if completed else "reached" if reached else "unreached")
		var picture := load("res://assets/environments/scenes/%s.png" % ["forest","desert","graveyard"][act]) as Texture2D
		var x := 30 + act * 352
		var scene := _art(column, "Biome%d" % act, picture, Rect2(x, 160, 344, 198))
		scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		scene.material = preload("res://scenes/expedition_room/storybook_still.tres")
		if not reached: scene.self_modulate = Color(.63, .66, .67, .48)
		var fight: Dictionary = last_fights.get(str(act), {})
		if reached and not fight.is_empty():
			# A run may also end outside combat. Don't attribute that to an earlier fight.
			if fight.boss or (not fight.won and act == report.chapter and fight.floor == report.floor):
				_add_battle_stamp(scene, fight)
		var badge := Panel.new()
		badge.name = "Act%d" % act
		badge.position = Vector2(x + 24, 357)
		badge.size = Vector2(294, 34)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("panel", PIXELS.surface(ACT_COLORS[act] if reached else Color("b4b5aa"), EDGE))
		column.add_child(badge)
		var stamp := Control.new()
		stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(stamp)
		stamp.draw.connect(func():
			if completed:
				stamp.draw_line(Vector2(13, 17), Vector2(19, 23), PALE, 3)
				stamp.draw_line(Vector2(19, 23), Vector2(31, 10), PALE, 3)
			elif reached:
				stamp.draw_texture(PIXELS.icon("paw", PALE, 2), Vector2(12, 6))
			else:
				stamp.draw_rect(Rect2(17, 11, 12, 12), Color("787e73"), false, 2)
		)
		var text := "第%d幕 · %s" % [act + 1, ["森林", "沙漠", "墓地"][act]]
		var act_label := _label(badge, "Name", text, Rect2(44, 2, 236, 30), 18, PALE if reached else MUTED)
		act_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if act < 2:
			for step in 3:
				var paw := _icon(column, "paw", Rect2(x + 316 + step * 12, 271 - (step % 2) * 13, 14, 14), ACT_COLORS[act] if completed else Color("a4a89a"))
				paw.rotation = .65

func _add_battle_stamp(scene: Control, fight: Dictionary) -> void:
	var boss := UnitStats.get_template(fight.get("boss_id", ""), true)
	var title: String = boss.name if boss else fight.name
	if title.is_empty(): title = "战斗记录"
	var ink := Color("496346") if fight.won else Color("974734")
	var caption := title
	var font := PIXELS.font_at(16)
	var text_width := font.get_string_size(GameLocale.text(caption), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if text_width > 210:
		caption = "抵达第%d层" % fight.floor
		text_width = font.get_string_size(GameLocale.text(caption), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var width := ceilf(text_width) + 4
	var stamp := Control.new()
	stamp.name = "BattleStamp"
	stamp.position = Vector2(12, 124)
	stamp.size = Vector2(96 + width, 62)
	stamp.mouse_filter = Control.MOUSE_FILTER_PASS
	var heading := GameLocale.format("第%d幕 · 第%d层", [fight.act + 1, fight.floor])
	stamp.tooltip_text = heading + " · " + GameLocale.text(title) + "\n" + GameLocale.text(_survivors_line(fight))
	if fight.top_damage > 0:
		stamp.tooltip_text += "\n" + GameLocale.text(_damage_line(fight))
	if fight.boss:
		var attempts: Array = report.get("recap", {}).get("boss_attempts", [])
		var stats := preload("res://custom_nodes/run_recap.gd").retry_summary(attempts, fight.act)
		if stats.total > 0:
			stamp.tooltip_text += "\n" + GameLocale.format("重打翻盘 %d/%d", [stats.wins, stats.total])
			if stats.comparable > 0:
				stamp.tooltip_text += "\n" + GameLocale.format("重打换位 %d/%d", [stats.moved, stats.comparable])
			if stats.unchanged > 0:
				stamp.tooltip_text += "\n" + GameLocale.format("原阵再败 %d/%d", [stats.repeat_losses, stats.unchanged])
			if not stats.gold.is_empty():
				stamp.tooltip_text += "\n" + GameLocale.text("开战金币") + "  " + "  ·  ".join(stats.gold)
	scene.add_child(stamp)
	var tag := Panel.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.position = Vector2(30, 15)
	tag.size = Vector2(stamp.size.x - 30, 32)
	tag.add_theme_stylebox_override("panel", PIXELS.attribute_card())
	stamp.add_child(tag)
	_label(stamp, "Encounter", caption, Rect2(64, 16, width, 30), 16, ink)
	tag.draw.connect(func():
		var rim := Color("d5aa5d") if fight.won else Color("c98066")
		_draw_medallion(tag, Vector2(1, 16), [[31, Color("634a37")], [29, rim], [26, ink], [24, Color("faebc9")]])
		var p := Vector2(tag.size.x - 19, 16)
		if fight.won:
			tag.draw_polyline(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(-2, 5), p + Vector2(7, -5)]), ink, 3)
		else:
			tag.draw_line(p - Vector2(5, 5), p + Vector2(5, 5), ink, 3)
			tag.draw_line(p - Vector2(-5, 5), p + Vector2(-5, 5), ink, 3)
	)
	var portrait := boss.get_portrait(1) if boss else PIXELS.icon("battle", ink, 4)
	_art(stamp, "Portrait", portrait, Rect2(9, 9, 44, 44)).stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

func _draw_medallion(target: Control, center: Vector2, rings: Array) -> void:
	for ring: Array in rings:
		var points := PackedVector2Array()
		for side in 12:
			points.append((center + Vector2.from_angle(TAU * side / 12) * ring[0]).snapped(Vector2.ONE))
		target.draw_colored_polygon(points, ring[1])

func _survivors_line(fight: Dictionary) -> String:
	var outcome := GameLocale.text("胜利" if fight.won else "败北")
	return "%s · %.1f秒 · 存活%d/%d" % [outcome, fight.seconds, fight.alive, fight.size_at_start]

func _damage_line(fight: Dictionary) -> String:
	return "伤害最高 · %s  %d" % [fight.top_name, fight.top_damage]

func _build_rewards() -> void:
	var band := Panel.new()
	band.name = "RewardBand"
	band.position = Vector2(30, 404)
	band.size = Vector2(1052, 134)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_theme_stylebox_override("panel", PIXELS.attribute_card())
	column.add_child(band)
	# Draw the coin with the game's pixel paw so the emblem remains crisp at UI scale.
	var coin := Control.new()
	coin.position = Vector2(46, 433)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(coin)
	coin.draw.connect(func():
		_draw_medallion(coin, Vector2(35, 35), [[34, Color("6d6246")], [31, Color("baab7b")], [26, Color("89794e")], [23, Color("c6b687")]])
		coin.draw_texture(PIXELS.icon("paw", Color("736445"), 3), Vector2(19, 18))
	)
	_label(column, "RewardUnit", "远征币", Rect2(128, 424, 175, 26), 18, MUTED)
	_label(column, "RewardValue", "+%d" % receipt.get("coins_earned", 0) if receipt.get("ok", false) else "—", Rect2(126, 448, 184, 70), 50, INK)
	PIXELS.rule(column, Vector2(317, 418), Vector2(1, 96), EDGE)
	PIXELS.rule(column, Vector2(872, 418), Vector2(1, 96), EDGE)
	var sources: Dictionary = receipt.get("coin_breakdown", {})
	if not receipt.get("ok", false):
		_label(column, "SaveError", "远征奖励保存失败：%s" % receipt.get("error", "未知错误"), Rect2(340, 423, 510, 88), 18, Color("8b5d46"), true)
	elif sources.is_empty():
		_label(column, "HistoricalReceipt", "奖励已发放", Rect2(340, 423, 510, 88), 18, MUTED, true)
	else:
		var entries := [
			["rooms", "探索", "paw", sources.room_count],
			["battles", "胜场", "sword", sources.battle_count],
			["elites", "精英", "enemy", sources.elite_count],
			["bosses", "首领", "enemy", sources.boss_count],
			["completion", "通关", "relic", 0],
			["difficulty_bonus", "难度加成", "speed", 0],
		]
		for index in entries.size():
			var entry: Array = entries[index]
			var x := 338 + (index % 3) * 176
			var y := 416 + (index / 3) * 54
			_icon(column, entry[2], Rect2(x, y + 12, 23, 23), MUTED)
			_label(column, "SourceTitle_" + entry[0], entry[1], Rect2(x + 34, y, 130, 26), 18, INK)
			var value := "+%d" % sources[entry[0]]
			if index == 5: value += " (%d%%)" % sources.difficulty_percent
			_label(column, "Source_" + entry[0], value, Rect2(x + 34, y + 25, 130, 26), 18, INK)
			var count := int(entry[3])
			if count > 0:
				var detail := Control.new()
				detail.position = Vector2(x, y)
				detail.size = Vector2(164, 51)
				detail.mouse_filter = Control.MOUSE_FILTER_PASS
				detail.tooltip_text = "%d × %d" % [count, int(sources[entry[0]]) / count]
				column.add_child(detail)
		PIXELS.rule(column, Vector2(336, 468), Vector2(514, 1), Color("bebdab"))
	_icon(column, "relic", Rect2(893, 426, 24, 24), MUTED)
	_label(column, "WalletHeading", "钱包", Rect2(930, 412, 136, 26), 16, INK)
	_label(column, "WalletValue", "", Rect2(930, 436, 136, 30), 20, INK)
	_icon(column, "paw", Rect2(893, 480, 24, 24), MUTED)
	_label(column, "UnlockHeading", "已解锁", Rect2(930, 469, 136, 24), 16, INK)
	_label(column, "AnimalUnlocks", "", Rect2(930, 492, 136, 26), 18, INK)

func _animal(parent: Control, animal: Dictionary, rect: Rect2) -> TextureRect:
	var stats := UnitStats.get_template(animal.id)
	var portrait := _art(parent, "", stats.get_portrait(int(animal.tier)) if stats else null, rect)
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_PASS
	portrait.tooltip_text = GameLocale.text(animal.name) + "  " + "★".repeat(int(animal.tier))
	return portrait

func _add_recap_button(recap: Dictionary) -> void:
	_animal(column, recap.best.score, Rect2(38, 30, 92, 86))
	_label(column, "MVP", "最佳伙伴", Rect2(34, 116, 100, 24), 16, Color("805d39")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	recap_button = _button("RecapButton", "旅程回顾", Rect2(776, 30, 184, 42))
	recap_button.icon = PIXELS.icon("paw", INK, 2)
	recap_button.pressed.connect(_toggle_recap)

func _toggle_recap() -> void:
	if not _recap_page:
		_recap_page = Control.new()
		_recap_page.name = "Recap"
		_recap_page.position = Vector2(30, 160)
		_recap_page.size = Vector2(1052, 378)
		_recap_page.hide()
		column.add_child(_recap_page)
		_build_recap(report.recap)
	_recap_page.visible = not _recap_page.visible
	recap_button.text = "返回结算" if _recap_page.visible else "旅程回顾"
	for node in _summary_content:
		node.visible = not _recap_page.visible

func _build_recap(recap: Dictionary) -> void:
	var paper := Panel.new()
	paper.name = "Highlights"
	paper.size = Vector2(1052, 160)
	paper.add_theme_stylebox_override("panel", PIXELS.attribute_card())
	_recap_page.add_child(paper)
	var winner: Dictionary = recap.best.score
	var accent := Color("895c32")
	_label(paper, "MvpName", winner.name, Rect2(24, 15, 188, 42), 28, INK)
	var appearances := "全程出战" if winner.battles == recap.battles else "出战 %d 场" % winner.battles
	_label(paper, "MvpBattles", appearances, Rect2(24, 61, 188, 26), 18, accent)
	PIXELS.rule(paper, Vector2(24, 101), Vector2(168, 1), EDGE)
	var total := "%d 战全胜" % recap.battles if recap.wins == recap.battles else "%d 战 · %d 胜" % [recap.battles,recap.wins]
	_label(paper, "Total", total, Rect2(24, 113, 186, 28), 16, MUTED)
	PIXELS.rule(paper, Vector2(218, 16), Vector2(1, 128), EDGE)
	var captions := ["伤害最高", "治疗最高", "承伤最高"]
	var index := 0
	for metric: String in preload("res://custom_nodes/run_recap.gd").METRICS:
		var y := 13 + index * 46
		var animal: Dictionary = recap.best.get(metric, {})
		_label(paper, metric+"Heading", captions[index], Rect2(238,y,148,40), 16, MUTED)
		if not animal.is_empty():
			_animal(paper, animal, Rect2(387,y,42,42))
			_label(paper, metric+"Name", animal.name, Rect2(437,y,126,40), 18, INK)
		var value := str(int(animal[metric])) if not animal.is_empty() else "—"
		_label(paper, metric+"Value", value, Rect2(566,y,86,40), 20, accent).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		index += 1
	PIXELS.rule(paper, Vector2(670, 16), Vector2(1, 128), EDGE)
	var fight: Dictionary = recap.highlight
	_label(paper, "Moment", "精彩一战", Rect2(692,10,150,28), 18, accent)
	_label(paper, "Where", "第%d幕 · 第%d层" % [fight.act+1,fight.floor], Rect2(845,10,182,28), 16, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(paper, "Encounter", fight.name, Rect2(692,39,336,36), 24, INK)
	_label(paper, "Survivors", _survivors_line(fight), Rect2(692,78,336,30), 16, INK)
	if fight.top_damage > 0:
		_label(paper, "TopDamage", _damage_line(fight), Rect2(692,110,336,32), 16, INK)
	_build_lineup(recap.lineup)
	_build_blessings(recap.blessings)

func _build_lineup(lineup: Array) -> void:
	# A light wash keeps the line art on the page but quiets the mountain
	# behind the last two names and the third blessing.
	var wash := TextureRect.new()
	wash.name = "RecapPaper"
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.position = Vector2(390, 210)
	wash.size = Vector2(660, 208)
	var tint := GradientTexture2D.new()
	tint.fill = GradientTexture2D.FILL_RADIAL
	tint.fill_from = Vector2(0.63, 0.55)
	tint.fill_to = Vector2(1.0, 0.55)
	tint.gradient = Gradient.new()
	tint.gradient.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	tint.gradient.colors = PackedColorArray([Color("f3ead6df"), Color("f3ead6b8"), Color("f3ead600")])
	wash.texture = tint
	_recap_page.add_child(wash)
	_label(_recap_page, "Team", "最终阵容", Rect2(20, 173, 155, 32), 20, INK)
	PIXELS.rule(_recap_page, Vector2(184,189), Vector2(848,1), EDGE)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(10,205)
	scroll.size = Vector2(1032,113)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_recap_page.add_child(scroll)
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 1032
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 0)
	scroll.add_child(row)
	var width := clampi(1032 / lineup.size(), 86, 134)
	for entry: Dictionary in lineup:
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(width, 96)
		row.add_child(slot)
		var long_name := GameLocale.uses_wide_layout()
		var height := 53 if long_name else 66
		_animal(slot, entry, Rect2((width - 68)/2, 0, 68, height)).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tier := int(entry.tier)
		for star in tier:
			_art(slot, "", TierIcon._glyph_for_tier(tier), Rect2((width-tier*12)/2+star*12, height, 11, 11))
		var label := _label(slot,"AnimalName",entry.name,Rect2(2,height+12,width-4,88-height),16,INK,long_name)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_constant_override("line_spacing", 0)

func _build_blessings(blessings: Array) -> void:
	if blessings.is_empty(): return
	PIXELS.rule(_recap_page, Vector2(18,314), Vector2(1014,1), EDGE)
	_label(_recap_page, "BlessingTitle", "祝福", Rect2(20,324,160,44), 18, INK)
	var pos := 188
	for id: String in blessings:
		var blessing := preload("res://data/campaign/blessing_service.gd").get_definition(id)
		if blessing.is_empty(): continue
		var icon := preload("res://scenes/ui/blessing_icons.gd").for_definition(blessing)
		var art := _art(_recap_page, "", icon, Rect2(pos,323,48,48))
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_PASS
		art.tooltip_text = blessing.description
		_label(_recap_page, "Blessing"+id, blessing.name, Rect2(pos+56,325,213,44), 18, INK)
		pos += 282

func _build_actions() -> void:
	var collection := _button("CollectionButton", "伙伴招募", Rect2(194, 548, 264, 44))
	collection.icon = PIXELS.icon("paw", INK, 2)
	collection.disabled = not report.saved
	collection.pressed.connect(_open_collection)
	var restart := _button("RestartButton", "重新开始", Rect2(476, 548, 196, 44), "primary")
	restart.disabled = not report.saved
	restart.pressed.connect(func(): restart_requested.emit())
	var menu := _button("MainMenuButton", "返回主菜单", Rect2(690, 548, 218, 44))
	menu.pressed.connect(func(): menu_requested.emit())
	if not report.saved:
		var retry := _button("RetryButton", "重试保存结算", Rect2(476, 548, 196, 44), "primary", 18)
		restart.hide()
		retry.pressed.connect(func(): retry_requested.emit())

func refresh_wallet() -> void:
	column.get_node("WalletValue").text = str(HERO.get_coins())
	column.get_node("AnimalUnlocks").text = "%d / %d" % [HERO.get_unlocked_ids().size(), HERO.total_animals()]

func _open_collection() -> void:
	if has_node("AnimalCollection") or not report.saved: return
	var collection := preload("res://scenes/collection/collection_screen.gd").new()
	collection.closed.connect(refresh_wallet)
	add_child(collection)

func _button(node_name: String, text: String, rect: Rect2, kind := "secondary", font_size := 20) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.set_meta("pixel_ui", true)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", PIXELS.font_at(font_size))
	button.add_theme_font_size_override("font_size", font_size)
	WOOD.button(button, kind == "primary")
	column.add_child(button)
	FIT.bind(button, rect.size, font_size, 14)
	return button

func _label(parent: Control, node_name: String, caption: String, rect: Rect2, font_size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = caption
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", PIXELS.font_at(font_size))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	FIT.bind(label, rect.size, font_size, 12 if node_name == "Description" or (_recap_page and _recap_page.is_ancestor_of(label)) else 14)
	return label

func _art(parent: Control, node_name: String, texture: Texture2D, rect: Rect2) -> TextureRect:
	var art := TextureRect.new()
	if not node_name.is_empty(): art.name = node_name
	art.texture = texture
	if node_name in ["Portrait", ""]:
		art.material = preload("res://assets/shaders/expedition_icon.tres")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.position = rect.position
	art.size = rect.size
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	return art

func _icon(parent: Control, kind: String, rect: Rect2, color: Color) -> TextureRect:
	return _art(parent, "", PIXELS.icon(kind, color, 2), rect)
