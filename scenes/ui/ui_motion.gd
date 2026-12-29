extends Node
## Presentation-only feedback; no gameplay waits and no permanent transform drift.

var target: Control
var base_scale := Vector2.ONE
var base_position := Vector2.ZERO
var base_color := Color.WHITE
var hover := false
var held := false
var scale_tween: Tween
var entry_tween: Tween
var moving_entry := false
var scaling_entry := false
var last_disabled := false

static func _controller(control: Control) -> Node:
	if control.has_node("UIMotion"):
		return control.get_node("UIMotion")
	var behavior = load("res://scenes/ui/ui_motion.gd").new()
	behavior.name = "UIMotion"
	behavior.target = control
	control.add_child(behavior)
	return behavior

static func observe(node: Node) -> void:
	if node is BaseButton:
		_bind_id.call_deferred(node.get_instance_id())

static func _bind_id(instance_id: int) -> void:
	var candidate := instance_from_id(instance_id)
	if is_instance_valid(candidate) and candidate is BaseButton:
		bind_button(candidate)

static func bind_button(control: BaseButton, _style := "scale") -> void:
	if not is_instance_valid(control) or not control.is_inside_tree() or control.is_queued_for_deletion():
		return
	# Dense pixel grids use their native hover/focus frames. Fractional zoom
	# blurs those pixels and clips the last focused card inside a scroll panel.
	if control.get_meta("pixel_ui", false) or control.get_meta("custom_hover_motion", false): return
	_controller(control)

static func enter(control: Control, delay := 0.0, offset := Vector2(0, 12)) -> void:
	if is_instance_valid(control) and control.is_inside_tree():
		_controller(control)._enter(delay, offset)

static func reveal(control: Control, delay := 0.0) -> void:
	if is_instance_valid(control) and control.is_inside_tree() and not control.is_queued_for_deletion():
		# Animate artwork/paper, while button hit surfaces keep their existing feedback.
		_controller(control)._enter(delay, Vector2.ZERO, not control is BaseButton)

static func stagger(controls: Array) -> void:
	var index := 0
	for control in controls:
		if control is Control and control.visible:
			enter(control, minf(index * 0.045, 0.27))
			index += 1

static func emphasize(control: Control) -> void:
	if is_instance_valid(control) and control.is_inside_tree():
		_controller(control)._emphasize()

static func set_rest_scale(control: Control, resting_scale: Vector2) -> void:
	if is_instance_valid(control) and control.is_inside_tree():
		var behavior := _controller(control)
		behavior.base_scale = resting_scale
		behavior._feedback()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	base_scale = target.scale
	base_color = target.modulate
	base_position = target.position
	target.resized.connect(_pivot)
	target.visibility_changed.connect(_visibility_changed)
	_pivot()
	var settings := get_node_or_null("/root/GameSettings")
	if settings:
		settings.settings_changed.connect(_settings_changed)
	if target is BaseButton:
		last_disabled = target.disabled
		target.draw.connect(_button_redrawn)
		target.mouse_entered.connect(func(): hover = true; _feedback())
		target.mouse_exited.connect(func(): hover = false; _feedback())
		target.focus_entered.connect(_feedback)
		target.focus_exited.connect(_feedback)
		target.button_down.connect(func(): held = true; _feedback())
		target.button_up.connect(func(): held = false; _feedback())

func _reduced() -> bool:
	if not is_inside_tree(): return true
	var settings := get_node_or_null("/root/GameSettings")
	return settings != null and bool(settings.values.get("reduce_motion", false))

func _pivot() -> void:
	target.pivot_offset = target.size * 0.5

func _new_tween() -> Tween:
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)

func _feedback() -> void:
	if not is_inside_tree() or not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion(): return
	if scale_tween and scale_tween.is_valid():
		scale_tween.kill()
	var factor := 1.0
	var pixel_text := target is BaseButton and preload("res://scenes/ui/pixel_style.gd").is_pixel_font(target.get_theme_font("font"))
	if not _reduced() and target is BaseButton and not target.disabled and not pixel_text:
		# Limit movement in screen pixels, so long text buttons remain steady.
		var amount := clampf(5.0 / maxf(target.size.x, 1.0), 0.008, 0.035)
		# Never shrink the clickable bounds on press: edge clicks must still release inside.
		if held: factor += amount * 1.4
		elif hover or target.has_focus(): factor += amount
	if _reduced():
		target.scale = base_scale
		return
	scale_tween = _new_tween()
	scale_tween.tween_property(target, "scale", base_scale * factor, 0.08 if held else 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _button_redrawn() -> void:
	# BaseButton redraws when disabled changes; avoid polling every frame.
	if last_disabled == target.disabled: return
	last_disabled = target.disabled
	if last_disabled:
		held = false
		if scale_tween and scale_tween.is_valid(): scale_tween.kill()
		target.scale = base_scale
	else:
		_feedback()

func _enter(delay: float, offset: Vector2, zoom := false) -> void:
	_finish_entry()
	base_position = target.position
	base_color = target.modulate
	if _reduced(): return
	moving_entry = offset != Vector2.ZERO and not target.get_parent() is Container
	scaling_entry = zoom
	if scaling_entry:
		if scale_tween and scale_tween.is_valid(): scale_tween.kill()
		_pivot()
		target.scale = base_scale * 1.025
	target.modulate.a = 0.0
	if moving_entry: target.position = base_position + offset
	entry_tween = _new_tween()
	if delay > 0.0: entry_tween.tween_interval(delay)
	entry_tween.tween_property(target, "modulate:a", base_color.a, 0.22)
	if moving_entry:
		entry_tween.parallel().tween_property(target, "position", base_position, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if scaling_entry:
		entry_tween.parallel().tween_property(target, "scale", base_scale, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	entry_tween.tween_callback(func(): moving_entry = false; scaling_entry = false)

func _emphasize() -> void:
	_finish_entry()
	if _reduced():
		target.scale = base_scale
		return
	if scale_tween and scale_tween.is_valid(): scale_tween.kill()
	_pivot()
	scale_tween = _new_tween()
	scale_tween.tween_property(target, "scale", base_scale * 1.035, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	scale_tween.tween_property(target, "scale", base_scale, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _finish_entry() -> void:
	if entry_tween and entry_tween.is_valid():
		entry_tween.kill()
		target.modulate.a = base_color.a
		if moving_entry: target.position = base_position
		if scaling_entry: target.scale = base_scale
	moving_entry = false
	scaling_entry = false

func _settings_changed() -> void:
	if _reduced():
		_finish_entry()
		if scale_tween and scale_tween.is_valid(): scale_tween.kill()
		target.scale = base_scale

func _visibility_changed() -> void:
	if not target.is_visible_in_tree():
		hover = false
		held = false
		_finish_entry()
		if scale_tween and scale_tween.is_valid(): scale_tween.kill()
		target.scale = base_scale
