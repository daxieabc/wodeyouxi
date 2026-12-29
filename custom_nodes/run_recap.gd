extends RefCounted
## A compact ledger in run_records, persisted alongside the ordinary checkpoints.
## It contains only values, never actor references or textures.
const KEY := "_recap"
const METRICS := ["damage", "healing", "taken"]

static func record(records: Dictionary, arena: Node, room: Room, won: bool) -> void:
	var handler := arena.get_node("BattleHandler")
	var encounter: BattleStats = arena.get("battle_stats")
	var battle := {
		"id": str(arena.get_meta("settlement_id", "")), "act": room.chapter_index,
		"floor": preload("res://data/campaign/chapter_data.gd").display_floor(room),
		"name": encounter.encounter_name if encounter else "",
		"boss": room.type == Room.Type.BOSS, "won": won, "seconds": snappedf(handler.combat_statistics.elapsed, 0.1),
	}
	var opening: Dictionary = handler.combat_statistics.leader_record
	if not opening.is_empty():
		battle["leader_id"] = opening.hero_id
		battle["linked"] = int(opening.get("link_count", 0)) >= preload("res://data/roster/leader_links.gd").REQUIRED
	if battle.boss and encounter:
		if not handler.combat_statistics.wanted_history.is_empty():
			battle["wanted"] = handler.combat_statistics.wanted_history.duplicate(true)
		for field in ["attempt", "opening_gold", "retry_gold", "formation_changed", "repositioned"]:
			if handler.boss_opening.has(field): battle[field] = handler.boss_opening[field]
		for enemy: UnitStats in encounter.enemies:
			if enemy.is_boss:
				battle["boss_id"] = enemy.get_unit_id()
				break
	add_battle(records, battle, handler.combat_statistics.records.values())

static func add_battle(records: Dictionary, battle: Dictionary, actors: Array) -> void:
	var book: Dictionary = records.get(KEY, {})
	# The retry prompt checkpoints the defeat before a subsequent abandon or retry.
	if battle.id == "" or book.get("last_id", "") == battle.id: return
	var totals: Dictionary = book.get("totals", {})
	var lineup := []
	var fielded := {}
	var alive := 0
	var top_damage := 0
	var top_name := ""
	for row: Dictionary in actors:
		var id := str(row.get("unit_id", ""))
		if id.is_empty() or row.get("temporary", false): continue
		lineup.append({"id": id, "name": row.name, "tier": row.tier})
		if not row.dead: alive += 1
		if row.damage > top_damage:
			top_damage = int(row.damage)
			top_name = str(row.name)
		var total: Dictionary = totals.get(id, {"id":id, "name":row.name, "tier":0, "damage":0, "healing":0, "taken":0, "score":0, "battles":0})
		total.tier = maxi(total.tier, row.tier)
		if not fielded.has(id): total.battles += 1
		fielded[id] = true
		for metric: String in METRICS:
			total[metric] += int(row[metric])
			total.score += int(row[metric])
		totals[id] = total
	if lineup.is_empty(): return
	if battle.act == 0 and battle.get("linked", false) and not book.has("first_link"):
		# Compare the last two deployments as multisets. Repeated copies count
		# for substitution history but never trigger a link on their own.
		var removed := []
		var added := []
		for old: Dictionary in book.get("lineup", []): removed.append(old.id)
		for piece: Dictionary in lineup:
			if piece.id in removed: removed.erase(piece.id)
			else: added.append(piece.id)
		book.first_link = {"number": int(book.get("battles", 0)) + 1, "hero_id": battle.leader_id, "removed": removed, "added": added}
	battle = battle.duplicate()
	battle.alive = alive
	battle.size_at_start = lineup.size()
	battle.top_name = top_name
	battle.top_damage = top_damage
	if battle.boss and battle.has("attempt"):
		# last_fights is replaced by the next attempt. Keep every boss outcome
		# with its opening gold and change flag, even across a retry checkpoint.
		var attempts: Array = book.get("boss_attempts", [])
		attempts.append(battle)
		book.boss_attempts = attempts
	# Keep one closing fight per act. A retry replaces the previous attempt
	# without losing its contribution to the run totals.
	var last_fights: Dictionary = book.get("last_fights", {})
	last_fights[str(battle.act)] = battle
	book.last_fights = last_fights
	if _more_memorable(battle, book.get("highlight", {})): book.highlight = battle
	book.last_id = battle.id
	book.totals = totals
	book.lineup = lineup
	book.battles = int(book.get("battles", 0)) + 1
	book.wins = int(book.get("wins", 0)) + int(battle.won)
	records[KEY] = book

# Favor a boss win, then a narrow victory and finally the longer fight.
static func _more_memorable(battle: Dictionary, previous: Dictionary) -> bool:
	if previous.is_empty(): return true
	if battle.won != previous.won: return battle.won
	if battle.boss != previous.boss: return battle.boss
	var margin: int = battle.alive * previous.size_at_start - previous.alive * battle.size_at_start
	if margin != 0: return margin < 0
	return battle.seconds > previous.seconds

static func retry_summary(attempts: Array, act := -1) -> Dictionary:
	var stats := {"total": 0, "wins": 0, "comparable": 0, "moved": 0, "unchanged": 0, "repeat_losses": 0, "gold": []}
	for battle: Dictionary in attempts:
		if battle.get("attempt", 1) < 2 or (act >= 0 and battle.act != act): continue
		stats.total += 1
		stats.wins += int(battle.won)
		if battle.has("repositioned"):
			stats.comparable += 1
			stats.moved += int(battle.repositioned)
		if battle.has("formation_changed") and not battle.formation_changed:
			stats.unchanged += 1
			stats.repeat_losses += int(not battle.won)
		if battle.has("opening_gold"):
			var gold := str(battle.opening_gold)
			if battle.has("retry_gold"): gold = "%d → %d" % [battle.retry_gold, battle.opening_gold]
			stats.gold.append(gold)
	return stats

static func summary(records: Dictionary, blessings: Array) -> Dictionary:
	var book: Dictionary = records.get(KEY, {})
	if book.is_empty(): return {}
	var best := {}
	for metric: String in ["score", "damage", "healing", "taken"]:
		var winner := {}
		for animal: Dictionary in book.totals.values():
			if winner.is_empty() or animal[metric] > winner[metric]:
				winner = animal
		if metric == "score" or winner[metric] > 0: best[metric] = winner
	return {"best": best, "lineup": book.lineup, "highlight": book.highlight, "last_fights": book.last_fights,
		"boss_attempts": book.get("boss_attempts", []),
		"retries": retry_summary(book.get("boss_attempts", [])),
		"first_link": book.get("first_link", {}),
		"battles": book.battles, "wins": book.wins, "blessings": blessings.duplicate()}
