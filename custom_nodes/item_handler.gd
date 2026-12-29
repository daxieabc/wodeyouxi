class_name ItemHandler
extends Node

signal item_removed(item: Item)
signal items_changed

const MAX_ITEMS_HELD := 3
const GAME_STATE = preload("res://data/game_state/game_state.tres")
static var _transaction_active := false

@export var item_db: ItemDB
@export var equipped_items: Array[Item] = []
@export var item_bench: PlayArea
@export var bench_item_scene: PackedScene
var last_error := ""


func _ready() -> void:
	_reindex()


static func get_item_limit(stats: UnitStats = null) -> int:
	return clampi(stats.tier, 1, MAX_ITEMS_HELD) if stats else 1


func capacity() -> int:
	var owner_node := get_parent()
	return get_item_limit(owner_node.stats) if owner_node is Unit or owner_node is BattleUnit else 1


static func equipment_locked() -> bool:
	var state: GameState = GAME_STATE
	return state.current_phase not in [GameState.Phase.PREPARATION, GameState.Phase.BATTLE] or PlayerStats.gambling_active


static func preparation_locked() -> bool:
	# Buying experience, selling animals and formation changes retain their
	# original preparation-only rule independently of live equipment changes.
	var state: GameState = GAME_STATE
	return state.current_phase != GameState.Phase.PREPARATION or equipment_locked()


func _fail(message: String) -> bool:
	last_error = message
	return false


func _is_preparation_owner() -> bool:
	var unit := get_parent() as Unit
	return is_inside_tree() and is_instance_valid(unit) and unit.is_in_group("units") and not unit.is_queued_for_deletion() and unit.stats != null and unit.stats.team == UnitStats.Team.PLAYER and unit.is_visible_in_tree() and _owner_arena() != null


func _owner_arena() -> Arena:
	var ancestor := get_parent()
	while ancestor and not ancestor is Arena: ancestor = ancestor.get_parent()
	return ancestor as Arena if ancestor and not ancestor.is_queued_for_deletion() else null


func _is_managed_owner() -> bool:
	var arena := _owner_arena()
	if not is_inside_tree() or not arena: return false
	var actor := get_parent()
	var state: GameState = GAME_STATE
	if actor is Unit:
		if not _is_preparation_owner(): return false
		# During combat only reserves remain editable preparation actors. The
		# deployed source is hidden and its live BattleUnit owns interaction.
		return arena.bench_unit_grid.units.values().has(actor) or (state.current_phase == GameState.Phase.PREPARATION and arena.arena_unit_grid.units.values().has(actor))
	if not actor is BattleUnit or state.current_phase != GameState.Phase.BATTLE: return false
	if actor.is_dying or actor.combat_finished or actor.is_queued_for_deletion() or not actor.is_visible_in_tree() or not actor.stats or actor.stats.health <= 0 or actor.stats.team != UnitStats.Team.PLAYER: return false
	if not actor.is_in_group("player_units") or actor.get_meta("temporary_unit", false): return false
	var source_ref: WeakRef = actor.get_meta("source_unit", null)
	var source := source_ref.get_ref() as Unit if source_ref else null
	return is_instance_valid(source) and arena.arena_unit_grid.units.values().has(source) and arena.get_node("GameArea/BattleUnitGrid").units.values().has(actor)


func _sync_preparation_inventory() -> void:
	# Publish both final arrays before any observer can save a transfer. Combat
	# loadouts are mirrors of the same physical resources, never cloned loot.
	var actor := get_parent() as BattleUnit
	if not actor: return
	var source_ref: WeakRef = actor.get_meta("source_unit", null)
	var source := source_ref.get_ref() as Unit if source_ref else null
	if not is_instance_valid(source): return
	source.item_handler.equipped_items.assign(equipped_items)
	source.item_handler._reindex()


func can_receive_item(item: Item) -> bool:
	last_error = ""
	if _transaction_active or equipment_locked(): return _fail("当前无法调整装备。")
	if not item or not _is_managed_owner(): return _fail("请选择己方存活动物或候补席中的动物。")
	if equipped_items.has(item): return _fail("这件装备已经在该动物身上。")
	if equipped_items.size() >= capacity(): return _fail("该动物的装备槽已满，升星后可增加装备槽。")
	return true


func _reindex() -> void:
	equipped_items = equipped_items.filter(func(item: Item): return item != null)
	var seen: Array[Item] = []
	for index in equipped_items.size():
		# Legacy serialized arrays may share a Resource between physical slots.
		if seen.has(equipped_items[index]): equipped_items[index] = equipped_items[index].duplicate(true)
		seen.append(equipped_items[index])
		equipped_items[index].equip_index = index


func add_item(new_item: Item) -> bool:
	last_error = ""
	if not can_receive_item(new_item): return false
	# Crafting is an explicit merchant transaction. Dropping onto an animal must
	# never consume another worn item, including during a live battle.
	return _try_equipping_item(new_item)


func _remove_item(idx: int) -> void:
	var item := equipped_items[idx]
	equipped_items.remove_at(idx)
	_reindex()
	_sync_preparation_inventory()
	item_removed.emit(item)


func copy_items_to(other_handler: ItemHandler) -> void:
	# Both lists refer to the same physical items. This keeps per-battle charges
	# and cooldowns intact when gear is moved between a fighter and reserves.
	other_handler.equipped_items.assign(equipped_items)
	other_handler._reindex()
	other_handler.items_changed.emit()


func return_items_from_unit(unit: Unit) -> bool:
	last_error = ""
	if not is_instance_valid(unit) or not unit.item_handler: return _fail("这只动物已不存在。")
	var owner_handler := unit.item_handler
	var state: GameState = GAME_STATE
	if owner_handler._transaction_active or equipment_locked() or state.current_phase != GameState.Phase.PREPARATION or not owner_handler._is_preparation_owner():
		return _fail("只能在备战时送别己方伙伴。")
	var returning := owner_handler.equipped_items.duplicate()
	if returning.is_empty(): return true
	var bench := _resolve_bench()
	# Selling always returns the actual physical resources, including event gifts.
	# Allocate another page if necessary before transferring ownership or selling.
	if is_instance_valid(bench) and bench.has_method("ensure_free_slots"):
		if not bench.ensure_free_slots(returning.size()): return _fail("无法扩展装备台，棋子和装备均已保留。")
	var result := owner_handler._unequip_all_to(bench)
	last_error = unit.item_handler.last_error
	if result and bench.has_method("set_page"):
		for tile: Vector2i in bench.unit_grid.units:
			var stored := bench.unit_grid.units[tile] as BenchItem
			if is_instance_valid(stored) and stored.item == returning[0]:
				bench.set_page(bench.page_for_tile(tile))
				break
	return result


func can_manage_item(item: Item) -> bool:
	if _transaction_active or equipment_locked() or not item or not equipped_items.has(item) or not is_inside_tree():
		return false
	return _is_managed_owner()


func transfer_item(item: Item, target_handler: ItemHandler) -> bool:
	last_error = ""
	if not can_manage_item(item): return _fail("当前无法移动这件装备。")
	if not is_instance_valid(target_handler) or target_handler == self: return _fail("请选择另一只己方动物。")
	if _owner_arena() != target_handler._owner_arena(): return _fail("只能转交给当前战场的己方动物。")
	if not target_handler.can_receive_item(item): return _fail(target_handler.last_error)
	# Validate both owners before changing either list. No add/recipe path is used:
	# moving an already finished item never crafts or consumes another item.
	_transaction_active = true
	equipped_items.erase(item)
	target_handler.equipped_items.append(item)
	_reindex()
	target_handler._reindex()
	_sync_preparation_inventory()
	target_handler._sync_preparation_inventory()
	item_removed.emit(item)
	items_changed.emit()
	target_handler.items_changed.emit()
	_transaction_active = false
	return true


func unequip_item_to(item: Item, bench: PlayArea, tile: Vector2i) -> bool:
	last_error = ""
	if not can_manage_item(item): return _fail("当前无法卸下这件装备。")
	if bench != _resolve_bench(): return _fail("请选择当前装备仓库。")
	if not is_instance_valid(bench) or not bench.unit_grid or not bench.unit_grid.can_place_unit(tile): return _fail("该位置没有空位，装备已保留。")
	var node := _make_bench_item(item)
	if not node: return _fail("无法放入装备仓库，装备已保留。")
	var blocked := bench.unit_grid.is_blocking_signals()
	_transaction_active = true
	bench.unit_grid.set_block_signals(true)
	equipped_items.erase(item)
	_reindex()
	_commit_bench_item(bench, node, tile)
	_sync_preparation_inventory()
	item_removed.emit(item)
	items_changed.emit()
	_publish_storage_transaction(bench, blocked)
	return true


func unequip_all() -> bool:
	return _unequip_all_to(_resolve_bench())


func _unequip_all_to(bench: PlayArea) -> bool:
	last_error = ""
	if _transaction_active or equipment_locked() or not _is_managed_owner(): return _fail("当前无法卸下这只动物的装备。")
	if equipped_items.is_empty(): return true
	if not is_instance_valid(bench) or _free_slots(bench) < equipped_items.size(): return _fail("装备仓库空位不足，所有装备均已保留。")
	# Stage all nodes before publishing any ownership change, allowing a complete
	# rollback if a scene cannot be instantiated or an unexpected slot conflict occurs.
	var staged: Array[BenchItem] = []
	for item in equipped_items:
		var node := _make_bench_item(item)
		if not node:
			for previous in staged: previous.free()
			return _fail("无法放入装备仓库，所有装备均已保留。")
		staged.append(node)
	var tiles: Array[Vector2i] = []
	for tile: Vector2i in bench.unit_grid.units:
		if not bench.unit_grid.is_tile_occupied(tile): tiles.append(tile)
	var removed := equipped_items.duplicate()
	var blocked := bench.unit_grid.is_blocking_signals()
	_transaction_active = true
	bench.unit_grid.set_block_signals(true)
	equipped_items.clear()
	for index in staged.size(): _commit_bench_item(bench, staged[index], tiles[index])
	_sync_preparation_inventory()
	for item in removed: item_removed.emit(item)
	items_changed.emit()
	_publish_storage_transaction(bench, blocked)
	return true


func _publish_storage_transaction(bench: PlayArea, was_blocked: bool) -> void:
	# Both source loadout and every destination cell are final before observers
	# can capture a save. Keep nested equipment commands locked during callbacks.
	bench.unit_grid.set_block_signals(was_blocked)
	if not was_blocked: bench.unit_grid.unit_grid_changed.emit()
	_transaction_active = false


func unequip_item(item: Item) -> bool:
	var bench := _resolve_bench()
	if not bench: return _fail("装备仓库不存在。")
	return unequip_item_to(item, bench, bench.unit_grid.get_first_empty_tile())


func discard_item(item: Item) -> bool:
	if not can_manage_item(item):
		return false
	_remove_item(equipped_items.find(item))
	items_changed.emit()
	return true


func _resolve_bench() -> PlayArea:
	if is_instance_valid(item_bench) and item_bench.is_inside_tree():
		return item_bench
	var ancestor := get_parent()
	while ancestor:
		var candidate := ancestor.get_node_or_null("ItemBench") as PlayArea
		if candidate:
			return candidate
		ancestor = ancestor.get_parent()
	return null


func _free_slots(bench: PlayArea) -> int:
	return bench.unit_grid.units.size() - bench.unit_grid.get_all_occupied_tiles().size()


func add_loot(item: Item) -> bool:
	if _transaction_active or not item:
		return false
	item = preload("res://custom_nodes/equipment_catalog.gd").migrate_item(item)
	var bench := _resolve_bench()
	if not bench:
		return false
	if bench.has_method("ensure_free_slots"):
		if not bench.ensure_free_slots(1): return false
	elif _free_slots(bench) == 0:
		return false
	var tile := bench.unit_grid.get_first_empty_tile()
	if not _place_on_bench(bench, item):
		return false
	# Bring automatic loot into view; a live drag keeps its current page stable.
	if bench.has_method("page_for_tile"): bench.set_page(bench.page_for_tile(tile))
	return true


func _place_on_bench(bench: PlayArea, item: Item, tile := Vector2i(-1,-1)) -> bool:
	if not is_instance_valid(bench) or not bench.unit_grid or not item:
		return false
	if tile == Vector2i(-1,-1): tile = bench.unit_grid.get_first_empty_tile()
	if not bench.unit_grid.can_place_unit(tile): return false
	var node := _make_bench_item(item)
	if not node: return false
	_commit_bench_item(bench, node, tile)
	return true


func _make_bench_item(item: Item) -> BenchItem:
	if not item: return null
	var scene := bench_item_scene if bench_item_scene else load("res://scenes/bench_item/bench_item.tscn") as PackedScene
	if not scene: return null
	var node := scene.instantiate() as BenchItem
	if not node: return null
	node.item = item
	return node


func _commit_bench_item(bench: PlayArea, node: BenchItem, tile: Vector2i) -> void:
	node.item_bench = bench
	node.current_tile = tile
	bench.add_child(node)
	node.global_position = bench.get_global_from_tile(node.current_tile)
	bench.unit_grid.add_unit(node.current_tile, node)


func _try_equipping_item(item: Item) -> bool:
	if not item: return _fail("这件装备已不存在。")
	if equipped_items.size() >= capacity():
		return _fail("该动物的装备槽已满，升星后可增加装备槽。")

	equipped_items.append(item)
	equipped_items[-1].equip_index = equipped_items.size()-1
	_sync_preparation_inventory()
	items_changed.emit()
	return true
