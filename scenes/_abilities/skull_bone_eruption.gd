extends UnitAbility
## Ground warnings lock at the victims' original positions. Moving out dodges them.

const SKILL_MARKS := preload("res://components/enemy_skill_marks.gd")

@export var warning_duration := 1.0
@export var linger_duration := 0.6
@export var blast_radius := 54.0

var warning_positions: Array[Vector2] = []
var _elapsed := 0.0
var _started := false
var _erupted := false


func use() -> void:
	if _started or not _caster_can_act():
		return
	_started = true
	caster.tree_exiting.connect(_cancel, CONNECT_ONE_SHOT)
	var enemies := get_tree().get_nodes_in_group(UnitStats.TARGET[caster.stats.team])
	enemies.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.stats.health > b.stats.health)
	for enemy: BattleUnit in enemies:
		if enemy.is_dying or enemy.is_queued_for_deletion():
			continue
		var target_position := enemy.get_battle_center()
		if warning_positions.any(func(point: Vector2) -> bool: return point.distance_to(target_position) < blast_radius):
			continue
		warning_positions.append(target_position)
		if warning_positions.size() == 3:
			break
	if not warning_positions.is_empty(): CombatSounds.warning(caster, "ground")
	queue_redraw()


func _process(delta: float) -> void:
	if not _started:
		return
	if not _caster_can_act():
		_cancel()
		return
	_elapsed += delta
	if not _erupted:
		if _elapsed >= warning_duration:
			_erupted = true
			_erupt()
		if not warning_positions.is_empty():
			queue_redraw()
	if _elapsed >= warning_duration + linger_duration:
		ability_cast_finished.emit()
		queue_free()


func _caster_can_act() -> bool:
	return is_instance_valid(caster) and caster.is_inside_tree() and not caster.is_dying and not caster.is_queued_for_deletion() and caster.unit_ai.enabled


func _cancel() -> void:
	_started = false
	queue_free()


func _erupt() -> void:
	if not _caster_can_act():
		return
	if not warning_positions.is_empty(): CombatSounds.skill(caster, "eruption")
	for enemy: BattleUnit in get_tree().get_nodes_in_group(UnitStats.TARGET[caster.stats.team]):
		if not is_instance_valid(enemy) or enemy.is_dying or enemy.is_queued_for_deletion():
			continue
		for point in warning_positions:
			if enemy.get_battle_center().distance_to(point) <= blast_radius:
				enemy._on_hurt(caster.stats.ability_power, caster.combat_source())
				break


func _draw() -> void:
	if not _started or _erupted:
		return
	var progress := clampf(_elapsed / maxf(warning_duration, 0.001), 0.0, 1.0)
	for world_point in warning_positions:
		var point := to_local(world_point)
		SKILL_MARKS.draw_mark(self, SKILL_MARKS.make_mark("骨刺爆发", "zone", point, point, blast_radius, 0.0, progress))
