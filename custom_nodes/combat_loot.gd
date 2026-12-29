extends RefCounted
## Equipment receipts are room-local, so retrying a saved fight cannot farm drops.

static func saved_storage_capacity(items: Array) -> int:
	# Saved placements preserve pages that already contain equipment. Incoming
	# purchases must fit these pages; only automatic loot creates another page.
	var required := items.size()
	for record: Dictionary in items:
		var tile: Variant = record.get("tile")
		if tile is Vector2i and tile.x >= 0 and tile.x < 4 and tile.y >= 0:
			required = maxi(required, (tile.y + 1) * 4)
	return maxi(1, ceili(float(required) / 8.0)) * 8


static func has_pending(room: Room) -> bool:
	return room != null and (room.pending_equipment != null or not room.ground_equipment.is_empty())


static func register_drop(room: Room, receipt: String, item: Item, position: Vector2) -> bool:
	if not room or not item or room.equipment_drop_ids.has(receipt):
		return false
	room.equipment_drop_ids.append(receipt)
	room.ground_equipment.append({"receipt": receipt, "item": item.duplicate(true), "position": position})
	return true


static func migrate_legacy(room: Room) -> bool:
	if not room or not room.pending_equipment:
		return false
	register_drop(room, "legacy_elite", room.pending_equipment, Vector2(640, 320))
	room.pending_equipment = null
	room.elite_reward_claimed = true
	return true


static func collect_saved(room: Room) -> int:
	if not room:
		return 0
	migrate_legacy(room)
	var collected := 0
	# Placement is assigned by the next arena; existing arranged items keep their tiles.
	for record: Dictionary in room.ground_equipment:
		if record.get("item") is Item:
			var item := preload("res://custom_nodes/equipment_catalog.gd").migrate_item(record.item)
			PlayerStats.bench_items_info.append({"item": item})
			collected += 1
	room.ground_equipment.clear()
	return collected
