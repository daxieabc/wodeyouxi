extends Node
## One automatic command per battle. No manual input or expedition charge bank.
signal changed
signal cast(hero_id: String, affected: int)

const RULES_TEXT := "满足条件自动释放，每场一次。"
const METEOR_RADIUS := 1.5 * Arena.CELL_SIZE.x
const BATTLE_FX := preload("res://components/pixelfx_battle.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const BONUS_HEAL := 0.20
const DEFINITIONS := {
	"warrior": {"name": "坚守号令", "role": "tank", "description": "全队生命<=60%时，全体存活伙伴获得25%最大生命护盾，持续6秒。"},
	"ranger": {"name": "疾风齐射", "role": "damage", "description": "开战10秒后，可普攻伙伴攻速＋40%，持续6秒。"},
	"wizard": {"name": "星陨", "role": "damage", "description": "3名敌人聚集时，轰击最密集处，造成魔法伤害（18＋领队等级×6），半径1.5格；最迟第12秒释放。"},
	"priest": {"name": "晨光救援", "role": "healing", "description": "伙伴生命低于30%时，治疗生命比例最低的伙伴40%最大生命，并净化。受仁心加成。"},
}
var hero_id := "warrior"
var active := false
var spent := false
var elapsed := 0.0
var handler: BattleHandler
var originals: Array[WeakRef] = []
var starting_health := 0.0
var cluster := {"count": 0, "center": Vector2.ZERO}
var _scan_elapsed := 0.0
var _last_status := ""
var ledger_id := 0
var link_count := 0

static func definition(id: String) -> Dictionary:
	return DEFINITIONS.get(id, DEFINITIONS.warrior)

static func meteor_damage(level: int, linked := false) -> int:
	var base := 18 + clampi(level, 1, 10) * 6
	return roundi(base * 1.5) if linked else base

static func guard_ratio(linked: bool) -> float:
	return 0.35 if linked else 0.25

static func wind_delay(linked: bool) -> int:
	return 6 if linked else 10

func _wind_delay() -> int:
	return wind_delay(link_count >= LINKS.REQUIRED)

func prepare(owner_handler: BattleHandler, team: Array, leader_id: String) -> void:
	handler = owner_handler
	hero_id = leader_id
	originals.clear()
	starting_health = 0.0
	var deployed_ids: Array[String] = []
	for actor: BattleUnit in team:
		if _live(actor, UnitStats.Team.PLAYER) and handler._starting_party_ids.has(str(actor.get_meta("party_id", ""))):
			originals.append(weakref(actor))
			deployed_ids.append(actor.stats.get_unit_id())
			starting_health += actor.stats.get_max_health()
	link_count = LINKS.count_deployed(hero_id, deployed_ids)
	elapsed = 0.0
	_scan_elapsed = 0.1
	cluster = {"count": 0, "center": Vector2.ZERO}
	spent = false
	active = DEFINITIONS.has(hero_id)
	if active: ledger_id = handler.combat_statistics.register_leader(hero_id, definition(hero_id).name, link_count)
	_last_status = ""
	_notify_status()

func _live(actor: BattleUnit, team: int) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and handler.get_parent().is_ancestor_of(actor) and not actor.is_queued_for_deletion() and not actor.is_dying and not actor.combat_finished and actor.stats.health > 0 and actor.stats.team == team

func living_allies() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for actor: BattleUnit in get_tree().get_nodes_in_group("player_units"):
		if _live(actor, UnitStats.Team.PLAYER): result.append(actor)
	return result

func team_health_ratio() -> float:
	var health := 0.0
	for reference in originals:
		var actor := reference.get_ref() as BattleUnit
		if _live(actor, UnitStats.Team.PLAYER): health += actor.stats.health
	return clampf(health / maxf(1.0, starting_health), 0.0, 1.0)

func _lowest_ally(exclude: BattleUnit = null) -> BattleUnit:
	var lowest: BattleUnit
	for actor: BattleUnit in living_allies():
		if actor == exclude: continue
		if lowest == null or actor.stats.get_health_percentage() < lowest.stats.get_health_percentage(): lowest = actor
	return lowest

func _can_advance() -> bool:
	return is_inside_tree() and active and not spent and is_instance_valid(handler) and not handler._resolved and not handler._preparing and handler.game_state.is_battling() and not get_tree().paused

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if not _can_advance(): return
	elapsed += maxf(0.0, delta)
	_scan_elapsed += maxf(0.0, delta)
	if hero_id == "wizard" and _scan_elapsed >= 0.1:
		_scan_elapsed = 0.0
		cluster = _densest_cluster()
	var ready := false
	match hero_id:
		"warrior": ready = starting_health > 0 and team_health_ratio() <= 0.6
		"ranger": ready = elapsed >= _wind_delay()
		"wizard": ready = int(cluster.count) > 0 and (int(cluster.count) >= 3 or elapsed >= 12.0)
		"priest":
			var target := _lowest_ally()
			ready = target != null and target.stats.get_health_percentage() < 0.3
	if ready and not living_allies().is_empty(): _release()
	_notify_status()

func status_text() -> String:
	if spent: return GameLocale.text("本场已释放")
	if not active: return GameLocale.text("本场结束")
	match hero_id:
		"warrior": return GameLocale.format("全队生命 %d%%／60%%触发", roundi(team_health_ratio() * 100))
		"ranger": return GameLocale.text("%d／%d秒") % [mini(_wind_delay(), floori(elapsed)), _wind_delay()]
		"wizard": return GameLocale.format("聚集 %d／3 · 最迟%d秒", [mini(3, int(cluster.count)), maxi(0, ceili(12 - elapsed))])
		"priest":
			var target := _lowest_ally()
			return GameLocale.format("最低生命 %d%%／30%%触发", roundi(target.stats.get_health_percentage() * 100) if target else 0)
	return ""

func _notify_status() -> void:
	var status := status_text()
	if status != _last_status:
		_last_status = status
		changed.emit()

func _source() -> Dictionary:
	return {"team": UnitStats.Team.PLAYER, "leader_skill": true, "damage_kind": "magic", "name": definition(hero_id).name,
		"id": ledger_id, "ledger": weakref(handler.combat_statistics)}

func _release() -> void:
	# Commit first: damage, death, heal and blessing callbacks can be reentrant.
	spent = true
	CombatSounds.leader(hero_id)
	var recipients: Array[BattleUnit] = living_allies()
	# Snapshot before narrowing recipients or callbacks that can end the fight.
	var alive := 0
	for ally in recipients:
		if handler._starting_party_ids.has(str(ally.get_meta("party_id", ""))): alive += 1
	var linked := link_count >= LINKS.REQUIRED
	match hero_id:
		"warrior":
			for actor in recipients:
				var before: int = actor.effects.shield_total()
				# The live guard arc and shield gauge follow the recipient's actual effect.
				actor.effects.add_shield("leader_guard", roundi(actor.stats.get_max_health() * guard_ratio(linked)), 6.0)
				handler.combat_statistics.record_leader_shield(actor.effects.shield_total() - before)
		"ranger":
			recipients = recipients.filter(func(actor: BattleUnit): return actor.stats.uses_attack_stats())
			for actor in recipients:
				actor.effects.add_modifier(Modifier.Type.UNIT_ATKSPEED, 0.40, true, "leader_wind", 6.0)
				BATTLE_FX.play(actor, "leaf_wind", BATTLE_FX.at_feet(actor) + Vector2(0, 4), 44.0)
		"wizard":
			recipients.clear()
			# Snapshot targets before the first death can complete the battle.
			for enemy: BattleUnit in get_tree().get_nodes_in_group("enemy_units"):
				if _live(enemy, UnitStats.Team.ENEMY) and enemy.get_battle_center().distance_to(cluster.center) <= METEOR_RADIUS + 0.01: recipients.append(enemy)
			BATTLE_FX.play(handler, "starfall", cluster.center, METEOR_RADIUS * 1.85)
			for enemy in recipients: enemy.hurt_box.hurt.emit(meteor_damage(PlayerStats.level, linked), _source())
		"priest":
			var target := _lowest_ally()
			var second := _lowest_ally(target) if linked else null
			recipients.assign([target])
			# Heal while anti-heal still applies, then remove negative effects.
			var healed := target.heal(target.stats.get_max_health() * 0.4, _source())
			var cleansed: bool = target.effects.cleanse()
			if healed > 0 or cleansed:
				BATTLE_FX.play(target, "bloom", BATTLE_FX.at_feet(target) + Vector2(-9, 9), 46.0)
			if _live(second, UnitStats.Team.PLAYER) and second.stats.get_health_percentage() < 1.0:
				recipients.append(second)
				var bonus := second.heal(second.stats.get_max_health() * BONUS_HEAL, _source())
				if bonus > 0:
					if second.feedback: second.feedback.show_linked_heal(bonus)
					BATTLE_FX.play(second, "bloom", BATTLE_FX.at_feet(second) + Vector2(-9, 9), 46.0)
	handler.combat_statistics.record_leader_cast(elapsed, recipients.size(), alive)
	cast.emit(hero_id, recipients.size())

func _densest_cluster() -> Dictionary:
	var positions: Array[Vector2] = []
	for enemy: BattleUnit in get_tree().get_nodes_in_group("enemy_units"):
		if _live(enemy, UnitStats.Team.ENEMY) and not enemy.get_meta("terrain_structure", false): positions.append(enemy.get_battle_center())
	var candidates := positions.duplicate()
	# A maximum-coverage circle can have two targets on its boundary. Include
	# those centers so a triangle is not missed by enemy-centered searches.
	for i in positions.size():
		for j in range(i + 1, positions.size()):
			var offset := positions[j] - positions[i]
			var distance := offset.length()
			if distance < 0.01 or distance > 2.0 * METEOR_RADIUS: continue
			var midpoint := (positions[i] + positions[j]) * 0.5
			var normal := offset.orthogonal() / distance * sqrt(maxf(0.0, METEOR_RADIUS * METEOR_RADIUS - distance * distance * 0.25))
			candidates.append(midpoint + normal)
			candidates.append(midpoint - normal)
	var best := {"count": 0, "center": Vector2.ZERO}
	for center: Vector2 in candidates:
		var count := 0
		for point: Vector2 in positions:
			if point.distance_to(center) <= METEOR_RADIUS + 0.01: count += 1
		if count > int(best.count): best = {"count": count, "center": center}
	return best

func stop() -> void:
	active = false
	_notify_status()
