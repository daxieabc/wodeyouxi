class_name GameState
extends Resource

enum Phase {
	PREPARATION, 
	BATTLE,
	BATTLE_FINISH,
}

@export var current_phase: Phase:
	set(value):
		current_phase = value
		changed.emit()


func is_battling() -> bool: 
	return current_phase == Phase.BATTLE
