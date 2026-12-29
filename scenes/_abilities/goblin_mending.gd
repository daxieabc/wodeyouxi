extends UnitAbility
## A short support cast for the forest shaman, using current living ally health.

const HEAL_RANGE := 320.0
const HEAL_RATIO := 0.18
const CAST_DURATION := 0.45
const HEAL_TIME := 0.27

var _started := false
var _finished := false
var _healed := false
var _elapsed := 0.0


func use() -> void:
	if _started or _finished:
		return
	_started = true
	if not _caster_alive():
		_finish()
		return
	caster.tree_exiting.connect(_cancel, CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	if not _started or _finished:
		return
	if not _caster_alive():
		_cancel()
		return
	_elapsed += delta
	if not _healed and _elapsed >= HEAL_TIME:
		_healed = true
		var target := _select_target()
		if target:
			var restored := target.heal(target.stats.get_max_health() * HEAL_RATIO, caster.combat_source())
			if restored > 0: CombatSounds.skill(caster, "heal")
	if _elapsed >= CAST_DURATION:
		_finish()


func _caster_alive() -> bool:
	return is_instance_valid(caster) and caster.is_inside_tree() and not caster.is_queued_for_deletion() and not caster.is_dying and caster.stats and caster.stats.health > 0


func _select_target() -> BattleUnit:
	var group := "enemy_units" if caster.stats.team == UnitStats.Team.ENEMY else "player_units"
	var candidates := get_tree().get_nodes_in_group(group)
	if not candidates.has(caster):
		candidates.append(caster)
	var best: BattleUnit
	var lowest_ratio := 1.0
	for candidate in candidates:
		var ally := candidate as BattleUnit
		if not is_instance_valid(ally) or not ally.is_inside_tree() or ally.is_queued_for_deletion() or ally.is_dying:
			continue
		if ally.stats.team != caster.stats.team or ally.stats.health <= 0:
			continue
		if caster.get_battle_center().distance_squared_to(ally.get_battle_center()) > HEAL_RANGE * HEAL_RANGE:
			continue
		var ratio := float(ally.stats.health) / maxi(1, ally.stats.get_max_health())
		if ratio < lowest_ratio:
			lowest_ratio = ratio
			best = ally
	return best


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_started = false
	ability_cast_finished.emit()
	queue_free()


func _cancel() -> void:
	_started = false
	_finished = true
	queue_free()


