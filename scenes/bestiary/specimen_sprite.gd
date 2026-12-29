extends UnitSprite
## Preview the same current textures as combat; copy definitions before looping.
const SHEET_DIRECTIONS := ["down", "down_right", "right", "up_right", "up", "up_left", "left", "down_left"]
var standing_attacks: Array[StringName] = []

func set_preview_zoom(zoom: float) -> void:
	set_meta("view_zoom", zoom)
	# Leave subsequent frame updates (including lift and pixel alignment) to UnitSprite.
	_refresh_visual_geometry()

func configure_preview(stats: UnitStats, animal: bool) -> void:
	super.configure(stats)
	if _pixel_material:
		_pixel_material.set_shader_parameter(&"guide_detail", animal and stats.tier > 1 and get_meta("hero_preview", false))
	standing_attacks.clear()
	if not animal: return
	# Share textures, but copy animation definitions before changing loop/timing.
	sprite_frames = sprite_frames.duplicate() as SpriteFrames
	for direction: String in SHEET_DIRECTIONS:
		var clip := StringName("attack_" + direction)
		if not _has_current_attack(clip):
			_replace_clip(clip, [_standing_texture(direction)], 1.0)
			standing_attacks.append(StringName(direction))
		else:
			# Repeat a complete strike with a short rest, without changing battle playback.
			var last := sprite_frames.get_frame_count(clip) - 1
			var duration := sprite_frames.get_frame_duration(clip, last)
			var texture := sprite_frames.get_frame_texture(clip, last)
			sprite_frames.set_frame(clip, last, texture, duration + sprite_frames.get_animation_speed(clip) * 0.6)
			sprite_frames.set_animation_loop(clip, true)
	play_action(&"idle")

func preview_action(action: StringName) -> void:
	play_action(action)
	if action == &"attack" and facing in standing_attacks:
		# In particular, a missing rear attack must not become the breathing clip.
		stop()

func _has_current_attack(clip: StringName) -> bool:
	if not sprite_frames.has_animation(clip) or sprite_frames.get_frame_count(clip) < 2:
		return false
	# Older atlas.png clips depict the retired designs. New motion is published
	# as named attack sheets; do not mistake an old clip's existence for readiness.
	for index in sprite_frames.get_frame_count(clip):
		var texture := sprite_frames.get_frame_texture(clip, index) as AtlasTexture
		if not texture or not texture.atlas: return false
		var filename := texture.atlas.resource_path.get_file()
		if not filename.begins_with("attack_") and not filename.begins_with("guide_attack_"):
			return false
	return true

func _standing_texture(direction: String) -> Texture2D:
	return sprite_frames.get_frame_texture(StringName("idle_" + direction), 0)

func _replace_clip(clip: StringName, textures: Array[Texture2D], fps: float) -> void:
	if sprite_frames.has_animation(clip):
		sprite_frames.clear(clip)
	else:
		sprite_frames.add_animation(clip)
	for texture in textures:
		sprite_frames.add_frame(clip, texture)
	sprite_frames.set_animation_speed(clip, fps)
	sprite_frames.set_animation_loop(clip, true)

func _attack_displacement() -> Vector2:
	# The guide displays the authored in-place motion without combat's extra lunge.
	return Vector2.ZERO
