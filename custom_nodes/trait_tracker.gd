class_name TraitTracker
extends Node

signal traits_changed(unique: Dictionary[Trait, int], active: Array[Trait])

@export var arena_grid: UnitGrid

var unique_traits: Dictionary[Trait, int]
var active_traits: Array[Trait]


func _ready() -> void:
	arena_grid.unit_grid_changed.connect(_update_traits)


func _update_traits() -> void:
	# Only deployed friendly pieces participate; bench/enemy units cannot fill
	# species thresholds or exact specialties, and consumed copies are ignored.
	var units := arena_grid.get_all_units().filter(func(unit): return Trait._eligible(unit))
	var unique_trait_list: Array[Trait] = Trait.get_unique_traits_for_units(units)
	active_traits = []
	unique_traits = {}
	
	for current_trait: Trait in unique_trait_list:
		if not current_trait.is_visible_for_units(units): continue
		var unique_units := current_trait.get_unique_unit_count(units)
		unique_traits[current_trait] = unique_units
		
		if current_trait.is_active_for_units(units):
			active_traits.append(current_trait)
	
	traits_changed.emit(unique_traits, active_traits)
