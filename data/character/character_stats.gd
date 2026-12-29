class_name CharacterStats
extends Resource

@export_group("Visuals")
@export var character_name: String
@export var profession: String
@export var hero_id: String
@export_multiline var description: String
@export_multiline var backstory: String
@export_multiline var passive_description: String
@export var portrait: Texture

@export_group("Basic")
@export var init_hp: int = preload("res://custom_nodes/morale_rules.gd").INITIAL
@export var init_xp: int = 0
@export var init_gold: int = 3
