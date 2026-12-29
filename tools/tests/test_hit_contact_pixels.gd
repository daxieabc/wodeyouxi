extends SceneTree
## Checks contact artwork on an isolated production board, including accelerated
## hits. Run with APPDATA/LOCALAPPDATA containing hit_contact_pixels.

var failures: Array[String] = []
var board: Node2D
var fx: Script


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_user_data_dir().contains("hit_contact_pixels"):
		push_error("An isolated hit_contact_pixels profile is required")
		quit(2)
		return
	root.get_node("GameSettings").values.reduce_motion = false
	var roster: Array[String] = []
	root.get_node("PlayerStats").start_new_run(load("res://data/character/warrior.tres"), roster, 0, false)
	fx = load("res://components/pixelfx_battle.gd")
	var arena = load("res://scenes/arena/arena.tscn").instantiate()
	var handler = arena.get_node("BattleHandler")
	handler.game_state = handler.game_state.duplicate()
	handler.game_state.current_phase = handler.game_state.Phase.BATTLE
	root.add_child(arena)
	handler.set_process(false)
	board = arena.game_area
	var target = _unit("enemies/goblin_slinger", Vector2(200, 140))
	var crow = _unit("units/crow", Vector2(200, 220))
	var cat = _unit("units/orange_cat", Vector2(168, 140))
	var goat = _unit("units/goat", Vector2(232, 140))
	var elephant = _unit("units/elephant", Vector2(200, 192))
	Engine.time_scale = 3.0
	var small := 0.0
	for index in 8:
		var incoming := Vector2.RIGHT.rotated(index * PI / 4.0)
		var body: Rect2 = target.skin.rest_body_rect
		var center: Vector2 = target.skin.global_position + body.get_center() + target.skin.body_motion_offset()
		var spark = _hit(crow, target, "hit", incoming)
		if not spark: continue
		var delta: Vector2 = center - spark.global_position
		_check(delta.normalized().dot(incoming) > 0.97, "spark faces the shot origin %d" % index)
		var radii := body.size * Vector2(0.38, 0.23)
		_check(absf((delta / radii).length() - 1.0) < 0.14, "spark lies on the torso rim %d" % index)
		small = spark.span
		if index == 0:
			# Simulate the idle pass immediately following a collision, before draw.
			spark._process(3.0 / 60.0)
			_check(spark._frame == 0, "2x battle keeps the first bright frame")
			spark._process(3.0 / 60.0)
			spark._process(3.0 / 60.0)
			_check(spark._frame == 1, "second bright frame follows at 2x")
		spark.queue_free()
	var swipe = _hit(cat, target, "paw")
	if swipe:
		_check((swipe.offset + Vector2(-16, 2)).length() <= 3.0, "first claw stroke lands near the contact point")
		swipe.queue_free()
	var medium = _hit(goat, target, "hit")
	if medium: medium.queue_free()
	var heavy = _hit(elephant, target, "thump")
	if heavy and medium:
		_check(small < medium.span and medium.span < heavy.span and heavy.span <= fx.MAX_CONTACT_SPAN,
			"light, medium and heavy marks are distinct and bounded")
		heavy.queue_free()
	target.effects.add_shield("probe", 100, 1.0)
	var block = _hit(cat, target, "block")
	if block: block.queue_free()
	var leader = fx.play(target, "block", target.global_position, 34.0)
	_check(leader != null and leader.z_index == fx.DEPTH, "leader shield remains a ground effect")
	var dot: Dictionary = crow.combat_source()
	dot["dot"] = true
	target._on_hurt(3, dot)
	_check(_board_marks() == [leader], "DOT cannot create a contact mark")
	if leader: leader.queue_free()
	root.get_node("GameSettings").values.reduce_motion = true
	var reduced = _hit(cat, target, "block")
	if reduced:
		reduced._show_at(0.1)
		_check(reduced._frame == 0, "reduced motion stays on a single frame")
		reduced._show_at(0.25)
		_check(reduced.is_queued_for_deletion(), "reduced contact expires")
	Engine.time_scale = 1.0
	arena.queue_free()
	await process_frame
	_check(get_nodes_in_group(fx.GROUP).is_empty(), "contact marks released with board")
	print("HIT CONTACT PIXELS ", JSON.stringify({"passed": failures.is_empty(), "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _unit(id: String, at: Vector2):
	var unit = load("res://scenes/battle_unit/battle_unit.tscn").instantiate()
	unit.stats = load("res://data/%s.tres" % id).duplicate()
	unit.stats.max_health.assign([1000, 1000, 1000])
	unit.position = at
	board.get_node("BattleUnitGrid").add_child(unit)
	unit.stats.health = 1000
	return unit


func _hit(actor, target, expected: String, incoming := Vector2.ZERO):
	var source: Dictionary = actor.combat_source()
	source["normal_attack"] = true
	if not incoming.is_zero_approx():
		source["strike_origin"] = target.get_battle_center() - incoming * 100.0
	target._on_hurt(5, source)
	var marks := _board_marks()
	_check(marks.size() == 1, "exactly one %s" % expected)
	if marks.is_empty(): return null
	var mark = marks[0]
	_check(mark.effect_id == expected and mark._frame == 0, "first frame of %s" % expected)
	_check(mark.z_index == 0 and mark.get_index() > target.get_parent().get_index()
		and target.health_bar.z_index > mark.z_index, "mark draws after grid and below bars")
	return mark


func _board_marks() -> Array:
	return get_nodes_in_group(fx.GROUP).filter(func(node: Node):
		return node.get_parent() == board and not node.is_queued_for_deletion())


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
