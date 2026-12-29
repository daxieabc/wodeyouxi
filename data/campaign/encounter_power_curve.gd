extends RefCounted
## Route pressure uses opening enemy totals, never the player's army or survivors.
const POWER := preload("res://custom_nodes/combat_power.gd")
const DIFFICULTY := preload("res://custom_nodes/difficulty_rules.gd")
# N0 team power. Start after the forest opening, then at each act entrance.
# Route depth sets the pace even when the player takes several service rooms.
const ENTRY := [600, 1530, 2650]
const PER_ROW := [62, 68, 80]
const ELITE_PREMIUM := [200, 260, 340]
const BOSS := [1460, 2550, 3810]
# Extra combat can advance the curve, but does not compound an elite's whole
# premium. A previously difficult enemy never makes the next step exponential.
const STEP := [62, 82, 100]
const COMBAT_KINDS := [Room.Type.MONSTER, Room.Type.ELITE, Room.Type.BOSS]
# The very first shop has few choices. Keep its authored encounter, then
# narrow the opening power gap over two shops before the first hard room.
const FOREST_SECOND := [360, 420, 435, 450, 465, 480]
const FOREST_THIRD := [480, 555, 585, 615, 645, 675]
const FOREST_JUMP_LIMIT := 1.6

static func total(encounter: BattleStats) -> int:
	var result := 0
	if encounter:
		for enemy: UnitStats in encounter.enemies: result += POWER.estimate(enemy)
	return result

static func minimum_power(room: Room, records: Dictionary, boss_row: int) -> int:
	if not room or room.type not in COMBAT_KINDS: return 0
	var act := clampi(room.chapter_index, 0, 2)
	var level := clampi(PlayerStats.difficulty_level, 0, DIFFICULTY.MAX_LEVEL)
	var previous: Dictionary = {}
	var forest_fights := {}
	var last_chapter := -1
	var last_row := -1
	for key in records:
		var parts := str(key).split(":")
		if parts.size() != 3 or not parts[0].is_valid_int() or not parts[1].is_valid_int(): continue
		var chapter := int(parts[0])
		var row := int(parts[1])
		# Exclude this room and future rooms when restoring a completed checkpoint.
		if chapter > room.chapter_index or (chapter == room.chapter_index and row >= room.row): continue
		var entry: Variant = records[key]
		if not entry is Dictionary or not entry.get("fought", false): continue
		if int(entry.get("kind", -1)) not in COMBAT_KINDS or int(entry.get("enemy_power", 0)) <= 0: continue
		if act == 0 and chapter == 0: forest_fights[row] = entry
		if chapter > last_chapter or (chapter == last_chapter and row > last_row):
			previous = entry
			last_chapter = chapter
			last_row = row
	# The first three normal rooms are selected by fight count, not map row.
	# The opening stays free of special mechanics on every difficulty.
	var opening := room.type == Room.Type.MONSTER and room.battle_stats != null and room.battle_stats.protected_opening
	if opening:
		if previous.is_empty(): return 0
		var opening_target: int = FOREST_SECOND[level] if last_row == 0 else FOREST_THIRD[level]
		return maxi(opening_target, int(previous.enemy_power) + 80)
	var previous_power := int(previous.get("enemy_power", 0))
	var after_elite: bool = last_chapter == act and previous.get("kind", -1) == Room.Type.ELITE
	var step := _power_step(act, room.type, after_elite, level)
	var target := _depth_target(act, room.row, room.type, boss_row, level)
	var budget := maxi(target, previous_power + step)
	if act == 0 and room.type != Room.Type.BOSS and forest_fights.size() in [3, 4, 5]:
		budget = _forest_transition(forest_fights, budget, previous_power, step, boss_row, level)
	# Escort guards have a distinct HP/attack mix, but fitting that mix to
	# a normal budget would erase their premium. Add one step after the floor
	# so a strong previous encounter cannot cancel the optional challenge.
	if room.type == Room.Type.MONSTER and int(room.event_state.get("treasure_bonus", 0)) > 0:
		budget += ceili(STEP[act] * DIFFICULTY.pressure(level))
	return budget

static func _depth_target(act: int, row: int, kind: int, boss_row: int, level: int) -> int:
	var depth := maxi(0, row - (4 if act == 0 else 0))
	var baseline: int = ENTRY[act] + depth * PER_ROW[act]
	if kind == Room.Type.ELITE: baseline += ELITE_PREMIUM[act]
	if kind == Room.Type.BOSS: baseline = BOSS[act]
	var progress := 1.0 if kind == Room.Type.BOSS else float(row) / maxi(1, boss_row)
	return roundi(baseline * DIFFICULTY.pressure(level, act, progress))

static func _power_step(act: int, kind: int, after_elite: bool, level: int) -> int:
	var increment: int = STEP[act]
	if kind in [Room.Type.ELITE, Room.Type.BOSS]: increment *= 2
	elif after_elite: increment = ceili(increment * 0.5)
	return ceili(increment * DIFFICULTY.pressure(level))

static func _forest_transition(fights: Dictionary, budget: int, previous: int, step: int, boss_row: int, level: int) -> int:
	# Don't amplify upward stat rounding from fight three. Keep the original
	# N0 cap of 720 even though its third fight has a budget of 480.
	if fights.size() == 3:
		var anchor := mini(previous, 450 if level == 0 else FOREST_THIRD[level])
		return mini(budget, floori(anchor * FOREST_JUMP_LIMIT))
	# Rebuild the uncut targets by row, including the floor after an elite.
	# The recorded enemy power includes stat rounding and survives a reload.
	var rows := fights.keys()
	rows.sort()
	var fourth: Dictionary = fights[rows[3]]
	var full_fourth := _depth_target(0, rows[3], fourth.kind, boss_row, level)
	if fights.size() == 4:
		var deferred := maxi(0, full_fourth - previous)
		var halfway := maxi(budget, full_fourth + step) - ceili(deferred * 0.5)
		# A long service-room detour must not move the spike to fight five.
		return mini(halfway, floori(previous * FOREST_JUMP_LIMIT))
	var fifth: Dictionary = fights[rows[4]]
	var fifth_step := _power_step(0, fifth.kind, fourth.kind == Room.Type.ELITE, level)
	var full_fifth := maxi(_depth_target(0, rows[4], fifth.kind, boss_row, level), full_fourth + fifth_step)
	return maxi(budget, full_fifth + step)

static func apply(encounter: BattleStats, room: Room, records: Dictionary, boss_row: int) -> void:
	var target := minimum_power(room, records, boss_row)
	if target <= 0 or not encounter or encounter.enemies.is_empty(): return
	# Fit the opening roster as a group. Authored formations vary from one
	# solo boss to a protected boss with three guards. Match both to the same
	# stage of progression, preserving relative stats and skill windups.
	var current := total(encounter)
	if current == target: return
	var originals: Array[Dictionary] = []
	for enemy: UnitStats in encounter.enemies:
		originals.append({"health":enemy.max_health.duplicate(), "attack":enemy.attack_damage.duplicate(), "power":enemy.ability_power})
	var low := 0.0 if current > target else 1.0
	var high := maxf(1.0, float(target) / maxf(1.0, current))
	_scale(encounter, originals, high)
	while total(encounter) < target:
		high *= 1.25
		_scale(encounter, originals, high)
	for iteration in 14:
		var middle := (low + high) * 0.5
		_scale(encounter, originals, middle)
		if total(encounter) >= target: high = middle
		else: low = middle
	_scale(encounter, originals, high)
	# A group of identical attackers can all round up together. Carrying that
	# whole jump into the next room can make an easier tier overtake a harder
	# one. Fine-tune HP only, leaving attacks, skills and N0 unchanged.
	if PlayerStats.difficulty_level > 0 and not encounter.protected_opening:
		_trim_rounding(encounter, target)

static func _trim_rounding(encounter: BattleStats, target: int) -> void:
	var actual := total(encounter)
	if actual <= target + 3: return
	# With fixed offense the rating is proportional to sqrt(HP). Use a
	# ceiling for each unit so identical guards keep identical stats.
	var ratio := pow(float(target) / actual, 2.0)
	var health: Array = []
	for enemy: UnitStats in encounter.enemies:
		health.append(enemy.max_health.duplicate())
		for tier in enemy.max_health.size():
			enemy.max_health[tier] = ceili(enemy.max_health[tier] * ratio)
	# Per-unit power is rounded too. Never drop below the required floor.
	if total(encounter) < target:
		for i in encounter.enemies.size():
			encounter.enemies[i].max_health = health[i]

static func _scale(encounter: BattleStats, originals: Array[Dictionary], factor: float) -> void:
	for index in encounter.enemies.size():
		var enemy := encounter.enemies[index]
		var original := originals[index]
		for tier in enemy.max_health.size():
			enemy.max_health[tier] = maxi(1, roundi(int(original.health[tier]) * factor))
		for tier in enemy.attack_damage.size():
			enemy.attack_damage[tier] = maxi(1, roundi(int(original.attack[tier]) * factor))
		enemy.ability_power = roundi(int(original.power) * factor)
