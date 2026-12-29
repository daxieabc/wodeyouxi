extends RefCounted
## Campaign order and encounter adjustments. The map always stores base encounters.

const COUNT := 3
const NAMES := ["森林", "沙漠", "墓地"]
const TILESETS := [
	"res://scenes/arena/tileset.tres",
	"res://assets/tileset/desert_set.tres",
	"res://assets/tileset/graveyard_set.tres",
]
const DIFFICULTY := preload("res://custom_nodes/difficulty_rules.gd")
const BATTLEFIELD := preload("res://scenes/arena/battlefield_layout.gd")
const ENEMY_CATALOG := preload("res://data/enemies/enemy_catalog.gd")
const COUNTERS := preload("res://data/enemies/enemy_counter_rules.gd")
const VOLLEY_CASTERS := ["goblin_bomber", "cactus_spitter", "cinder_zombie"]
const DRAIN_CASTERS := ["forest_wisp", "desert_wisp", "ghost_bride"]

# StS2: 15 / 14 / 13 selectable pre-boss rows, a boss and the opening
# Ancient. Our opening blessing is that first floor, outside the route graph.
const MAP_ROOM_COUNTS := [16, 15, 14]
const EASY_BATTLE_COUNTS := [3, 0, 0]

static func map_room_count(index: int) -> int:
	return MAP_ROOM_COUNTS[clampi(index, 0, COUNT - 1)]

static func displayed_floor_count(index: int) -> int:
	return map_room_count(index) + 1

static func display_floor(room: Room) -> int:
	return room.row + (2 if room.rules_version >= 5 else 1)

static func encounter_history(act: int, records: Dictionary) -> Dictionary:
	var normal_count := 0
	var recent: Array[String] = []
	var tactical_seen: Array[String] = []
	# Room keys are chapter:row:column. Sort by row, not Dictionary insertion
	# order, so a save round trip cannot change the next encounter.
	var ordered: Array[Dictionary] = []
	for raw_key in records:
		var parts := str(raw_key).split(":")
		var value: Variant = records[raw_key]
		if parts.size() != 3 or not value is Dictionary or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		var record: Dictionary = value
		if int(parts[0]) != act or not record.get("fought", record.get("won", false)):
			continue
		ordered.append({"row":int(parts[1]), "record":record})
	ordered.sort_custom(func(a,b): return a.row < b.row)
	for entry: Dictionary in ordered:
		var record: Dictionary = entry.record
		if int(record.get("kind", -1)) == Room.Type.MONSTER:
			normal_count += 1
		var id := str(record.get("encounter_id", ""))
		if not id.is_empty(): recent.append(id)
		if id in ["forest_guided_volley", "forest_guided_healer"] and id not in tactical_seen: tactical_seen.append(id)
	return {"normal_count":normal_count, "recent":recent.slice(maxi(0, recent.size()-2)), "tactical_seen":tactical_seen}

static func preview_room_encounter(room: Room) -> BattleStats:
	if room.rules_version < 5 or (room.battle_stats and room.battle_stats.encounter_locked):
		return room.battle_stats
	var history := encounter_history(room.chapter_index, PlayerStats.run_records)
	var recent: Array = history.recent.duplicate()
	# Event battles can separate the two first hard rooms. Keep their teaching
	# decisions distinct even after the ordinary two-encounter window moves on.
	if room.chapter_index == 0 and history.normal_count in [3, 4]:
		for id: String in history.tactical_seen:
			if id not in recent: recent.append(id)
	var battle := make_room_encounter(room, history.normal_count, recent)
	var limit := DIFFICULTY.reinforced_room_limit(PlayerStats.difficulty_level)
	var used: Array = PlayerStats.run_records.get("_reinforced_rooms",{}).get(str(room.chapter_index),[])
	var eligible: bool = room.type in [Room.Type.MONSTER,Room.Type.ELITE] and not battle.protected_opening and not (room.chapter_index > 0 and int(history.normal_count) == 0)
	if PlayerStats.difficulty_level in [2, 3]:
		# Teach the same counterplay in each biome. A preview locks the lineup
		# but only entering a room consumes the corresponding reinforcement.
		if eligible and history.normal_count >= EASY_BATTLE_COUNTS[room.chapter_index] and used.size() < limit:
			_reinforce_flanks(battle, room.chapter_index, used.size() == 1)
	elif eligible and used.size() < limit:
		var rng := RandomNumberGenerator.new()
		rng.seed = room.room_seed+history.normal_count*313+9091
		if rng.randf() < (0.90 if PlayerStats.difficulty_level == 5 else 0.65):
			var config: Dictionary = ENEMY_CATALOG.encounter_config(battle.encounter_id)
			var has_tempo: bool = PlayerStats.difficulty_level >= 3 and int(config.get("tempo_actor_index",-1))>=0 and not str(config.get("tempo_kind","")).is_empty()
			var tempo: bool = has_tempo and (not config.get("supports_cooperation",false) or rng.randf()<0.5)
			battle.mechanic_variant = "tempo" if tempo else "cooperation" if config.get("supports_cooperation",false) else ""
			battle.mechanic_multiplier = DIFFICULTY.tempo_cooldown_multiplier(PlayerStats.difficulty_level) if tempo else 1.0
			if battle.mechanic_variant == "tempo":
				battle.tempo_actor_index = int(config.get("tempo_actor_index",-1))
				battle.tempo_kind = str(config.get("tempo_kind",""))
				battle.mechanic_preview = "%s的%s冷却缩至%d%%，预警时间不变。" % [
					battle.enemies[battle.tempo_actor_index].name, config.tempo_label, roundi(battle.mechanic_multiplier * 100)]
			if battle.mechanic_variant == "cooperation":
				var change: Dictionary = config.cooperation
				var slot := int(change.replace_index)
				if slot < battle.enemies.size():
					battle.bounty_override = battle.roll_gold_reward()
					var replacement: UnitStats = UnitStats.get_template(change.replacement_id, true).duplicate(true)
					replacement.unit_id = str(change.replacement_id)
					replacement.drop_items = []
					battle.enemies[slot] = replacement
					battle.refresh_gold_reward()
					battle.mechanic_preview = "协作强化 · %s × 2" % replacement.name
	room.battle_stats = battle
	battle.encounter_locked = true
	return battle

static func _reinforce_flanks(battle: BattleStats, act: int, rear_attack: bool) -> void:
	# Reuse the opening bomber if present. Extra casters share the same team
	# power budget in create_encounter, and never inflate the original bounty.
	var id: String = DRAIN_CASTERS[act] if rear_attack else VOLLEY_CASTERS[act]
	var anchors := [Vector2i(3, 0)] if rear_attack else [Vector2i(0, 0), Vector2i(7, 0)]
	battle.bounty_override = battle.roll_gold_reward()
	battle.mechanic_variant = "rear_drain" if rear_attack else "flank_volley"
	battle.mechanic_preview = "后排汲取 · 相邻近战代受一半伤害" if rear_attack else "两翼轰击 · 首轮瞄准后排"
	battle.mechanic_multiplier = DIFFICULTY.tempo_cooldown_multiplier(PlayerStats.difficulty_level)
	battle.tempo_kind = "drain" if rear_attack else "volley"
	var existing := battle.enemies.find_custom(func(enemy: UnitStats): return enemy.get_unit_id() == id)
	battle.tempo_actor_index = existing if existing >= 0 else battle.enemies.size()
	for cell: Vector2i in anchors:
		if existing >= 0:
			battle.enemies_position[existing] = cell
			existing = -1
			continue
		var enemy := UnitStats.get_template(id, true).duplicate() as UnitStats
		enemy.unit_id = id
		enemy.drop_items = []
		enemy.counter_skills_enabled = true
		battle.enemies.append(enemy)
		battle.enemies_position.append(cell)
	BATTLEFIELD.normalize_enemy_positions(battle)
	battle.refresh_gold_reward()

static func prepare_room_encounter(room: Room) -> void:
	if room.rules_version < 5: return
	# An event has already shown its own encounter before the player chooses
	# whether to fight; it must not reroll through the normal-room ordinal pool.
	if room.type == Room.Type.EVENT and room.battle_stats:
		room.battle_stats.encounter_locked = true
		return
	room.battle_stats = preview_room_encounter(room)
	room.battle_stats.encounter_locked = true
	if not room.battle_stats.mechanic_variant.is_empty() and not room.reinforcement_counted:
		var state: Dictionary = PlayerStats.run_records.get("_reinforced_rooms",{}).duplicate(true)
		var key := str(room.chapter_index)
		var rooms: Array = state.get(key,[])
		var id := "%d:%d:%d" % [room.chapter_index,room.row,room.column]
		if id not in rooms: rooms.append(id)
		state[key] = rooms
		PlayerStats.run_records["_reinforced_rooms"] = state
		room.reinforcement_counted = true

static func make_room_encounter(room: Room, normal_battles_before: int = -1, recent: Array = [], difficulty_override: int = -1) -> BattleStats:
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 1709
	var act := clampi(room.chapter_index, 0, 2)
	var difficulty := PlayerStats.difficulty_level if difficulty_override < 0 else difficulty_override
	var depth := room.row + 1
	var elite := room.type == Room.Type.ELITE
	var boss := room.type == Room.Type.BOSS
	var ordinal := normal_battles_before if normal_battles_before >= 0 else room.row
	var easy: bool = not elite and not boss and ordinal < EASY_BATTLE_COUNTS[act]
	var band := "boss" if boss else "elite" if elite else "easy" if easy else "hard"
	var pool := ENEMY_CATALOG.encounter_pool(act, band, difficulty)
	if act == 0 and room.type == Room.Type.MONSTER and band == "hard" and ordinal in [3, 4]:
		pool = ENEMY_CATALOG.filter_encounters(ENEMY_CATALOG.FOREST_TACTICAL_ENCOUNTERS, difficulty)
	var eligible: Array = pool.filter(func(entry): return str(entry[0]) not in recent)
	if eligible.is_empty(): eligible = pool
	var formation: Array = eligible[rng.randi_range(0, eligible.size()-1)]
	var config: Dictionary = ENEMY_CATALOG.encounter_config(str(formation[0]))
	var battle := BattleStats.new()
	battle.weight = 1.0
	battle.battle_tier = 2 if elite else 0
	battle.encounter_id = formation[0]
	battle.encounter_name = formation[1]
	battle.encounter_band = band
	battle.protected_opening = act == 0 and easy and room.type == Room.Type.MONSTER
	# Easy is based on actual normal battle count, not on how many event rooms
	# were taken. Later acts keep developed parties under pressure immediately.
	var count: int = 3 + act * 2 if easy else 3 + (depth - 1) / 4 + act * 2 + rng.randi_range(0,1)
	if elite: count = mini(14, count + 2)
	if boss: count = 3 + act * 2
	count = maxi(count, formation[2].size())
	if config.get("fixed_count",false): count = formation[2].size()
	var ids: Array[String] = []
	ids.assign(formation[2])
	var reinforcement_budget := float(count) * (1.22 if elite else 1.12)
	for id: String in ids: reinforcement_budget -= ENEMY_CATALOG.get_cost(id)
	for i in range(ids.size(), count):
		var reinforcement: String = formation[3][(i-formation[2].size()) % formation[3].size()]
		if not boss and ENEMY_CATALOG.get_cost(reinforcement) > reinforcement_budget + 0.001:
			var affordable: Array = formation[3].filter(func(id): return ENEMY_CATALOG.get_cost(id) <= reinforcement_budget + 0.001)
			if affordable.is_empty(): break
			reinforcement = affordable[0]
		ids.append(reinforcement)
		reinforcement_budget -= ENEMY_CATALOG.get_cost(reinforcement)
	var occupied := {}
	# Boss reserves its full 2x2 footprint before any accompanying unit.
	if boss:
		for y in [1,2]:
			for x in [3,4]: occupied[Vector2i(x,y)] = true
	var placements: Array = _encounter_placements(config,difficulty,battle.protected_opening,boss)
	for i in ids.size():
		var id := ids[i]
		var enemy := UnitStats.get_template(id, true).duplicate() as UnitStats
		enemy.unit_id = id
		enemy.max_health = enemy.max_health.duplicate()
		enemy.attack_damage = enemy.attack_damage.duplicate()
		# These are private room copies; royal guards must not strengthen ordinary
		# scout/healer encounters or change their shared resource templates.
		var room_health := int(config.get("health_overrides",{}).get(id,0))
		if room_health > 0: enemy.max_health.fill(room_health)
		enemy.drop_items = []
		battle.enemies.append(enemy)
		if i < placements.size():
			var cell: Vector2i = placements[i]
			battle.enemies_position.append(cell)
			for y in enemy.footprint.y:
				for x in enemy.footprint.x: occupied[cell+Vector2i(x,y)] = true
		elif boss and i == 0:
			battle.enemies_position.append(Vector2i(3,1))
		else:
			battle.enemies_position.append(_formation_cell(enemy, occupied, rng, difficulty))
	battle.refresh_gold_reward()
	battle.xp_reward = experience_reward(act, band) if room.type != Room.Type.EVENT else 1
	COUNTERS.configure_encounter(battle, band, rng)
	return battle

static func _encounter_placements(config: Dictionary, difficulty: int, protected: bool, boss: bool) -> Array:
	var authored: Array = config.get("placements",[])
	if difficulty < 1 or protected or boss: return authored
	var coordinated := authored.duplicate()
	for index in coordinated.size():
		var cell: Vector2i = coordinated[index]
		if cell.x not in [1,6]: continue
		# Bring outer guards toward the central support. Rear marks stay offset
		# behind matching front guards; standalone rear supporters move inward.
		var has_front_guard := authored.any(func(pos): return pos.x==cell.x and pos.y==2)
		if cell.y==2 or (cell.y==0 and not has_front_guard):
			cell.x += 1 if cell.x==1 else -1
			coordinated[index] = cell
	var occupied := {}
	for index in coordinated.size():
		var stats := UnitStats.get_template(str(config.core[index]), true)
		var cell: Vector2i = coordinated[index]
		for y in stats.footprint.y:
			for x in stats.footprint.x:
				var point := cell+Vector2i(x,y)
				if point.x<0 or point.x>=8 or point.y<0 or point.y>=3 or occupied.has(point): return authored
				occupied[point] = true
	return coordinated

static func _formation_cell(enemy: UnitStats, occupied: Dictionary, rng: RandomNumberGenerator, difficulty: int = -1) -> Vector2i:
	var tier := PlayerStats.difficulty_level if difficulty < 0 else difficulty
	var rows := [2,1,0] if enemy.attack_range <= 1 else [0,1,2] if tier >= 1 else [1,0,2]
	# Center-first alternating columns create a coherent line with small seeded
	# asymmetry. Ranged units prefer the rear; they never occupy the boss body.
	var columns := [3,4,2,5,1,6,0,7] if rng.randf() < 0.5 else [4,3,5,2,6,1,7,0]
	for y in rows:
		for x in columns:
			var cell := Vector2i(x,y)
			if not occupied.has(cell):
				occupied[cell] = true
				return cell
	push_error("Enemy formation exhausted its 8x3 deployment area")
	return Vector2i.ZERO


static func get_chapter_name(index: int) -> String:
	return NAMES[clampi(index, 0, COUNT - 1)]


static func get_tileset_path(index: int) -> String:
	return TILESETS[clampi(index, 0, COUNT - 1)]


static func migrate_room_encounter(room: Room, chapter: int = -1) -> void:
	# Version-gated by SaveGame: keep the selected route, seed and casualty ledger.
	# The encounter remains unscaled; create_encounter applies chapter/N5 once.
	if not room or not room.battle_stats:
		return
	if chapter >= 0:
		room.chapter_index = clampi(chapter,0,COUNT-1)
	room.battle_stats = make_room_encounter(room)


static func experience_reward(index: int, band: String) -> int:
	var chapter := clampi(index, 0, COUNT - 1)
	match band:
		"boss": return [8,16,32][chapter]
		"elite": return [3,4,6][chapter]
		"event": return 1
		"easy": return [1,2,3][chapter]
		_: return [2,2,3][chapter]

static func encounter_experience(base: BattleStats, index: int, room: Room = null) -> int:
	# Normalize rewards on the arena copy, including locked and pre-band saves.
	var band := base.encounter_band
	if room and room.type == Room.Type.EVENT: return experience_reward(index, "event")
	if (room and room.type == Room.Type.BOSS) or band == "boss" or base.battle_tier == 3 or base.enemies.any(func(enemy): return enemy.is_boss):
		band = "boss"
	elif (room and room.type == Room.Type.ELITE) or band == "elite" or base.battle_tier == 2:
		band = "elite"
	elif room and room.type == Room.Type.MONSTER:
		# Ignore the current room's record when restoring a checkpoint.
		var prior := PlayerStats.run_records.duplicate()
		prior.erase("%d:%d:%d" % [index,room.row,room.column])
		band = "easy" if encounter_history(index, prior).normal_count < EASY_BATTLE_COUNTS[clampi(index,0,2)] else "hard"
	return experience_reward(index, band)

static func create_encounter(base: BattleStats, index: int, room: Room = null) -> BattleStats:
	if not base:
		return null
	var chapter := clampi(index, 0, COUNT - 1)
	var encounter := base.duplicate() as BattleStats
	encounter.enemies = []
	encounter.enemies_position = base.enemies_position.duplicate()
	encounter.blocked_deployment_cells = base.blocked_deployment_cells.duplicate()
	# Events and reference fixtures use the authored stats. The opening room
	# has a per-formation adjustment for the one-slot starting economy.
	var opening_scale: Dictionary = {}
	if chapter == 0 and room and room.row == 0 and room.type == Room.Type.MONSTER and base.protected_opening:
		opening_scale = ENEMY_CATALOG.encounter_config(base.encounter_id).get("opening_scale", {})
	for enemy: UnitStats in base.enemies:
		var copy := enemy.duplicate() as UnitStats
		copy.unit_id = enemy.get_unit_id()
		copy.max_health = enemy.max_health.duplicate()
		copy.attack_damage = enemy.attack_damage.duplicate()
		if not opening_scale.is_empty():
			for i in copy.max_health.size():
				copy.max_health[i] = maxi(1, roundi(copy.max_health[i] * float(opening_scale.health)))
			for i in copy.attack_damage.size():
				copy.attack_damage[i] = maxi(1, roundi(copy.attack_damage[i] * float(opening_scale.damage)))
			copy.ability_power = roundi(copy.ability_power * float(opening_scale.damage))
		encounter.enemies.append(copy)
	preload("res://data/campaign/encounter_power_curve.gd").apply(encounter, room, PlayerStats.run_records, map_room_count(chapter) - 1)
	encounter.refresh_gold_reward()
	encounter.xp_reward = encounter_experience(base, chapter, room)
	BATTLEFIELD.normalize_enemy_positions(encounter)
	COUNTERS.bind_reinforcement(encounter)
	return encounter
