extends RefCounted
## Shared chapter-aware pixel artwork for battle controls and empty slots.
const KEYS := ["forest", "desert", "graveyard"]
static var _textures: Dictionary = {}

static func texture(chapter: int, part: String) -> AtlasTexture:
	var pixel_style := preload("res://scenes/ui/pixel_style.gd")
	var index := clampi(chapter,0,2)
	if part == "stone":
		return pixel_style.atlas("res://assets/tileset/%s_set.png" % KEYS[index], Rect2(128, 384, 64, 64))
	if part == "plinth":
		return pixel_style.atlas("res://assets/ui/camp_board/%s/plinth.png" % KEYS[index])
	var kind := "dark" if part == "blue_button" else "primary" if part == "button" else "panel"
	return pixel_style.texture(index,Vector2(256,96) if part in ["button","blue_button","card"] else Vector2(384,384),kind)

static func style(chapter: int, part := "card", edge := 12.0, tint := Color.WHITE) -> StyleBoxTexture:
	var result := StyleBoxTexture.new()
	result.texture = texture(chapter,part)
	result.set_texture_margin_all(0)
	result.set_expand_margin_all(0)
	# Buttons use complete horizontal artwork. Resizable panels use draw().
	result.modulate_color = tint
	result.set_content_margin_all(edge)
	return result

static func draw(canvas: CanvasItem, chapter: int, part: String, rect: Rect2, edge := 12.0, tint := Color.WHITE) -> void:
	var source := texture(chapter,part)
	var cut := 76.0 if part == "panel" else 32.0
	var s := source.get_size()
	cut = minf(cut,minf(s.x,s.y)*0.24)
	var e := minf(edge,minf(rect.size.x,rect.size.y)*0.40)
	var sx := [0.0,cut,s.x-cut,s.x]
	var sy := [0.0,cut,s.y-cut,s.y]
	var dx := [rect.position.x,rect.position.x+e,rect.end.x-e,rect.end.x]
	var dy := [rect.position.y,rect.position.y+e,rect.end.y-e,rect.end.y]
	for y in 3:
		for x in 3:
			var target := Rect2(dx[x],dy[y],dx[x+1]-dx[x],dy[y+1]-dy[y])
			var region := Rect2(sx[x],sy[y],sx[x+1]-sx[x],sy[y+1]-sy[y])
			if x == 1 and y == 1 and target.size.x > target.size.y*3.5:
				# Keep fibers isotropic on the very wide HUD rail. Repeating small
				# source patches avoids stretching square paper grain into stripes.
				var pitch := 160.0
				var scale := minf(region.size.x,region.size.y)/pitch
				var left := target.position.x
				while left < target.end.x:
					var width := minf(pitch,target.end.x-left)
					canvas.draw_texture_rect_region(source,Rect2(left,target.position.y,width,target.size.y),Rect2(region.position,Vector2(width,target.size.y)*scale),tint)
					left += width
			else:
				canvas.draw_texture_rect_region(source,target,region,tint)

static func button(button_node: Button, chapter: int, part := "blue_button", light_text := true) -> void:
	for state in ["normal","hover","pressed","disabled"]:
		var skin := style(chapter,part,0)
		# This horizontal asset scales as a whole; its painted rim is only a few
		# screen pixels, leaving the original button's content area unchanged.
		skin.set_texture_margin_all(0)
		skin.modulate_color = Color(1.08,1.08,1.06) if state == "hover" else (Color(.84,.85,.85) if state in ["pressed","disabled"] else Color.WHITE)
		button_node.add_theme_stylebox_override(state,skin)
	var ink := Color("f4eee0") if light_text else Color("414940")
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button_node.add_theme_color_override(state,ink)
	button_node.add_theme_color_override("font_disabled_color",Color(ink,0.58))
	button_node.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
