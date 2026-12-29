extends Node2D
## A stationary, short pixel highlight. It never changes the animal's pose,
## transform or material, so a cascade can replace silver with gold safely.

const DURATION := 0.18
const SILVER := Color("e7f4ff")
const GOLD := Color("ffd46b")
const SHADER := preload("res://custom_nodes/unit_upgrade_flash.gdshader")

var source: AnimatedSprite2D
var flash_color := SILVER
var duration := DURATION
var reduced_motion := false
var silhouette: Sprite2D
var started_msec := 0
var _strength := 1.0

func setup(sprite: AnimatedSprite2D, tier: int, reduced: bool) -> void:
	source = sprite
	flash_color = GOLD if tier >= 3 else SILVER
	reduced_motion = reduced
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 4
	started_msec = Time.get_ticks_msec()
	silhouette = Sprite2D.new()
	silhouette.centered = source.centered
	silhouette.offset = source.offset
	var tint := ShaderMaterial.new()
	tint.shader = SHADER
	tint.set_shader_parameter("flash_color", flash_color)
	silhouette.material = tint
	add_child(silhouette)
	_sync_sprite()
	_update_strength()

func _process(_delta: float) -> void:
	if not is_instance_valid(source) or source.is_queued_for_deletion():
		queue_free()
		return
	var elapsed := float(Time.get_ticks_msec() - started_msec) / 1000.0
	if elapsed >= duration:
		queue_free()
		return
	_strength = 1.0 - elapsed / duration
	_sync_sprite()
	_update_strength()

func _sync_sprite() -> void:
	if not is_instance_valid(source) or not source.sprite_frames or not source.sprite_frames.has_animation(source.animation):
		return
	position = get_parent().to_local(source.global_position)
	silhouette.scale = source.scale
	silhouette.offset = source.offset
	silhouette.centered = source.centered
	silhouette.texture = source.sprite_frames.get_frame_texture(source.animation, source.frame)
	silhouette.flip_h = source.flip_h
	silhouette.flip_v = source.flip_v

func _update_strength() -> void:
	# Reduce-motion retains the color cue with a subdued fade, without sparks.
	silhouette.modulate.a = _strength * (0.20 if reduced_motion else 0.72)
	queue_redraw()

func _draw() -> void:
	if reduced_motion:
		return
	var ink := Color(flash_color, _strength)
	# Small static square-ended highlights, on the same pixel grid as the art.
	for at: Vector2 in [Vector2(-20,-18),Vector2(20,-20),Vector2(-18,18),Vector2(20,16)]:
		draw_rect(Rect2(at-Vector2(3,1),Vector2(6,2)),ink)
		draw_rect(Rect2(at-Vector2(1,3),Vector2(2,6)),ink)
