extends Control
## Live deployment count on the chapter's population sign.
const ART := preload("res://scenes/arena/camp_board_art.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
var count_label: Label
var used := 0
var capacity := 1
var chapter_index := 0
var _flash := 0.0
var _initialized := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_PASS
	count_label = _label(Vector2(32, 22), Vector2(106, 26), 22, Color.WHITE)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	set_process(false)

func _label(at: Vector2, dimensions: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = at
	label.size = dimensions
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	add_child(label)
	preload("res://scenes/ui/localized_layout.gd").bind(label,dimensions,font_size)
	return label

func present(occupied: int, limit: int) -> void:
	if _initialized and occupied != used and not GameSettings.values.get("reduce_motion",false): _flash = 0.35
	used = occupied
	capacity = maxi(1,limit)
	count_label.text = "%d / %d" % [used, capacity]
	count_label.add_theme_color_override("font_color",_accent())
	count_label.add_theme_constant_override("outline_size",0)
	if used > capacity: tooltip_text = GameLocale.format("撤回 %d 名伙伴后可开战。",[used-capacity])
	elif used == capacity:
		if preload("res://custom_nodes/blessing_population.gd").available():
			tooltip_text = GameLocale.text("编队已满员；可在商店花80金币扩充1人口。")
		elif PlayerStats.is_max_level():
			tooltip_text = GameLocale.text("已达人口上限。")
		else:
			tooltip_text = GameLocale.text("编队已满员；升级领队可提高上限。")
	else: tooltip_text = GameLocale.format("还可上阵 %d 名伙伴。",[capacity-used])
	_initialized = true
	set_process(_flash > 0)
	queue_redraw()

func _accent() -> Color:
	if used > capacity: return Color("a44336")
	if chapter_index == 2: return GRAVEYARD.INK
	if used < capacity: return Color("856128")
	return Color("655038") if chapter_index == 1 else Color("3e543e")

func apply_chapter(chapter: int) -> void:
	chapter_index = chapter
	if is_instance_valid(count_label): present(used,capacity)

func _process(delta: float) -> void:
	_flash = maxf(0,_flash-delta/maxf(Engine.time_scale,0.01))
	if GameSettings.values.get("reduce_motion",false): _flash = 0
	queue_redraw()
	if _flash == 0: set_process(false)

func _draw() -> void:
	if chapter_index == 1:
		DESERT.draw_banner(self)
	elif chapter_index == 2:
		GRAVEYARD.draw_banner(self)
	else:
		ART.draw_prop(self, chapter_index, "banner", Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.94 if used == capacity else 1.0))
	if _flash > 0:
		draw_line(Vector2(67, 55), Vector2(103, 55), Color(_accent(), _flash / 0.35), 1)

func _make_custom_tooltip(for_text: String) -> Object:
	var card := preload("res://scenes/ui/compact_info_chip.gd").hover_card(GameLocale.text("出战编队"),for_text)
	card.ready.connect(func():
		if card.get_parent() is PopupPanel: card.get_parent().add_theme_stylebox_override("panel",StyleBoxEmpty.new()), CONNECT_ONE_SHOT)
	return card
