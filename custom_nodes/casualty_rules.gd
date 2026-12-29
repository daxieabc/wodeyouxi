extends RefCounted

static func damage_for(_tier: int, _rarity: int) -> int:
	return 0

static func cap_casualties(_raw: int, _won: bool) -> int:
	return 0

static func cap_total(_casualties: int, _enemies: int, won: bool, kind: String, grade := "") -> Dictionary:
	# Surviving enemies and fallen animals never multiply morale loss.
	var enemy := 0 if won else preload("res://custom_nodes/morale_rules.gd").defeat_loss(kind, grade)
	return {"casualty":0, "enemy":enemy, "total":enemy}

static func ensure_party_id(unit: Unit) -> String:
	var id: String = unit.get_meta("party_id", "")
	if id.is_empty():
		id = Crypto.new().generate_random_bytes(16).hex_encode()
		unit.set_meta("party_id", id)
	return id
