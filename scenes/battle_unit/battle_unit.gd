class_name BattleUnit
extends Area2D

signal died(unit: BattleUnit)

const BATTLE_PIXELS := preload("res://components/pixelfx_battle.gd")
const IMPACT_WEIGHT := preload("res://data/attack_profiles.gd").Weight
const FELINE_IMPACTS := ["orange_cat", "calico_cat", "lion", "tiger", "snow_leopard", "black_cat"]

@export var stats: UnitStats: set = _set_stats

@onready var skin: UnitSprite = $Skin
@onready var detect_range: DetectRange = $DetectRange
@onready var hurt_box: HurtBox = $HurtBox
@onready var tier_icon: TierIcon = $TierIcon
@onready var health_bar: HealthBar = $HealthBar
@onready var mana_bar: ManaBar = $ManaBar
@onready var ability_spawner: SceneSpawner = $AbilitySpawner
@onready var attack_timer: Timer = $AttackTimer
@onready var item_handler: ItemHandler = $ItemHandler
@onready var melee_attack: Attack = $MeleeAttack
@onready var modifier_handler: ModifierHandler = $ModifierHandler
@onready var ranged_attack: Attack = $RangedAttack
@onready var target_finder: TargetFinder = $TargetFinder
@onready var unit_ai: UnitAI = $UnitAI
var is_dying := false
var combat_finished := false
var final_attack_capable := false
var combat_statistics: Node
var battlefield_terrain: Node
var combat_id := 0
var effects: Node
var feedback: Node
var _mana_fraction := 0.0
var _guard_visible := false
var _guard_foot := Vector2.ZERO


func _process(_delta: float) -> void:
	if not stats or is_dying or combat_finished or not effects: return
	if stats.is_boss:
		# BattleUnitGrid starts at the board's inner rim. Do not paint into it.
		var top := skin.position.y + skin.rest_body_rect.position.y
		health_bar.position.y = maxf(top - 17, 2.0 - position.y)
		mana_bar.position.y = health_bar.position.y + 9.0
	if effects.shields.is_empty() and not _guard_visible and health_bar.shield_points == 0:
		return
	health_bar.shield_points = effects.shield_total()
	var guard: bool = effects.shields.has("leader_guard")
	if guard:
		# Keep the ground anchor steady through walk frames. Use the sprite's
		# actual lunge and recoil without reading texture pixels every frame.
		var foot := (skin.position + skin.body_motion_offset() + Vector2(0, skin.rest_body_rect.end.y - 2)).round()
		if foot != _guard_foot:
			_guard_foot = foot
			queue_redraw()
	if guard != _guard_visible:
		_guard_visible = guard
		queue_redraw()


func _draw() -> void:
	if not _guard_visible or is_dying or combat_finished: return
	var radius := clampf(skin.rest_body_rect.size.x * .55 + 2, 11, 31)
	var arc := PackedVector2Array()
	for i in 17:
		var angle := lerpf(-.17, PI + .17, i / 16.0)
		arc.append((_guard_foot + Vector2.from_angle(angle) * Vector2(radius, 4)).round())
	draw_polyline(arc, Color("794e26"), 3.0)
	draw_polyline(arc, Color("ffdf84"), 1.5)
	draw_rect(Rect2(arc[8] - Vector2(2, 2), Vector2(4, 4)), Color("b6732a"))
	draw_rect(Rect2(arc[8] - Vector2.ONE, Vector2(2, 2)), Color("fff5c7"))


func _physics_process(delta: float) -> void:
	if not stats or not unit_ai.enabled or is_dying or combat_finished:
		return
	if stats.team == UnitStats.Team.PLAYER:
		var bonus: float = battlefield_terrain.mana_regen_bonus(self) if is_instance_valid(battlefield_terrain) else 0.0
		gain_mana((4.0 + bonus) * delta)
	elif stats.is_boss and stats.ability:
		gain_mana(10.0 * delta)

func can_act() -> bool:
	return not is_dying and not combat_finished and (not effects or (effects.strongest("sealed") <= 0 and effects.strongest("enemy_seal") <= 0 and effects.strongest("enemy_buried") <= 0 and effects.strongest("stunned") <= 0))

func gain_mana(amount: float) -> int:
	if amount <= 0 or stats.max_mana <= 0 or not can_act() or effects.cast_locked:
		return 0
	var passives := get_animal_passives()
	if passives and passives.has_method("can_gain_mana") and not passives.can_gain_mana(self): return 0
	if stats.mana >= stats.max_mana:
		_mana_fraction = 0.0
		return 0
	_mana_fraction += amount
	var granted := mini(floori(_mana_fraction), stats.max_mana-stats.mana)
	_mana_fraction -= granted
	if granted > 0: stats.mana += granted
	return granted


func _ready() -> void:
	effects = preload("res://components/combat_effects.gd").new()
	add_child(effects)
	effects.setup(self)
	hurt_box.hurt.connect(_on_hurt)
	skin.action_finished.connect(_on_action_finished)
	_set_stats(stats)
	feedback = preload("res://components/combat_feedback.gd").new()
	feedback.name = "CombatFeedback"
	add_child(feedback)


func _set_stats(value: UnitStats) -> void:
	if stats and stats.changed.is_connected(_position_tier_icon):
		stats.changed.disconnect(_position_tier_icon)
	stats = value
	
	if not stats or not is_instance_valid(tier_icon):
		return
	
	stats = value.duplicate()
	stats.unit_id = value.get_unit_id()
	collision_layer = stats.get_team_collision_layer()
	hurt_box.collision_layer = stats.get_team_collision_layer()
	hurt_box.collision_mask = stats.get_team_collision_mask()
	
	skin.center_in_cell = true
	skin.configure(stats)
	tier_icon.stats = stats
	stats.changed.connect(_position_tier_icon)
	_setup_footprint()
	skin.face_direction(Vector2.UP if stats.team == UnitStats.Team.PLAYER else Vector2.DOWN)
	
	ability_spawner.scene = stats.ability
	melee_attack.spawner.scene = stats.melee_attack
	ranged_attack.spawner.scene = stats.ranged_attack
	
	detect_range.stats = stats
	health_bar.stats = stats
	mana_bar.stats = stats
	
	stats.health_reached_zero.connect(_die)


func get_battle_center() -> Vector2:
	return global_position + Vector2(stats.footprint - Vector2i.ONE) * 32.0


func _setup_footprint() -> void:
	var center := Vector2(stats.footprint - Vector2i.ONE) * 32.0
	var body_size := stats.get_body_collision_size()
	skin.position = center
	detect_range.position = center
	$AttackAnchor.position = center
	for shape_node: CollisionShape2D in [$CollisionShape2D, $HurtBox/CollisionShape2D]:
		var rectangle := RectangleShape2D.new()
		rectangle.size = body_size
		shape_node.shape = rectangle
		shape_node.position = center
	var subject_top := skin.rest_body_rect.position.y
	health_bar.position = skin.position + Vector2(-15, subject_top - 14)
	mana_bar.position = skin.position + Vector2(-15, subject_top - 7)
	_position_tier_icon()
	if stats.is_boss:
		health_bar.position = skin.position + Vector2(-52, subject_top - 17)
		health_bar.size = Vector2(104, 8)
		mana_bar.position = skin.position + Vector2(-52, subject_top - 8)
		mana_bar.size = Vector2(104, 5)
		tier_icon.hide()


func _position_tier_icon() -> void:
	if combat_finished and not is_dying and stats.health > 0:
		# Status icons are gone during review. Keep a compact star/bar stack
		# anchored to the winner's front-facing standing silhouette.
		var body := skin.get_visible_body_rect()
		var head := skin.position + Vector2(body.get_center().x, body.position.y)
		health_bar.position = head + Vector2(-health_bar.size.x * .5, -17 if stats.is_boss else -14)
		mana_bar.position = head + Vector2(-mana_bar.size.x * .5, -8 if stats.is_boss else -7)
		tier_icon.position = Vector2(head.x - tier_icon.size.x * .5, health_bar.position.y - 3 - tier_icon.size.y)
		return
	# Reserve the status-icon row above the bars so buffs cannot cover stars.
	tier_icon.position = skin.position + Vector2(-tier_icon.size.x * 0.5, skin.rest_body_rect.position.y - 36 - tier_icon.size.y)


func combat_source() -> Dictionary:
	var source := {"id": combat_id, "name": stats.name, "team": stats.team, "actor": weakref(self), "damage_kind": "physical"}
	# Store the factor on the packet: delayed hits and DOT survive their caster.
	source["outgoing_damage_multiplier"] = get_meta("enemy_damage_multiplier", preload("res://data/enemies/enemy_counter_rules.gd").damage_multiplier(stats))
	source["party_id"] = get_meta("party_id", "")
	source["source_unit"] = get_meta("source_unit") if has_meta("source_unit") else null
	source["attack_is_melee"] = stats.is_melee()
	source["attacker_tier"] = stats.tier
	var synergy := get_synergy()
	# Summons inherit the encounter's difficulty factor, never the caster's
	# temporary weakness. Delayed hits keep the buff active at launch.
	if synergy:
		var temporary: float = synergy.outgoing_multiplier(self)
		if temporary != 1.0: source["evolution_multiplier"] = temporary
	if is_instance_valid(combat_statistics):
		source["ledger"] = weakref(combat_statistics)
	return source

func freeze_after_battle() -> void:
	if combat_finished: return
	# Inspection keeps the final attack capability; freezing only stops actions.
	final_attack_capable = can_auto_attack()
	combat_finished = true
	_guard_visible = false
	health_bar.boss_mark = &""
	health_bar.shield_points = 0
	queue_redraw()
	if feedback: feedback.finish()
	# End combat at the final position; living actors retain only their idle loop.
	# Lock sprite requests before exiting the AI state, whose exit may request idle.
	skin.freeze(not is_dying and stats.health > 0)
	_position_tier_icon()
	unit_ai.enabled = false
	UnitNavigation.stop_unit(self)
	attack_timer.stop()
	set_physics_process(false)
	effects.set_physics_process(false)
	detect_range.set_deferred("monitoring", false)
	hurt_box.set_deferred("monitoring", false)
	hurt_box.set_deferred("collision_layer", 0)
	hurt_box.set_deferred("collision_mask", 0)
	# The actor itself remains pickable, including a final casualty, for review.
	set_deferred("collision_layer", stats.get_team_collision_layer())
	set_deferred("collision_mask", 0)

func can_auto_attack() -> bool:
	if not can_act(): return false
	if effects and (effects.strongest("disarmed") > 0.0 or effects.strongest("enemy_channeling") > 0.0): return false
	return stats.team != UnitStats.Team.PLAYER or preload("res://data/roster/animal_passive_rules.gd").can_attack(stats.get_unit_id())

func get_basic_attack_damage() -> float:
	return stats.get_basic_attack_damage(
		get_attack_power(),
		modifier_handler.get_modified_value(stats.get_ability_power(), Modifier.Type.UNIT_AP))

func get_attack_power() -> float:
	return modifier_handler.get_modified_value(stats.get_attack_damage(), Modifier.Type.UNIT_AD)


func get_movement_slow_multiplier() -> float:
	if not effects: return 1.0
	return 1.0 - minf(0.5, effects.strongest("move_slow"))

func get_enemy_counters() -> Node:
	if not has_meta("enemy_counter_combat"): return null
	var reference := get_meta("enemy_counter_combat") as WeakRef
	return reference.get_ref() if reference and is_instance_valid(reference.get_ref()) else null

func get_animal_passives() -> Node:
	if not has_meta("animal_passive_combat"): return null
	var reference := get_meta("animal_passive_combat") as WeakRef
	return reference.get_ref() if reference and is_instance_valid(reference.get_ref()) else null

func get_synergy() -> Node:
	if not has_meta("synergy_combat"):
		return null
	var reference := get_meta("synergy_combat") as WeakRef
	return reference.get_ref() if reference and is_instance_valid(reference.get_ref()) else null

func get_blessing_combat() -> Node:
	if not has_meta("blessing_combat"): return null
	var reference := get_meta("blessing_combat") as WeakRef
	return reference.get_ref() if reference and is_instance_valid(reference.get_ref()) else null

func get_attack_interval() -> float:
	var rate := modifier_handler.get_modified_value(stats.attack_speed, Modifier.Type.UNIT_ATKSPEED)
	if effects:
		rate *= 1.0 - minf(0.4, effects.strongest("attack_slow"))
	rate = clampf(rate, 0.4, 3.0)
	var synergy := get_synergy()
	if synergy: rate *= synergy.attack_speed_multiplier(self)
	if is_instance_valid(battlefield_terrain) and battlefield_terrain.in_quicksand(self):
		rate *= preload("res://data/campaign/battlefield_terrain_rules.gd").SAND_ATTACK_MULTIPLIER
	return 1.0 / rate


func get_resistance(magic := false) -> float:
	var value := modifier_handler.get_modified_value(stats.magic_resist if magic else stats.armor, Modifier.Type.UNIT_MAGICRESIST if magic else Modifier.Type.UNIT_ARMOR)
	if is_instance_valid(battlefield_terrain): value += battlefield_terrain.defense_bonus(self)
	if effects: value *= 1.0 - minf(0.4, effects.strongest("magic_resist_reduction" if magic else "armor_reduction"))
	return value

func _record_effect(source: Dictionary, metric: String, amount: int) -> void:
	var reference = source.get("ledger") as WeakRef
	if reference and is_instance_valid(reference.get_ref()):
		reference.get_ref().record_effect(source.get("id", 0), metric, amount, stats.name)


func _play_hit_pixels(attacker: BattleUnit, damage: int, absorbed: int, direction: Vector2, weight: int) -> void:
	# Aim just inside the incoming side of the body. The cached resting ellipse
	# follows the drawn lunge without reading each animation texture from the GPU.
	var body := skin.rest_body_rect
	var center := skin.global_position + body.get_center()
	# A lethal packet clears the defender's lunge before that same frame draws.
	if damage < stats.health:
		center += skin.body_motion_offset()
	# Keep vertical impacts on the torso, away from the feet and health bar.
	var radii := (body.size * Vector2(0.38, 0.23)).max(Vector2.ONE)
	var point := center - direction / maxf((direction / radii).length(), 0.001)
	var size_bonus := clampf((maxf(body.size.x, body.size.y) - 30.0) * 0.16, 0.0, 6.0)
	if absorbed > 0:
		var block_span := (24.0 if damage > 0 else 21.0) + size_bonus
		BATTLE_PIXELS.play(self, "block", point, block_span, direction.angle(), true)
		return

	var id := attacker.stats.get_unit_id() if is_instance_valid(attacker) else ""
	var effect := "hit"
	var span := 23.0 if weight == IMPACT_WEIGHT.LIGHT else 29.0
	if id in FELINE_IMPACTS:
		effect = "paw"
	elif weight == IMPACT_WEIGHT.HEAVY:
		effect = "thump"
		span = 35.0
	BATTLE_PIXELS.play(self, effect, point, span + size_bonus, direction.angle(), true)


# A negative weight keeps other damage on the quieter, non-impact audio lane.
func _show_contact(source: Dictionary, damage: int, absorbed: int) -> int:
	if source.get("team", stats.team) == stats.team or source.get("leader_skill", false) or source.get("terrain", false):
		return -1
	if source.get("dot", false) or source.get("transfer", false) or source.get("reflection", false) \
			or source.get("reflected", false) or source.has("companion_link") or source.has("evolution"):
		return -1
	var ordinary := bool(source.get("normal_attack", false))
	if absorbed <= 0 and (damage <= 0 or not ordinary):
		return -1
	var reference := source.get("actor") as WeakRef
	var attacker := reference.get_ref() as BattleUnit if reference else null
	var origin: Vector2 = source.get("strike_origin", attacker.get_battle_center() if attacker else get_battle_center() - Vector2.RIGHT)
	var incoming := origin.direction_to(get_battle_center())
	if incoming.is_zero_approx(): incoming = Vector2.RIGHT
	var weight := clampi(int(source.get("strike_weight", attacker.skin.impact_weight() if attacker else IMPACT_WEIGHT.MEDIUM)),
		IMPACT_WEIGHT.LIGHT, IMPACT_WEIGHT.HEAVY)
	_play_hit_pixels(attacker, damage, absorbed, incoming, weight)
	if ordinary:
		if attacker and attacker.stats.is_melee() and not source.get("extra_attack", false):
			attacker.skin.confirm_melee_contact(attacker.stats.tier >= 3 and damage >= stats.health)
		skin.react_to_hit(incoming, weight, damage == 0)
	return weight if ordinary else -1


func _on_hurt(damage: float, source: Dictionary = {}) -> void:
	if combat_finished or is_dying or is_queued_for_deletion() or damage <= 0:
		return
	var synergy := get_synergy()
	var avoidance := get_animal_passives()
	if avoidance and avoidance.avoids_attack(self, source):
		if feedback: feedback.show_miss()
		return
	if synergy:
		var native_chance: float = avoidance.attack_evasion_chance(self, source) if avoidance else 0.0
		if synergy.avoids_attack(self, source, native_chance):
			if feedback: feedback.show_miss()
			return
	if is_instance_valid(battlefield_terrain) and battlefield_terrain.avoids_attack(self, source):
		CombatSounds.terrain(&"grass_cover", self)
		if feedback: feedback.show_miss()
		return
	var resolved := damage
	var incoming_passives := get_animal_passives()
	var blessings := get_blessing_combat()
	var counters := get_enemy_counters()
	var multiplier := 1.0
	if not source.get("transfer", false):
		multiplier *= float(source.get("outgoing_damage_multiplier", 1.0))
	if synergy and source.get("damage_kind", "physical") != "true":
		multiplier *= 1.0 - synergy.damage_reduction(self)
	if synergy:
		multiplier *= synergy.damage_multiplier(source, self)
	if incoming_passives:
		multiplier *= incoming_passives.incoming_multiplier(self, source)
	if blessings:
		multiplier *= blessings.incoming_multiplier(self)
	if source.get("damage_kind", "physical") != "true" and not stats.is_boss and stats.team == UnitStats.Team.ENEMY and source.get("team", -1) == UnitStats.Team.PLAYER and PlayerStats.blessings.has("tide_clear"):
		multiplier *= 1.1
	resolved *= multiplier
	if PlayerStats.design_version == "expedition_v0.3" and source.get("damage_kind", "physical") != "true":
		var magic: bool = source.get("damage_kind", "physical") == "magic"
		var resistance := get_resistance(magic)
		if not magic and source.get("normal_attack", false): resistance *= 1.0-clampf(float(source.get("armor_penetration",0.0)),0.0,0.6)
		resolved *= 100.0 / (100.0 + maxf(0, resistance))
	if counters and counters.has_method("before_damage"):
		resolved = counters.before_damage(self, source, resolved)
	for effect in _equipment_effects():
		resolved = effect.before_damage(source, resolved)
	if resolved <= 0: return
	var remaining_damage := float(maxi(1, roundi(resolved)))
	var shield_absorbed := 0
	var shield_broken := false
	if effects:
		var shield_multiplier: float = float(source.get("shield_damage_multiplier", 1.0))
		var before: float = effects.shield_points()
		remaining_damage = effects.absorb(remaining_damage, shield_multiplier, combat_statistics)
		var after: float = effects.shield_points()
		shield_absorbed = roundi(before - after)
		shield_broken = before > 0.0 and after <= 0.0
	var rounded := maxi(0, roundi(remaining_damage))
	if counters and counters.has_method("transfer_life_damage"):
		rounded = maxi(0, roundi(counters.transfer_life_damage(self, source, rounded)))
	if incoming_passives and incoming_passives.has_method("transfer_life_damage"):
		rounded = maxi(0,roundi(incoming_passives.transfer_life_damage(self,source,rounded)))
	var effective := mini(rounded, maxi(0, stats.health))
	var weight := _show_contact(source, effective, shield_absorbed)
	CombatSounds.hurt(self, effective, shield_absorbed, shield_broken, weight)
	if effective > 0: set_meta("lethal_source",source.duplicate())
	# Commit the hit before health emits death: a lethal casualty can finish the
	# battle synchronously, while late projectiles must still retain attribution.
	if is_instance_valid(combat_statistics):
		combat_statistics.record_incoming(combat_id, effective, shield_absorbed, source, effective >= stats.health)
	if source.get("team", stats.team) != stats.team:
		_record_effect(source, "damage", effective)
	stats.health -= effective
	# A lethal hit may synchronously finish combat. Do not run follow-up heals,
	# reflection or mana effects after the final snapshot has been frozen.
	if combat_finished: return
	if effective > 0 and stats.team == UnitStats.Team.PLAYER and not source.get("transfer",false) and not source.get("reflected",false) and not source.get("reflection",false) and not source.get("dot",false) and not source.get("terrain",false) and not source.get("no_mana",false) and not source.get("extra_attack",false) and not source.has("companion_link") and source.get("counter_kind","") != "rally":
		gain_mana(minf(12.0, effective * 100.0 / maxf(1.0, stats.get_max_health())))
	if effects:
		effects.after_hurt(effective)
	if blessings:
		blessings.on_hit(self,source)
	if synergy:
		synergy.on_hit(self, source, effective)
	var passives := get_animal_passives()
	if passives: passives.on_hit(self,source,effective)
	if counters: counters.on_damage_taken(self, source, effective)
	if combat_finished: return
	for effect in _equipment_effects(): effect.on_damage_taken(source, effective)
	var attack_reference := source.get("actor") as WeakRef
	var attacker := attack_reference.get_ref() as BattleUnit if attack_reference else null
	if is_instance_valid(attacker) and not attacker.combat_finished and attacker.stats.team != stats.team:
		for effect in attacker._equipment_effects(): effect.on_normal_attack_hit(self, source, effective, damage)


func _equipment_effects() -> Array[Node]:
	var result: Array[Node] = []
	for child in get_children():
		if child.has_meta("equipment_effect_id") and not child.is_queued_for_deletion(): result.append(child)
	return result


func heal(amount: float, source: Dictionary = {}) -> int:
	if combat_finished or is_dying or is_queued_for_deletion() or amount <= 0:
		return 0
	var multiplier := 1.0
	var actor_reference := source.get("actor") as WeakRef
	var caster := actor_reference.get_ref() as Node if actor_reference else null
	var synergy := get_synergy()
	if synergy:
		if is_instance_valid(caster):
			multiplier = synergy.healing_multiplier(caster)
		multiplier *= synergy.target_healing_multiplier(caster, self)
	# Source-less heals are self/formation effects (for example blessings).
	if stats.team == UnitStats.Team.PLAYER and source.get("team", stats.team) == UnitStats.Team.PLAYER and PlayerStats.hero_id == "priest":
		multiplier *= 1.25
	var reduced := roundi(amount * multiplier * (1.0 - clampf(effects.strongest("healing_reduction"),0.0,1.0))) if effects else roundi(amount)
	var effective := mini(reduced, maxi(0, stats.get_max_health() - stats.health))
	var critical := stats.team == UnitStats.Team.PLAYER and stats.get_health_percentage() <= 0.30
	stats.health += effective
	if critical and effective >= ceili(stats.get_max_health() * 0.05) and feedback:
		feedback.show_rescue(effective)
	if effective > 0 and not source.get("leader_skill", false):
		BATTLE_PIXELS.play(self, "heal", BATTLE_PIXELS.at_feet(self), clampf(stats.get_body_extent() * 0.70, 24.0, 33.0))
	if source.get("team", -1) == stats.team:
		_record_effect(source, "healing", effective)
	if effective > 0 and synergy and not source.has("evolution") and is_instance_valid(caster):
		synergy.after_heal(caster, self, effective)
	return effective


func _die() -> void:
	if is_dying:
		return
	CombatSounds.death(self)
	if stats.team == UnitStats.Team.ENEMY and not get_meta("terrain_structure", false):
		var last_hit: Dictionary = get_meta("lethal_source", {})
		if last_hit.get("team", -1) == UnitStats.Team.PLAYER and int(last_hit.get("attacker_tier", 0)) >= 3:
			if feedback: feedback.show_finisher()
	is_dying = true
	if _guard_visible: queue_redraw()
	if feedback: feedback.finish()
	if is_instance_valid(combat_statistics): combat_statistics.record_death(combat_id, get_battle_center())
	var synergy := get_synergy()
	if synergy:
		synergy.on_unit_died(self)
	var blessings := get_blessing_combat()
	if blessings:
		blessings.on_unit_died(self)
	unit_ai.enabled = false
	attack_timer.stop()
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	hurt_box.set_deferred("collision_layer", 0)
	hurt_box.set_deferred("collision_mask", 0)
	detect_range.set_deferred("monitoring", false)
	health_bar.hide()
	mana_bar.hide()
	tier_icon.disable_display()
	skin.play_action(&"death")
	died.emit(self)


func _on_action_finished(action: StringName) -> void:
	if action == &"death" and not combat_finished:
		queue_free()
