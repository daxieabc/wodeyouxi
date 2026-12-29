class_name Arena
extends Node2D

signal loot_changed

const CELL_SIZE := Vector2(64, 64)
const HALF_CELL_SIZE := Vector2(32, 32)
const CHAPTER_DATA := preload("res://data/campaign/chapter_data.gd")
const BATTLEFIELD := preload("res://scenes/arena/battlefield_layout.gd")
const EVOLUTION_PANEL := preload("res://scenes/arena/evolution_panel.gd")

@export var battle_stats: BattleStats
var chapter_index := 0
var floor_number := 1
var loot_room: Room
var evolution_panel: EVOLUTION_PANEL
var farewell_button: Button
var _loot_markers: Dictionary = {}

@onready var game_area: PlayArea = $GameArea
@onready var battle_grid: UnitGrid = $GameArea/BattleUnitGrid
@onready var item_bench: PlayArea = $ItemBench
@onready var item_handler: ItemHandler = $ItemHandler
@onready var unit_mover: UnitMover = $UnitMover
@onready var unit_spawner: UnitSpawner = $UnitSpawner
@onready var unit_combiner: UnitCombiner = $UnitCombiner
@onready var trait_tracker: TraitTracker = $TraitTracker
@onready var card_shop: CardShop = %CardShop
@onready var traits: Traits = %Traits
@onready var battle_header = $UI/BattleHeader
@onready var back_button: Button = $UI/BattleHeader/MenuButton
@onready var battle_reward: BattleReward = %BattleReward
@onready var arena_unit_grid: UnitGrid = $GameArea/ArenaUnitGrid
@onready var bench_unit_grid: UnitGrid = $Bench/BenchUnitGrid


func _ready() -> void:
	BATTLEFIELD.configure(self)
	# Keep the TileMaps for cell conversion and navigation, but replace their old art.
	$Visuals/Background.hide()
	$Visuals/Walls.hide()
	game_area.self_modulate.a = 0.0
	$Bench.self_modulate.a = 0.0
	var backdrop := preload("res://scenes/arena/battlefield_backdrop.gd").new()
	backdrop.name = "BattlefieldBackdrop"
	backdrop.chapter_index = chapter_index
	backdrop.board_rect = Rect2(game_area.position, Vector2(BATTLEFIELD.COLUMNS, BATTLEFIELD.ROWS) * CELL_SIZE)
	add_child(backdrop)
	move_child(backdrop, 0)
	var attack_range := preload("res://scenes/arena/attack_range_display.gd").new()
	attack_range.name = "AttackRangeDisplay"
	game_area.add_child(attack_range)
	game_area.move_child(attack_range, 0)
	var deployment_highlight := preload("res://scenes/arena/deployment_highlight.gd").new()
	deployment_highlight.name = "DeploymentHighlight"
	add_child(deployment_highlight)
	deployment_highlight.setup(self)
	# 绑定生成的unit的能力
	unit_spawner.unit_spawned.connect(unit_mover.setup_unit)
	unit_spawner.unit_spawned.connect(unit_combiner.queue_unit_combination_update.unbind(1))

	# 绑定战斗结束
	battle_reward.battle_reward_finish.connect(_after_battle_reward)
	card_shop.unit_bought.connect(unit_spawner.spawn_unit)
	trait_tracker.traits_changed.connect(traits.update_traits)
	traits.targets_changed.connect(card_shop._refresh_ownership)
	back_button.pressed.connect(_on_back_button_pressed)

	UnitNavigation.initialize(battle_grid, game_area)
	var blessing_management := preload("res://scenes/arena/blessing_management.gd").new()
	blessing_management.name = "BlessingManagement"
	$UI.add_child(blessing_management)
	blessing_management.setup(self)
	farewell_button = preload("res://scenes/arena/farewell_button.gd").new()
	farewell_button.name = "FarewellButton"
	$UI.add_child(farewell_button)
	farewell_button.setup(self)
	evolution_panel = EVOLUTION_PANEL.new()
	evolution_panel.name = "EvolutionPanel"
	add_child(evolution_panel)
	evolution_panel.setup(self)
	var viewport_layout := preload("res://scenes/arena/battle_viewport_layout.gd").new()
	viewport_layout.name = "BattleViewportLayout"
	add_child(viewport_layout)


func _exit_tree() -> void:
	GameSettings.apply_battle_timing(false)

func play_merge_feedback(unit: Unit, consumed_positions: PackedVector2Array) -> void:
	unit.animations.play_upgrade_flash(unit.stats.tier, consumed_positions)
	if unit.stats.tier == 3:
		evolution_panel._queue_refresh()

func apply_chapter(index: int) -> void:
	chapter_index = clampi(index, 0, CHAPTER_DATA.COUNT - 1)
	var tileset := load(CHAPTER_DATA.get_tileset_path(chapter_index)) as TileSet
	# All three atlases use the same coordinates, including ground, props and benches.
	for path: String in ["Visuals/Background", "Visuals/Walls", "GameArea", "Bench", "ItemBench"]:
		var layer := get_node(path) as TileMapLayer
		layer.tile_set = tileset
	battle_header.apply_chapter(chapter_index)
	var backdrop := get_node_or_null("BattlefieldBackdrop")
	if backdrop: backdrop.apply_chapter(chapter_index)
	traits.apply_chapter(chapter_index)
	evolution_panel.apply_chapter()
	$UI/CombatStatisticsPanel.apply_chapter(chapter_index)
	card_shop.apply_chapter(chapter_index)
	var controls := get_node_or_null("UI/BattleControls")
	if controls: controls.apply_chapter(chapter_index)
	item_bench.apply_chapter(chapter_index)
	$UI/StartBattleButton.apply_chapter(chapter_index)
	battle_reward.apply_chapter(chapter_index)


func set_floor(value: int, total_floors := -1) -> void:
	var total := total_floors if total_floors > 0 else CHAPTER_DATA.displayed_floor_count(chapter_index)
	floor_number = clampi(value, 1, total)


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main/main.tscn")


func _after_battle_reward() -> void:
	collect_ground_equipment()
	capture_party()


func drop_equipment(item: Item, death_position: Vector2, receipt: String) -> void:
	if not loot_room:
		loot_room = Room.new()
	var offset := Vector2(22 + (loot_room.ground_equipment.size() % 2) * 12, 10)
	var drop_position := (death_position + offset).clamp(game_area.global_position + Vector2(16, 16), game_area.global_position + Vector2(496, 368))
	if not preload("res://custom_nodes/combat_loot.gd").register_drop(loot_room, receipt, item, drop_position):
		return
	if item.grade >= 2: UISounds.loot(item)
	if receipt == "elite": loot_room.elite_reward_claimed = true
	# Reserve the receipt immediately. Physics callbacks may create the bench
	# Area2D on the next frame, without ever creating a ground pickup.
	if Engine.is_in_physics_frame():
		collect_ground_equipment.call_deferred()
		loot_changed.emit()
	else:
		collect_ground_equipment()


func restore_ground_equipment() -> void:
	if not loot_room: return
	preload("res://custom_nodes/combat_loot.gd").migrate_legacy(loot_room)
	collect_ground_equipment()


func collect_ground_equipment() -> int:
	if not loot_room: return 0
	var collected := 0
	for record: Dictionary in loot_room.ground_equipment.duplicate():
		if not item_handler.add_loot(record.item): continue
		var marker: Node = _loot_markers.get(record.receipt)
		if is_instance_valid(marker): marker.queue_free()
		_loot_markers.erase(record.receipt)
		loot_room.ground_equipment.erase(record)
		collected += 1
	if collected > 0:
		capture_party()
		loot_changed.emit()
	return collected


func capture_party() -> void:
	# A journey claim temporarily makes the saved party authoritative. Deferred
	# UI refreshes can still call this method while the old arena is frozen.
	if get_meta("event_reward_review",false): return
	# 保存场上player的所有棋子
	var all_units : Array[Unit] = arena_unit_grid.get_all_units() + bench_unit_grid.get_all_units()
	var saved_positions := {}
	for grid: UnitGrid in [arena_unit_grid, bench_unit_grid]:
		for tile: Vector2i in grid.units:
			var unit := grid.units[tile] as Unit
			if is_instance_valid(unit):
				var origin: Vector2 = BATTLEFIELD.SAVED_BENCH_ORIGIN if grid == bench_unit_grid else BATTLEFIELD.SAVED_BOARD_ORIGIN
				saved_positions[unit.get_instance_id()] = origin + Vector2(tile) * CELL_SIZE
	PlayerStats.update_current_units(all_units, saved_positions)
	# 保存物品栏上的物品
	PlayerStats.update_bench_items(item_bench.unit_grid)


func prepare_arena() -> void:
	$BattleViewportLayout.prepare_report(loot_room)
	battle_header.morale_panel.get_node("MoraleMeter").bind_room(loot_room)
	var shop_key := "%d:%d:%d" % [chapter_index,loot_room.row,loot_room.column] if loot_room else "arena:%d" % get_instance_id()
	preload("res://custom_nodes/recruit_service.gd").begin_battle_shop(shop_key)
	# Restore the complete formation before recomputing shop advice and traits.
	# Keep the final notifications synchronous so callers see the finished UI.
	card_shop.begin_update()
	var restoring_grids: Array[UnitGrid] = [arena_unit_grid, bench_unit_grid, unit_spawner.enemy_grid, item_bench.unit_grid]
	for grid: UnitGrid in restoring_grids: grid.begin_update()
	unit_spawner.game_state.current_phase = GameState.Phase.PREPARATION
	arena_unit_grid.set_blocked_deployment(battle_stats.blocked_deployment_cells)
	var counter_preview := get_node_or_null("EnemyCounterPreview")
	if counter_preview: counter_preview.queue_free()
	counter_preview = preload("res://scenes/arena/enemy_counter_preview.gd").new()
	counter_preview.name = "EnemyCounterPreview"
	add_child(counter_preview)
	counter_preview.setup(self)
	BATTLEFIELD.normalize_saved_party(self)
	preload("res://custom_nodes/blessing_cultivation.gd").restore_ready()
	$UI/BlessingManagement.restore_reservations()
	# 根据player_stats生成我方单位
	for unit_info: Dictionary in PlayerStats.current_units_info:
		var unit_stats : UnitStats = unit_info.get("state")
		var pos : Vector2 = unit_info.get("pos")
		if unit_stats != null and pos != null:
			pos = BATTLEFIELD.saved_position_for_display(pos, self)
			var new_unit := unit_spawner.spawn_player_unit(unit_stats, pos)
			# 恢复棋子上的物品
			if new_unit:
				new_unit.set_meta("party_id", unit_info.get("party_id", ""))
				var items: Array = unit_info.get("items", [])
				for item: Item in items:
					if item:
						new_unit.item_handler.add_item(item)

	# 根据battle_stats生成敌方单位
	var min_size = min(battle_stats.enemies.size(), battle_stats.enemies_position.size())
	for i in range(min_size):
		var enemy_stat = battle_stats.enemies[i]
		var tile_pos = battle_stats.enemies_position[i]
		unit_spawner.spawn_enemy_unit(enemy_stat, tile_pos)

	# 恢复物品栏上的物品
	_restore_bench_items()
	restore_ground_equipment()

	# 根据battle_stats设置胜利奖励
	battle_reward.set_goldlabel(battle_stats.roll_gold_reward(preload("res://custom_nodes/expedition_random.gd").room_rng(loot_room, "battle_reward")))
	battle_reward.get_node("RewardCard/Rewards/Gold").tooltip_text = preload("res://custom_nodes/enemy_settlement.gd").reward_description(battle_stats.enemies) if battle_stats.enemy_bounty_enabled else "训练挑战不结算普通战利品。"
	battle_reward.set_xplabel(battle_stats.xp_reward)
	for grid: UnitGrid in restoring_grids: grid.end_update()
	card_shop.end_update()
	$UI/BlessingManagement.refresh()
	var old_terrain := get_node_or_null("BattlefieldTerrain")
	if old_terrain:
		old_terrain.name = "RetiredBattlefieldTerrain"
		old_terrain.stop()
		old_terrain.hide()
		old_terrain.queue_free()
	var terrain := preload("res://scenes/arena/battlefield_terrain.gd").new()
	terrain.name = "BattlefieldTerrain"
	add_child(terrain)
	# Draw terrain over the board illustration and beneath actors/telegraphs.
	move_child(terrain, 1)
	terrain.setup(self)


func _restore_bench_items() -> void:
	var bench_item_scene: PackedScene = item_handler.bench_item_scene
	if not bench_item_scene or not item_bench:
		return
	var required := PlayerStats.bench_items_info.size()
	for info: Dictionary in PlayerStats.bench_items_info:
		var tile: Variant = info.get("tile")
		if tile is Vector2i and tile.x >= 0 and tile.x < 4 and tile.y >= 0:
			required = maxi(required, (tile.y + 1) * 4)
	item_bench.ensure_capacity(required)

	var item_grid: UnitGrid = item_bench.unit_grid
	var placements: Array[Dictionary] = []
	var pending: Array[Dictionary] = []
	var reserved: Dictionary = {}
	# Reserve saved positions before assigning space to tavern purchases or legacy saves.
	for item_info: Dictionary in PlayerStats.bench_items_info:
		if not item_info.get("item") is Item:
			continue
		var tile: Variant = item_info.get("tile")
		if tile is Vector2i and item_grid.can_place_unit(tile) and not reserved.has(tile):
			reserved[tile] = true
			placements.append({"item": item_info.item, "tile": tile})
		else:
			pending.append(item_info)
	for item_info: Dictionary in pending:
		for tile: Vector2i in item_grid.units:
			if not reserved.has(tile) and item_grid.can_place_unit(tile):
				reserved[tile] = true
				placements.append({"item": item_info.item, "tile": tile})
				break
	for placement: Dictionary in placements:
		var tile: Vector2i = placement.tile
		var bench_item: BenchItem = bench_item_scene.instantiate() as BenchItem
		item_bench.add_child(bench_item)
		bench_item.item = placement.item
		bench_item.item_bench = item_bench
		bench_item.current_tile = tile
		bench_item.global_position = item_bench.get_global_from_tile(tile)
		item_grid.add_unit(tile, bench_item)
