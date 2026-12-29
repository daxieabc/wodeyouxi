class_name FiniteStateMachine
extends RefCounted

signal state_changed(new_state: State)

var state: State


func change_state(new_state: State) -> void:
	if state:
		state.exit()
	
	state = new_state
	if state:
		state.enter()
	state_changed.emit(state)
