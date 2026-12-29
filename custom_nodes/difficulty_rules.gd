extends RefCounted

const MAX_LEVEL := 5
# The curve uses a team budget. This is not a multiplier on top of the
# previous enemy's HP or the player's current strength.
# Columns are N0–N5. Each row is the target at that act's boss.
# N0 is the learning route. N1 tests drafting and economy before adding
# tactical encounters on N2+. The same route budget applies on every visit.
const ACT_END_PRESSURE := [
	[1.0, 1.40, 1.44, 1.48, 1.52, 1.56],
	[1.0, 1.61, 1.65, 1.69, 1.73, 1.77],
	[1.0, 2.26, 2.31, 2.36, 2.41, 2.46],
]
const TEMPO_COOLDOWN := [1.0, 1.0, 1.0, 0.95, 0.88, 0.80]
const BOSS_COOLDOWN := [1.0, 1.0, 1.0, 1.0, 0.90, 0.82]
const RESTRICTIONS := [
	"敌方加强前后排掩护，森林前三场普通战保底1经验",
	"每幕至多1场两翼轰击，胜利+2经验",
	"每幕至多2场强化战，强化技能冷却缩至95%",
	"每幕至多3场强化战，首领主循环冷却缩至90%",
	"每幕至多4场强化战，首领主循环冷却缩至82%",
]

static func pressure(level: int, act: int = 0, progress: float = 1.0) -> float:
	var tier := clampi(level, 0, MAX_LEVEL)
	var stage := clampi(act, 0, ACT_END_PRESSURE.size() - 1)
	var start: float = ACT_END_PRESSURE[maxi(stage - 1, 0)][tier]
	var finish: float = ACT_END_PRESSURE[stage][tier]
	return lerpf(start, finish, clampf(progress, 0.0, 1.0))

static func tempo_cooldown_multiplier(level: int) -> float:
	return TEMPO_COOLDOWN[clampi(level, 0, MAX_LEVEL)]

static func pressure_description(level: int) -> String:
	return "敌军逐战增强 · 各幕末基准为N0的%d%%/%d%%/%d%%" % [
		roundi(pressure(level, 0) * 100), roundi(pressure(level, 1) * 100), roundi(pressure(level, 2) * 100)]

static func description(level: int) -> String:
	var tier := clampi(level, 0, MAX_LEVEL)
	var lines: Array[String] = ["N%d · %s" % [tier, "基础远征" if tier == 0 else "进阶远征"]]
	if tier > 0: lines.append(RESTRICTIONS[tier - 1])
	if tier > 0: lines.append(pressure_description(tier))
	if tier == 0: lines.append("森林前三场普通战保底1经验")
	if tier >= 3: lines.append("强化战 · 胜利额外获得2经验")
	return "\n".join(lines)

static func elite_weight_multiplier(_level: int) -> float:
	return 1.0

static func hero_health(_base: int, _level: int) -> int:
	return preload("res://custom_nodes/morale_rules.gd").INITIAL

static func healing_amount(base: int, _level: int) -> int:
	return maxi(0,base)

static func equipment_price(base: int, _level: int) -> int:
	return base

static func reroll_price(_level: int) -> int:
	return 2

static func casualty_extra(_level: int) -> int:
	return 0

static func defeat_extra(_level: int) -> int:
	return 0

static func reinforced_room_limit(level: int) -> int:
	return maxi(0,clampi(level,0,MAX_LEVEL)-1)

static func boss_cooldown_multiplier(level: int) -> float:
	return BOSS_COOLDOWN[clampi(level, 0, MAX_LEVEL)]

static func boss_retry_allowed(_level: int) -> bool:
	return true
