class_name BattleStats
extends Resource

@export_range(0, 10) var battle_tier: int
@export_range(0.0, 10.0) var weight: float
@export var gold_reward_min: int
@export var gold_reward_max: int
@export var enemy_bounty_enabled := true
@export var bounty_override := -1
@export var xp_reward: int
@export var enemies: Array[UnitStats]
@export var enemies_position: Array[Vector2i]
# Saved with the room so reloads/retries retain the exact encounter identity.
@export var encounter_id := ""
@export var encounter_name := ""
@export var encounter_band := ""
@export var encounter_locked := false
@export var mechanic_variant := ""
@export var mechanic_multiplier := 1.0
@export var mechanic_preview := ""
@export var tempo_actor_index := -1
@export var tempo_kind := ""
@export var protected_opening := false
@export var blocked_deployment_cells: Array[Vector2i] = []

var accumulated_weight: float = 0.0


func roll_gold_reward(_rng: RandomNumberGenerator = null) -> int:
	# The room's original lineup is stable across reloads and boss retries.
	# Runtime reinforcements and resurrections cannot inflate its bounty.
	if not enemy_bounty_enabled: return 0
	return bounty_override if bounty_override >= 0 else preload("res://custom_nodes/enemy_settlement.gd").victory_gold(enemies)

func refresh_gold_reward() -> void:
	gold_reward_min = roll_gold_reward()
	gold_reward_max = gold_reward_min
