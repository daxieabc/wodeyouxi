class_name ChaseState
extends State

signal target_reached(target: BattleUnit)
signal stuck

var actor_unit: BattleUnit
var _active := false
var _retarget_elapsed := 0.0


func enter() -> void:
	actor_unit = actor as BattleUnit
	_active = true


func exit() -> void:
	_active = false
	UnitNavigation.stop_unit(actor_unit)


func physics_process(delta: float) -> void:
	_retarget_elapsed += delta
	chase()


func chase() -> void:
	if not _active or actor_unit.is_dying:
		return
	if actor_unit.target_finder.has_target_in_range():
		_end_chase.call_deferred()
		return
	if not UnitNavigation.is_ready():
		return
	var target := actor_unit.target_finder.target
	if not is_instance_valid(target) or target.is_dying or _retarget_elapsed >= 0.35:
		_retarget_elapsed = 0.0
		actor_unit.target_finder.find_target()
		target = actor_unit.target_finder.target
	if not is_instance_valid(target):
		actor_unit.skin.play_action(&"idle")
		stuck.emit()
		return
	UnitNavigation.request_move(actor_unit, target)


func _end_chase() -> void:
	if not _active or not actor_unit.unit_ai.enabled or actor_unit.is_dying:
		return
	if actor_unit.target_finder.has_target_in_range():
		target_reached.emit(actor_unit.target_finder.targets_in_range[0])
