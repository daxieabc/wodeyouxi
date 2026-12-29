extends RefCounted
## A compact snapshot of the live debuffs that tint a combat sprite.
const SHADER := preload("res://assets/shaders/paper_star_contrast.gdshader")
const ARMOR := 1
const MAGIC := 2
const WITHER := 4
const ALL := ARMOR | MAGIC | WITHER
const STATS := {"armor_reduction": ARMOR, "magic_resist_reduction": MAGIC, "healing_reduction": WITHER}
const SLOTS := ["armor_break", "magic_break", "healing_reduction"]
const ART := ["armor_break_sign", "magic_break_sign", "wither_feather_sign"]
const OWN_MATERIAL := &"body_status_material"
const ORIGINAL := &"body_status_previous_material"
const ART_FRAME := &"body_status_frame"
static var _painted_pixels: Dictionary = {}


static func snapshot(unit: Node) -> int:
	if unit.is_dying or unit.combat_finished or not unit.effects:
		return 0
	var effects: Node = unit.effects
	if effects.debuffs.is_empty():
		return 0
	var mask := 0
	for row: Dictionary in effects.debuffs.values():
		if float(row.get("time", 0.0)) > 0.0:
			mask |= _for_values(row["values"])
	return mask


static func _for_values(values: Dictionary) -> int:
	var mask := 0
	for stat: String in STATS:
		if float(values.get(stat, 0.0)) > 0.0:
			mask |= int(STATS[stat])
	return mask


static func painted_pixels(texture: Texture2D) -> Rect2:
	if not _painted_pixels.has(texture):
		_painted_pixels[texture] = Rect2(texture.get_image().get_used_rect())
	return _painted_pixels[texture]


static func apply(sprite: CanvasItem, mask: int, texture: Texture2D) -> void:
	var ink := sprite.material as ShaderMaterial
	if mask == 0 or not texture:
		clear(sprite)
		return

	if not ink or ink.shader != SHADER:
		sprite.set_meta(ORIGINAL, sprite.material)
		ink = ShaderMaterial.new()
		ink.shader = SHADER
		ink.set_shader_parameter("star_edge_enabled", false)
		sprite.set_meta(OWN_MATERIAL, ink)
		sprite.material = ink
	if ink.get_shader_parameter("body_status_mask") != mask:
		ink.set_shader_parameter("body_status_mask", mask)
	if not ink.has_meta(ART_FRAME) or ink.get_meta(ART_FRAME) != texture:
		ink.set_meta(ART_FRAME, texture)
		ink.set_shader_parameter("body_status_rect", _painted_uv(texture))


static func clear(sprite: CanvasItem) -> void:
	if sprite.has_meta(OWN_MATERIAL):
		if sprite.material == sprite.get_meta(OWN_MATERIAL):
			sprite.material = sprite.get_meta(ORIGINAL, null) if sprite.has_meta(ORIGINAL) else null
		sprite.remove_meta(OWN_MATERIAL)
		sprite.remove_meta(ORIGINAL)
	var ink := sprite.material as ShaderMaterial
	if ink and ink.shader == SHADER and ink.get_shader_parameter("body_status_mask") != 0:
		ink.set_shader_parameter("body_status_mask", 0)
		ink.remove_meta(ART_FRAME)


static func _painted_uv(texture: Texture2D) -> Vector4:
	var pixels := painted_pixels(texture)
	var sheet_size := texture.get_size()
	if texture is AtlasTexture and texture.atlas:
		pixels.position += texture.region.position
		sheet_size = texture.atlas.get_size()
	var at := pixels.position / sheet_size
	var span := pixels.size.max(Vector2.ONE) / sheet_size
	return Vector4(at.x, at.y, span.x, span.y)
