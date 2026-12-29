extends RefCounted
## Commander resources are whole morale pips; animal health is unchanged.
const INITIAL := 3
const BASELINE := 3
const MAXIMUM := 7
const STEP_BONUS := 0.03
const RALLY_ROLLS := 2
const SOURCE := "morale"

# The first rematch keeps the original formation bonus. Never refund a pip
# or change the ledger used for defeat, recovery and the next room.
static func combat_value(current: int, room: Room, preview_retry := false) -> int:
	if current > 0 and room and room.type == Room.Type.BOSS and room.battle_retry_count + int(preview_retry) == 1:
		return clampi(room.boss_opening_morale, current, MAXIMUM)
	return current

static func defeat_loss(kind: String, grade := "") -> int:
	return 3 if kind == "boss" else 2 if grade == "crushing" else 1

static func bonus_ratio(value: int) -> float:
	# A weakened expedition loses its bonus, never the animals' base stats.
	return (clampi(value, BASELINE, MAXIMUM) - BASELINE) * STEP_BONUS

static func rally_rolls(before: int, after: int) -> int:
	# Called only for a paid combat loss. Healing above the threshold re-arms it.
	return RALLY_ROLLS if before >= BASELINE and after > 0 and after < BASELINE else 0

static func rally_hint(rolls: int) -> String:
	return GameLocale.format("本幕免费刷新 +%d", [rolls])

static func multiplier(value: int) -> float:
	return 1.0 + bonus_ratio(value)

static func modifier_rows(value: int) -> Array[Array]:
	var rows: Array[Array] = []
	var bonus := bonus_ratio(value)
	if is_zero_approx(bonus): return rows
	for kind in [Modifier.Type.UNIT_MAXHEALTH, Modifier.Type.UNIT_AD,
			Modifier.Type.UNIT_AP, Modifier.Type.UNIT_ATKSPEED,
			Modifier.Type.UNIT_ARMOR, Modifier.Type.UNIT_MAGICRESIST]:
		rows.append([kind, bonus, true, SOURCE])
	return rows
