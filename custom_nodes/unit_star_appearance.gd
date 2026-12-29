extends Node2D
## Shared, cosmetic-only star appearance for both sprites and skinned paper meshes.
const SHADER := preload("res://assets/shaders/paper_star_contrast.gdshader")
const SILVER := Color("e9f3ff")
const GOLD := Color("ffdf83")
var ink := ShaderMaterial.new()
var _target: CanvasItem
var _previous_material: Material
var _tier := 0
var _texture: Texture2D

func _init() -> void:
	name = "StarAppearance"
	ink.shader = SHADER

func sync(source: AnimatedSprite2D, target: CanvasItem, texture: Texture2D, tier: int, reduced: bool) -> void:
	if _target != target:
		_restore_material()
		_target = target
		_previous_material = target.material
		_target.material = ink
	if tier != _tier:
		_tier = tier
		var tint := GOLD if tier >= 3 else SILVER
		ink.set_shader_parameter("edge_color",tint)
		ink.set_shader_parameter("light_strength",.96 if tier >= 3 else .9)
	if _texture != texture:
		_texture = texture
		var region := Rect2(Vector2.ZERO,Vector2.ONE)
		if texture is AtlasTexture and texture.atlas:
			var area: Rect2 = texture.region
			if area.size == Vector2.ZERO: area.size = texture.atlas.get_size()
			region = Rect2(area.position / texture.atlas.get_size(),area.size / texture.atlas.get_size())
		ink.set_shader_parameter("uv_region",Vector4(region.position.x,region.position.y,region.size.x,region.size.y))
	# Width is measured in board pixels, then converted to source texture pixels.
	# Zoomed bestiary views retain the same proportions as the battlefield.
	var zoom := float(source.get_meta("view_zoom",1.0))
	var density := zoom / maxf(source.scale.x,.001)
	ink.set_shader_parameter("edge_width",1.4 * density)
	ink.set_shader_parameter("separator_width",.6 * density)
	ink.set_shader_parameter("motion",0.0 if reduced else 1.0)

func clear() -> void:
	_restore_material()
	hide()
	queue_free()

func _restore_material() -> void:
	if is_instance_valid(_target) and _target.material == ink:
		_target.material = _previous_material
	_target = null
	_previous_material = null
