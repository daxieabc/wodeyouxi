extends RefCounted
## Economic traits use opening participants and persistent room receipts.
const RULES := preload("res://data/roster/animal_utility_rules.gd")
const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const LOOT := preload("res://custom_nodes/combat_loot.gd")

var host: Node
var participants: Dictionary = {}
var room_key := ""
var highest: Dictionary = {}
var arena: Node
var pending_rewards: Array[String] = []

func prepare(runtime: Node, opening: Dictionary, key: String) -> void:
	stop()
	host = runtime
	participants = opening.duplicate()
	room_key = key
	arena = runtime.get_parent()
	while arena and not arena.has_method("drop_equipment"): arena = arena.get_parent()
	for state: Dictionary in participants.values():
		var id := str(state.species)
		highest[id] = maxi(int(highest.get(id, 0)), int(state.tier))

func _room() -> Dictionary:
	var state: Dictionary = PlayerStats.animal_utility_state
	if not state.get("rooms") is Dictionary: state.rooms = {}
	if not state.rooms.has(room_key): state.rooms[room_key] = {"kills":{}, "bounty":0, "salvage":false, "settled":false}
	return state.rooms[room_key]

func record_kill(killer: Dictionary, enemy: Node) -> bool:
	var receipt := _room()
	if receipt.settled: return false
	var slot := str(enemy.get_meta("enemy_spawn_slot", ""))
	if slot.is_empty() or receipt.kills.has(slot): return false
	# Record every real kill, including another animal's, to prevent retry theft.
	receipt.kills[slot] = str(killer.get("party_id", ""))
	if str(killer.get("species", "")) == "raccoon" and not str(killer.get("party_id", "")).is_empty():
		var cap := RULES.value_for("raccoon", int(highest.get("raccoon", killer.tier)))
		receipt.bounty = maxi(int(receipt.bounty), mini(cap, int(receipt.bounty) + 1))
	if str(killer.get("species", "")) == "crow" and not str(killer.get("party_id", "")).is_empty() and enemy.has_meta("elite_loot") and _encounter_kind() == "elite":
		receipt.salvage = true
	return true

func _encounter_kind() -> String:
	return str(arena.get_meta("encounter_kind", "normal")) if is_instance_valid(arena) else str(host.get_meta("encounter_kind", "normal"))

func settle(won: bool) -> Dictionary:
	if not won: return {"gold":0, "changed":false}
	var receipt := _room()
	if receipt.settled: return {"gold":0, "changed":false}
	# Commit all receipts before dropping loot: collection emits checkpoints.
	receipt.settled = true
	var gold := RULES.value_for("pig", int(highest.pig)) if highest.has("pig") else 0
	gold += int(receipt.bounty)
	var rewards: Array[String] = []
	if receipt.salvage: rewards.append("salvage")
	if highest.has("crab"):
		var progress := int(PlayerStats.animal_utility_state.get("forge_progress", 0)) + 1
		var required := RULES.value_for("crab", int(highest.crab))
		if progress >= required:
			progress -= required
			rewards.append("forge")
		PlayerStats.animal_utility_state.forge_progress = progress
	pending_rewards.append_array(rewards)
	return {"gold":gold, "changed":true}

func _basic_item(kind: String) -> Item:
	var options: Array = GEAR.CATALOG.keys().filter(func(id): return int(GEAR.CATALOG[id].grade) == 0)
	options.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = (PlayerStats.run_id + ":animal_utility:" + room_key + ":" + kind).hash()
	return GEAR.create(str(options[rng.randi_range(0, options.size() - 1)]))

func flush_rewards() -> void:
	if pending_rewards.is_empty(): return
	var rewards := pending_rewards.duplicate()
	# Collection may synchronously checkpoint and invoke another flush. Reserve
	# every drop first so that snapshot also owns any not-yet-collected items.
	pending_rewards.clear()
	if is_instance_valid(arena):
		if not arena.loot_room: arena.loot_room = Room.new()
		for kind: String in rewards:
			LOOT.register_drop(arena.loot_room, "animal_utility:%s:%s" % [room_key, kind], _basic_item(kind), Vector2(640, 320))
		arena.collect_ground_equipment()
	else:
		# Formal offboard storage is uncapped; the next arena assigns a page.
		for kind: String in rewards: PlayerStats.bench_items_info.append({"item":_basic_item(kind)})

func stop() -> void:
	participants.clear()
	highest.clear()
	pending_rewards.clear()
	arena = null
	host = null
