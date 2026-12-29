extends Control
## Read-only view of the material picker. A missing ingredient is free here.
## The fee on the right is the later tavern transaction.
const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const FORGE := preload("res://custom_nodes/equipment_forge.gd")
const FIT := preload("res://scenes/ui/localized_layout.gd")
const INK := Color("343d43")
const SAGE := Color("436753")
const OCHRE := Color("88532f")
var active_button: Button

func _ready() -> void:
	name = "RecipePreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func reset() -> void:
	hide()
	active_button = null
	for child in get_children():
		remove_child(child)
		child.queue_free()

func present(button: Button) -> void:
	if active_button == button: return
	reset()
	active_button = button
	var rows: Array = button.option.recipes
	size = Vector2(370, 26 + rows.size() * 30)
	_text("可选材料", Rect2(0,0,142,24), SAGE)
	_text("合成装备", Rect2(169,0,122,24), INK)
	_text("酒馆工费", Rect2(296,0,74,24), OCHRE)
	for i in rows.size():
		var y := 26 + i * 30
		_item(rows[i].received, 0, y, 142, SAGE)
		_text("→", Rect2(145,y,22,26), OCHRE)
		_item(rows[i].result, 169, y, 125, INK)
		var fee := FORGE.effective_fee(FORGE.recipe_for_result(rows[i].result))
		_text(GameLocale.format("%d 金币", [fee]), Rect2(296,y,74,26), OCHRE)
	show()

func _item(id: String, x: int, y: int, width: int, color: Color) -> void:
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(x, y+1)
	icon.size = Vector2(24,24)
	icon.texture = GEAR.create(id, true).sprite_texture
	icon.material = preload("res://assets/shaders/expedition_icon.tres")
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	_text(GEAR.CATALOG[id].name, Rect2(x+27,y,width-27,26), color)

func _text(caption: String, bounds: Rect2, color: Color) -> void:
	var label := Label.new()
	label.text = caption
	label.position = bounds.position
	label.size = bounds.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color",color)
	label.add_theme_font_size_override("font_size",16)
	add_child(label)
	FIT.bind(label,bounds.size,16)
