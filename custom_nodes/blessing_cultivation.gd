extends RefCounted
## Nursery animals and sprouts belong to this save ledger, never the animal roster.
const LAYOUT := preload("res://scenes/arena/battlefield_layout.gd")
const INVENTORY := preload("res://custom_nodes/recruit_inventory.gd")
const REPLACEMENTS := preload("res://data/roster/animal_replacements.gd")
const EMPTY := Vector2i(-1, -1)

static func state() -> Dictionary:
	var choices: Dictionary = PlayerStats.chapter_blessing_choices
	if not choices.get("_cultivation") is Dictionary:
		choices["_cultivation"] = {"used":0, "nests":[], "sprouts":[], "completed":{}, "garden_granted":false}
	var data: Dictionary = choices["_cultivation"]
	for nest: Dictionary in data.nests:
		var old: UnitStats = nest.info.state
		var migrated: UnitStats = REPLACEMENTS.migrate_stats(old)
		if old != migrated:
			migrated.purchase_discount = old.purchase_discount
			nest.info.state = migrated
	return data

static func initialize_on_choose(id: String) -> void:
	var data := state()
	if id != "traveling_garden" or data.garden_granted: return
	data.garden_granted = true
	for index in 3:
		data.sprouts.append({"id":"sprout-%d" % index, "tile":EMPTY, "value":1})

static func reserved_bench_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for record: Dictionary in state().nests + state().sprouts:
		var tile: Vector2i = record.get("tile", EMPTY)
		if tile != EMPTY: cells.append(tile)
	return cells

static func _free_bench_tile(ignore_party_id := "") -> Vector2i:
	var occupied := reserved_bench_cells()
	for info: Dictionary in PlayerStats.current_units_info:
		if str(info.get("party_id", "")) == ignore_party_id and not ignore_party_id.is_empty(): continue
		var pos: Vector2 = info.get("pos", Vector2.ZERO)
		var tile := Vector2i(((pos - LAYOUT.SAVED_BENCH_ORIGIN) / LAYOUT.CELL_SIZE).floor())
		if LAYOUT.BENCH_BOUNDS.has_point(tile): occupied.append(tile)
	for x in 10:
		var tile := Vector2i(x, 0)
		if not occupied.has(tile): return tile
	return EMPTY

static func begin_nest(party_id: String) -> bool:
	var data := state()
	if "warm_nest" not in PlayerStats.blessings or int(data.used) >= 2 or party_id.is_empty(): return false
	INVENTORY.ensure_inventory()
	for info: Dictionary in PlayerStats.current_units_info:
		if str(info.get("party_id", "")) != party_id: continue
		var animal: UnitStats = info.get("state")
		if not animal or animal.tier != 1 or animal.gold_cost < 1 or animal.gold_cost > 3: return false
		var tile := Vector2i(((Vector2(info.pos) - LAYOUT.SAVED_BENCH_ORIGIN) / LAYOUT.CELL_SIZE).floor())
		if not LAYOUT.BENCH_BOUNDS.has_point(tile) or reserved_bench_cells().has(tile): return false
		if not INVENTORY.claim_direct(animal.get_unit_id(), 2): return false
		var saved := info.duplicate()
		saved.pos = LAYOUT.SAVED_BENCH_ORIGIN + Vector2(tile) * LAYOUT.CELL_SIZE
		data.nests.append({"info":saved, "tile":tile, "battles":0, "ready":false})
		data.used = int(data.used) + 1
		PlayerStats.current_units_info.erase(info)
		PlayerStats.recruit_changed.emit()
		return true
	return false

static func cancel_nest(party_id: String) -> bool:
	var data := state()
	for nest: Dictionary in data.nests:
		if str(nest.info.get("party_id", "")) != party_id or nest.ready: continue
		var animal: UnitStats = nest.info.state
		INVENTORY.return_copies(animal.get_unit_id(), 1)
		INVENTORY.return_copies(animal.get_unit_id(), 1)
		PlayerStats.current_units_info.append(nest.info)
		data.nests.erase(nest)
		# Cancelling forfeits time spent, not a successful fostering.
		data.used = maxi(0, int(data.used) - 1)
		PlayerStats.recruit_changed.emit()
		return true
	return false

static func restore_ready() -> void:
	var data := state()
	for nest: Dictionary in data.nests.duplicate():
		if not nest.ready: continue
		PlayerStats.current_units_info.append(nest.info)
		data.nests.erase(nest)

static func claim_pending() -> int:
	var count := 0
	for sprout: Dictionary in state().sprouts:
		if sprout.tile != EMPTY: continue
		var tile := _free_bench_tile()
		if tile == EMPTY: break
		sprout.tile = tile
		count += 1
	return count

static func sell_sprout(id: String) -> bool:
	var data := state()
	for sprout: Dictionary in data.sprouts:
		if str(sprout.id) != id or sprout.tile == EMPTY: continue
		PlayerStats.gold += clampi(int(sprout.value), 1, 6)
		data.sprouts.erase(sprout)
		PlayerStats.recruit_changed.emit()
		return true
	return false

static func complete_room(room_key: String) -> void:
	var data := state()
	if room_key.is_empty() or data.completed.has(room_key): return
	data.completed[room_key] = true
	for nest: Dictionary in data.nests:
		if nest.ready: continue
		nest.battles = mini(3, int(nest.battles) + 1)
		if nest.battles == 3:
			nest.info.state.tier = 2
			nest.info.state.reset_health()
			nest.ready = true
	for sprout: Dictionary in data.sprouts:
		sprout.value = mini(6, int(sprout.value) + 1)
