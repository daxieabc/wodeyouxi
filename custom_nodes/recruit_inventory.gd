extends RefCounted
## A run owns a finite number of one-star equivalents. Offers reserve copies;
## merging changes only their shape, while sale returns 1 / 3 / 9 copies.
const RULES = preload("res://scenes/roster_selector/roster_rules.gd")

static func copies_for_tier(tier: int) -> int:
	return [1, 3, 9][clampi(tier, 1, 3) - 1]

static func ensure_inventory() -> void:
	preload("res://data/roster/animal_replacements.gd").migrate_player(PlayerStats)
	var state := PlayerStats.recruit_state
	if state.get("inventory_version", 0) == 1 and state.get("capacity") is Dictionary and state.get("owned_copies") is Dictionary:
		return
	var ids: Array[String] = PlayerStats.candidate_ids
	if not RULES.validation_error(ids).is_empty(): ids = RULES.default_ids(PlayerStats.hero_id)
	var capacity := {}
	for id: String in ids: capacity[id] = int(capacity.get(id, 0)) + 9
	var owned := {}
	for info: Dictionary in PlayerStats.current_units_info:
		var stats := info.get("state") as UnitStats
		if not stats: continue
		var id := stats.get_unit_id()
		owned[id] = int(owned.get(id, 0)) + copies_for_tier(stats.tier)
	# Incubating animals are temporarily absent from the party. Preserve both
	# their physical copy and the two copies reserved for their eventual upgrade.
	var cultivation: Dictionary = PlayerStats.chapter_blessing_choices.get("_cultivation", {})
	for nest: Dictionary in cultivation.get("nests", []):
		var stats := nest.get("info", {}).get("state") as UnitStats
		if not stats: continue
		var id := stats.get_unit_id()
		var reserved := copies_for_tier(stats.tier) if bool(nest.get("ready", false)) else copies_for_tier(stats.tier) + 2
		owned[id] = int(owned.get(id, 0)) + reserved
	# Older runs could already own more than the new limit or a rewarded animal
	# outside their selected pool. Preserve those animals without granting extras.
	for id: String in owned: capacity[id] = maxi(int(capacity.get(id, 0)), int(owned[id]))
	state.capacity = capacity
	state.owned_copies = owned
	state.inventory_version = 1
	validate_offers()

static func capacity(id: String) -> int:
	ensure_inventory()
	return int(PlayerStats.recruit_state.capacity.get(id, 0))

static func owned(id: String) -> int:
	ensure_inventory()
	return int(PlayerStats.recruit_state.owned_copies.get(id, 0))

static func remaining(id: String) -> int:
	return maxi(0, capacity(id) - owned(id))

static func selection_weight(id: String) -> int:
	# Drafted cards set the odds; purchases only determine eligibility. A partial
	# three-star animal must not become progressively harder to finish buying.
	return capacity(id) if remaining(id) > 0 else 0

static func validate_offers() -> void:
	ensure_inventory()
	var state := PlayerStats.recruit_state
	var reserved := {}
	var offers: Array = state.get("offers", [])
	var bought: Array = state.get("bought", [])
	for index in offers.size():
		if index < bought.size() and bought[index]: continue
		var id := String(offers[index])
		if id.is_empty(): continue
		if int(reserved.get(id, 0)) >= remaining(id):
			offers[index] = ""
		else:
			reserved[id] = int(reserved.get(id, 0)) + 1

static func can_claim_offer(index: int, id: String) -> bool:
	validate_offers()
	var state := PlayerStats.recruit_state
	var offers: Array = state.get("offers", [])
	var bought: Array = state.get("bought", [])
	return not id.is_empty() and index >= 0 and index < offers.size() and index < bought.size() and not bought[index] and offers[index] == id and remaining(id) > 0

static func claim_offer(index: int, id: String) -> bool:
	if not can_claim_offer(index, id): return false
	PlayerStats.recruit_state.owned_copies[id] = owned(id) + 1
	PlayerStats.recruit_state.bought[index] = true
	return true

static func claim_direct(id: String, amount: int) -> bool:
	if amount <= 0 or remaining(id) < amount: return false
	PlayerStats.recruit_state.owned_copies[id] = owned(id) + amount
	# A reward may use stock displayed in a shop slot. Remove only the now
	# over-reserved slots; never reroll or substitute another animal for free.
	validate_offers()
	return true

static func return_copies(id: String, tier: int) -> void:
	ensure_inventory()
	PlayerStats.recruit_state.owned_copies[id] = maxi(0, owned(id) - copies_for_tier(tier))
	PlayerStats.recruit_changed.emit()
