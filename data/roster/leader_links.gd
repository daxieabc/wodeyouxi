extends RefCounted
## Links count distinct deployed animal types, just like species bonuses.
const SPECIES := preload("res://data/roster/animal_species.gd")
const REQUIRED := 2
const LEADERS := {
	"warrior": {"species": "species_bear", "name": "熊族", "team": "autumn_bears", "detail": "上阵2种熊族，护盾提高至35%。"},
	"ranger": {"species": "species_canine", "name": "犬族", "team": "northern_pact", "detail": "上阵2种犬族，提前至第6秒释放。"},
	"wizard": {"species": "species_bird", "name": "鸟族", "team": "feather_watch", "detail": "上阵2种鸟族，星陨伤害＋50%。"},
	"priest": {"species": "species_marine", "name": "海族", "team": "dawn_clinic", "detail": "上阵2种海族，生命比例次低者也回复20%。"},
}

static func matches(hero_id: String, unit_id: String) -> bool:
	var trait_data := SPECIES.get_trait_for(unit_id)
	return trait_data != null and LEADERS.has(hero_id) and trait_data.link_id == LEADERS[hero_id].species

static func count_deployed(hero_id: String, ids: Array) -> int:
	var counted := {}
	for id in ids:
		if matches(hero_id, str(id)): counted[str(id)] = true
		if counted.size() == REQUIRED: break
	return counted.size()

static func detail(hero_id: String) -> String:
	return GameLocale.text(LEADERS[hero_id].detail) if LEADERS.has(hero_id) else ""

static func deployed(hero_id: String, count: int) -> String:
	if not LEADERS.has(hero_id): return ""
	return GameLocale.text(LEADERS[hero_id].name) + " · " + (GameLocale.text("已上阵 %d/%d") % [count, REQUIRED])

static func cast_badge(record: Dictionary) -> Texture2D:
	if not record.has("cast_time") or record.get("link_count", 0) < REQUIRED: return null
	var hero := str(record.get("hero_id", ""))
	if not LEADERS.has(hero): return null
	return SPECIES.BADGES.for_species(LEADERS[hero].species)

static func loss_gap(record: Dictionary) -> String:
	if not record.has("first_gap"): return ""
	var delta := (GameLocale.text("%.1f秒") % float(record.first_gap)).replace(".0", "")
	return GameLocale.format("首位阵亡比%s早%s", [GameLocale.text(record.skill), delta])

static func cast_details(record: Dictionary) -> String:
	if not record.has("cast_time"): return ""
	var second := String.num(record.cast_time, 1).trim_suffix(".0")
	var timing := GameLocale.format("%s秒 · %d名目标", [second, record.affected])
	var title := GameLocale.text(record.skill)
	if cast_badge(record):
		title += " · " + deployed(record.hero_id, record.link_count)
	var lines: Array[String] = [title, timing]
	if record.has("first_gap"): lines.append(loss_gap(record))
	if record.has("alive"):
		lines.append(GameLocale.text("释放时存活 %d 名伙伴") % int(record.alive))
	match record.get("hero_id", ""):
		"warrior":
			lines.append(GameLocale.text("发放护盾 %d · 实际吸收 %d") % [record.shield_granted, roundi(record.shield_absorbed)])
		"wizard":
			lines.append(GameLocale.text("有效伤害 %d") % record.damage)
		"priest":
			lines.append(GameLocale.text("有效治疗 %d") % record.healing)
			for index in record.heal_targets.size():
				var target: Dictionary = record.heal_targets[index]
				lines.append("%d. %s +%d" % [index + 1, GameLocale.text(target.name), target.amount])
	return "\n".join(lines)

static func progress(hero_id: String, count: int, recommended := false) -> String:
	if not LEADERS.has(hero_id): return ""
	var pattern := "荐·领队 %s %d/2" if recommended else "领队 · %s %d/2"
	return GameLocale.text(pattern) % [GameLocale.text(LEADERS[hero_id].name), count]

static func team_progress(team: Dictionary, full := false) -> String:
	var caption := GameLocale.text(team.name) if full else GameLocale.text("推荐")
	return "%s · %s %d/%d" % [caption, GameLocale.text(team.species), team.count, team.goal]
