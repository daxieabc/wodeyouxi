class_name CardShop
extends Control

signal unit_bought(unit: UnitStats)

@export var unit_grids: Array[UnitGrid]
@export var offboard_mode := false
@export var compact_header_space := false

@onready var card_spawner:  = $SceneSpawner
@onready var shop_cards: VBoxContainer = %ShopCards

const CARD_CNT := 5
const RECRUIT = preload("res://custom_nodes/recruit_service.gd")
const ADVICE = preload("res://custom_nodes/formation_advisor.gd")
const GAME_STATE = preload("res://data/game_state/game_state.tres")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const FOREST_STYLE := preload("res://scenes/card_shop/forest_shop_style.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
var chapter_index := 0
var stone_texture: AtlasTexture
var _game_state: GameState = GAME_STATE
var lock_button: Button
var _last_gold := -1
var _offer_signature := ""
var _update_depth := 0
var _ownership_dirty := false

func begin_update() -> void:
	_update_depth += 1

func end_update() -> void:
	if _update_depth == 0: return
	_update_depth -= 1
	if _update_depth == 0 and _ownership_dirty:
		_ownership_dirty = false
		_refresh_ownership()


func _ready() -> void:
	if not offboard_mode: add_to_group("battle_recruit_shops")
	theme = MapArt.paper_theme()
	add_theme_stylebox_override("panel", _paper_style())
	PlayerStats.player_gold_changed.connect(_update_wallet)
	_update_wallet()
	RECRUIT.ensure_offers()
	_init_cards()
	lock_button = Button.new()
	lock_button.name = "LockButton"
	lock_button.custom_minimum_size = Vector2(44, 28)
	lock_button.toggle_mode = true
	lock_button.add_theme_font_size_override("font_size", 16)
	lock_button.tooltip_text = "保留商品和空位至下场战斗，随后自动解锁。"
	lock_button.set_meta("ui_sound", &"")
	lock_button.pressed.connect(_on_lock_button_pressed)
	$VBoxContainer/Header.add_child(lock_button)
	if compact_header_space:
		$VBoxContainer/Header/Title.clip_text = true
		for action: Button in $VBoxContainer/Actions.get_children():
			action.custom_minimum_size = Vector2(0, 32)
			action.clip_text = true
			action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	PlayerStats.recruit_changed.connect(refresh_from_state)
	PlayerStats.player_population_changed.connect(_refresh_ownership)
	for grid: UnitGrid in unit_grids:
		if is_instance_valid(grid) and not grid.unit_grid_changed.is_connected(_refresh_ownership):
			grid.unit_grid_changed.connect(_refresh_ownership)
	var arena := _find_arena()
	if arena:
		var storage_grid := arena.get_node("ItemBench/ItemUnitGrid") as UnitGrid
		if storage_grid: storage_grid.unit_grid_changed.connect(_refresh_ownership)
	_game_state.changed.connect(_refresh_ownership)
	refresh_from_state()
	if not offboard_mode: apply_chapter(chapter_index)

func _draw() -> void:
	if uses_battle_list():
		var header_line: float = $VBoxContainer.position.y + $VBoxContainer/Header.size.y + 1
		if chapter_index == 1:
			DESERT.draw_panel(self, header_line)
		elif chapter_index == 2:
			GRAVEYARD.draw_panel(self, header_line)
		else:
			draw_line(Vector2(10, header_line), Vector2(size.x - 10, header_line), FOREST_STYLE.RULE)
		return
	if stone_texture:
		preload("res://scenes/arena/pixel_battle_art.gd").draw(self,chapter_index,"panel",Rect2(Vector2.ZERO,size),16)
		draw_line(Vector2(12,35),Vector2(size.x-12,35),Color(STONE.palette(chapter_index).edge,.32),1)

func uses_battle_list() -> bool:
	return compact_header_space and not offboard_mode


func _paper_style() -> StyleBoxFlat:
	var paper := theme.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	paper.content_margin_left = 6 if compact_header_space else 12
	paper.content_margin_right = paper.content_margin_left
	paper.content_margin_top = 6
	paper.content_margin_bottom = 6
	return paper


func apply_chapter(index: int) -> void:
	chapter_index = clampi(index,0,2)
	stone_texture = STONE.texture(chapter_index,"panel")
	if not is_node_ready(): return
	var battle_list := uses_battle_list()
	var list_colors := FOREST_STYLE.colors(chapter_index)
	if battle_list:
		add_theme_stylebox_override("panel", FOREST_STYLE.panel(chapter_index))
	else:
		var paper := _paper_style()
		paper.bg_color = Color.TRANSPARENT
		paper.set_border_width_all(0)
		paper.shadow_size = 0
		add_theme_stylebox_override("panel", paper)
	var p := STONE.palette(chapter_index)
	var title: Label = $VBoxContainer/Header/Title
	var wallet: Label = %GoldLabel
	var header: HBoxContainer = $VBoxContainer/Header
	STONE.mark_label(title, list_colors.ink if battle_list else p.ink)
	STONE.mark_label(wallet, list_colors.price if battle_list else p.accent)
	header.custom_minimum_size.y = 32 if battle_list else 28
	shop_cards.add_theme_constant_override("separation", 1 if battle_list else 4)
	lock_button.custom_minimum_size = Vector2(38, 26) if battle_list else Vector2(44, 28)
	lock_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER if battle_list else Control.SIZE_FILL
	for label: Label in [title, wallet]:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if battle_list else VERTICAL_ALIGNMENT_TOP
	if battle_list:
		header.add_theme_constant_override("separation", 4)
		wallet.remove_theme_font_override("font")
		wallet.add_theme_font_size_override("font_size", 16)
		lock_button.add_theme_font_override("font", FOREST_STYLE.SMALL_FONT)
		lock_button.add_theme_font_size_override("font_size", 12)
	else:
		header.remove_theme_constant_override("separation")
		wallet.remove_theme_font_override("font")
		wallet.remove_theme_font_size_override("font_size")
		lock_button.remove_theme_font_override("font")
		lock_button.add_theme_font_size_override("font_size", 16)
	for card: UnitCard in shop_cards.get_children(): card.apply_chapter(chapter_index)
	for button: Button in [lock_button,$VBoxContainer/Actions/RerollButton,$VBoxContainer/Actions/XPButton]:
		if battle_list:
			if button != lock_button:
				preload("res://scenes/ui/localized_layout.gd").bind(button, Vector2(88, 0), 16)
			var fill: Color = list_colors.xp if button == $VBoxContainer/Actions/XPButton else list_colors.button
			var edges := [Color("4a594a"), DESERT.DARK, GRAVEYARD.DARK]
			FOREST_STYLE.button(button, fill, FOREST_STYLE.LIGHT_TEXT, edges[chapter_index])
		else:
			button.remove_theme_stylebox_override("hover_pressed")
			button.remove_theme_color_override("font_hover_pressed_color")
			preload("res://scenes/arena/pixel_battle_art.gd").button(button,chapter_index)
	queue_redraw()


func _update_wallet() -> void:
	%GoldLabel.text = "金币 %d" % PlayerStats.gold
	if _last_gold >= 0 and _last_gold != PlayerStats.gold:
		preload("res://scenes/ui/ui_motion.gd").emphasize(%GoldLabel)
	_last_gold = PlayerStats.gold
	%GoldLabel.mouse_filter = Control.MOUSE_FILTER_PASS
	%GoldLabel.tooltip_text = preload("res://custom_nodes/expedition_economy.gd").wallet_hint()


func _init_cards() -> void:
	for i in CARD_CNT:
		var new_card := card_spawner.spawn_scene(shop_cards) as UnitCard
		
		if compact_header_space: new_card.fit_battle_header_space()
		new_card.unit_grids = unit_grids
		new_card.unit_bought.connect(_on_unit_bought.bind(i))
		new_card.custom_purchase = _try_custom_purchase.bind(new_card, i)


func refresh_from_state() -> void:
	if not is_node_ready():
		return
	var offers := RECRUIT.get_offers()
	var identities: PackedStringArray = []
	for offer in offers:
		identities.append(offer.get_unit_id() if offer else "")
	var signature := ",".join(identities)
	for index in mini(shop_cards.get_child_count(), offers.size()):
		var card := shop_cards.get_child(index) as UnitCard
		card.set_offer(offers[index], RECRUIT.is_bought(index), false)
	if lock_button:
		lock_button.set_pressed_no_signal(PlayerStats.recruit_state.get("locked", false))
		lock_button.text = "已锁" if lock_button.button_pressed else "锁定"
	_refresh_ownership()
	if signature != _offer_signature:
		for index in shop_cards.get_child_count():
			shop_cards.get_child(index).animate_offer(index * 0.035)
		_offer_signature = signature


func _refresh_ownership() -> void:
	if not is_node_ready(): return
	if _update_depth > 0:
		_ownership_dirty = true
		return
	var unlocked := preload("res://custom_nodes/hero_progression.gd").get_unlocked_ids()
	var counts := {}
	var merge_candidates: Array = []
	var deployed: Array = []
	if offboard_mode or unit_grids.is_empty():
		for info: Dictionary in PlayerStats.current_units_info:
			var stats := info.get("state") as UnitStats
			if stats:
				var id := stats.get_unit_id()
				counts[id] = int(counts.get(id, 0)) + stats.get_combined_unit_count()
				merge_candidates.append(stats)
				var layout = preload("res://scenes/arena/battlefield_layout.gd")
				var tile := Vector2i(((Vector2(info.get("pos", Vector2.ZERO)) - layout.SAVED_BOARD_ORIGIN) / layout.CELL_SIZE).floor())
				if layout.PLAYER_BOUNDS.has_point(tile): deployed.append(stats)
	else:
		# Live grids are authoritative in the Arena. A saved snapshot can still
		# contain the last animal just sold or consumed by an animated merge.
		var seen := {}
		for grid: UnitGrid in unit_grids:
			if not is_instance_valid(grid): continue
			for candidate in grid.units.values():
				var unit := candidate as Unit
				if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_in_group("units") or seen.has(unit): continue
				seen[unit] = true
				if unit.item_handler and not unit.item_handler.items_changed.is_connected(_refresh_ownership):
					unit.item_handler.items_changed.connect(_refresh_ownership)
				var id := unit.stats.get_unit_id()
				counts[id] = int(counts.get(id, 0)) + unit.stats.get_combined_unit_count()
				if grid.unit_grid_name == "arena": deployed.append(unit.stats)
				if not _game_state.is_battling() or grid.unit_grid_name != "arena": merge_candidates.append(unit.stats)
	var arena := _find_arena()
	var hints := ADVICE.matchup_hints(arena.battle_stats, deployed) if arena and _game_state.current_phase == GameState.Phase.PREPARATION else {}
	for card: UnitCard in shop_cards.get_children():
		card.owned_count = int(counts.get(card.unit_stats.get_unit_id(), 0)) if card.unit_stats else 0
		var advice: Dictionary = ADVICE.forecast(card.unit_stats, merge_candidates, deployed, unlocked)
		if card.unit_stats: advice["matchup"] = hints.get(card.unit_stats.get_unit_id(), "")
		_verify_upgrade_advice(card.unit_stats, advice)
		card.set_formation_advice(advice, false)
	_update_availability(unlocked)

func _verify_upgrade_advice(offer: UnitStats, advice: Dictionary) -> void:
	if int(advice.get("upgrade_tier", 0)) == 0: return
	var original: Array = []
	var plan: Dictionary
	if offboard_mode or unit_grids.is_empty():
		original = PlayerStats.current_units_info.map(func(info): return info.state)
		plan = RECRUIT.plan_purchase(PlayerStats.current_units_info, PlayerStats.bench_items_info, offer)
	else:
		var arena := _find_arena()
		if not arena or not arena.is_node_ready(): return
		var bench_only := _game_state.is_battling()
		var units := _purchase_units(arena, bench_only)
		original = units.map(func(unit): return unit.stats)
		plan = _plan_live_purchase(arena, units, offer, bench_only)
	var tier := 0
	if str(plan.get("error", "")).is_empty():
		for info: Dictionary in plan.get("party", []):
			var source := int(info.source_index)
			var previous_tier: int = original[source].tier if source >= 0 and source < original.size() else 1
			if info.state.get_unit_id() == offer.get_unit_id() and info.state.tier > previous_tier:
				tier = maxi(tier, info.state.tier)
	if tier < int(advice.upgrade_tier):
		advice.upgrade_tier = tier
		advice.warning = str(plan.error) if not str(plan.get("error", "")).is_empty() else "装备区已满，更高星级合成暂缓。"


func _on_unit_bought(unit: UnitStats, index: int) -> void:
	if RECRUIT.mark_bought(index):
		unit_bought.emit(unit)

func _on_lock_button_pressed() -> void:
	var was_locked := bool(PlayerStats.recruit_state.get("locked", false))
	RECRUIT.set_locked(lock_button.button_pressed)
	if was_locked != bool(PlayerStats.recruit_state.get("locked", false)):
		UISounds.play(&"shop_latch")

func _on_reroll_button_pressed() -> void:
	refresh_from_state()

func _update_availability(unlocked_ids: Variant = null) -> void:
	if not is_node_ready() or not is_inside_tree() or is_queued_for_deletion():
		return
	var unlocked: Array[String] = preload("res://custom_nodes/hero_progression.gd").get_unlocked_ids() if unlocked_ids == null else unlocked_ids
	var arena := _find_arena()
	var reward := arena.get_node_or_null("BattleReward") as CanvasItem if arena else null
	var blocked := PlayerStats.gambling_active or PlayerStats.run_finished or (not offboard_mode and (_game_state.current_phase not in [GameState.Phase.PREPARATION, GameState.Phase.BATTLE] or (reward and reward.visible)))
	var full_combat_bench: bool = not blocked and not offboard_mode and _game_state.is_battling() and arena != null and arena.is_node_ready() and is_instance_valid(arena.bench_unit_grid) and arena.bench_unit_grid.is_grid_full()
	var units: Array[Unit] = []
	if full_combat_bench: units = _purchase_units(arena, true)
	for card in shop_cards.get_children():
		card.purchase_locked = blocked
		card.purchase_block_reason = ""
		if full_combat_bench and card.unit_stats and not card.bought:
			var plan := _plan_live_purchase(arena, units, card.unit_stats, true)
			card.purchase_locked = not plan.error.is_empty()
			if card.purchase_locked:
				card.purchase_block_reason = "备战席已满" if plan.error == "备战席已满，该动物无法在备战席合成。" else "合成空间不足"
		card.update(unlocked)
		if card.unit_stats and not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("buy", card.unit_stats.get_unit_id()):
			card.purchase_locked = true
			card.purchase_block_reason = "稍后练习"
			card.update(unlocked)
	$VBoxContainer/Actions/RerollButton.visible = not offboard_mode
	$VBoxContainer/Actions/RerollButton.refresh_locked = offboard_mode or blocked
	$VBoxContainer/Actions/RerollButton._on_player_stats_changed()
	if lock_button:
		lock_button.disabled = blocked or not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("lock")

func _try_custom_purchase(card: UnitCard, index: int) -> bool:
	if card.unit_stats and not preload("res://custom_nodes/battle_tutorial_rules.gd").allows("buy", card.unit_stats.get_unit_id()): return true
	if get_tree().paused or PlayerStats.gambling_active or PlayerStats.run_finished or (not offboard_mode and _game_state.current_phase not in [GameState.Phase.PREPARATION, GameState.Phase.BATTLE]):
		return true
	if not card.unit_stats or PlayerStats.gold < RECRUIT.BLESSING.purchase_price(card.unit_stats) or not RECRUIT.INVENTORY.can_claim_offer(index, card.unit_stats.get_unit_id()):
		refresh_from_state()
		return true
	if offboard_mode:
		if not RECRUIT.purchase_offboard(index):
			UISounds.play(&"error")
			TooltipHandler.show_timed_popup("招募无法完成：检查棋盘、候补席、装备区空间或动物库存。", 2.0)
		else:
			UISounds.play_stream(card.buy_sound)
			WorldSounds.personality(card.unit_stats)
		return true
	var arena := _find_arena()
	if not arena or arena.battle_reward.visible or not is_visible_in_tree():
		return true
	var bench_only := _game_state.is_battling()
	var charged_price := RECRUIT.BLESSING.purchase_price(card.unit_stats)
	var purchase_stats := RECRUIT.BLESSING.purchase_copy(card.unit_stats, charged_price)
	# Departing merge sprites do not own deployment space anymore.
	for grid: UnitGrid in unit_grids:
		for tile: Vector2i in grid.units:
			var outgoing := grid.units[tile] as Unit
			if is_instance_valid(outgoing) and (outgoing.is_queued_for_deletion() or not outgoing.is_in_group("units")):
				grid.remove_unit(tile)
	var units := _purchase_units(arena, bench_only)
	var plan := _plan_live_purchase(arena, units, purchase_stats, bench_only)
	var merges_immediately: bool = plan.error.is_empty() and not plan.get("merges", []).is_empty()
	if not bench_only and not merges_immediately and (not arena.bench_unit_grid.is_grid_full() or not arena.arena_unit_grid.is_grid_full()):
		# Reserve capacity and consume the exact visible offer before spawning.
		# Non-merging purchases (including equipment-blocked upgrades) still
		# occupy a free cell. A valid merge uses the existing copies' locations
		# before spawning, so a fresh leftmost reserve cell cannot steal it.
		if not RECRUIT.INVENTORY.claim_offer(index, card.unit_stats.get_unit_id()):
			return true
		var purchased := arena.unit_spawner.spawn_unit(purchase_stats)
		if not purchased:
			PlayerStats.recruit_state.bought[index] = false
			RECRUIT.INVENTORY.return_copies(card.unit_stats.get_unit_id(), 1)
			return true
		PlayerStats.gold -= charged_price
		RECRUIT.BLESSING.purchased(card.unit_stats, charged_price)
		card.bought = true
		arena.capture_party()
		PlayerStats.recruit_changed.emit()
		UISounds.play_stream(card.buy_sound)
		WorldSounds.personality(purchased.stats)
		return true
	# Combat always uses an atomic reserve-only purchase. Never give the planner
	# the hidden deployed originals that own the currently fighting copies.
	if not plan.error.is_empty():
		UISounds.play(&"error")
		TooltipHandler.show_timed_popup(plan.error, 2.0)
		return true
	if not RECRUIT.INVENTORY.claim_offer(index, card.unit_stats.get_unit_id()):
		return true
	# The automatic combiner may already hold callbacks for these same units.
	# Its snapshot is invalid once this immediate transaction changes tiers.
	arena.unit_combiner.cancel_pending_combinations()
	# The planner records every actual merge in order, including cascades.
	# Transfer instance promises before removing any participating live nodes.
	var merge_positions: Dictionary[int, PackedVector2Array] = {}
	for merge: Dictionary in plan.get("merges", []):
		var survivor_index := int(merge.survivor)
		if survivor_index < 0: continue
		var origins: PackedVector2Array = merge_positions.get(survivor_index, PackedVector2Array())
		for source: int in merge.consumed:
			if source < 0: continue
			origins.append(units[source].skin.global_position)
			origins.append_array(merge_positions.get(source, PackedVector2Array()))
			merge_positions.erase(source)
		merge_positions[survivor_index] = origins
	var retained := {}
	var upgraded_sources := PackedInt32Array()
	var upgraded_tier := 0
	for info: Dictionary in plan.party:
		retained[int(info.source_index)] = true
	for source in units.size():
		if retained.has(source):
			continue
		var consumed := units[source]
		for grid: UnitGrid in unit_grids:
			for tile: Vector2i in grid.units:
				if grid.units[tile] == consumed:
					grid.remove_unit(tile)
		consumed.remove_from_group("units")
		consumed.hide()
		consumed.drag_and_drop.enabled = false
		consumed.item_handler.equipped_items.clear()
		consumed.queue_free()
	for info: Dictionary in plan.party:
		if info.source_index < 0:
			arena.unit_spawner.spawn_unit(info.state)
			continue
		var survivor := units[int(info.source_index)]
		if survivor.stats.tier == info.state.tier:
			continue
		# Keep the existing stats object so the sprite retains its facing, clip,
		# position and scale while its tier-specific art refreshes.
		survivor.stats.permanent_attack = info.state.permanent_attack
		survivor.stats.permanent_health = info.state.permanent_health
		survivor.stats.permanent_healing = info.state.permanent_healing
		survivor.stats.permanent_power = info.state.permanent_power
		survivor.stats.purchase_discount = info.state.purchase_discount
		survivor.stats.personal_training = info.state.personal_training.duplicate(true)
		survivor.stats.tier = info.state.tier
		upgraded_sources.append(int(info.source_index))
		upgraded_tier = maxi(upgraded_tier, survivor.stats.tier)
		survivor.item_handler.equipped_items.assign(info.items)
		survivor.item_handler._reindex()
		survivor.item_handler.items_changed.emit()
	for overflow_index in range(arena.item_bench.unit_grid.get_all_occupied_tiles().size(), plan.items.size()):
		var bench_item := arena.item_handler.bench_item_scene.instantiate() as BenchItem
		arena.item_bench.add_child(bench_item)
		bench_item.item = plan.items[overflow_index].item
		bench_item.item_bench = arena.item_bench
		bench_item.current_tile = arena.item_bench.unit_grid.get_first_empty_tile()
		bench_item.global_position = arena.item_bench.get_global_from_tile(bench_item.current_tile)
		arena.item_bench.unit_grid.add_unit(bench_item.current_tile, bench_item)
	PlayerStats.gold -= charged_price
	RECRUIT.BLESSING.purchased(card.unit_stats, charged_price)
	card.bought = true
	arena.capture_party()
	for source in upgraded_sources:
		var survivor := units[source]
		arena.play_merge_feedback(survivor, merge_positions.get(source, PackedVector2Array()))
	arena.unit_combiner.queue_unit_combination_update()
	PlayerStats.recruit_changed.emit()
	UISounds.play_stream(card.buy_sound)
	if upgraded_tier >= 2: UISounds.upgrade(upgraded_tier)
	WorldSounds.personality(card.unit_stats)
	return true

func _purchase_units(arena: Arena, bench_only: bool) -> Array[Unit]:
	var units: Array[Unit] = arena.bench_unit_grid.get_all_units() if bench_only else arena.arena_unit_grid.get_all_units() + arena.bench_unit_grid.get_all_units()
	return units.filter(func(unit: Unit): return is_instance_valid(unit) and unit.is_in_group("units") and not unit.is_queued_for_deletion())

func _plan_live_purchase(arena: Arena, units: Array[Unit], unit_stats: UnitStats, bench_only: bool) -> Dictionary:
	var party: Array[Dictionary] = []
	var layout := preload("res://scenes/arena/battlefield_layout.gd")
	for unit in units:
		# Grid ownership is authoritative. Scaled display positions can fall a
		# fraction below a cell boundary and make a full bench appear empty.
		var tile: Variant = arena.bench_unit_grid.units.find_key(unit)
		var origin: Vector2 = layout.SAVED_BENCH_ORIGIN
		if tile == null:
			tile = arena.arena_unit_grid.units.find_key(unit)
			origin = layout.SAVED_BOARD_ORIGIN
		if tile == null: return {"error": "棋子正在移动，请稍后再试。"}
		party.append({"state": unit.stats, "pos": origin + Vector2(tile) * layout.CELL_SIZE, "items": unit.item_handler.equipped_items.duplicate()})
	var items: Array[Dictionary] = []
	for stored in arena.item_bench.unit_grid.units.values():
		if is_instance_valid(stored) and not stored.is_queued_for_deletion():
			items.append({"item": stored.item})
	return RECRUIT.plan_purchase(party, items, unit_stats, 1, layout.SAVED_BOARD_ORIGIN, layout.SAVED_BENCH_ORIGIN, arena.item_bench.unit_grid.units.size(), arena.arena_unit_grid.blocked_deployment_cells, bench_only)

func _find_arena() -> Arena:
	var node := get_parent()
	while node:
		if node is Arena:
			return node as Arena
		node = node.get_parent()
	return null
