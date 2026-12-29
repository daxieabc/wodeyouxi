extends RefCounted
## Snapshot actual deployed enemies before battle actors die, convert or revive.
## The room resource carries completed receipts through the normal run checkpoint.

static func formation(grid: UnitGrid) -> Dictionary:
	# Compare committed cells, never an actor's dragged or animated position.
	# Party ids distinguish two copies of the same species at the same tier.
	var result := {}
	for cell: Vector2i in grid.get_all_occupied_tiles():
		var unit := grid.units[cell] as Unit
		if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_in_group("units"): continue
		result[cell] = {"party_id": str(unit.get_meta("party_id", "")), "unit_id": unit.stats.get_unit_id(), "tier": unit.stats.tier}
	return result

static func boss_opening(room: Room, grid: UnitGrid) -> Dictionary:
	var current := formation(grid)
	var result := {"attempt": room.battle_retry_count + 1, "opening_gold": PlayerStats.gold, "formation": current}
	if room.battle_retry_count > 0 and not room.battle_history.is_empty():
		var receipt: Dictionary = room.battle_history.back()
		if receipt.has("retry_gold"): result["retry_gold"] = receipt.retry_gold
		var last: Dictionary = receipt.get("formation", {})
		if not last.is_empty():
			result["formation_changed"] = current != last
			# Compare actual surviving identities. A purchase or a star upgrade alone
			# does not mean a piece has moved to a new cell.
			var previous_cells := {}
			for cell in last:
				var id := str(last[cell].party_id)
				if not id.is_empty(): previous_cells[id] = cell
			result["repositioned"] = false
			for cell in current:
				var id := str(current[cell].party_id)
				if previous_cells.has(id) and previous_cells[id] != cell:
					result.repositioned = true
					break
	return result

static func snapshot(units: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var positions: Dictionary = {}
	for unit in units:
		if not is_instance_valid(unit) or not unit.stats:
			continue
		var stats: UnitStats = unit.stats
		var id := stats.get_unit_id()
		var key := id if not id.is_empty() else stats.name
		if positions.has(key):
			result[int(positions[key])].count += 1
		else:
			positions[key] = result.size()
			result.append({"id": id, "name": stats.name, "count": 1})
	return result

static func record(room: Room, settlement_id: String, enemies: Array, won: bool, hp_lost: int) -> bool:
	if not room or settlement_id.is_empty() or enemies.is_empty():
		return false
	for previous: Dictionary in room.battle_history:
		if str(previous.get("settlement_id", "")) == settlement_id:
			return false
	room.battle_history.append({
		"settlement_id": settlement_id,
		"attempt": room.battle_retry_count + 1,
		"won": won,
		"hp_lost": maxi(hp_lost, 0),
		"enemies": enemies.duplicate(true),
	})
	# The retry checkpoint clears pending_defeat. Keep the previous deployment
	# even on a timeout without a casualty.
	if not won and room.type == Room.Type.BOSS:
		var summary: Dictionary = room.pending_defeat.get("battle_summary", {})
		var first: Dictionary = summary.get("first", {})
		if not first.is_empty(): room.battle_history.back()["first"] = first.duplicate(true)
		for key in ["wanted", "leader"]:
			if not summary.get(key, {}).is_empty(): room.battle_history.back()[key] = summary[key].duplicate(true)
		var opening: Dictionary = room.pending_defeat.get("boss_opening", {})
		if not opening.is_empty(): room.battle_history.back().merge(opening.duplicate(true))
	return true

static func description(room: Room) -> String:
	if not room or room.battle_history.is_empty():
		return ""
	var lines := PackedStringArray(["战斗记录"])
	for receipt: Dictionary in room.battle_history:
		var outcome := "胜利" if receipt.get("won", false) else "败北"
		if room.type == Room.Type.BOSS or room.battle_retry_count > 0:
			lines.append("第%d次 · %s · 士气 -%d格" % [int(receipt.get("attempt", 1)), outcome, int(receipt.get("hp_lost", 0))])
		else:
			lines.append("%s · 士气 -%d格" % [outcome, int(receipt.get("hp_lost", 0))])
		var enemy_names := PackedStringArray()
		for enemy: Dictionary in receipt.get("enemies", []):
			enemy_names.append("%s ×%d" % [str(enemy.get("name", "")), int(enemy.get("count", 0))])
		lines.append("、".join(enemy_names))
	return "\n".join(lines)
