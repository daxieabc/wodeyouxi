extends RefCounted
## New investments belong to one owned UnitStats. Legacy species grants remain
## readable, but never become the destination of a new camp transaction.
const KINDS := ["attack", "health", "power", "attack_speed", "armor", "magic_resist"]
const REST := 2
const RESUPPLY := 3
const FREE_REROLLS := 2
const DEFINITIONS := {
	"attack": {"title": "武艺训练", "gain": "攻击力 +2", "metric": "attack", "modifier": Modifier.Type.UNIT_AD, "amount": 2.0, "percent": false},
	"health": {"title": "体能训练", "gain": "最大生命 +12", "metric": "max_health", "modifier": Modifier.Type.UNIT_MAXHEALTH, "amount": 12.0, "percent": false},
	"power": {"title": "灵性训练", "gain": "法术强度 +15", "metric": "power", "modifier": Modifier.Type.UNIT_AP, "amount": 15.0, "percent": false},
	"attack_speed": {"title": "敏捷训练", "gain": "攻速 +0.10次/秒", "metric": "attack_speed", "modifier": Modifier.Type.UNIT_ATKSPEED, "amount": 0.10, "percent": false},
	"armor": {"title": "护甲训练", "gain": "护甲 +6", "metric": "armor", "modifier": Modifier.Type.UNIT_ARMOR, "amount": 6.0, "percent": false},
	"magic_resist": {"title": "魔抗训练", "gain": "魔法抗性 +6", "metric": "magic_resist", "modifier": Modifier.Type.UNIT_MAGICRESIST, "amount": 6.0, "percent": false},
}

static func definitions() -> Dictionary:
	return DEFINITIONS.duplicate(true)

static func is_trained(stats: UnitStats) -> bool:
	return stats != null and (not stats.personal_training.is_empty() or PlayerStats.training_by_id.has(stats.get_unit_id()))

static func completed_count(room: Room) -> int:
	return maxi(0,room.camp_training_count) if room else 0

static func rest_used(room: Room) -> bool:
	return not room or room.expedition_completed or room.expedition_choice != -1 or completed_count(room) > 0

static func training_used(room: Room) -> bool:
	return room != null and (completed_count(room) > 0 or room.expedition_choice >= 5)

static func availability_error(room: Room) -> String:
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return "本次远征已经结束。"
	if not room or room.expedition_completed: return "这处营地已离开。"
	if room.type not in [Room.Type.TREASURE, Room.Type.CAMPFIRE]: return "这里无法训练动物。"
	if room.expedition_choice == REST: return "本营地已选择休息，无法训练。"
	if room.expedition_choice == RESUPPLY: return "本营地已整备，无法训练。"
	if training_used(room): return "本营地已完成训练，只能训练一次。"
	if room.expedition_choice != -1: return "这处营地已经行动过。"
	return ""

static func purchase_error(room: Room, entry: Dictionary, kind: String) -> String:
	var reason := availability_error(room)
	return reason if not reason.is_empty() else error(entry, kind)

static func error(entry: Dictionary, kind: String) -> String:
	var index := int(entry.get("index", -1))
	var stats := entry.get("stats") as UnitStats
	if not stats or index < 0 or index >= PlayerStats.current_units_info.size() or PlayerStats.current_units_info[index].get("state") != stats:
		return "这只动物已不在队伍中，请重新选择。"
	if stats.team != UnitStats.Team.PLAYER: return "请选择已购买的动物。"
	if kind not in DEFINITIONS: return "请选择训练方向。"
	if kind in ["attack", "attack_speed"] and not stats.uses_attack_stats():
		return "这只动物不会普攻，无法进行攻击或攻速训练。"
	if kind == "power" and not stats.uses_ability_power():
		return "这只动物的技能不使用法强，无法进行法强训练。"
	if kind == "attack" and stats.uses_magic_attack():
		return "这只动物使用魔法普攻，请选择法强或攻速训练。"
	# Lazy load avoids a compile-time cycle: snapshots use modifier_rows, which
	# does not call eligibility or perform a transaction.
	if kind in ["power", "attack_speed"]:
		var values: Dictionary = load("res://custom_nodes/camp_training_preview.gd").snapshot(entry)
		if kind == "power" and float(values.power) >= 250.0:
			return "法术强度已达上限，训练不会收益。"
		if kind == "attack_speed":
			if not values.can_attack: return "这只动物不会普攻，无法进行攻速训练。"
			if float(values.attack_speed) >= 3.0: return "攻击速度已达上限，训练不会收益。"
	return ""

static func train(room: Room, entry: Dictionary, kind: String) -> Dictionary:
	var reason := purchase_error(room, entry, kind)
	if not reason.is_empty(): return {"ok": false, "message": reason}
	var stats := entry.stats as UnitStats
	# Replace the dictionary so a shallow resource copy cannot share a writable
	# record with another animal, a plan, a preview or a fighting actor.
	var investments := stats.personal_training.duplicate(true)
	investments[kind] = maxi(0, int(investments.get(kind, 0))) + 1
	stats.personal_training = investments
	room.camp_training_count = 1
	room.expedition_choice = 5 + KINDS.find(kind)
	# Commit the room receipt before listeners can refresh or checkpoint the grant.
	stats.emit_changed()
	return {"ok": true, "cost": 0, "message": "%s完成%s；仅这只动物获得提升，合成后保留。" % [stats.name, DEFINITIONS[kind].title]}

static func modifier_rows(stats: UnitStats, proposed_kind := "") -> Array[Array]:
	var result: Array[Array] = []
	if not stats: return result
	for kind: String in KINDS:
		var count := maxi(0, int(stats.personal_training.get(kind, 0))) + (1 if kind == proposed_kind else 0)
		if count <= 0: continue
		var definition: Dictionary = DEFINITIONS[kind]
		result.append([definition.modifier, float(definition.amount) * count, definition.percent, "personal_training_" + kind])
	return result
