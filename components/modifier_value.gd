@tool
class_name ModifierValue
extends Resource

enum Type {PERCENT_BASED, FLAT, ZERO}

@export var type: Type
@export var percent_value: float
@export var flat_value: float
@export var source: String


func _init() -> void:
	resource_local_to_scene = true


static func from_amount(amount: float, percent: bool, value_source := "") -> ModifierValue:
	var value := ModifierValue.new()
	value.type = Type.PERCENT_BASED if percent else Type.FLAT
	value.percent_value = amount if percent else 0.0
	value.flat_value = 0.0 if percent else amount
	value.source = value_source
	return value


func _to_string() -> String:
	return "----Type: %s | Source: %s | %%: %s | Flat: %s" % [
		Type.keys()[type],
		source,
		percent_value,
		flat_value
	]
