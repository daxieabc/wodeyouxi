extends SceneTree
## Headless regression for the battle clock. No settings or saves are written.
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, detail: String) -> void:
	print("PASS " if condition else "FAIL ", detail)
	if not condition:
		failures += 1

func _run() -> void:
	var settings = root.get_node("GameSettings")
	var arena = load("res://scenes/arena/arena.gd").new()
	var handler = load("res://custom_nodes/battle_handler.gd").new()
	arena.add_child(handler)
	# Outside the scene tree the handler's @onready bindings are not populated.
	handler.combat_statistics = load("res://custom_nodes/combat_statistics.gd").new()
	arena.add_child(handler.combat_statistics)
	arena.loot_room = load("res://data/room/room.gd").new()
	var state = load("res://data/game_state/game_state.gd").new()
	handler.game_state = state
	var original: Dictionary = settings.values.duplicate(true)
	var ticks := Engine.physics_ticks_per_second
	var steps := Engine.max_physics_steps_per_frame
	_check(settings.defaults().battle_speed == 1.0 and settings.sanitize({"battle_speed": 3.0}).battle_speed == 1.0, "normal by default")
	for speed in [1.5, 1.0]:
		settings.values.battle_speed = settings.sanitize({"battle_speed": speed}).battle_speed
		state.current_phase = state.Phase.BATTLE
		handler._start_battle_clock()
		handler._sync_battle_timing()
		var scale: float = 1.5 * speed
		_check(handler.elapsed == 0 and Engine.time_scale == scale and Engine.physics_ticks_per_second == roundi(ticks * scale),
			"opening multiplier %s, scaled physics" % speed)
		_check(settings.battle_speed_locked and settings.sanitize({"battle_speed": 2.0}).battle_speed == speed, "locked settings")
		# A notification or late change to the underlying preference must not
		# change the active fight. Only the next battle samples it again.
		settings.values.battle_speed = 2.0
		settings.settings_changed.emit()
		handler._sync_battle_timing()
		_check(Engine.time_scale == scale, "active speed stays fixed")
		handler._process(58.5)
		_check(handler.elapsed == 39.0 and Engine.time_scale == scale, "same combat time before overtime")
		handler._process(1.5)
		_check(handler.elapsed == 40.0 and handler.battle_speed_multiplier() == 2.0 and Engine.time_scale == 3.0,
			"automatic double speed replaces opening speed")
		handler._process(57.0)
		_check(handler.elapsed == 59.0, "same combat time before timeout")
		state.current_phase = state.Phase.BATTLE_FINISH
		handler._sync_battle_timing()
		_check(not settings.battle_speed_locked and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == ticks and Engine.max_physics_steps_per_frame == steps, "settlement resets speed, physics and lock")
	arena.loot_room.event_state = {"dummy": {"seconds": 15.0}}
	settings.values.battle_speed = 1.5
	state.current_phase = state.Phase.BATTLE
	handler._start_battle_clock()
	handler._sync_battle_timing()
	handler._process(9.0)
	_check(handler.elapsed == 9.0 and Engine.time_scale == 2.25 and not handler.has_automatic_speedup(), "training uses its own simulation clock")
	arena.free()
	settings.apply_battle_timing(false)
	settings.values = original
	quit(failures)
