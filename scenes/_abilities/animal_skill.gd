extends UnitAbility
var context: Dictionary = {}
var _service: WeakRef
var _released := false

func use() -> void:
	if not is_instance_valid(caster): return
	var service = caster.get_animal_passives()
	if not service:
		ability_cast_finished.emit()
		return
	_service = weakref(service)
	context = service.start_skill(caster)
	if context.is_empty():
		ability_cast_finished.emit()
		return
	var target = service._ref(context.get("target",null))
	var direction: Vector2 = target.get_battle_center()-caster.get_battle_center() if is_instance_valid(target) else Vector2.RIGHT
	caster.skin.play_cast(direction,float(context.cast_time))
	await get_tree().create_timer(float(context.cast_time),false).timeout
	if not is_instance_valid(caster) or caster.combat_finished or caster.is_dying or caster.effects.strongest("enemy_seal")>0.0 or not is_instance_valid(service) or not service.active:
		cancel_visual()
		return
	caster.skin.sync_cast_release()
	_released = service.resolve_skill(caster,context)
	if context.mode in ["tiger","giraffe"]: await get_tree().create_timer(.65,false).timeout
	if is_instance_valid(caster) and not caster.combat_finished: ability_cast_finished.emit()

func cancel_visual() -> void:
	if _released or not _service: return
	var service = _service.get_ref()
	if is_instance_valid(service): service.cancel_skill_visual(caster,context)

func _exit_tree() -> void:
	cancel_visual()
