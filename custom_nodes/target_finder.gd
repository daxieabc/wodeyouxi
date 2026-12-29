class_name TargetFinder
extends Node

signal targets_in_range_changed

@export var actor: BattleUnit

var target: BattleUnit
var targets_in_range: Array[BattleUnit]


func _ready() -> void:
	actor.ready.connect(
		func():
			actor.detect_range.area_entered.connect(_on_area_entered)
			actor.detect_range.area_exited.connect(_on_area_exited)
	, CONNECT_ONE_SHOT
	)


func find_target() -> void:
	var forced := _forced_target()
	if forced:
		target = UnitNavigation.find_reachable_target(actor, [forced])
		if target: return
	var candidates := _live_opponents()
	var passives := actor.get_animal_passives()
	if passives and passives.has_method("chase_target"):
		var preferred: BattleUnit = passives.chase_target(actor,candidates)
		if is_instance_valid(preferred) and preferred in candidates:
			target = UnitNavigation.find_reachable_target(actor,[preferred])
			if target: return
	target = UnitNavigation.find_reachable_target(actor,candidates)


func has_target_in_range() -> bool:
	var forced := _forced_target()
	if forced and actor.detect_range.is_unit_in_range(forced, actor.global_position):
		targets_in_range = [forced]
		return true
	if forced and UnitNavigation.find_reachable_target(actor, [forced]):
		targets_in_range.clear()
		return false
	targets_in_range = _live_opponents().filter(
		func(candidate: BattleUnit): return actor.detect_range.is_unit_in_range(candidate, actor.global_position)
	)
	targets_in_range.sort_custom(func(a: BattleUnit, b: BattleUnit):
		return actor.get_battle_center().distance_squared_to(a.get_battle_center()) < actor.get_battle_center().distance_squared_to(b.get_battle_center()))
	var passives := actor.get_animal_passives()
	if passives and passives.has_method("select_attack_target") and not targets_in_range.is_empty():
		var preferred: BattleUnit = passives.select_attack_target(actor,targets_in_range)
		if preferred and preferred in targets_in_range:
			targets_in_range.erase(preferred)
			targets_in_range.push_front(preferred)
	return targets_in_range.size() > 0

func _forced_target() -> BattleUnit:
	var counters := actor.get_enemy_counters()
	if counters and counters.has_method("forced_target"):
		var forced: BattleUnit = counters.forced_target(actor)
		if is_instance_valid(forced) and not forced.is_dying and not forced.is_queued_for_deletion(): return forced
	return null


func _live_opponents() -> Array[BattleUnit]:
	var candidates: Array[BattleUnit] = []
	var opposing_group: String = UnitStats.TARGET[actor.stats.team]
	for unit: BattleUnit in actor.get_tree().get_nodes_in_group(opposing_group):
		if not unit.is_dying and not unit.is_queued_for_deletion() and unit.effects.strongest("enemy_buried") <= 0:
			candidates.append(unit)
	return candidates


func _on_area_entered(area: Area2D) -> void:
	if not area is BattleUnit or area.is_dying or area.stats.team == actor.stats.team:
		return
	
	if not targets_in_range.has(area):
		targets_in_range.append(area)
	targets_in_range_changed.emit()


func _on_area_exited(area: Area2D) -> void:
	if not area is BattleUnit:
		return
	
	targets_in_range.erase(area)
	targets_in_range_changed.emit()


func choose_normal_attack_target(current: BattleUnit, commit := false) -> BattleUnit:
	var forced := _forced_target()
	if forced:
		if actor.detect_range.is_unit_in_range(forced,actor.global_position): return forced
		if UnitNavigation.find_reachable_target(actor,[forced]): return null
	var candidates := _live_opponents().filter(func(unit: BattleUnit):return actor.detect_range.is_unit_in_range(unit,actor.global_position))
	var passives := actor.get_animal_passives()
	if passives and passives.has_method("select_attack_target"):
		var preferred: BattleUnit = passives.select_attack_target(actor,candidates,commit)
		if is_instance_valid(preferred) and preferred in candidates: return preferred
	return current if is_instance_valid(current) and current in candidates else null
