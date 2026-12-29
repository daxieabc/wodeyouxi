extends RefCounted
## Stone artwork for the forest battle HUD.

const SHADOW := Color("374238")
const SIDE := Color("60695e")
const FACET := Color("828d80")
const FACE := Color("9ca598")
const LIGHT := Color("b2b9a8")
const MOSS := Color("748054")
const PALETTE_SHADER := preload("res://scenes/arena/forest_stone_palette.gdshader")
static var _material: ShaderMaterial


static func draw_profile_backing(panel: Control) -> void:
	var right := panel.size.x
	panel.draw_colored_polygon(PackedVector2Array([
		Vector2(1, 18), Vector2(13, 6), Vector2(right - 21, 6), Vector2(right - 9, 10),
		Vector2(right - 1, 20), Vector2(right - 1, 43), Vector2(right - 12, 53),
		Vector2(13, 55), Vector2(1, 45),
	]), Color("707a70e9"))
	panel.draw_colored_polygon(PackedVector2Array([
		Vector2(4, 17), Vector2(15, 8), Vector2(right - 23, 8), Vector2(right - 11, 12),
		Vector2(right - 3, 21), Vector2(right - 3, 38), Vector2(right - 13, 47),
		Vector2(13, 49), Vector2(4, 42),
	]), Color("c7cec3e0"))
	panel.draw_polyline(PackedVector2Array([
		Vector2(68, 9), Vector2(right - 23, 9), Vector2(right - 12, 13), Vector2(right - 5, 21),
	]), Color("e3e8decb"), 2)
	panel.draw_line(Vector2(66, 50), Vector2(right - 15, 48), Color("939e91bf"), 2)
	for moss: Rect2 in [Rect2(73, 11, 5, 2), Rect2(82, 13, 4, 1),
		Rect2(right - 16, 43, 7, 2), Rect2(right - 11, 40, 3, 3)]:
		panel.draw_rect(moss, Color("a9b29fc2"))
	_draw_profile_engraving(panel, right)


static func _draw_profile_engraving(panel: Control, right: float) -> void:
	# Low-relief sprigs follow the lower rim, below the centers of the blessing icons.
	var cuts: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(72, 45), Vector2(81, 42), Vector2(92, 42), Vector2(104, 44),
			Vector2(116, 44), Vector2(128, 41), Vector2(143, 40)]),
		PackedVector2Array([Vector2(91, 42), Vector2(87, 39), Vector2(81, 38), Vector2(83, 41), Vector2(91, 42)]),
		PackedVector2Array([Vector2(112, 44), Vector2(119, 39), Vector2(127, 38), Vector2(123, 42), Vector2(112, 44)]),
		PackedVector2Array([Vector2(133, 41), Vector2(130, 37), Vector2(123, 36), Vector2(127, 40), Vector2(133, 41)]),
		PackedVector2Array([Vector2(right - 94, 44), Vector2(right - 83, 41), Vector2(right - 70, 41),
			Vector2(right - 59, 43), Vector2(right - 44, 43), Vector2(right - 34, 40), Vector2(right - 23, 38)]),
		PackedVector2Array([Vector2(right - 75, 41), Vector2(right - 80, 37), Vector2(right - 88, 36),
			Vector2(right - 83, 40), Vector2(right - 75, 41)]),
		PackedVector2Array([Vector2(right - 52, 43), Vector2(right - 46, 38), Vector2(right - 38, 37),
			Vector2(right - 41, 41), Vector2(right - 52, 43)]),
		PackedVector2Array([Vector2(right - 31, 40), Vector2(right - 29, 35), Vector2(right - 22, 33),
			Vector2(right - 24, 37), Vector2(right - 31, 40)]),
		PackedVector2Array([Vector2(157, 11), Vector2(164, 13), Vector2(168, 13), Vector2(173, 15), Vector2(181, 15)]),
		PackedVector2Array([Vector2(186, 43), Vector2(191, 44), Vector2(198, 44)]),
	]
	for cut in cuts:
		var bevel := cut.duplicate()
		for index in bevel.size():
			bevel[index].y += 1.0
		panel.draw_polyline(bevel, Color("eef1e549"), 1)
		panel.draw_polyline(cut, Color("75817850"), 1)


static func make_strip(textures: Array[Texture2D], step: Vector2, art_limit: Vector2) -> Node2D:
	var strip := Node2D.new()
	strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	strip.material = _stone_material()
	var cell_size := Vector2.ONE * maxf(step.x, step.y)
	var placements: Array[Rect2] = []
	for index in textures.size():
		var source_size := textures[index].get_size()
		var fitted := (source_size * minf(art_limit.x / source_size.x, art_limit.y / source_size.y)).round()
		var inset := ((cell_size - fitted) * 0.5).round()
		placements.append(Rect2(inset + step * index, fitted))
	strip.draw.connect(func():
		for index in textures.size():
			strip.draw_texture_rect(textures[index], placements[index], false))
	return strip


static func _stone_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = PALETTE_SHADER
		_material.set_shader_parameter("shadow", SHADOW)
		_material.set_shader_parameter("side", SIDE)
		_material.set_shader_parameter("facet", FACET)
		_material.set_shader_parameter("face", FACE)
		_material.set_shader_parameter("light", LIGHT)
		_material.set_shader_parameter("moss", MOSS)
	return _material
