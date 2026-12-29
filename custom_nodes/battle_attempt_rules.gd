extends RefCounted
## Rules shared by the result preview, settlement and persisted room.
const PERFECT_GOLD := 2
const REINFORCED_XP := 2

static func can_retry(room: Room) -> bool:
	return room != null and room.type == Room.Type.BOSS and PlayerStats.hp > 0 and not PlayerStats.run_finished

static func prepare(room: Room) -> void:
	var serial := int(room.event_state.get("battle_serial", 0))
	if room.battle_retry_serial == serial: return
	room.battle_retry_serial = serial
	room.battle_retry_count = 0
	room.boss_opening_morale = 0
	room.pending_defeat.clear()
	room.battle_casualties.clear()

static func grade(won: bool, deployed: int, surviving: int, enemies_deployed: int, enemies_surviving: int) -> String:
	if deployed <= 0: return ""
	if won and surviving == deployed: return "perfect"
	if not won and enemies_deployed > 0 and enemies_surviving == enemies_deployed: return "crushing"
	return ""

static func extra_experience(room: Room, won: bool, kind: String, difficulty: int, base_xp: int) -> int:
	# Some events use normal loot, so check the actual room as well as the settlement kind.
	if not room or not room.battle_stats or room.battle_retry_count > 0 or base_xp <= 0:
		return 0
	var normal := room.type == Room.Type.MONSTER and kind == "normal"
	var elite := room.type == Room.Type.ELITE and kind == "elite"
	if won:
		return REINFORCED_XP if (normal or elite) and not room.battle_stats.mechanic_variant.is_empty() else 0
	# A half-reward defeat already pays at least one XP whenever the base is two or more.
	if normal and room.chapter_index == 0 and room.battle_stats.protected_opening and difficulty in [0, 1] and base_xp == 1:
		return 1
	return 0

static func rewards(gold: int, xp: int, won: bool, kind: String, result_grade: String, retried: bool) -> Vector2i:
	if won:
		gold += PERFECT_GOLD if result_grade == "perfect" else 0
	elif kind in ["normal", "elite"]:
		gold /= 2
		xp /= 2
	else:
		gold = 0
		xp = 0
	if retried:
		gold /= 2
		xp /= 2
	return Vector2i(gold, xp)
