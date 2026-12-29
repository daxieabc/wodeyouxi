extends CanvasLayer

const DETAILED_TOOLTIP = preload("res://scenes/tooltips/detailed_tooltip.tscn")
const UNIT_TOOLTIP = preload("res://scenes/tooltips/unit_tooltip.tscn")

@onready var popup: GamePopup = %Popup
@onready var popup_2: GamePopup = %Popup2
@onready var timer: Timer = $Timer
var equipment_hover: CanvasLayer
var status_toast: CanvasLayer

func hide_status_toast() -> void:
	if not is_instance_valid(status_toast): return
	status_toast.hide()
	status_toast.queue_free()
	status_toast = null

func show_status_toast(message: String, time: float = 1.8, wallet: Control = null, top := 44, above_wallet := false) -> void:
	# Informational income never occupies the interactive detail popup, hides a
	# tutorial, or lets an old notification timer close a newly opened inspector.
	hide_status_toast()
	status_toast = CanvasLayer.new()
	status_toast.name = "StatusToast"
	status_toast.layer = 11
	status_toast.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(status_toast)
	var panel := PanelContainer.new()
	panel.name = "Message"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme = MapArt.paper_theme()
	var paper := preload("res://scenes/arena/sidebar_style.gd").style(Color("f2ecd8"), Color("72907d"), 8)
	paper.set_content_margin_all(4 if wallet else 10)
	panel.add_theme_stylebox_override("panel", paper)
	status_toast.add_child(panel)
	var label := Label.new()
	label.text = message
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16 if wallet else 18)
	label.add_theme_color_override("font_color", Color("385947"))
	panel.add_child(label)
	var place := func():
		var view := panel.get_viewport_rect().size
		if is_instance_valid(wallet):
			if above_wallet:
				# The hall wallet rotates and scales with the painted sign.
				var corner := wallet.get_global_transform_with_canvas() * Vector2(wallet.size.x, 0)
				panel.position = (corner - panel.size - Vector2(0, 18)).floor().max(Vector2(4, 4))
				return
			# The shop can still be opening. Use the gap below the menu row,
			# never the top enemy row or the central journey banner.
			panel.position = Vector2(view.x - panel.size.x - 12, top)
		else:
			panel.position = Vector2((view.x - panel.size.x) * 0.5, 86)
	if wallet: wallet.tree_exiting.connect(status_toast.queue_free, CONNECT_ONE_SHOT)
	panel.resized.connect(place)
	var viewport := panel.get_viewport()
	viewport.size_changed.connect(place)
	status_toast.tree_exiting.connect(func(): viewport.size_changed.disconnect(place))
	place.call()
	var expiry := Timer.new()
	expiry.one_shot = true
	expiry.ignore_time_scale = true
	status_toast.add_child(expiry)
	expiry.timeout.connect(status_toast.queue_free)
	expiry.start(maxf(0.05, time))

func show_equipment(source: CanvasItem, item: Item, anchor: Rect2) -> void:
	if not is_instance_valid(equipment_hover):
		equipment_hover = preload("res://scenes/item_ui/equipment_hover.gd").new()
		add_child(equipment_hover)
	equipment_hover.request_show(source,item,anchor)

func hide_equipment(origin: CanvasItem = null) -> void:
	if is_instance_valid(equipment_hover) and (origin == null or equipment_hover.source == origin):
		equipment_hover.dismiss()

func begin_equipment_drag(handler: ItemHandler, item: Item, center: Vector2) -> bool:
	var proxy := preload("res://scenes/item_ui/equipment_drag.gd").new()
	add_child(proxy)
	if not proxy.begin(handler,item,center):
		proxy.queue_free()
		return false
	hide_equipment()
	popup_2.hide_popup()
	popup.hide_popup()
	return true

func show_timed_popup(message: String, time: float) -> void:
	var label := Label.new()
	label.text = message
	await popup.show_popup(label, Vector2i.ZERO)
	TooltipHandler.popup.center()
	timer.wait_time = time
	timer.start()
	popup.hidden.connect(func(): timer.stop(), CONNECT_ONE_SHOT)
	timer.timeout.connect(func(): popup.hide_popup(), CONNECT_ONE_SHOT)
