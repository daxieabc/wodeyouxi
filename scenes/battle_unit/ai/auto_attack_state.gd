class_name AutoAttackState
extends State

signal target_left_range
signal target_died

var actor_unit: BattleUnit
var as_modifier: Modifier
var target: BattleUnit
var _active := false


func _init(new_actor: Node, current_target: BattleUnit) -> void:
	super(new_actor)
	target = current_target


func enter() -> void:
	actor_unit = actor as BattleUnit
	_active = true
	as_modifier = actor_unit.modifier_handler.get_modifier(Modifier.Type.UNIT_ATKSPEED)
	as_modifier.changed.connect(_setup_attack_timer)
	actor_unit.detect_range.area_exited.connect(_on_detect_range_exited)
	actor_unit.attack_timer.timeout.connect(_attack)
	actor_unit.skin.impact.connect(_on_attack_impact)
	actor_unit.skin.play_action(&"idle", target.get_battle_center() - actor_unit.get_battle_center())
	_setup_attack_timer()


func exit() -> void:
	_active = false
	as_modifier.changed.disconnect(_setup_attack_timer)
	actor_unit.detect_range.area_exited.disconnect(_on_detect_range_exited)
	actor_unit.attack_timer.stop()
	actor_unit.attack_timer.timeout.disconnect(_attack)
	actor_unit.skin.impact.disconnect(_on_attack_impact)
	if not actor_unit.is_dying:
		actor_unit.skin.play_action(&"idle")


func _setup_attack_timer() -> void:
	var interval := actor_unit.get_attack_interval()
	actor_unit.attack_timer.wait_time = maxf(0.1, interval)
	actor_unit.attack_timer.start()


func physics_process(_delta: float) -> void:
	if not _active or actor_unit.is_dying:
		return
	if not is_instance_valid(target) or target.is_dying:
		target_died.emit()
	elif not actor_unit.detect_range.is_unit_in_range(target, actor_unit.global_position):
		_leave_target()
	elif actor_unit.skin.current_action == &"idle":
		# The cooldown is part of combat too: do not retain the last detour's
		# direction until the next attack. Active attack/retreat poses own theirs.
		actor_unit.skin.face_direction(target.get_battle_center() - actor_unit.get_battle_center())


func _attack() -> void:
	if not _active or actor_unit.is_dying or not actor_unit.can_auto_attack():
		return
	if not is_instance_valid(target) or target.is_dying:
		target_died.emit()
		return
	var chosen := actor_unit.target_finder.choose_normal_attack_target(target)
	if not chosen:
		_leave_target()
		return
	target = chosen
	if not actor_unit.detect_range.is_unit_in_range(target, actor_unit.global_position):
		_leave_target()
		return
	# Temporary slow is not an AS modifier signal. Sample the next interval at
	# each real timer cycle; do not restart the timer every time a debuff lands.
	actor_unit.attack_timer.wait_time = maxf(.1,actor_unit.get_attack_interval())
	actor_unit.skin.play_basic_attack(target.get_battle_center() - actor_unit.get_battle_center(), target.skin,
		minf(0.5, actor_unit.attack_timer.wait_time * 0.8))


func _on_attack_impact() -> void:
	if not _active or actor_unit.is_dying or not actor_unit.can_auto_attack() or not is_instance_valid(target) or target.is_dying:
		return
	# Resolve redirection at the real release frame; previews never spend one-shot taunts.
	var chosen := actor_unit.target_finder.choose_normal_attack_target(target,true)
	if not chosen:
		_leave_target()
		return
	target = chosen
	# A blink or movement during the windup cannot turn melee into a remote hit.
	if actor_unit.stats.is_melee() and not actor_unit.detect_range.is_unit_in_range(target, actor_unit.global_position):
		_leave_target()
		return
	CombatSounds.attack(actor_unit)
	var damage := actor_unit.get_basic_attack_damage()
	var source := actor_unit.combat_source()
	var synergy := actor_unit.get_synergy()
	if synergy:
		var packet: Dictionary = synergy.before_attack(actor_unit, target)
		damage = packet.damage
		source = packet.source
	if actor_unit.stats.team == UnitStats.Team.ENEMY:
		damage *= 1.0 + float(actor_unit.get_meta("enemy_damage_boost",0.0))
		source["enemy_boost_applied"] = true
	source["normal_attack"] = true
	source["damage_kind"] = actor_unit.stats.get_attack_damage_kind()
	var blessings := actor_unit.get_blessing_combat()
	if blessings:
		source = blessings.tag_attack(source)
	# A ranged strike can land after its owner has moved or left the board.
	source["strike_origin"] = actor_unit.get_battle_center()
	source["strike_weight"] = actor_unit.skin.impact_weight()
	if actor_unit.stats.is_melee():
		target._on_hurt(damage, source)
	else:
		var projectile := actor_unit.ranged_attack.attack(target.global_position) as Projectile
		projectile.target = target.global_position
		projectile.hitbox.collision_layer = actor_unit.stats.get_team_collision_layer()
		projectile.hitbox.collision_mask = actor_unit.stats.get_team_collision_mask()
		projectile.hitbox.damage = damage
		projectile.hitbox.source = source
	if actor_unit.combat_finished: return
	if synergy:
		synergy.on_attack_released(actor_unit, target, source)
	var passives := actor_unit.get_animal_passives()
	if passives: passives.on_attack(actor_unit,target)
	# Mana belongs to the strike/release frame, not an old completion callback.
	actor_unit.gain_mana(UnitStats.MANA_PER_ATTACK)
	if _active and is_instance_valid(target) and target.is_dying:
		target_died.emit.call_deferred()


func _on_detect_range_exited(area: Area2D) -> void:
	if _active and area == target and not actor_unit.detect_range.is_unit_in_range(target, actor_unit.global_position):
		_leave_target()


func _leave_target() -> void:
	var passives := actor_unit.get_animal_passives()
	if passives and passives.has_method("on_target_left_range"): passives.on_target_left_range(actor_unit,target)
	target_left_range.emit()
