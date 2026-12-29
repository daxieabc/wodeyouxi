class_name Item
extends Resource

const GLOBAL_IDS := ["dawn_bell", "rally_banner", "herb_lantern", "clearwater_pendant", "guardian_standard", "life_blossom", "eclipse_orb", "lionheart_seal"]

@export var name: String
@export var id: StringName
@export_multiline var description: String
@export var component: bool
@export_range(0, 2) var grade := 0
@export var effect_data: Dictionary = {}
@export_enum("unit", "global") var scope := "unit"
@export var sprite_texture: Texture2D
@export var modifiers: Dictionary[Modifier.Type, ModifierValue]

var equip_index := -1
## Transient state belongs to the physical item, not the current wearer/slot.
## It is deliberately not exported into a save.
var combat_state: Dictionary = {}

func ensure_combat_state(token: String) -> Dictionary:
	if str(combat_state.get("battle_token", "")) != token:
		combat_state.clear()
		combat_state.battle_token = token
	return combat_state

func is_global() -> bool:
	# Effect target scope only: every item still needs a physical equipment slot.
	return scope == "global" or String(id) in GLOBAL_IDS


func is_team_equipment() -> bool:
	return is_global()


static func find_item(items: Array[Item], item: Item) -> int:
	for i in items.size():
		if items[i].equals(item):
			return i
	
	return -1


func equals(other_item: Item) -> bool:
	return self.id == other_item.id


func apply_modifiers(mod_handler: ModifierHandler) -> void:
	if is_global(): return
	for type: Modifier.Type in modifiers.keys():
		var unit_modifier := mod_handler.get_modifier(type)
		# The definition may be shared by multiple physical item instances.
		var mod_value := modifiers[type].duplicate() as ModifierValue
		mod_value.source = _get_unique_id()
		unit_modifier.add_new_value(mod_value)


# This is overrode by combined items
func apply_bonus_effect(battle_unit: BattleUnit) -> void:
	if is_global(): return
	if effect_data.is_empty(): return
	ensure_combat_state(str(battle_unit.get_meta("equipment_battle_token", "actor_%s" % battle_unit.get_instance_id())))
	for child in battle_unit.get_children():
		if child.has_meta("equipment_effect_id") and child.get_meta("equipment_effect_id") == id and not child.is_queued_for_deletion(): return
	var effect := preload("res://components/equipment_effect.gd").new()
	effect.set_meta("equipment_effect_id", id)
	effect.set_meta("equipment_item_instance", get_instance_id())
	battle_unit.add_child(effect)
	effect.setup(battle_unit, String(id), effect_data, self)


func remove_bonus_effect(battle_unit: BattleUnit) -> void:
	for child in battle_unit.get_children():
		if int(child.get_meta("equipment_item_instance", 0)) != get_instance_id(): continue
		child.detach()
		child.queue_free()


func remove_modifiers(mod_handler: ModifierHandler) -> void:
	for type: Modifier.Type in modifiers.keys():
		var unit_modifier := mod_handler.get_modifier(type)
		unit_modifier.remove_value(_get_unique_id())


func _get_unique_id() -> String:
	return "equipment_%s_%s" % [id, get_instance_id()]


func _to_string() -> String:
	return "Item: %s (%s) | %s" % [name, _get_unique_id(), description]
