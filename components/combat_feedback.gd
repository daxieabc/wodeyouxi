extends Node2D
## Actor-bound feedback. Accents never move collision shapes or delay simulation.
var actor: Node2D
var _miss_label: Label
var _miss_time := 0.0
var _rescue: Label
var _rescue_time := 0.0
var _rescue_on_right := false
var _linked_heal_time := 0.0
const LINKED_HEAL_DURATION := 0.68
const EVOLUTION_STYLE := preload("res://scenes/ui/evolution_style.gd")
const IMPACT_TIME := 0.47
var _impact_time := 0.0
var _impact_element := ""


func _ready() -> void:
	name = "CombatFeedback"
	actor = get_parent()
	z_index = 4
	set_process(false)


func finish() -> void:
	_miss_time = 0.0
	_rescue_time = 0.0
	_linked_heal_time = 0.0
	_impact_time = 0.0
	hide()
	set_process(false)

func show_evolution(element: String) -> void:
	if actor.combat_finished or actor.is_dying or not is_inside_tree(): return
	# One small stamp per recipient. Refreshes and overlapping area effects
	# must not produce columns of floating numbers on top of another unit.
	if _impact_time > IMPACT_TIME - 0.12: return
	_impact_element = element
	_impact_time = IMPACT_TIME
	set_process(true)
	queue_redraw()

func _draw_impact() -> void:
	var body: Rect2 = actor.skin.get_visible_body_rect()
	var reduced := bool(GameSettings.values.get("reduce_motion", false))
	var frame := clampi(int((1.0 - _impact_time / IMPACT_TIME) * 7.0), 0, 6)
	var lift := 0 if reduced else frame
	var side := 1 if _rescue_time > 0.0 and not _rescue_on_right else -1
	var x := body.end.x + 3.0 if side > 0 else body.position.x - 3.0
	var center: Vector2 = (actor.skin.position + Vector2(x, body.get_center().y + 3.0 - lift)).round()
	var alpha := minf(1.0, _impact_time / 0.14)
	var stamp := EVOLUTION_STYLE.stamp(_impact_element, 1)
	draw_texture(stamp, center - Vector2(6, 6), Color(1.0, 1.0, 1.0, alpha))
	if reduced or frame > 4: return
	# Crisp fragments with a lit bevel and a two-pixel cast edge.
	var color := EVOLUTION_STYLE.color(_impact_element)
	for offset in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var point := center + Vector2(offset.x * (7 + frame), offset.y * (5 + frame))
		draw_rect(Rect2(point, Vector2(3, 3)), Color("1b2b41"))
		draw_rect(Rect2(point, Vector2(2, 2)), color)
		draw_rect(Rect2(point, Vector2.ONE), color.lightened(0.8))

func show_linked_heal(amount: int) -> void:
	if amount <= 0 or not is_inside_tree() or actor.combat_finished or actor.is_dying: return
	# Reuse an existing critical-heal number. Never double-count the heal or
	# change the body sprite's modulation while it is moving or taking damage.
	show_rescue(amount)
	_linked_heal_time = LINKED_HEAL_DURATION
	set_process(true)
	queue_redraw()

func _draw() -> void:
	if _impact_time > 0.0: _draw_impact()
	if _linked_heal_time <= 0.0: return
	var body: Rect2 = actor.skin.get_visible_body_rect()
	var reduced := bool(GameSettings.values.get("reduce_motion", false))
	var rise := 0.0 if reduced else 7.0 * (1.0 - _linked_heal_time / LINKED_HEAL_DURATION)
	var alpha := minf(1.0, _linked_heal_time * 5.0)
	# Place two mint glints around the second recipient, below the bars.
	for side in [-1, 1]:
		var edge := body.position.x if side < 0 else body.end.x
		var y := body.position.y + body.size.y * (0.32 if side < 0 else 0.7)
		var at: Vector2 = (actor.skin.position + Vector2(edge, y - rise)).round()
		for axis in [Vector2(6, 2), Vector2(2, 6)]:
			draw_rect(Rect2(at - axis, axis * 2), Color("267765", alpha * .85))
			var core: Vector2 = axis - Vector2.ONE
			draw_rect(Rect2(at - core, core * 2), Color("e6ffaf", alpha))

func show_finisher() -> void:
	if not is_inside_tree() or GameSettings.values.get("reduce_motion", false): return
	var body: Rect2 = actor.skin.get_visible_body_rect()
	var accent := preload("res://components/finishing_stars.gd").new()
	# Detach from the defeated unit so its cleanup cannot erase the last blow.
	actor.get_parent().add_child(accent)
	accent.global_position = (actor.skin.global_position + body.get_center()).round()
	accent.radius = clampf(body.size.x * 0.47, 12.0, 30.0)

func show_rescue(amount: int) -> void:
	if not is_inside_tree() or _rescue_time > 0 or actor.combat_finished or actor.is_dying: return
	if not is_instance_valid(_rescue):
		_rescue = Label.new()
		_rescue.name = "Rescue"
		_rescue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rescue.add_theme_font_override("font", preload("res://scenes/ui/pixel_style.gd").font_at(16))
		_rescue.add_theme_font_size_override("font_size", 16)
		_rescue.add_theme_color_override("font_color", Color("0c4b31"))
		_rescue.add_theme_color_override("font_outline_color", Color("e5ffc2"))
		_rescue.add_theme_constant_override("outline_size", 2)
		# Bitmap pixel fonts can ignore glyph outlines on the lighter boards.
		_rescue.add_theme_color_override("font_shadow_color", Color("e5ffc2"))
		_rescue.add_theme_constant_override("shadow_offset_x", 1)
		_rescue.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_rescue)
	_rescue.text = "+%d" % amount
	_rescue.reset_size()
	# Place the amount on the less crowded flank, once per heal. Never let
	# changing targets make the number flicker between sides mid-animation.
	var weights := Vector2.ZERO
	for peer in get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("player_units"):
		if peer == actor or not peer is BattleUnit or peer.is_dying: continue
		var offset: Vector2 = peer.get_battle_center() - actor.get_battle_center()
		if absf(offset.y) > 38.0 or absf(offset.x) > 85.0: continue
		weights[0 if offset.x < 0 else 1] += 1.0
	_rescue_on_right = weights.x > weights.y
	_rescue_time = 0.84
	_move_rescue()
	set_process(true)

func _move_rescue() -> void:
	var body: Rect2 = actor.skin.get_visible_body_rect()
	var rise := 0.0 if GameSettings.values.get("reduce_motion",false) else minf(11.0, (0.84 - _rescue_time) * 26.0)
	var x := body.end.x + 3.0 if _rescue_on_right else body.position.x - _rescue.size.x - 3.0
	_rescue.position = (actor.skin.position + Vector2(x, body.get_center().y - rise)).round()
	_rescue.modulate.a = clampf((_rescue_time - 0.14) / 0.20, 0.0, 1.0)
	_rescue.visible = _rescue_time > 0.14

func show_miss() -> void:
	if actor.combat_finished or actor.is_dying: return
	if not is_instance_valid(_miss_label):
		_miss_label = Label.new()
		_miss_label.name = "MissLabel"
		_miss_label.text = "MISS"
		_miss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_miss_label.add_theme_font_override("font", preload("res://assets/theme/game_theme.tres").default_font)
		_miss_label.add_theme_font_size_override("font_size", 14)
		_miss_label.add_theme_color_override("font_color", Color("354b3e"))
		_miss_label.add_theme_color_override("font_outline_color", Color("f6eed1"))
		_miss_label.add_theme_constant_override("outline_size", 4)
		add_child(_miss_label)
	_miss_time = 0.65
	_miss_label.modulate.a = 1.0
	_position_miss()
	_miss_label.show()
	set_process(true)

func _position_miss() -> void:
	var body: Rect2 = actor.skin.get_visible_body_rect()
	# Beside the animal, away from stars and the health bar.
	_miss_label.position = (actor.skin.position+Vector2(body.end.x+3,body.position.y+6)).round()

func _process(delta: float) -> void:
	if not actor.stats: return
	if actor.combat_finished or actor.is_dying:
		finish()
		return
	if _rescue_time > 0.0:
		_rescue_time = maxf(0.0, _rescue_time - delta / maxf(1.0, Engine.time_scale))
		_move_rescue()
	if _miss_time > 0.0:
		_miss_time = maxf(0.0, _miss_time-delta)
		_position_miss()
		_miss_label.modulate.a = minf(1.0, _miss_time/0.2)
		_miss_label.visible = _miss_time > 0.0
	if _linked_heal_time > 0.0:
		_linked_heal_time = maxf(0.0, _linked_heal_time - delta / maxf(1.0, Engine.time_scale))
		queue_redraw()
	if _impact_time > 0.0:
		_impact_time = maxf(0.0, _impact_time - delta / maxf(1.0, Engine.time_scale))
		queue_redraw()
	if _miss_time == 0.0 and _rescue_time == 0.0 and _linked_heal_time == 0.0 and _impact_time == 0.0:
		set_process(false)
