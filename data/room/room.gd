class_name Room
extends Resource

enum Type {NOT_ASSIGNED, MONSTER, TREASURE, CAMPFIRE, SHOP, BOSS, EVENT, ELITE}

@export var type: Type
@export var row: int
@export var column: int
@export var position: Vector2
# Exporting Array[Room] on Room itself retains the script at shutdown in
# Godot 4.7. Store resources here and narrow to Room when following links.
@export var next_rooms: Array[Resource]
@export var selected := false
# This is only used by the MONSTER and BOSS types
@export var battle_stats: BattleStats
# This is only used by the EVENT room type
@export var event_scene: PackedScene

# Room-local transactions travel with the map resource in the run save.
@export var expedition_choice: int = -1
@export var expedition_completed := false
# A camp grants one free training or one rest; the receipt persists on reload.
@export var camp_training_count := 0
@export var recruit_unit_id: StringName = &""
@export var shop_purchases: PackedStringArray = []
@export var gamble_used := false
@export var gamble_won := false
@export var rules_version := 0
@export var chapter_index := 0
@export var room_seed: int = 0
@export var boss_attempts := 0
@export var battle_retry_count := 0
@export var boss_opening_morale := 0
@export var battle_retry_serial := 0
@export var pending_defeat: Dictionary = {}
@export var event_kind := ""
@export var event_state: Dictionary = {}
@export var event_choice := ""
@export var event_resolved := false
@export var npc_stock: Array[Dictionary] = []
@export var tavern_prepared := false
@export var apothecary_stock: Array[Dictionary] = []
@export var apothecary_prepared := false
@export var blackjack: Dictionary = {}
@export var blackjack_hands := 0
@export var gambler_game := ""
@export var gambler_plays := 0
@export var gambler_result: Dictionary = {}
@export var noticeboard_used := false
# Deprecated consumable fields: load old rooms safely; migration clears them.
@export var battle_potions_used := 0
@export var battle_casualties: Dictionary = {}
@export var reinforcement_counted := false
# Completed attempts only. Older saves intentionally have no invented history.
@export var battle_history: Array[Dictionary] = []
@export var elite_reward_claimed := false
@export var pending_equipment: Item
# Ground loot and its receipt survive leaving/reloading the same encounter.
@export var ground_equipment: Array[Dictionary] = []
@export var equipment_drop_ids: PackedStringArray = []
@export var potion_loot_rolled := false
@export var pending_potion := ""


func _to_string() -> String:
	return "%s (%s)" % [column, Type.keys()[type][0]]
