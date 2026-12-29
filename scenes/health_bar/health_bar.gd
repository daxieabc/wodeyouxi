class_name HealthBar
extends ProgressBar

const HEALTH_PER_SEGMENT := 50
const SEPARATOR_COLOR := Color(0.12, 0.17, 0.14, 0.9)

@export var stats: UnitStats : set = _set_stats
var boss_mark: StringName = &"":
	set(next):
		if boss_mark == next: return
		boss_mark = next
		queue_redraw()
var shield_points := 0:
	set(next):
		if shield_points == next: return
		shield_points = next
		queue_redraw()


func _ready() -> void:
	resized.connect(queue_redraw)


func _set_stats(new_stats: UnitStats) -> void:
	if stats and stats.changed.is_connected(_on_stats_changed):
		stats.changed.disconnect(_on_stats_changed)
	stats = new_stats
	if stats:
		stats.changed.connect(_on_stats_changed)
		# The original fill belongs to the packed scene, shared by both teams.
		var fill := get_theme_stylebox("fill").duplicate() as StyleBoxFlat
		if fill:
			fill.bg_color = Color("e97448") if stats.team == UnitStats.Team.ENEMY else Color("38bc80")
			add_theme_stylebox_override("fill", fill)
	_on_stats_changed()


func _on_stats_changed() -> void:
	value = stats.health / float(maxi(1, stats.get_max_health())) * 100 if stats else 0.0
	queue_redraw()


func _draw() -> void:
	if not stats or stats.health <= 0:
		return
	var maximum := maxi(1, stats.get_max_health())
	# Keep the existing one-pixel frame intact. Tick positions depend on the
	# maximum HP, never on remaining HP, so damage cannot shift the scale.
	var inner := Rect2(Vector2.ONE, size - Vector2(2, 2))
	if inner.size.x <= 0 or inner.size.y <= 0:
		return
	var spacing := inner.size.x * HEALTH_PER_SEGMENT / float(maximum)
	# Sample densely segmented boss bars at whole multiples of the 50 HP step.
	var step := HEALTH_PER_SEGMENT * (maxi(1, ceili(4.0 / spacing)) if stats.is_boss else 1)
	for health in range(step, mini(maximum, stats.health), step):
		var x := inner.position.x + inner.size.x * health / float(maximum)
		draw_rect(Rect2(roundf(x), inner.position.y, 1, inner.size.y), SEPARATOR_COLOR)
	if stats.is_boss and stats.team == UnitStats.Team.ENEMY:
		preload("res://scenes/ui/boss_crown.gd").paint(self, Vector2(-15, floorf(size.y * .5) - 5))
	elif stats.team == UnitStats.Team.ENEMY:
		# Notched tip remains visible even at one HP and without color cues.
		var mid := floorf(size.y * .5)
		draw_rect(Rect2(-2, mid - 2, 3, 4), Color("472634"))
		draw_rect(Rect2(-3, mid - 1, 2, 2), Color("472634"))
		draw_rect(Rect2(-2, mid - 1, 2, 2), Color("ffca7e"))
	if shield_points > 0:
		var length := clampf(roundf(inner.size.x * shield_points / maximum), 2, inner.size.x)
		draw_rect(Rect2(0, -3, length + 2, 3), Color("524028"))
		draw_rect(Rect2(1, -2, length, 2), Color("ffe493"))
	if not boss_mark.is_empty():
		_draw_boss_mark(Vector2(size.x + 2, floorf(size.y * .5) - 4))


func _draw_boss_mark(at: Vector2) -> void:
	# One small emblem stays attached to the affected actor as it moves.
	if boss_mark == &"shadow":
		draw_rect(Rect2(at + Vector2(1, 0), Vector2(6, 8)), Color("422c57"))
		draw_rect(Rect2(at + Vector2(0, 2), Vector2(8, 4)), Color("422c57"))
		draw_rect(Rect2(at + Vector2(1, 2), Vector2(6, 4)), Color("b299da"))
		draw_rect(Rect2(at + Vector2(3, 1), Vector2(2, 6)), Color("fff1da"))
		draw_rect(Rect2(at + Vector2(3, 3), Vector2(2, 2)), Color("422c57"))
		return
	var seed := boss_mark == &"seed"
	draw_rect(Rect2(at + Vector2(0, 2), Vector2(8, 5)), Color("2d3b31"))
	draw_rect(Rect2(at + Vector2(2, 0), Vector2(4, 8)), Color("2d3b31"))
	draw_rect(Rect2(at + Vector2(1, 3), Vector2(6, 3)), Color("e4973a" if seed else "96bd4e"))
	draw_rect(Rect2(at + Vector2(3, 1), Vector2(2, 6)), Color("ffe18b" if seed else "c6de70"))
	draw_rect(Rect2(at + Vector2(2, 2), Vector2(2, 2)), Color("fff4ce"))
