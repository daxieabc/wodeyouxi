extends RefCounted
## Only entered rooms go into the run ledger. Unchosen map branches are never draws.
static func remember(room: Room, records: Dictionary) -> bool:
	if room.type != Room.Type.EVENT or room.event_kind.is_empty(): return false
	var key := "%d:%d:%d" % [room.chapter_index, room.row, room.column]
	var record: Dictionary = records.get(key, {})
	if record.get("event_kind", "") == room.event_kind and record.get("kind", -1) == Room.Type.EVENT:
		return false
	record["kind"] = Room.Type.EVENT
	record["event_kind"] = room.event_kind
	records[key] = record
	return true
