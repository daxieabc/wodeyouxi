extends RefCounted
## Authored coordinates stay 1280x720; only layout, never the framebuffer, is fitted.
const DESIGN := Vector2(1280,720)

static func center_fixed_children(host: Node) -> void:
	for child in host.get_children():
		if not child is Control or child.has_meta("native_centered"): continue
		# Full-rect backgrounds/overlays and container layouts already respond to size.
		if child.anchor_left != 0.0 or child.anchor_right != 0.0 or child.anchor_top != 0.0 or child.anchor_bottom != 0.0: continue
		child.set_meta("native_centered",true)
		child.set_anchor(SIDE_LEFT,0.5,true)
		child.set_anchor(SIDE_RIGHT,0.5,true)
		child.set_anchor(SIDE_TOP,0.5,true)
		child.set_anchor(SIDE_BOTTOM,0.5,true)
		child.offset_left -= DESIGN.x/2.0
		child.offset_right -= DESIGN.x/2.0
		child.offset_top -= DESIGN.y/2.0
		child.offset_bottom -= DESIGN.y/2.0

static func cover_rect(view_size: Vector2) -> Rect2:
	var factor := maxf(view_size.x/DESIGN.x, view_size.y/DESIGN.y)
	var dimensions := DESIGN*factor
	return Rect2((view_size-dimensions)*0.5,dimensions)

static func fit_illustration_content(content: Control, view_size: Vector2) -> void:
	# Same transform as the KEEP_ASPECT_COVERED painting beneath the hotspots.
	var rect := cover_rect(view_size)
	content.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	content.size = DESIGN
	content.scale = Vector2.ONE*(rect.size.x/DESIGN.x)
	content.position = rect.position

static func pin_footer(control: Control, view_size: Vector2, design_y: float) -> void:
	control.position.y = design_y + view_size.y-DESIGN.y
