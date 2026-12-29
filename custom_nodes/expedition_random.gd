extends RefCounted
## Internal random streams stay stable within a saved expedition.
## New runs receive a random identity in PlayerStats; there is no replay code.

static func derive(identity: String, domain: String) -> int:
	return (identity + ":" + domain).sha256_text().left(15).hex_to_int()

static func rng(domain: String) -> RandomNumberGenerator:
	var result := RandomNumberGenerator.new()
	result.seed = derive(PlayerStats.run_id, domain)
	return result

static func room_rng(room: Room, domain: String) -> RandomNumberGenerator:
	var result := RandomNumberGenerator.new()
	result.seed = derive(str(room.room_seed) if room else PlayerStats.run_id, domain)
	return result
