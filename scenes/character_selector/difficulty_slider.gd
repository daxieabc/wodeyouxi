extends Control
## Six discrete difficulty targets with one keyboard focus stop for the group.
signal value_changed(level: int)

const RULES = preload("res://custom_nodes/difficulty_rules.gd")
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const STYLE = preload("res://scenes/character_selector/leader_dossier_style.gd")
const LAST_LEVEL := RULES.MAX_LEVEL
const GAP := 8.0
var value := 0
var max_unlocked := 0
var palette: Dictionary = STYLE.DAY
var _interactive := false
var _dragging := false
var _hovered := -1

func _ready() -> void:
	set_interactive(true)
	mouse_exited.connect(func(): _hovered = -1; queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(func(): _dragging = false; queue_redraw())
	resized.connect(queue_redraw)
	GameLocale.language_changed.connect(func(_language: String): queue_redraw())

func configure(unlocked: int) -> void:
	max_unlocked = clampi(unlocked, 0, LAST_LEVEL)
	set_value_no_signal(value)

func set_interactive(enabled: bool) -> void:
	if _interactive == enabled:
		return
	_interactive = enabled
	_dragging = false
	_hovered = -1
	focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	queue_redraw()

func set_value_no_signal(level: int) -> void:
	value = clampi(level, 0, max_unlocked)
	queue_redraw()

func _bounds(level: int) -> Rect2:
	var width := floorf((size.x - GAP * LAST_LEVEL) / (LAST_LEVEL + 1))
	return Rect2(level * (width + GAP), 0, width, size.y)

func _level_at(at: Vector2) -> int:
	for level in LAST_LEVEL + 1:
		if _bounds(level).has_point(at):
			return level
	return -1

func _choose(level: int) -> void:
	if level < 0 or level > max_unlocked or level == value:
		return
	value = level
	queue_redraw()
	value_changed.emit(value)

func _gui_input(event: InputEvent) -> void:
	if not _interactive or preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			var level := _level_at(event.position)
			if level >= 0:
				grab_focus()
				_choose(level)
		accept_event()
	elif event is InputEventMouseMotion:
		_hovered = _level_at(event.position)
		if _dragging:
			_choose(_hovered)
		queue_redraw()
	elif event.is_pressed():
		if event.is_action_pressed("ui_left"):
			_choose(value - 1)
		elif event.is_action_pressed("ui_right"):
			_choose(value + 1)
		elif event is InputEventKey and event.keycode == KEY_HOME:
			_choose(0)
		elif event is InputEventKey and event.keycode == KEY_END:
			_choose(max_unlocked)
		else:
			return
		accept_event()

func _get_tooltip(at: Vector2) -> String:
	var level := _level_at(at)
	if level < 0:
		return ""
	if level > max_unlocked:
		return GameLocale.format("通关 N%d 后解锁", [level - 1])
	var rule := "基础远征 · 无额外限制" if level == 0 else String(RULES.RESTRICTIONS[level - 1])
	return "N%d · %s" % [level, GameLocale.text(rule)]

func _draw() -> void:
	var font := STYLE.font()
	var font_size := STYLE.BODY_SIZE
	var baseline := roundf((size.y - font.get_height(font_size)) / 2.0 + font.get_ascent(font_size))
	var lock := PIXELS.icon("lock", palette.locked_ink, 1)
	for level in LAST_LEVEL + 1:
		var bounds := _bounds(level)
		var locked := level > max_unlocked
		var selected := level == value
		var fill: Color = palette.locked if locked else palette.primary if selected else palette.tile
		var shade: Color = palette.locked_edge if locked else palette.primary_edge if selected else palette.edge
		if _hovered == level and not locked:
			fill = fill.lightened(0.11)
		draw_style_box(STYLE.paper(fill, shade), bounds)
		var center := bounds.get_center().round()
		if locked:
			draw_texture(lock, Vector2(bounds.end.x - 24, roundf(center.y - lock.get_height() / 2.0)))
		elif selected:
			var pos := Vector2(bounds.end.x - 19, center.y)
			draw_polyline(PackedVector2Array([pos + Vector2(-4, 0), pos + Vector2(-1, 3), pos + Vector2(5, -3)]), STYLE.WARM_LIGHT, 2)
		var caption := "N%d" % level
		var text_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var text_x := roundf(center.x - text_width * 0.5 - (7 if locked or selected else 0))
		var ink: Color = palette.locked_ink if locked else STYLE.LIGHT if selected else palette.ink
		draw_string(font, Vector2(text_x, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	if has_focus():
		draw_rect(_bounds(value).grow(2), palette.focus, false, 2)
