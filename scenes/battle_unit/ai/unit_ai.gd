class_name UnitAI
extends Node

@export var debug_label: Label
@export var enabled: bool: set = _set_enabled
@export var actor: BattleUnit

var fsm: FiniteStateMachine
var movement_overridden := false:
	set(value):
		movement_overridden = value
		if value and is_instance_valid(actor):
			UnitNavigation.stop_unit(actor)
			if fsm and fsm.state and not fsm.state is AutoAttackState:
				fsm.change_state(null)


func _ready() -> void:
	fsm = FiniteStateMachine.new()
	fsm.state_changed.connect(
		func(new_state: State):
			if not debug_label or not new_state:
				return
			debug_label.text = new_state.get_script().get_global_name()
	)


func _set_enabled(value: bool) -> void:
	if value and is_instance_valid(actor) and actor.combat_finished: return
	if enabled == value:
		return
	enabled = value
	if not fsm:
		return
	
	if enabled:
		_start_chasing()
		actor.stats.mana_bar_filled.connect(_on_mana_bar_filled)
	else:
		fsm.change_state(null)
		if actor.stats.mana_bar_filled.is_connected(_on_mana_bar_filled):
			actor.stats.mana_bar_filled.disconnect(_on_mana_bar_filled)


func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if not actor.can_act():
		if fsm.state: fsm.change_state(null)
		UnitNavigation.stop_unit(actor)
		return
	if actor.stats.max_mana > 0 and actor.stats.mana >= actor.stats.max_mana:
		_on_mana_bar_filled()
	if not fsm.state: _start_chasing()
	if not fsm.state: return
	fsm.state.physics_process(delta)


func _process(delta: float) -> void:
	if not enabled or not fsm.state:
		return

	fsm.state.process(delta)


func _start_chasing() -> void:
	if not enabled or actor.is_dying:
		return
	if not actor.can_auto_attack():
		fsm.change_state(null)
		actor.skin.play_action(&"idle")
		return
	# Boss movement owns navigation while ordinary attacks retain their timer,
	# impact frame, target checks and projectile pipeline.
	if movement_overridden:
		if actor.target_finder.has_target_in_range():
			_on_chase_state_target_reached(actor.target_finder.targets_in_range[0])
		else:
			fsm.change_state(null)
		return
	var chase_state := ChaseState.new(actor)
	chase_state.stuck.connect(_on_chase_state_stuck, CONNECT_ONE_SHOT)
	chase_state.target_reached.connect(_on_chase_state_target_reached, CONNECT_ONE_SHOT)
	fsm.change_state(chase_state)
	
	chase_state.chase()


func _on_chase_state_stuck() -> void:
	if not enabled or actor.is_dying:
		return
	actor.skin.play_action(&"idle")
	var stuck_state := StuckState.new(actor)
	stuck_state.timeout.connect(_start_chasing, CONNECT_ONE_SHOT)
	fsm.change_state(stuck_state)


func _on_chase_state_target_reached(target: BattleUnit) -> void:
	if not enabled or actor.is_dying:
		return
	var aa_state := AutoAttackState.new(actor, target)
	aa_state.target_died.connect(_start_chasing, CONNECT_ONE_SHOT)
	aa_state.target_left_range.connect(_start_chasing, CONNECT_ONE_SHOT)
	fsm.change_state(aa_state)


func _on_mana_bar_filled() -> void:
	if not enabled or not actor.can_act() or not actor.stats.ability or actor.effects.cast_locked or actor.effects.strongest("silenced") > 0.0:
		return
	var passives := actor.get_animal_passives()
	if passives and passives.has_method("can_start_skill") and not passives.can_start_skill(actor): return
	var cast_state := CastState.new(actor)
	cast_state.ability_cast_finished.connect(_start_chasing, CONNECT_ONE_SHOT)
	fsm.change_state(cast_state)
