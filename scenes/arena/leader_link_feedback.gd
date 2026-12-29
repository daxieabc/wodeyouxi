extends RefCounted
## Compare settled formations only. The first one belongs to arena restoration.
const LEADER := preload("res://custom_nodes/leader_active_skill.gd")

var active := false
var _hero := ""

func reset() -> void:
	_hero = ""
	active = false

func observe(hero: String, count: int) -> String:
	var linked := count >= LEADER.LINKS.REQUIRED
	var changed := hero == _hero and active != linked
	_hero = hero
	active = linked
	if not changed or not LEADER.LINKS.LEADERS.has(hero): return ""
	var title := GameLocale.text(LEADER.definition(hero).name)
	if hero == "warrior": title = GameLocale.text("护盾")
	if hero == "priest": title = GameLocale.text("第二人治疗")
	return "%s %s→%s" % [title, _value(hero, not linked), _value(hero, linked)]

func _value(hero: String, linked: bool) -> String:
	match hero:
		"ranger": return GameLocale.text("%d秒") % LEADER.wind_delay(linked)
		"warrior": return "%d%%" % roundi(LEADER.guard_ratio(linked) * 100)
		"wizard": return str(LEADER.meteor_damage(PlayerStats.level, linked))
		"priest": return "%d%%" % (roundi(LEADER.BONUS_HEAL * 100) if linked else 0)
	return ""
