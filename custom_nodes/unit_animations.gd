class_name UnitAnimations
extends Node

const UPGRADE_FLASH := preload("res://custom_nodes/unit_upgrade_flash.gd")
const PROMOTION_EFFECT := preload("res://custom_nodes/unit_promotion_effect.gd")

@export var unit: Unit
var upgrade_flash: Node2D


func play_upgrade_flash(new_tier: int, consumed_positions := PackedVector2Array()) -> float:
	if not is_instance_valid(unit) or not is_instance_valid(unit.skin) or unit.is_queued_for_deletion():
		return 0.0
	if is_instance_valid(upgrade_flash):
		upgrade_flash.hide()
		upgrade_flash.set_process(false)
		upgrade_flash.queue_free()
	var reduced := bool(GameSettings.values.get("reduce_motion", false))
	if unit.tier_icon.uses_promotion_style() and not reduced:
		var promotion := PROMOTION_EFFECT.new()
		promotion.name = "UpgradeFlash"
		unit.add_child(promotion)
		promotion.setup(unit.skin, unit.tier_icon, new_tier, consumed_positions)
		upgrade_flash = promotion
		return promotion.duration
	unit.tier_icon.set_promotion_progress(1.0)
	upgrade_flash = UPGRADE_FLASH.new()
	upgrade_flash.name = "UpgradeFlash"
	unit.add_child(upgrade_flash)
	upgrade_flash.setup(unit.skin, new_tier, reduced)
	return 0.0
