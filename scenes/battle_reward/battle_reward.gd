class_name BattleReward
extends Panel

signal battle_reward_finish
signal retry_requested

@onready var gold_label: Label = %GoldLabel
@onready var xp_label: Label = %XPLabel
var reward_gold: int = 0
var reward_xp: int = 0
var was_victory := true
# Each arena owns one receipt. Showing it again must not allow a second claim.
var _claimed := false
var _continued := false
var _configured_gold := 0
var _configured_xp := 0
var _open_run_summary := Callable()
var _loot_feedback: Dictionary = {}
var _pending_loot: Array[String] = []
const FIELD_GUIDE := preload("res://scenes/bestiary/field_guide_style.gd")
const WOOD := preload("res://scenes/roster_selector/roster_style.gd")
const DETAILS := preload("res://scenes/battle_reward/result_details.gd")
const MOTION := preload("res://scenes/ui/ui_motion.gd")
const CHAPTER_COLORS := [
	{"accent":Color("446f5f"),"strip":Color("e4e6d2"),"edge":Color("cbd0b5"),"ink":Color("354f45")},
	{"accent":Color("886239"),"strip":Color("eee1c9"),"edge":Color("ccb996"),"ink":Color("604b35")},
	{"accent":Color("526a88"),"strip":Color("dde3ec"),"edge":Color("b9c5d4"),"ink":Color("414f66")},
]
const BOOK := preload("res://assets/ui/pixel/book.svg")
const ACTION_INSET := 36.0
const ACTION_HEIGHT := 44.0
const ACTION_GAP := 12.0
const FOOTER_PADDING := 38.0
@onready var details: VBoxContainer = $RewardCard/FeedbackScroll/Details
var _paper: NinePatchRect
var _summary_strip: Panel
var _fit_queued := false
var hp_loss := 0
var _morale_change := 0
var casualty_loss := 0
var chapter_index := 0
var _awaiting_decision := false
var _accept_defeat := Callable()
var _retry_button: Button
var _retry_preview: Label
const MORALE := preload("res://custom_nodes/morale_rules.gd")
const ATTEMPTS := preload("res://custom_nodes/battle_attempt_rules.gd")

func _ready() -> void:
	theme = MapArt.paper_theme()
	z_index = 80
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	$RewardCard.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_layout_center_card()
	_retry_button = $RewardCard/ContinueButton.duplicate() as Button
	_retry_button.name = "RetryButton"
	for connection in _retry_button.pressed.get_connections():
		_retry_button.pressed.disconnect(connection.callable)
	_retry_button.pressed.connect(func():
		if _awaiting_decision and PlayerStats.hp > 0:
			retry_requested.emit())
	$RewardCard.add_child(_retry_button)
	preload("res://scenes/ui/localized_layout.gd").bind(_retry_button.get_node("Label"), Vector2(146, 40), 16)
	_retry_button.hide()
	_retry_preview = Label.new()
	_retry_preview.name = "RetryPreview"
	_retry_preview.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_retry_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_retry_preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_retry_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_retry_preview.position.x = 24
	_retry_preview.size = Vector2(336, 24)
	_retry_preview.hide()
	$RewardCard.add_child(_retry_preview)
	preload("res://scenes/ui/localized_layout.gd").bind(_retry_preview, _retry_preview.size, 16)
	PlayerStats.player_hp_changed.connect(_refresh_retry_availability)
	PlayerStats.recruit_changed.connect(_refresh_retry_availability)
	GameLocale.language_changed.connect(_refresh_retry_availability.unbind(1))
	gold_label.text = "+%d" % reward_gold
	xp_label.text = "+%d" % reward_xp
	# Only the central card consumes input. Phase guards lock mutations; the board,
	# report and tooltip CanvasLayer remain available for read-only inspection.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path in ["Title", "Outcome", "ResultDiscription", "Health/Loss", "Hint", "ContinueButton/Label", "Rewards/Gold/GoldLabel", "Rewards/XP/XPLabel"]:
		var label := $RewardCard.get_node(path) as Label
		preload("res://scenes/ui/localized_layout.gd").bind(label, label.size, label.get_theme_font_size("font_size"))
	visibility_changed.connect(_sync_arena_controls)
	visibility_changed.connect(_refresh_feedback)
	visibility_changed.connect(_present)
	var ledger := get_parent().get_node_or_null("CombatStatistics")
	if ledger: ledger.changed.connect(_on_report_changed)
	if get_parent().has_signal("loot_changed"): get_parent().loot_changed.connect(_refresh_feedback)
	_setup_summary_visuals()
	apply_chapter(get_parent().get("chapter_index") if get_parent().get("chapter_index") != null else 0)
	details.minimum_size_changed.connect(_queue_fit)
	$RewardCard/Relics.minimum_size_changed.connect(_queue_fit)
	get_viewport().size_changed.connect(_queue_fit)
	GameLocale.language_changed.connect(func(_language): _refresh_feedback())
	_sync_arena_controls()
	_queue_fit()

func _present() -> void:
	if not is_node_ready() or not is_visible_in_tree(): return
	# The card may resize as casualties and loot arrive. Only its opacity changes;
	# inner tiles can scale without competing with the live card layout.
	MOTION.enter($RewardCard, 0.0, Vector2.ZERO)
	MOTION.reveal($RewardCard/Title)
	MOTION.reveal($RewardCard/Rewards/Gold, 0.08)
	MOTION.reveal($RewardCard/Rewards/XP, 0.12)

func _setup_summary_visuals() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_paper = NinePatchRect.new()
	_paper.name = "ResultPaper"
	_paper.texture = FIELD_GUIDE.SHEET_ART
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		_paper.set_patch_margin(edge, 92)
	$RewardCard.add_child(_paper)
	$RewardCard.move_child(_paper, 0)
	_summary_strip = Panel.new()
	_summary_strip.name = "SummaryStrip"
	_summary_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$RewardCard.add_child(_summary_strip)
	$RewardCard.move_child(_summary_strip, 1)
	for x in [144, 240]:
		var divider := ColorRect.new()
		divider.color = Color("c4ccb4")
		divider.position = Vector2(x, 10)
		divider.size = Vector2(1, 32)
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_summary_strip.add_child(divider)
	for name in ["Health", "Rewards/Gold", "Rewards/XP"]:
		var tile := $RewardCard.get_node(name) as Panel
		tile.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	preload("res://scenes/ui/morale_display.gd").attach($RewardCard/Health, Rect2(8, 5, 128, 32), true, true)
	$RewardCard/ResultDiscription.hide()
	DETAILS.icon($RewardCard/Rewards/Gold, preload("res://assets/ui/compact/coin.svg"), Vector2(14, 12), Vector2(28, 28)).name = "GoldIcon"
	DETAILS.icon($RewardCard/Rewards/XP, BOOK, Vector2(14, 14), Vector2(24, 24)).name = "BookIcon"

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index,0,2)
	if not is_instance_valid(_paper): return
	var colors: Dictionary = CHAPTER_COLORS[chapter_index]
	var strip_style := FIELD_GUIDE.attribute_card().duplicate() as StyleBoxTexture
	strip_style.modulate_color = Color.WHITE.lerp(colors.strip, 0.55)
	_summary_strip.add_theme_stylebox_override("panel",strip_style)
	for divider in _summary_strip.get_children(): divider.color = colors.edge
	_apply_outcome_colors()
	details.set_palette(colors)
	if visible: _refresh_feedback()
	_queue_fit()

func _style_actions() -> void:
	var colors: Dictionary = CHAPTER_COLORS[chapter_index]
	for button: Button in [$RewardCard/ContinueButton, _retry_button]:
		var primary: bool = button == (_retry_button if _awaiting_decision else $RewardCard/ContinueButton)
		WOOD.button(button, primary)
		button.get_node("Label").add_theme_color_override("font_color", colors.ink)

func _apply_outcome_colors() -> void:
	var accent: Color = CHAPTER_COLORS[chapter_index].accent if was_victory else Color("a06151")
	$RewardCard/Title.add_theme_color_override("font_color",accent)
	$RewardCard/Outcome.add_theme_color_override("font_color",accent)

func _queue_fit() -> void:
	if _fit_queued: return
	_fit_queued = true
	_fit_card.call_deferred()

func _fit_card() -> void:
	_fit_queued = false
	var show_change := _morale_change != 0
	var strip_height := 64.0 if show_change else 52.0
	var strip_y := 78.0 if $RewardCard/Outcome.text.is_empty() else 100.0
	_summary_strip.position = Vector2(24, strip_y)
	$RewardCard/Health.position.y = strip_y
	$RewardCard/Rewards.position.y = strip_y
	_summary_strip.size = Vector2(336, strip_height)
	for divider: ColorRect in _summary_strip.get_children():
		divider.size.y = strip_height - 20
	$RewardCard/Health.size.y = strip_height
	$RewardCard/Health/MoraleDisplay.position.y = 5 if show_change else 10
	$RewardCard/ResultDiscription.position.y = strip_y + (6 if show_change else 11)
	$RewardCard/Health/Loss.visible = show_change
	for kind in ["Gold", "XP"]:
		var tile := $RewardCard/Rewards.get_node(kind) as Panel
		tile.size.y = strip_height
		tile.get_node(kind + "Label").position.y = (strip_height - 30) * 0.5
		var icon := tile.get_node("GoldIcon" if kind == "Gold" else "BookIcon") as TextureRect
		icon.position.y = (strip_height - icon.size.y) * 0.5
	var next_y := strip_y + strip_height
	$RewardCard/Hint.visible = not $RewardCard/Hint.text.is_empty()
	if $RewardCard/Hint.visible:
		$RewardCard/Hint.position.y = next_y + 8
		var hint_height: int = 22 * $RewardCard/Hint.text.split("\n").size() - 2
		$RewardCard/Hint.size.y = hint_height
		$RewardCard/Hint/LocalizedLayout.bounds = Vector2(336, hint_height)
		next_y += hint_height + 8
	var viewport_size := get_viewport_rect().size
	var center := viewport_size * 0.5
	var bottom := viewport_size.y - 88.0
	# The board and reserve share a zoomed canvas, but the receipt uses screen pixels.
	var arena := get_parent() as Arena
	if arena and arena.is_node_ready():
		center = arena.game_area.get_global_transform_with_canvas() * (Vector2(arena.battle_grid.size) * Arena.HALF_CELL_SIZE)
		bottom = arena.unit_spawner.bench.get_global_transform_with_canvas().origin.y - 8.0
	var actions_height := ACTION_HEIGHT
	_retry_preview.visible = _awaiting_decision
	if _awaiting_decision: actions_height += 28
	var has_growth := details.has_node("Growth")
	var top_limit := 46.0 if has_growth else 88.0
	var max_card_height := maxf(280, bottom - top_limit)
	var gap := 5.0 if has_growth else 10.0
	var action_gap := 10.0 if has_growth else 16.0
	# Keep battle recap, equipment and actions fixed. Only the casualties and
	# growth list scrolls, even when a retry or chapter bonus adds extra notes.
	if $RewardCard/BattleReview.visible:
		$RewardCard/BattleReview.position.y = next_y + gap
		next_y += gap + $RewardCard/BattleReview.size.y
	if $RewardCard/Relics.visible:
		$RewardCard/Relics.position.y = next_y + gap
		$RewardCard/Relics.size.y = $RewardCard/Relics.get_combined_minimum_size().y
		next_y += gap + $RewardCard/Relics.size.y
	var detail_budget := maxf(0, max_card_height - next_y - gap - action_gap - actions_height - FOOTER_PADDING)
	var height := minf(detail_budget, details.get_combined_minimum_size().y) if details.get_child_count() else 0.0
	if has_growth and height < details.get_combined_minimum_size().y:
		height = details.complete_rows_height(height)
	$RewardCard/FeedbackScroll.visible = height > 0
	$RewardCard/FeedbackScroll.position.y = next_y + gap
	$RewardCard/FeedbackScroll.size.y = height
	if height > 0: next_y += gap + height
	var action_y := next_y + action_gap
	if _awaiting_decision:
		_retry_preview.position.y = action_y
		action_y += 28
	var inner_width: float = $RewardCard.size.x - ACTION_INSET * 2
	var half_width := (inner_width - ACTION_GAP) * .5
	var continue_button: Button = $RewardCard/ContinueButton
	continue_button.size = Vector2(half_width if _awaiting_decision else minf(256, inner_width), ACTION_HEIGHT)
	_retry_button.size = Vector2(half_width, ACTION_HEIGHT)
	if _awaiting_decision:
		continue_button.position = Vector2(ACTION_INSET, action_y)
		_retry_button.position = Vector2(ACTION_INSET + half_width + ACTION_GAP, action_y)
	else:
		continue_button.position = Vector2(($RewardCard.size.x - continue_button.size.x) * .5, action_y)
	for button: Button in [continue_button, _retry_button]:
		var action_fit := button.get_node("Label/LocalizedLayout")
		# The paper's lower four pixels are its cast shadow, not its text face.
		action_fit.bounds = button.size - Vector2(16, 4)
		action_fit.original_font = 16
		action_fit._queue_fit()
	_style_actions()
	$RewardCard.size.y = action_y + ACTION_HEIGHT + FOOTER_PADDING
	# Preserve the painted deckle as the receipt grows to fit casualties and drops.
	var paper_scale: float = $RewardCard.size.x / _paper.texture.get_width()
	_paper.scale = Vector2.ONE * paper_scale
	_paper.size = $RewardCard.size / paper_scale
	var at: Vector2 = (center - $RewardCard.size * 0.5).round()
	at.y = clampf(at.y, top_limit, maxf(top_limit, floorf(bottom - $RewardCard.size.y)))
	$RewardCard.position = at

func _layout_center_card() -> void:
	$RewardCard.size.x = 384
	for path in ["Title", "Outcome", "Hint", "FeedbackScroll"]:
		$RewardCard.get_node(path).position.x = 24
		$RewardCard.get_node(path).size.x = 336
		if $RewardCard.get_node(path) is Label:
			$RewardCard.get_node(path).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	$RewardCard/Title.position.y = 28
	$RewardCard/Title.add_theme_font_size_override("font_size", 32)
	$RewardCard/Outcome.position.y = 70
	$RewardCard/Health.position = Vector2(24, 100)
	$RewardCard/Health.size = Vector2(144, 52)
	$RewardCard/Health/Bar.hide()
	$RewardCard/Health/Loss.position = Vector2(8, 40)
	$RewardCard/Health/Loss.size = Vector2(128, 20)
	$RewardCard/Health/Loss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$RewardCard/Health/Loss.add_theme_font_size_override("font_size", 14)
	$RewardCard/Health/Loss.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	$RewardCard/ResultDiscription.position = Vector2(64, 111)
	$RewardCard/ResultDiscription.size = Vector2(98, 30)
	$RewardCard/ResultDiscription.add_theme_font_size_override("font_size", 20)
	$RewardCard/ResultDiscription.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	$RewardCard/Rewards.position = Vector2(168, 100)
	$RewardCard/Rewards.size = Vector2(192, 64)
	$RewardCard/Rewards/Gold.position = Vector2.ZERO
	$RewardCard/Rewards/XP.position = Vector2(96, 0)
	for kind in ["Gold", "XP"]:
		var tile := $RewardCard/Rewards.get_node(kind)
		tile.size = Vector2(96, 52)
		var label := tile.get_node(kind + "Label") as Label
		label.position = Vector2(46, 11)
		label.size = Vector2(46, 30)
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.add_theme_font_size_override("font_size", 22)
		tile.get_node("Caption").hide()
	$RewardCard/ContinueButton.position.x = 64
	$RewardCard/ContinueButton.size = Vector2(256, 40)

func _on_report_changed() -> void:
	var ledger := get_parent().get_node_or_null("CombatStatistics")
	if ledger and ledger.active and ledger.records.is_empty(): _loot_feedback.clear()
	if visible: _refresh_feedback()

func set_morale_change(amount: int) -> void:
	_morale_change = amount
	$RewardCard/Health/Loss.text = "%+d" % amount if amount != 0 else ""
	$RewardCard/Health/Loss.add_theme_color_override("font_color", Color("386848") if amount > 0 else Color("a64a3b"))
	_queue_fit()

func _refresh_feedback() -> void:
	if not is_node_ready(): return
	_pending_loot.clear()
	var arena := get_parent() as Arena
	if arena and arena.loot_room:
		for drop: Dictionary in arena.loot_room.ground_equipment:
			var item := drop.get("item") as Item
			if not item: continue
			var receipt := str(drop.get("receipt", item.id))
			_pending_loot.append(receipt)
			_loot_feedback[receipt] = item
		if arena.loot_room.pending_equipment:
			_pending_loot.append("legacy_elite")
			_loot_feedback["legacy_elite"] = arena.loot_room.pending_equipment
	var ledger := get_parent().get_node_or_null("CombatStatistics")
	details.rebuild_review($RewardCard/BattleReview, ledger)
	details.rebuild_loot($RewardCard/Relics, _loot_feedback, _pending_loot)
	details.rebuild(ledger, get_parent().get_meta("restored_casualties", {}))
	$RewardCard/FeedbackScroll.scroll_vertical = 0
	_queue_fit()


func _sync_arena_controls() -> void:
	if not is_node_ready(): return
	# Keep the shop's existing column visible; its own phase guards lock buying,
	# rerolling and XP while retaining hover information during result review.
	var shop := get_parent().get_node_or_null("UI/CardShop") as CanvasItem
	if shop: shop.show()
	var start := get_parent().get_node_or_null("UI/StartBattleButton") as CanvasItem
	if start:
		start.visible = not visible
		start._update()

func append_hint(message: String) -> void:
	var hint := $RewardCard/Hint
	if message.is_empty() or message in hint.text.split("\n"): return
	hint.text = message if hint.text.is_empty() else hint.text + "\n" + message
	_queue_fit()


func _first_position_hint(room: Room) -> void:
	if PlayerStats.difficulty_level != 2 or PlayerStats.hp <= 0 or PlayerStats.guidance_state.get("first_loss_hint", false): return
	if not room or room.type not in [Room.Type.MONSTER, Room.Type.ELITE] or get_parent().get_meta("battle_tutorial", false): return
	var ledger := get_parent().get_node_or_null("CombatStatistics")
	if not ledger: return
	var first := {}
	for row: Dictionary in ledger.get_casualties():
		if row.get("temporary", false) or not row.has("death_order"): continue
		if first.is_empty() or row.death_order < first.death_order: first = row
	if first.is_empty(): return
	# The casualty's starting row, not where the moving unit eventually fell.
	var tip := "试试在后排旁留一名护卫"
	if first.get("is_front", false):
		tip = "试试把先倒下的前排后移一格" if ledger.battle_summary().get("front_count", 0) > 1 else "试试让两名近战并肩接敌"
	append_hint(tip)
	PlayerStats.guidance_state["first_loss_hint"] = true

func _on_continue_button_pressed() -> void:
	var arena := get_parent() as Arena
	if _continued or not is_visible_in_tree() or not arena or arena.unit_spawner.game_state.current_phase != GameState.Phase.BATTLE_FINISH:
		return
	if _awaiting_decision:
		var accept := _accept_defeat
		_awaiting_decision = false
		_accept_defeat = Callable()
		_retry_button.hide()
		if accept.is_valid(): accept.call()
		return
	# Continue dismisses the receipt only. The corner action owns progression.
	UISounds.play(&"confirm")
	hide()


func can_continue_forward() -> bool:
	var arena := get_parent() as Arena
	return arena != null and arena.is_node_ready() and arena.unit_spawner.game_state.current_phase == GameState.Phase.BATTLE_FINISH \
		and not visible and not _awaiting_decision and not _continued \
		and (_open_run_summary.is_valid() or (PlayerStats.hp > 0 and not PlayerStats.run_finished))


func continue_forward() -> void:
	if not can_continue_forward(): return
	_continued = true
	_sync_arena_controls()
	if _open_run_summary.is_valid():
		_open_run_summary.call()
		return
	claim_rewards()
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()

	emit_signal("battle_reward_finish")
	Events.battle_reward_exited.emit()


func allow_run_summary_review(open_summary: Callable) -> void:
	# Terminal settlement is committed by Run; the corner action opens its
	# existing summary only after Continue has dismissed this receipt.
	_open_run_summary = open_summary
	_awaiting_decision = false
	_accept_defeat = Callable()
	_retry_button.hide()
	_continued = false
	$RewardCard/ContinueButton.disabled = false
	$RewardCard/ContinueButton/Label.text = "继续"
	append_hint("远征已结束")
	if not _claimed:
		gold_label.text = "+0"
		xp_label.text = "+0"
	_refresh_feedback()


func claim_rewards() -> void:
	if _awaiting_decision or _claimed or PlayerStats.hp <= 0 or PlayerStats.run_finished:
		return
	_claimed = true
	var previous_xp_ratio := 1.0 if PlayerStats.is_max_level() else PlayerStats.xp / float(maxi(1,PlayerStats.get_current_xp_requirement()))
	var previous_level := PlayerStats.level
	if reward_gold > 0 or reward_xp > 0: UISounds.play(&"reward")
	PlayerStats.gold += reward_gold
	# A zero-XP defeat must not consume an old save's preserved XP bank.
	if reward_xp > 0:
		PlayerStats.xp += reward_xp
	if reward_gold > 0 or reward_xp > 0:
		var receipt := preload("res://scenes/battle_reward/reward_feedback.gd").new()
		receipt.previous_xp_ratio = previous_xp_ratio
		receipt.previous_level = previous_level
		add_child(receipt)


func set_goldlabel(gold: int) -> void:
	_configured_gold = gold
	reward_gold = gold
	gold_label.text = "+%d" % gold
	

func set_xplabel(xp: int) -> void:
	_configured_xp = xp
	reward_xp = xp
	xp_label.text = "+%d" % xp


func show_defeat_choice(loss: int, accept: Callable) -> void:
	_awaiting_decision = true
	_accept_defeat = accept
	$RewardCard/ContinueButton.disabled = false
	hp_loss = loss
	$RewardCard/ContinueButton/Label.text = "结束远征"
	$RewardCard/ContinueButton.tooltip_text = ""
	$RewardCard/ContinueButton/Label.add_theme_font_size_override("font_size", 16)
	_retry_button.get_node("Label").add_theme_font_size_override("font_size", 16)
	_retry_button.show()
	$RewardCard/Hint.text = _retry_terms()
	_refresh_retry_availability()
	_refresh_feedback()

func _retry_terms() -> String:
	return GameLocale.text("重打奖励减半 · 再败士气 -3")

func _refresh_retry_availability() -> void:
	if not is_instance_valid(_retry_button) or not _awaiting_decision: return
	var room: Room = get_parent().get("loot_room")
	var bonus := roundi(MORALE.bonus_ratio(MORALE.combat_value(PlayerStats.hp, room, true)) * 100)
	_retry_preview.add_theme_color_override("font_color", CHAPTER_COLORS[chapter_index].accent)
	_retry_preview.text = GameLocale.text("士气加成") + " +%d%%    ·    " % bonus + GameLocale.format("免费刷新 %d", [PlayerStats.free_rerolls])
	_retry_button.disabled = PlayerStats.hp <= 0
	_retry_button.get_node("Label").text = "重打"
	_retry_button.tooltip_text = "士气耗尽" if PlayerStats.hp <= 0 else "免费返回备战"
	_retry_button.get_node("Label").modulate.a = 0.5 if _retry_button.disabled else 1.0

func set_outcome(won: bool, hp_lost: int, reason := "", _casualty_lost := 0, result_grade := "") -> void:
	UISounds.play(&"boss_victory" if won and str(get_parent().get_meta("encounter_kind", "normal")) == "boss" else &"victory" if won else &"defeat")
	get_parent().set_meta("encounter_resolved", true)
	was_victory = won
	_continued = false
	_open_run_summary = Callable()
	_awaiting_decision = false
	_accept_defeat = Callable()
	_retry_button.hide()
	$RewardCard/ContinueButton/Label.text = "继续"
	$RewardCard/ContinueButton.tooltip_text = ""
	$RewardCard/ContinueButton/Label.remove_theme_font_size_override("font_size")
	var kind := str(get_parent().get_meta("encounter_kind", "normal"))
	var room: Room = get_parent().get("loot_room")
	var retried := room != null and room.battle_retry_count > 0
	var amounts := ATTEMPTS.rewards(_configured_gold, _configured_xp, won, kind, result_grade, retried)
	reward_gold = amounts.x
	reward_xp = amounts.y
	$RewardCard/Hint.text = ""
	_first_position_hint(room)
	if PlayerStats.hp > 0:
		reward_xp += ATTEMPTS.extra_experience(room, won, kind, PlayerStats.difficulty_level, _configured_xp)
	gold_label.text = "+%d" % reward_gold
	xp_label.text = "+%d" % reward_xp
	$RewardCard/Title.text = "完胜" if result_grade == "perfect" else "完败" if result_grade == "crushing" else "战斗胜利" if won else "战斗失利"
	hp_loss = 0 if won else maxi(0, hp_lost)
	set_morale_change(-hp_loss)
	casualty_loss = 0
	_apply_outcome_colors()
	var outcome := str({"timeout": "战斗超时", "annihilation": "同归于尽", "commander": "士气耗尽"}.get(reason, ""))
	if reason == "timeout_health":
		outcome = "超时判定 · 剩余总血量领先" if won else "超时判定 · 敌方剩余总血量领先"
	elif reason == "timeout_tie":
		outcome = "超时判定 · 双方剩余总血量相同"
	$RewardCard/Outcome.text = outcome
	$RewardCard/ResultDiscription.text = "%d / %d" % [PlayerStats.hp, PlayerStats.max_hp]
	$RewardCard/Health/Bar.max_value = maxi(1, PlayerStats.max_hp)
	$RewardCard/Health/Bar.value = PlayerStats.hp
	$RewardCard/ContinueButton.disabled = PlayerStats.hp <= 0 or PlayerStats.run_finished
	_refresh_feedback()
