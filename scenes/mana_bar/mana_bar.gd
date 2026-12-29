class_name ManaBar
extends ProgressBar

@export var stats: UnitStats : set = _set_stats


func _set_stats(new_stats: UnitStats) -> void:
	stats = new_stats
	stats.changed.connect(_on_stats_changed)
	_on_stats_changed()


func _on_stats_changed() -> void:
	if not stats or stats.max_mana <= 0 or not stats.ability:
		hide()
		value = 0.0
		return
	show()
	value = stats.mana / float(stats.max_mana) * 100
