extends SceneTree
## Measure the enemies a player actually faces on paired paths. No simulated
## player wins: assume the route was traversed and skip optional event fights.
var M: int
var E: int
var B: int
var player: Node
var chapters: Script
var curve: Script
var rules: Script
var out: FileAccess
var failures := 0
var last_power := 0
var forest_fights := 0
var last_tier_power := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/balance_20261213/"):
		push_error("Use isolated balance_20261213 userdata")
		quit(90)
		return
	player = root.get_node("PlayerStats")
	chapters = load("res://data/campaign/chapter_data.gd")
	curve = load("res://data/campaign/encounter_power_curve.gd")
	rules = load("res://custom_nodes/difficulty_rules.gd")
	_check_pressure_ramp()
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() else 12
	out = FileAccess.open("user://routes.csv", FileAccess.WRITE)
	out.store_line("seed,tier,path,act,row,band,id,variant,power,hp,attack,xp,gold")
	var kind = load("res://data/room/room.gd").Type
	M = kind.MONSTER
	E = kind.ELITE
	B = kind.BOSS
	_check_forest_transition(kind.EVENT)
	var generator = load("res://scenes/map/map_generator.gd").new()
	# Hold references during the audit to avoid loading hundreds of sprite
	# frames again on every map. Encounters still use private stat copies.
	var templates := []
	var catalog = load("res://data/enemies/enemy_catalog.gd")
	for act in 3:
		for id in catalog.ids_for_chapter(act):
			templates.append(load("res://data/enemies/%s.tres" % id))
	for sample in count:
		var map_seed := 49037 + 131 * sample
		last_tier_power.clear()
		for level in range(6):
			player.difficulty_level = level
			for risk in [false, true]:
				last_power = 0
				forest_fights = 0
				player.run_records = {}
				for act in range(3):
					generator.chapter_index = act
					var graph: Array = generator.generate_map(map_seed + act * 503, level)
					var room: Resource = graph[0][3]
					while room:
						if room.type in [M,E,B]: _measure(room, map_seed, level, risk)
						if room.next_rooms.is_empty(): break
						var next: Resource = room.next_rooms[0]
						for branch: Resource in room.next_rooms:
							if _priority(branch, risk) > _priority(next, risk): next = branch
						room = next
					var used: Array = player.run_records.get("_reinforced_rooms",{}).get(str(act),[])
					_check(used.size() <= rules.reinforced_room_limit(level), "Reinforcement cap")
		out.flush()
		print("Map pairs sampled: ",sample + 1)
	generator.free()
	out.close()
	print("BALANCE_ROUTES seeds=",count," failures=",failures)
	quit(int(failures > 0))

func _check_pressure_ramp() -> void:
	var locale = root.get_node("GameLocale")
	for level in range(rules.MAX_LEVEL + 1):
		var description: String = rules.pressure_description(level)
		var english: String = locale.english.translate_text(description)
		_check(english != description, "Untranslated pressure description N%d" % level)
		for act in chapters.COUNT:
			var first: float = rules.pressure(level, act, 0.0)
			var last: float = rules.pressure(level, act)
			var context := "N%d act %d" % [level, act + 1]
			if level == 0:
				_check(is_equal_approx(last, 1.0), "Learning route changed: " + context)
			else:
				_check(last > rules.pressure(level - 1, act), "Difficulty budgets crossed: " + context)
			_check(is_equal_approx(first, rules.pressure(level, maxi(0, act - 1))), "Pressure discontinuity: " + context)
			_check(is_equal_approx(rules.pressure(level, act, 0.5), (first + last) * 0.5), "Unexpected midpoint: " + context)
			if act == 0 or level == 0:
				_check(is_equal_approx(first, last), "Unexpected forest or N0 ramp: " + context)
			else:
				_check(last > first, "Flat late-game target: " + context)
			var amount := "%d%%" % roundi(last * 100)
			_check(description.contains(amount) and english.contains(amount), "Incorrect budget description: " + context)

func _check_forest_transition(event: int) -> void:
	var room: Resource = load("res://data/room/room.gd").new()
	var boss_row: int = chapters.map_room_count(0) - 1
	var lower_tier := 0
	for tier in range(6):
		player.difficulty_level = tier
		var context := " N%d" % tier
		var pressure: float = rules.pressure(tier)
		var third: int = curve.FOREST_THIRD[tier]
		if tier == 0:
			_check(curve.FOREST_SECOND[tier] == 360 and third == 480, "Learning route opening changed")
		else:
			_check(curve.FOREST_SECOND[tier] > curve.FOREST_SECOND[tier - 1] and third > curve.FOREST_THIRD[tier - 1], "Opening tiers crossed" + context)
		# Shuffled save order, a loss, an event fight, a skipped room and
		# current/future checkpoints must all give the same three prior fights.
		var records := {
			"0:9:1":{"kind":E, "fought":true, "enemy_power":9000},
			"0:4:3":{"kind":M, "fought":true, "won":false, "enemy_power":third},
			"0:1:5":{"kind":M, "fought":true, "enemy_power":curve.FOREST_SECOND[tier]},
			"0:3:3":{"kind":event, "fought":true, "enemy_power":9000},
			"0:6:3":{"kind":event, "fought":true, "enemy_power":9000},
			"0:10:3":{"kind":event, "fought":true, "enemy_power":9000},
			"0:0:3":{"kind":M, "fought":true, "enemy_power":240},
			"0:2:3":{"kind":M, "fought":false, "enemy_power":9000},
			"0:5:1":{"kind":E, "fought":true, "enemy_power":9000},
		}
		room.type = E
		room.row = 5
		var before := records.duplicate(true)
		var fourth: int = curve.minimum_power(room, records, boss_row)
		_check(records == before, "Preview changed history" + context)
		_check(fourth > lower_tier and fourth <= floori(1.6 * third), "First elite jump or tier inversion" + context)
		if tier >= 3: _check(fourth == floori(1.6 * third), "Unexpected high-tier elite cap" + context)
		lower_tier = fourth
		records["0:4:3"].enemy_power = third + 20
		_check(curve.minimum_power(room, records, boss_row) == fourth, "Third-fight rounding amplified" + context)
		records["0:4:3"].enemy_power = third
		room.type = M
		var ordinary := mini(roundi(662 * pressure), floori(1.6 * third))
		_check(curve.minimum_power(room, records, boss_row) == ordinary, "Ordinary fourth fight or opening cap" + context)
		records.erase("0:9:1")
		records["0:5:1"].enemy_power = fourth
		room.row = 7
		var fifth: int = curve.minimum_power(room, records, boss_row)
		var deferred := roundi(862 * pressure) - fourth
		var step := ceili(31 * pressure)
		_check(absi((fifth - fourth - step) * 2 - deferred) <= 1, "Fifth fight did not recover half" + context)
		records["0:7:1"] = {"kind":M, "fought":true, "enemy_power":fifth}
		room.row = 8
		var sixth: int = curve.minimum_power(room, records, boss_row)
		_check(sixth == roundi(862 * pressure) + step + ceili(62 * pressure), "Sixth fight missed normal curve" + context)
		records.erase("0:7:1")
		room.row = 13
		room.type = E
		_check(curve.minimum_power(room, records, boss_row) <= floori(1.6 * fourth), "Delayed fifth fight spike" + context)
		records.erase("0:5:1")
		_check(curve.minimum_power(room, records, boss_row) == fourth, "Detours bypassed first elite cap" + context)
		room.type = B
		room.row = boss_row
		_check(curve.minimum_power(room, records, boss_row) == roundi(curve.BOSS[0] * pressure), "Early boss changed" + context)

func _priority(room: Resource, risk: bool) -> int:
	if room.type == E: return 3 if risk else 0
	if room.type == M: return 2 if risk else 1
	return 1 if risk else 2

func _measure(room: Resource, map_seed: int, level: int, risk: bool) -> void:
	var preview: Resource = chapters.preview_room_encounter(room)
	var snapshot := _stats(preview)
	chapters.prepare_room_encounter(room)
	var battle: Resource = chapters.create_encounter(room.battle_stats, room.chapter_index, room)
	_check(preview == room.battle_stats and snapshot == _stats(preview), "Preview or base template changed")
	_check(battle.enemies.size() == battle.enemies_position.size(), "Enemy count")
	var power: int = curve.total(battle)
	var key := "%d:%d:%d" % [room.chapter_index,room.row,room.column]
	var context := "seed=%d N%d %s %s" % [map_seed,level,key,battle.encounter_id]
	_check(power > last_power, "Pressure stalled: " + context)
	if room.chapter_index == 0 and room.type != B:
		forest_fights += 1
		if forest_fights in [4, 5]:
			var target: int = curve.minimum_power(room, player.run_records, chapters.map_room_count(0) - 1)
			_check(target <= floori(1.6 * last_power) and power >= target, "Forest transition budget: " + context)
	last_power = power
	var tier_key := "%s:%s:%s" % [str(risk), key, battle.encounter_band]
	if battle.protected_opening:
		# Opening targets are close enough to round to identical integer stats.
		_check(power >= last_tier_power.get(tier_key, 0), "Opening inversion: " + context)
	else:
		_check(power > last_tier_power.get(tier_key, 0), "Tier inversion: " + context)
	last_tier_power[tier_key] = power
	_check(battle.xp_reward == chapters.experience_reward(room.chapter_index, battle.encounter_band), "Base XP mismatch: " + context)
	if not battle.mechanic_variant.is_empty():
		_check(not battle.mechanic_preview.is_empty() and battle.mechanic_preview == preview.mechanic_preview, "Missing preview: " + context)
		_check(not battle.protected_opening and room.type != B, "Protected battle reinforced: " + context)
		if battle.mechanic_variant == "tempo":
			_check(battle.mechanic_preview.contains("%d%%" % roundi(battle.mechanic_multiplier * 100)), "Incorrect cooldown: " + context)
			_check(battle.mechanic_multiplier == rules.tempo_cooldown_multiplier(level), "Tempo mismatch: " + context)
	# Alternating wins and losses must both advance the next room. Explicitly
	# check a failed boss retry against the same pre-battle history.
	player.run_records[key] = {"fought":true, "won":room.type != B and room.row % 2 == 0, "encounter_id":battle.encounter_id, "kind":room.type, "enemy_power":power}
	if room.type == B:
		_check(power >= roundi(curve.BOSS[room.chapter_index] * rules.pressure(level, room.chapter_index)), "Boss below act target: " + context)
		var retry: Resource = chapters.create_encounter(preview, room.chapter_index, room)
		_check(_stats(retry) == _stats(battle), "Boss retry changed: " + key)
		player.run_records[key].won = true
	out.store_csv_line(PackedStringArray([str(map_seed),str(level),"hunt" if risk else "safe",str(room.chapter_index + 1),
		str(room.row),battle.encounter_band,battle.encounter_id,battle.mechanic_variant,str(power),
		str(battle.enemies[0].max_health[0]),str(battle.enemies[0].attack_damage[0]),str(battle.xp_reward),str(battle.roll_gold_reward())]))

func _stats(battle: Resource) -> Array:
	var result := []
	for unit: Resource in battle.enemies:
		result.append([unit.get_unit_id(),unit.max_health[0],unit.attack_damage[0],unit.ability_power])
	return result

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
