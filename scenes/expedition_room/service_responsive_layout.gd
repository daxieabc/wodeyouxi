extends RefCounted
## Expand form geometry without stretching text or artwork with Control.scale.

static func place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size
	var fitting := control.get_node_or_null("LocalizedLayout")
	if fitting != null:
		fitting.bounds = rect.size
		control.set_meta("localized_text_bounds", rect.size)
		fitting._queue_fit()

static func resize_form(root: Control, design_size: Vector2, live_size: Vector2) -> void:
	root.size = live_size
	_resize_children(root, live_size / design_size)

static func _resize_children(parent: Control, ratio: Vector2) -> void:
	if parent is Container: return
	for child in parent.get_children():
		if not child is Control: continue
		if child.anchor_left == 0 and child.anchor_right == 0 and child.anchor_top == 0 and child.anchor_bottom == 0:
			if not child.has_meta("service_authored_rect"):
				child.set_meta("service_authored_rect", child.get_rect())
			var authored: Rect2 = child.get_meta("service_authored_rect")
			place(child, Rect2(authored.position * ratio, authored.size * ratio))
		_resize_children(child, ratio)
