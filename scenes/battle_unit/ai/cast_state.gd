class_name CastState
extends State

signal ability_cast_finished

var actor_unit: BattleUnit
var ability: UnitAbility


func enter() -> void:
	actor_unit = actor as BattleUnit
	actor_unit.effects.cast_locked = true
	actor_unit.stats.mana = 0
	
	if not actor_unit.stats.ability:
		ability_cast_finished.emit.call_deferred()
	else:
		# Roster skills start their authored windup after selecting the real target.
		if actor_unit.stats.ability.resource_path!="res://scenes/_abilities/animal_skill.tscn": actor_unit.skin.play_action(&"cast")
		ability = actor_unit.ability_spawner.spawn_scene(actor_unit.get_tree().root) as UnitAbility
		ability.caster = actor_unit
		ability.global_position = actor_unit.global_position
		ability.ability_cast_finished.connect(_on_ability_cast_finished, CONNECT_ONE_SHOT)
		_use_ability.call_deferred()


func _use_ability() -> void:
	if not is_instance_valid(actor_unit) or actor_unit.combat_finished or not actor_unit.unit_ai.enabled: return
	if is_instance_valid(ability) and not ability.is_queued_for_deletion(): ability.use()


func exit() -> void:
	actor_unit.effects.cast_locked = false
	if ability:
		if ability.has_method("cancel_visual"): ability.call("cancel_visual")
		ability.queue_free()


func _on_ability_cast_finished() -> void:
	ability_cast_finished.emit()
	if is_instance_valid(actor_unit) and not actor_unit.is_dying:
		actor_unit.effects.completed_cast.call_deferred()
