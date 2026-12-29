class_name UnitCard
extends Button

signal unit_bought(unit: UnitStats)

const RARITY_INK := [Color("74877a"), Color("568363"), Color("527caa"), Color("8e73a3"), Color("aa8240")]
const RARITY_PAPER := [Color("e9ede7"), Color("dcecd4"), Color("dceaf6"), Color("eadff2"), Color("f5e8c9")]
const STONE_RARITY_PAPER := [Color("e0e2da"), Color("c2d5b6"), Color("bdd3e5"), Color("d3bedf"), Color("e4ca96")]
const OWNED_INK := Color("b58139")
const GAME_STATE = preload("res://data/game_state/game_state.tres")
const LINK_TEXT = preload("res://scenes/traits/link_text.gd")
const LINKS = preload("res://data/roster/leader_links.gd")
const PROGRESSION = preload("res://custom_nodes/hero_progression.gd")
const SHOP_HOVER = preload("res://scenes/ui/shop_unit_hover.gd")
const COMPACT_CHIP = preload("res://scenes/ui/compact_info_chip.gd")
const INSPECTION = preload("res://custom_nodes/unit_inspection.gd")
const ADVICE := preload("res://custom_nodes/formation_advisor.gd")
const TUTORIAL := preload("res://custom_nodes/battle_tutorial_rules.gd")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const FOREST_STYLE := preload("res://scenes/card_shop/forest_shop_style.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const RECRUIT_BLESSING = preload("res://custom_nodes/blessing_recruit.gd")
var chapter_index := -1
var stone_texture: AtlasTexture

@export var unit_stats: UnitStats : set = _set_unit_stats
@export var unit_grids: Array[UnitGrid]
@export var buy_sound: AudioStream

@onready var traits: Label = %Traits
@onready var unit_name: Label = %UnitName
@onready var empty_placeholder: ColorRect = %EmptyPlaceholder
@onready var unit_icon: TextureRect = %UnitIcon
@onready var back_drop: Control = %BackDrop
@onready var price: Label = %Price
@onready var range_label: Label = %Range
@onready var purchase_hint: Label = %PurchaseHint
@onready var rarity_stripe: ColorRect = %RarityStripe
@onready var empty_title: Label = %EmptyTitle
@onready var owned_badge: Label = %OwnedBadge

var bought := false
var border_color: Color
var _styled_rarity := -1
var _styled_owned := false
var owned_count := 0
var custom_purchase: Callable
var purchase_locked := false
var purchase_block_reason := ""
var species_label: Label
var formation_advice: Dictionary = {}
var _setting_offer := false
var _presented_bought := false
var _compact_offer := false
var _marks := preload("res://scenes/unit_card/offer_marks.gd").new()


func _ready() -> void:
	theme = MapArt.paper_theme()
	species_label = Label.new()
	species_label.name = "Species"
	species_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	species_label.position = Vector2(82, 44)
	species_label.size = Vector2(142, 17)
	species_label.clip_text = true
	species_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	back_drop.add_child(species_label)
	back_drop.add_child(_marks)
	traits.position.y = 62
	traits.size.y = 17
	range_label.position.y = 27
	purchase_hint.position.y = 27
	for label: Label in [unit_name,traits,price,range_label,purchase_hint,empty_title,owned_badge]:
		label.add_theme_font_size_override("font_size", 16)
	for label: Label in [species_label, traits]: label.add_theme_font_size_override("font_size", 16)
	for label: Label in [range_label, purchase_hint]:
		label.add_theme_font_size_override("font_size", 16)
		label.size.y = 18
	var text_widths := {unit_name: 102, traits: 142, price: 40, range_label: 72, purchase_hint: 66, empty_title: 226, owned_badge: 64}
	text_widths[species_label] = 142
	for label: Label in text_widths:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		preload("res://scenes/ui/localized_layout.gd").bind(label, Vector2(text_widths[label], label.size.y), label.get_theme_font_size("font_size"))
	traits.clip_text = true
	traits.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color("f7e7be")
	badge.border_color = OWNED_INK
	badge.set_border_width_all(1)
	badge.anti_aliasing = false
	owned_badge.add_theme_stylebox_override("normal", badge)
	owned_badge.add_theme_color_override("font_color", Color("704d20"))
	GameLocale.language_changed.connect(func(_language):
		if _uses_battle_list():
			fit_battle_header_space()
		update())
	PlayerStats.player_gold_changed.connect(update)
	mouse_entered.connect(_show_inspection)
	update()
	resized.connect(_center_card_contents)
	_center_card_contents()

func _center_card_contents() -> void:
	# Taller fullscreen rows retain the original text/icon size and center as a group.
	if is_instance_valid(back_drop):
		back_drop.offset_top = roundf(maxf(0, size.y - custom_minimum_size.y) * 0.5)
		back_drop.offset_bottom = -back_drop.offset_top
		var empty_inset := back_drop.offset_top if _uses_battle_list() else 0.0
		empty_placeholder.offset_top = 4.0 + empty_inset
		empty_placeholder.offset_bottom = -4.0 - empty_inset


func reset_bought_state() -> void:
	bought = false
	update()


func update(unlocked_ids: Variant = null) -> void:
	if not is_node_ready() or _setting_offer:
		return
	queue_redraw()
	# Share one current archive snapshot throughout this refresh; never retain it
	# across purchases, collection changes, archive switches or language changes.
	var unlocked: Array[String] = PROGRESSION.get_unlocked_ids() if unlocked_ids == null else unlocked_ids
	empty_placeholder.visible = bought or unit_stats == null
	back_drop.visible = not empty_placeholder.visible
	if bought and not _presented_bought:
		preload("res://scenes/ui/ui_motion.gd").reveal(empty_placeholder)
	_presented_bought = bought
	var known := unit_stats != null and PROGRESSION.REPLACEMENTS.canonical_id(unit_stats.get_unit_id()) in unlocked
	_marks.visible = known and _uses_battle_list() and not empty_placeholder.visible and not TUTORIAL.active()
	if _marks.visible:
		_marks.present(ADVICE.is_target(unit_stats.get_unit_id()), not purchase_locked and int(formation_advice.get("upgrade_tier", 0)) > 0, recommendation_role())
	empty_title.visible = not (bought and known and _uses_battle_list())
	owned_badge.visible = known and owned_count > 0 and not empty_placeholder.visible
	owned_badge.text = "已有%d" % owned_count
	if _compact_offer and owned_badge.visible:
		owned_badge.text = "×%d" % owned_count
	if unit_stats and (_styled_rarity != (unit_stats.rarity if known else 0) or _styled_owned != owned_badge.visible):
		_style_rarity(known)
	if empty_placeholder.visible:
		var filled := bought and unit_stats != null
		var limited := not filled and not preload("res://custom_nodes/battle_tutorial_rules.gd").active()
		empty_title.text = "已招募" if filled else ("当前等级库存不足" if limited else "—")
		disabled = true
		tooltip_text = "升级可解锁更高费用的动物，送别可补回库存。" if limited else ""
		return
	if not known:
		unit_icon.texture = null
		unit_name.text = "未知伙伴"
		species_label.text = "族群 未解锁"
		traits.text = ""
		range_label.text = "未解锁"
		price.text = "?"
		purchase_hint.text = "待解锁"
		_update_compact_offer_row()
		disabled = true
		tooltip_text = "达到%s后解锁" % PROGRESSION.unlock_requirement(unit_stats.get_unit_id())
		return
	unit_icon.texture = unit_stats.get_portrait()
	unit_icon.material = preload("res://assets/shaders/expedition_icon.tres")
	unit_name.text = unit_stats.name
	var species := LINK_TEXT.compact(unit_stats, unlocked)
	species_label.text = species.trim_prefix(GameLocale.text("族群") + " · ") if _uses_battle_list() else species
	traits.text = GameLocale.text("三星进化")
	traits.tooltip_text = LINK_TEXT.evolution_source(unit_stats.get_unit_id(), false)
	range_label.text = GameLocale.text("魔法" if unit_stats.uses_magic_attack() else "物理") + "·" + GameLocale.text("近战" if unit_stats.is_melee() else "远程") if unit_stats.uses_attack_stats() else GameLocale.text("不普攻")
	var purchase_price := RECRUIT_BLESSING.purchase_price(unit_stats)
	price.text = GameLocale.text("%d 金") % purchase_price
	var has_enough_gold := PlayerStats.gold >= purchase_price
	disabled = purchase_locked or not has_enough_gold
	purchase_hint.text = purchase_block_reason if purchase_locked else ("" if has_enough_gold else "金币不足")
	purchase_hint.add_theme_color_override("font_color", Color("55705a") if has_enough_gold else Color("8f503e"))
	unit_icon.modulate.a = 1.0 if has_enough_gold else 0.65
	var price_ink: Color = FOREST_STYLE.colors(chapter_index).price if _uses_battle_list() else Color("7f6132")
	price.add_theme_color_override("font_color", price_ink if has_enough_gold else Color("8f503e"))
	_apply_formation_advice(has_enough_gold)
	_update_compact_offer_row(int(formation_advice.get("leader_count", -1)), formation_advice.get("recommendation", {}))
	# The interactive inspector owns known offers, including those without advice.
	# Leaving native tooltip text here opens a second inspector after its delay.
	tooltip_text = ""


func recommendation_role() -> String:
	if not unit_stats or formation_advice.get("recommendation", {}).is_empty(): return ""
	var team: Dictionary = PlayerStats.guidance_state.get("recommended_team", {})
	return "领队核心" if unit_stats.get_unit_id() in team.get("core_ids", []) else "扩充位"

func set_formation_advice(value: Dictionary, refresh := true) -> void:
	formation_advice = value
	if refresh: update()


func _apply_formation_advice(affordable: bool) -> void:
	if formation_advice.is_empty(): return
	var upgrade := int(formation_advice.get("upgrade_tier", 0))
	var activations: Array = formation_advice.get("activates", [])
	var tracked: bool = formation_advice.get("tracked_match", false)
	var hint := ""
	if upgrade > 0:
		hint = "可升三星" if upgrade == 3 else "可升二星"
	elif not activations.is_empty():
		hint = "上阵激活"
	elif tracked:
		hint = "追踪伙伴"
	if not purchase_locked and affordable and not hint.is_empty():
		purchase_hint.text = hint
		purchase_hint.add_theme_color_override("font_color", Color("8a5c20") if upgrade > 0 else Color("356b54"))


func _make_custom_tooltip(for_text: String) -> Object:
	if not unit_stats or not unit_icon.texture or bought:
		return COMPACT_CHIP.hover_card("库存与购买", for_text)
	# Godot can invoke this callback even for an empty tooltip string.
	# Known offers are exclusively shown through the interactive popup below.
	return null


func _create_inspection_panel() -> Control:
	var card := SHOP_HOVER.new()
	card.configure(unit_stats, purchase_hint.text)
	card.offer = weakref(self)
	return card


func can_mark_offer() -> bool:
	return _uses_battle_list() and can_inspect() and not TUTORIAL.active() and not PlayerStats.run_finished and not PlayerStats.gambling_active and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and can_mark_offer():
		accept_event()
		ADVICE.toggle_target(unit_stats.get_unit_id())


func can_inspect() -> bool:
	if not is_node_ready() or not is_visible_in_tree() or get_tree().paused or bought or not unit_stats or not unit_icon.texture: return false
	if get_tree().get_first_node_in_group("dragging"): return false
	var node: Node = get_parent()
	while node:
		if node is Arena: return node.is_node_ready() and not node.battle_reward.visible
		node = node.get_parent()
	return true


func hover_rect() -> Rect2:
	return get_global_transform_with_canvas() * Rect2(Vector2.ZERO,size)


func _show_inspection() -> void:
	if not can_inspect() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	var popup: GamePopup = TooltipHandler.popup
	# An incidental hover must not replace a right-clicked unit's details.
	if preload("res://custom_nodes/battle_tutorial_rules.gd").active():
		if purchase_locked or popup.is_inspecting_unit(): return
	if popup.visible and popup.content_container.get_child_count() > 0 and not popup.content_container.get_child(0).has_method("is_inspection_panel"): return
	popup.show_popup(_create_inspection_panel(),Vector2i.ZERO,self)


func compact_stat_values() -> Dictionary:
	return INSPECTION.snapshot(unit_stats, null) if unit_stats else {}


func set_owned_count(value: int) -> void:
	owned_count = maxi(0, value)
	update()


func _style_rarity(known := true) -> void:
	_styled_rarity = unit_stats.rarity if known else 0
	_styled_owned = owned_badge.visible
	border_color = RARITY_INK[_styled_rarity]
	if stone_texture:
		rarity_stripe.color = border_color
		_apply_stone_labels()
		queue_redraw()
		return
	var paper: Color = RARITY_PAPER[_styled_rarity]
	rarity_stripe.color = border_color
	$BackDrop/PortraitPaper.color = paper.darkened(0.035)
	species_label.add_theme_color_override("font_color", Color("376e78"))
	traits.add_theme_color_override("font_color", Color("86642d"))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = paper
		if state == "hover":
			style.bg_color = paper.lightened(0.18)
		elif state == "pressed":
			style.bg_color = paper.darkened(0.08)
		elif state == "disabled":
			style.bg_color = paper.lerp(Color("e9ede3"), 0.3)
		elif state == "focus":
			style.bg_color = Color.TRANSPARENT
		style.border_color = OWNED_INK if _styled_owned else border_color
		style.set_border_width_all(3 if _styled_owned else 2)
		style.border_width_bottom = 4
		style.anti_aliasing = false
		add_theme_stylebox_override(state, style)

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index,0,2)
	stone_texture = STONE.texture(chapter_index,"card")
	if not is_node_ready(): return
	for state in ["normal","hover","pressed","disabled","focus"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	if _compact_offer:
		fit_battle_header_space()
	_styled_rarity = -1
	_apply_stone_labels()
	update()

func _apply_stone_labels() -> void:
	var p := STONE.palette(chapter_index)
	var battle_list := _uses_battle_list()
	var list_colors := FOREST_STYLE.colors(chapter_index)
	$BackDrop/PortraitPaper.color = Color.TRANSPARENT
	empty_placeholder.color = Color.TRANSPARENT
	rarity_stripe.visible = false
	STONE.mark_label(unit_name, list_colors.ink if battle_list else p.ink)
	STONE.mark_label(species_label, list_colors.detail if battle_list else p.species)
	STONE.mark_label(traits,p.accent)
	STONE.mark_label(range_label, list_colors.detail if battle_list else p.ink)
	STONE.mark_label(empty_title,p.muted)
	owned_badge.add_theme_stylebox_override("normal",STONE.face(p.paper.lightened(0.05),p.accent))
	STONE.mark_label(owned_badge,p.accent)

func _draw() -> void:
	if not stone_texture: return
	if _uses_battle_list():
		_draw_battle_row()
		return
	var p := STONE.palette(chapter_index)
	var tint := Color.WHITE
	if disabled: tint = Color(0.93,0.93,0.93)
	elif is_pressed(): tint = Color(0.92,0.92,0.92)
	elif is_hovered(): tint = Color(1.055,1.055,1.055)
	preload("res://scenes/arena/pixel_battle_art.gd").draw(self,chapter_index,"card",Rect2(Vector2.ZERO,size),10,tint)
	if not bought and unit_stats:
		# Rarity colors cover the card face, not just a narrow stripe. A translucent
		# matte wash retains the chapter's stone grain and never colors the animal.
		var quality := clampi(_styled_rarity,0,4)
		var face_color: Color = STONE_RARITY_PAPER[quality].lerp(p.paper,0.10)
		if is_pressed() and not disabled: face_color = face_color.darkened(0.05)
		elif is_hovered() and not disabled: face_color = face_color.lightened(0.06)
		# Keep paper fibers visible under the five matte rarity washes.
		var wash := STONE.face(Color(face_color,0.44 if quality > 0 else 0.12),Color.TRANSPARENT,0)
		wash.draw(get_canvas_item(),Rect2(Vector2(5,5),size-Vector2(10,10)))
		var edge_color: Color = RARITY_INK[quality].lerp(p.ink,0.12)
		var edge := STONE.face(Color.TRANSPARENT,Color(edge_color,.65),1)
		edge.draw(get_canvas_item(),Rect2(Vector2(3,3),size-Vector2(6,6)))
		if not disabled and (is_hovered() or has_focus()):
			draw_rect(Rect2(Vector2(5,5),size-Vector2(10,10)),Color(edge_color.lightened(0.25),0.8),false,1)


func _uses_battle_list() -> bool:
	return _compact_offer


func _draw_battle_row() -> void:
	var list_colors := FOREST_STYLE.colors(chapter_index)
	if bought and unit_stats and not empty_title.visible:
		var portrait := unit_stats.get_portrait()
		var middle := (size * 0.5).round()
		if portrait:
			var extent := portrait.get_size()
			var icon_size := (extent * (34.0 / maxf(extent.x, extent.y))).round()
			draw_texture_rect(portrait, Rect2((middle - icon_size * 0.5 - Vector2(9, 0)).round(), icon_size), false, Color(1, 1, 1, 0.42))
		var at := middle + Vector2(14, 0)
		draw_polyline(PackedVector2Array([at + Vector2(-3, 0), at + Vector2(1, 4), at + Vector2(9, -5)]), list_colors.detail, 2)
	if unit_stats and not bought:
		var papers := STONE_RARITY_PAPER
		match chapter_index:
			1: papers = DESERT.MERCHANT_PAPERS
			2: papers = GRAVEYARD.MERCHANT_PAPERS
		var quality := clampi(_styled_rarity, 0, papers.size() - 1)
		var fill: Color = papers[quality]
		var highlighted := not disabled and (is_pressed() or is_hovered() or has_focus())
		if disabled:
			fill = fill.lerp(list_colors.highlight, 0.28)
		elif highlighted:
			fill = fill.darkened(0.08) if is_pressed() else fill.lightened(0.12)
		if GAME_STATE.is_battling() and not highlighted:
			fill = fill.lerp(list_colors.highlight, 0.42)
		var row := STONE.face(Color(fill, 0.68 if disabled else 0.80), Color.TRANSPARENT, 0)
		row.draw(get_canvas_item(), Rect2(Vector2(1, 2), size - Vector2(2, 4)))
		if quality > 0 or highlighted:
			var accent: Color = list_colors.accent if quality == 0 else RARITY_INK[quality]
			draw_rect(Rect2(1, 10, 2, size.y - 20), accent)
	if get_index() < get_parent().get_child_count() - 1:
		draw_line(Vector2(5, size.y - 1), Vector2(size.x - 5, size.y - 1), list_colors.rule)


func _set_unit_stats(value: UnitStats) -> void:
	unit_stats = value
	update()

func set_offer(value: UnitStats, purchased: bool, refresh := true) -> void:
	_setting_offer = true
	unit_stats = value
	bought = purchased
	_setting_offer = false
	if refresh: update()


func animate_offer(delay := 0.0) -> void:
	# Only the content moves: purchase edges and the layout remain stable.
	preload("res://scenes/ui/ui_motion.gd").reveal(empty_placeholder if empty_placeholder.visible else back_drop, delay)


func _on_pressed() -> void:
	if get_tree().paused or purchase_locked or PlayerStats.gambling_active or bought or not unit_stats or PlayerStats.gold < RECRUIT_BLESSING.purchase_price(unit_stats):
		return
	if not PROGRESSION.is_unlocked("", unit_stats.get_unit_id()): return
	if custom_purchase.is_valid() and custom_purchase.call():
		return
	var eligible_grids := unit_grids.filter(func(grid: UnitGrid):
		return grid.unit_grid_name != "arena" or not GAME_STATE.is_battling()
	)
	if not unit_grids.is_empty() and eligible_grids.all(func(grid: UnitGrid): return grid.is_grid_full()):
		UISounds.play(&"error")
		TooltipHandler.show_timed_popup("没有可放置棋子的位置，请先腾出空间。", 2.0)
		return
	bought = true
	var charged_price := RECRUIT_BLESSING.purchase_price(unit_stats)
	PlayerStats.gold -= charged_price
	var purchased := RECRUIT_BLESSING.purchase_copy(unit_stats, charged_price)
	RECRUIT_BLESSING.purchased(unit_stats, charged_price)
	update()
	unit_bought.emit(purchased)
	WorldSounds.personality(unit_stats)
	UISounds.play_stream(buy_sound)


func fit_battle_header_space() -> void:
	# Draw the compact arena offer at native font size.
	_compact_offer = true
	custom_minimum_size = Vector2(184, 68)
	rarity_stripe.size.y = 58
	var paper: Control = back_drop.get_node("PortraitPaper")
	paper.position = Vector2(8, 9)
	paper.size = Vector2(48, 48)
	unit_icon.position = Vector2(9, 10)
	unit_icon.size = Vector2(46, 46)
	var battle_list := _uses_battle_list()
	traits.visible = not battle_list
	if battle_list:
		var stacked := GameLocale.uses_wide_layout()
		# Long compound animal names get two lines without covering the cost.
		unit_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if stacked else TextServer.AUTOWRAP_OFF
		unit_name.add_theme_constant_override("line_spacing", 0)
		_compact_label(unit_name, Vector2(56, 2), Vector2(97, 32) if stacked else Vector2(87, 20))
		_compact_label(price, Vector2(154 if stacked else 144, 2), Vector2(26 if stacked else 36, 20))
		_compact_label(range_label, Vector2(56, 34 if stacked else 23), Vector2(124, 16 if stacked else 20))
		purchase_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if stacked else TextServer.AUTOWRAP_OFF
		purchase_hint.add_theme_constant_override("line_spacing", 0)
		_compact_label(purchase_hint, Vector2(56, 34 if stacked else 23), Vector2(124, 32 if stacked else 20))
		_compact_label(species_label, Vector2(56, 50 if stacked else 44), Vector2(124, 16 if stacked else 20))
		_compact_label(owned_badge, Vector2(8, 48), Vector2(44, 20))
	else:
		_compact_label(unit_name, Vector2(60, 1), Vector2(80, 18))
		_compact_label(price, Vector2(140, 1), Vector2(40, 18))
		_compact_label(range_label, Vector2(60, 18), Vector2(88, 16))
		_compact_label(purchase_hint, Vector2(60, 18), Vector2(120, 16))
		_compact_label(species_label, Vector2(60, 34), Vector2(120, 16))
		_compact_label(traits, Vector2(60, 50), Vector2(120, 16))
		_compact_label(owned_badge, Vector2(7, 45), Vector2(50, 20))
	_compact_label(empty_title, Vector2(0, 18), Vector2(176, 24))
	_center_card_contents()
	_update_compact_offer_row()


func _update_compact_offer_row(link_count := -1, team: Dictionary = {}) -> void:
	if _compact_offer:
		range_label.visible = purchase_hint.text.is_empty()
		species_label.visible = not _uses_battle_list() or purchase_hint.text.is_empty()
		if not _uses_battle_list(): return
		var wide := GameLocale.uses_wide_layout()
		var marked := link_count >= 0 or not team.is_empty()
		if wide:
			var hint_width := purchase_hint.get_theme_font("font").get_string_size(GameLocale.text(purchase_hint.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var height := 16 if marked and hint_width <= 124 else 32
			if purchase_hint.size.y != height:
				_compact_label(purchase_hint, Vector2(56, 34), Vector2(124, height))
		if marked:
			species_label.text = LINKS.progress(PlayerStats.hero_id, link_count, not team.is_empty()) if link_count >= 0 else LINKS.team_progress(team)
			if species_label.get_theme_font("font").get_string_size(species_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > species_label.size.x:
				if link_count >= 0:
					species_label.text = GameLocale.text("领队联动 %d/2" if team.is_empty() else "荐·领队 %d/2") % link_count
				else:
					species_label.text = GameLocale.text("推荐 %d/%d") % [team.count, team.goal]
			# A translated purchase warning can use both lines. Never cover it.
			species_label.visible = not wide or purchase_hint.size.y <= 16


func _compact_label(label: Label, at: Vector2, bounds: Vector2) -> void:
	label.add_theme_font_size_override("font_size", 16)
	label.position = at
	label.size = bounds
	label.set_meta("localized_text_bounds", bounds)
	var layout = label.get_node_or_null("LocalizedLayout")
	if layout:
		layout.bounds = bounds
		layout.original_font = 16
		layout._queue_fit()
