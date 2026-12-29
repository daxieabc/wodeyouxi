extends Button
## A dedicated drop target and mouse-only, two-step alternative. Both use
## BattleControls' transaction so storage failures leave the piece in place.
const TUTORIAL := preload("res://custom_nodes/battle_tutorial_rules.gd")
const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const FLAG := [
	"  o          ",
	"  ||aaa      ",
	"  ||yyyyya   ",
	"  ||yywwyyya ",
	"  ||aaayyyya ",
	"  ||   aaa   ",
	"  ||         ",
	"  ||    ww   ",
	"  ||  wwwww  ",
	"  ||    ww   ",
	" oooo        ",
]
var arena: Arena
var controls
var selecting := false
var pending: Unit
var _tier := 0
var _value := 0
var _caption: Label
var _flag: Texture2D
var _hot := false
var _last_drag: Unit
var _last_over := false

func setup(owner_arena: Arena) -> void:
	arena = owner_arena
	controls = arena.get_node("UI/BattleControls")
	focus_mode = Control.FOCUS_NONE
	set_meta("pixel_ui", true)
	set_meta("custom_hover_motion", true)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var img := Image.create(13, 11, false, Image.FORMAT_RGBA8)
	var colors := {"o": Color("d69f62"), "|": Color("e0c199"), "y": Color("f8be59"), "a": Color("ca7545"), "w": Color("fff2ca")}
	for y in FLAG.size():
		for x in FLAG[y].length():
			var c: String = FLAG[y][x]
			if colors.has(c): img.set_pixel(x, y, colors[c])
	img.resize(26, 22, Image.INTERPOLATE_NEAREST)
	_flag = ImageTexture.create_from_image(img)
	add_theme_font_override("font", PIXELS.font())
	add_theme_font_size_override("font_size", 16)
	add_theme_constant_override("h_separation", 8)
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var surface := StyleBoxFlat.new()
		var hot: bool = state in ["hover", "pressed", "hover_pressed"]
		surface.bg_color = Color("674431") if hot else Color("34495e")
		if state == "disabled": surface.bg_color = Color("394655")
		surface.set_border_width_all(2)
		surface.border_width_bottom = 4
		surface.border_color = Color("e8ab58") if hot else Color("19283d")
		surface.set_corner_radius_all(4)
		surface.anti_aliasing = false
		surface.set_content_margin_all(6)
		surface.shadow_size = 0
		add_theme_stylebox_override(state, surface)
		add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, Color("b1bcc3") if state == "disabled" else Color("fff0c8"))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_caption = Label.new()
	_caption.name = "PartnerQuote"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", PIXELS.font())
	_caption.add_theme_font_size_override("font_size", 16)
	_caption.add_theme_color_override("font_color", Color("ffedbf"))
	var tag := StyleBoxFlat.new()
	tag.bg_color = Color("213449")
	tag.border_color = Color("e9b96f")
	tag.set_border_width_all(1)
	tag.set_content_margin_all(5)
	_caption.add_theme_stylebox_override("normal", tag)
	_caption.hide()
	add_child(_caption)
	pressed.connect(_activate)
	arena.unit_spawner.game_state.changed.connect(_reset)
	arena.visibility_changed.connect(_reset)
	get_window().focus_exited.connect(_reset)
	GameLocale.language_changed.connect(_reset.unbind(1))
	resized.connect(_refresh)
	_reset()

func _available() -> bool:
	return is_instance_valid(arena) and arena.is_visible_in_tree() and not arena.battle_reward.visible \
		and not arena.get_meta("event_reward_review", false) and not ItemHandler.preparation_locked() \
		and (not is_instance_valid(arena.evolution_panel) or not arena.evolution_panel.visible) \
		and TUTORIAL.allows("sell", "turtle")

func _reset() -> void:
	selecting = false
	pending = null
	_tier = 0
	_last_drag = null
	_last_over = false
	_refresh()

func _refresh() -> void:
	if not is_instance_valid(_caption): return
	disabled = not _available()
	var showing := pending if is_instance_valid(pending) else _last_drag
	var confirm := is_instance_valid(pending)
	var preview := is_instance_valid(showing) and not disabled
	var label := GameLocale.text("送别伙伴")
	if preview:
		var amount := showing.stats.get_gold_value()
		label = GameLocale.format("送别 · +%d金", [amount])
		if confirm: label = GameLocale.format("确认 · +%d金", [amount])
		_caption.text = "★".repeat(showing.stats.tier) + " " + GameLocale.text(showing.stats.name)
		_caption.size = Vector2(maxf(size.x, _caption.get_combined_minimum_size().x), 29)
		_caption.position = Vector2(0, -_caption.size.y - 3)
	elif selecting: label = GameLocale.text("选择伙伴")
	_caption.visible = preview
	text = label
	tooltip_text = GameLocale.text("右键或点击空白处取消。" if selecting or confirm else "拖入伙伴，或点击后选择。送别可获得金币，装备退回装备席。")
	_hot = selecting or confirm or _last_over
	icon = _flag if not preview and PIXELS.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 50 <= size.x else null
	queue_redraw()

func _draw() -> void:
	if size.x < 20: return
	var shine := Color("eab567") if _hot or is_hovered() else Color("72889b")
	draw_rect(Rect2(5, 2, size.x - 10, 2), shine)
	if _hot and not disabled: draw_rect(Rect2(5, size.y - 5, size.x - 10, 2), Color("eda749"))

func _process(_delta: float) -> void:
	if not is_visible_in_tree(): return
	if disabled != (not _available()): _reset()
	if disabled: return
	if _tier > 0 and (not is_instance_valid(pending) or not controls._valid_unit(pending) or pending.stats.tier != _tier or pending.stats.get_gold_value() != _value):
		_reset()
		return
	var dragged := get_tree().get_first_node_in_group("dragging") as Unit
	if is_instance_valid(dragged) and not controls._sale_error(dragged).is_empty(): dragged = null
	var over := is_instance_valid(dragged) and accepts_drop(dragged.drag_and_drop.pointer_position())
	if dragged != _last_drag or over != _last_over:
		_last_drag = dragged
		_last_over = over
		_refresh()

func _input(event: InputEvent) -> void:
	if not selecting and not is_instance_valid(pending): return
	if not _available() or not is_visible_in_tree():
		_reset()
		return
	if event.is_action_pressed("pause") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		_reset()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return
	if _contains(event.position): return
	get_viewport().set_input_as_handled()
	var partner: Unit = controls._hovered_unit(event.position)
	if is_instance_valid(partner):
		_select(partner)
	else:
		_reset()

func _select(unit: Unit) -> void:
	var error: String = controls._sale_error(unit)
	if not error.is_empty():
		controls._notice(error)
		_reset()
		return
	selecting = false
	pending = unit
	_tier = unit.stats.tier
	_value = unit.stats.get_gold_value()
	_refresh()

func _activate() -> void:
	if not _available() or get_tree().get_first_node_in_group("dragging"): return
	if is_instance_valid(pending):
		var unit := pending
		var valid: bool = controls._valid_unit(unit) and unit.stats.tier == _tier and unit.stats.get_gold_value() == _value
		_reset()
		if valid:
			controls._sell(unit)
	else:
		selecting = not selecting
		_refresh()

func _contains(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(get_global_transform_with_canvas().affine_inverse() * point)

func accepts_drop(point: Vector2) -> bool:
	return is_visible_in_tree() and _available() and _contains(point)

func request_farewell(unit: Unit) -> bool:
	# Drag, detail view and hotkey must all protect a three-star partner.
	_reset()
	if not _available() or not is_instance_valid(unit): return false
	if unit.stats.tier == 3:
		_select(unit)
		return is_instance_valid(pending)
	return controls._sell(unit)
