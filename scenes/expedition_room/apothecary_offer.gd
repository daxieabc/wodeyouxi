extends Button
## Stationary click targets for bottles and their shelf lettering.
const Art := preload("res://scenes/expedition_room/apothecary_shelf_art.gd")
const Service := preload("res://custom_nodes/apothecary_service.gd")
const ForestStyle := preload("res://scenes/expedition_room/forest_tavern_style.gd")
const ShopDisplay := preload("res://scenes/expedition_room/forest_shop_display.gd")
const STAND_TINTS := [Color("a49487"), Color("b6a18d"), Color("87838e")]
const GLASS_LIGHT := [Color("ece7d8"), Color("fff0db"), Color("eee2f2")]
var chapter := 0
var offer: Dictionary = {}
var purchase_error := ""
var content: Control
var bottle: TextureRect
var plaque: Control

func _init() -> void: set_meta("custom_hover_motion",true)

func _ready() -> void:
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	tooltip_text = ""
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	disabled = not purchase_error.is_empty()
	content = Control.new()
	content.name = "Display"
	content.size = size
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	var sold := bool(offer.get("sold",false))
	accessibility_name = str(offer.name)
	var details := "" if sold else Service.summary(offer)
	var summary := GameLocale.text(details.get_slice("\n", 0))
	var recovery := Service.morale_recovery(offer)
	if not sold and recovery > 0:
		summary = GameLocale.format("恢复%d格士气", [recovery])
		if PlayerStats.hp >= PlayerStats.max_hp:
			summary = GameLocale.format("恢复%d格 · 已满", [recovery])
		details = summary + "\n" + GameLocale.text(details.get_slice("\n", 1))
	var bounds := ShopDisplay.sign_bounds(size, summary, true)
	var deck := ShopDisplay.platform(content, bounds, size.y, 137.0, STAND_TINTS[Art.chapter(chapter)])
	if not sold:
		var sprite := Art.bottle(int(offer.get("art",0)))
		var extent := 76.0
		var bottle_rect := Rect2((size.x - extent) * 0.5, deck - extent, extent, extent)
		_image("BottleShadow", Art.contact_shadow(), Rect2(size.x * 0.5 - 34, deck - 3, 72, 14))
		bottle = _image("PotionBottle",sprite,bottle_rect)
		bottle.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_build_sign(sold, bounds, details, summary)
	if disabled: mouse_default_cursor_shape = Control.CURSOR_ARROW
	mouse_entered.connect(_feedback)
	mouse_exited.connect(_feedback)
	focus_entered.connect(_feedback)
	focus_exited.connect(_feedback)
	_feedback.call_deferred()

func _build_sign(sold: bool, bounds: Rect2, details: String, summary: String) -> void:
	var recovery := Service.morale_recovery(offer)
	var tier := recovery - 1 if recovery > 0 else 2
	plaque = ShopDisplay.nameplate(content, bounds, tier)
	if sold:
		ForestStyle.caption(plaque, "已售罄", Rect2(6, 4, plaque.size.x - 12, plaque.size.y - 13), 20, ShopDisplay.MUTED_INK).name = "SoldOut"
		return
	ShopDisplay.offer_text(plaque, str(offer.name), int(offer.price), summary, true, disabled)
	if disabled:
		tooltip_text = purchase_error
		details += "\n" + purchase_error
	accessibility_description = GameLocale.text(details)

func _image(node_name: String, texture: Texture2D, rect: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.name = node_name
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_SCALE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = texture
	image.material = preload("res://assets/shaders/expedition_icon.tres")
	content.add_child(image)
	image.position = rect.position
	image.size = rect.size
	if node_name == "PotionBottle": image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return image

func _feedback() -> void:
	var active := not disabled and (is_hovered() or has_focus())
	if is_instance_valid(bottle):
		var light: Color = GLASS_LIGHT[Art.chapter(chapter)]
		if disabled: light *= Color(0.71, 0.71, 0.71)
		bottle.modulate = light * Color(1.10, 1.08, 1.04) if active else light
	plaque.modulate = ShopDisplay.HOVER_TINT if active else Color.WHITE
