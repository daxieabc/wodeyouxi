class_name UnitSprite
extends AnimatedSprite2D

signal impact
signal action_finished(action: StringName)

const DIRECTIONS: Array[StringName] = [&"right", &"down_right", &"down", &"down_left", &"left", &"up_left", &"up", &"up_right"]
const MIRRORED := {&"left": &"right", &"down_left": &"down_right", &"up_left": &"up_right"}
const TURN_HYSTERESIS := PI / 36.0 # Five degrees beyond the 22.5-degree sector edge.
const ENEMY_SKILL_POSE := preload("res://custom_nodes/enemy_skill_pose.gd")
const PIXEL_INK = preload("res://assets/shaders/expedition_icon.tres")
const ANIMAL_PIXEL_RESOLVE := preload("res://assets/shaders/animal_pixel_resolve.gdshader")
const ATTACK_PROFILES := preload("res://data/attack_profiles.gd")
const STRIKE_HOLD := [0.030, 0.050, 0.080]
const RECOVERY_RATE := [1.45, 1.2, 1.0]
const RECOIL_DISTANCE := [2.0, 3.25, 5.5]
const RECOIL_DURATION := [0.105, 0.130, 0.165]

# Only board/reserve and combat actors opt in; guide/collection previews stay plain.
@export var star_effects_enabled := false

var center_in_cell := false
var deployment_height_limit := 0.0
var rest_body_rect := Rect2()
var _cell_shift := Vector2.ZERO
var _anchor_facing := &""
var _on_reserve := false
var _reserve_scale := 1.0
static var _painted_pixels: Dictionary = {}

var current_action: StringName = &"idle"
var facing: StringName = &"down"
var death_locked := false
var frozen := false
var _impact_sent := false
var _stats: UnitStats
var _changing_frames := false
var _attack_profile: Dictionary = {}
var _attack_direction := Vector2.RIGHT
var _reach := 0.0
var _contact_frame := -1
var _hold_left := 0.0
var _recovery_speed := 1.0
var _next_facing := Vector2.ZERO
var _recoil := Vector2.ZERO
var _recoil_peak := Vector2.ZERO
var _recoil_time := 0.0
var _recoil_duration := 0.0
var _star_appearance: Node2D
var _cast_recovery := false
var _cast_pose_held := false
var _support_recovery := false
var _enemy_skill_pose: ENEMY_SKILL_POSE
var _pixel_material: ShaderMaterial
var _pixel_frame: AtlasTexture
var _aura: Node2D
var _appearance_branch := -1


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame_changed.connect(_on_frame_changed)
	animation_finished.connect(_on_animation_finished)


func configure(stats: UnitStats) -> void:
	_clear_enemy_skill_pose()
	_clear_contact()
	_clear_recoil()
	_changing_frames = true
	if _stats and _stats.changed.is_connected(_on_stats_changed):
		_stats.changed.disconnect(_on_stats_changed)
	_stats = stats
	_appearance_branch = -2
	_attack_profile = ATTACK_PROFILES.for_unit(stats)
	_stats.changed.connect(_on_stats_changed)
	stop()
	frozen = false
	death_locked = false
	current_action = &"idle"
	_cast_recovery = false
	_cast_pose_held = false
	_support_recovery = false
	facing = &"down"
	flip_h = false
	var selected_frames := stats.get_sprite_frames()
	sprite_frames = selected_frames if selected_frames else _static_frames(stats.skin_texture)
	_refresh_cell_alignment(sprite_frames)
	_refresh_visual_geometry()
	_changing_frames = false
	play_action(&"idle")


func _on_stats_changed() -> void:
	var selected_frames := _stats.get_sprite_frames()
	_refresh_cell_alignment(selected_frames if selected_frames else sprite_frames)
	_refresh_visual_geometry()
	if not selected_frames or selected_frames == sprite_frames:
		return
	_clear_enemy_skill_pose()
	# Resolving the new clip also handles a tier that provides its own left
	# artwork instead of mirrored right artwork. The current action is retained.
	var previous_frame := frame
	var previous_progress := frame_progress
	var was_playing := is_playing()
	_changing_frames = true
	sprite_frames = selected_frames
	_refresh_visual_geometry()
	var selected_clip := _resolve_clip(current_action)
	play(selected_clip)
	set_frame_and_progress(mini(previous_frame, sprite_frames.get_frame_count(selected_clip) - 1), previous_progress)
	if not was_playing:
		pause()
	_changing_frames = false
	# A newly authored star may strike earlier than the old sheet. The swap
	# suppresses frame notifications, so settle a due, undelivered hit once.
	_on_frame_changed()


func face_direction(direction: Vector2) -> void:
	if frozen or death_locked or _cast_pose_held or (_support_recovery and is_playing()) or direction.is_zero_approx():
		return
	if _contact_frame >= 0:
		_next_facing = direction
		return
	_set_direction(direction, true)
	if current_action in [&"walk", &"idle"]:
		play_action(current_action)


func play_action(action: StringName, direction := Vector2.ZERO, duration := 0.0) -> void:
	if frozen or death_locked or not sprite_frames:
		return
	# Retarget immediately, but let the blow land before the AI turns the body.
	# A new attack, a cast, death and the end of combat always take precedence.
	if _contact_frame >= 0 and action in [&"idle", &"walk"] and is_playing():
		if not direction.is_zero_approx():
			_next_facing = direction
		if action == &"idle" or frame <= _contact_frame + 1:
			return
		if direction.is_zero_approx():
			direction = _next_facing
	if action == &"death":
		_clear_enemy_skill_pose()
	# A movement skill owns its ready pose until the actual travel ends.
	# Navigation may keep requesting walk/idle while that travel is locked.
	if _cast_pose_held and action in [&"walk", &"idle"]:
		return
	# A brief opening support flick is cosmetic: keep its recovery across AI
	# navigation requests, while real attacks, spells and death may interrupt it.
	if _support_recovery and is_playing() and action in [&"walk", &"idle"]:
		return
	# A completed spell may return its gameplay state to idle before its small
	# visual recovery finishes. Movement, attacks and death still interrupt it.
	if action == &"idle" and current_action == &"cast" and _cast_recovery and is_playing():
		return
	if action != &"cast":
		_cast_recovery = false
		_cast_pose_held = false
	_support_recovery = false
	if not direction.is_zero_approx():
		_set_direction(direction, action in [&"walk", &"idle"])
	if action in [&"attack", &"attack_visual"]:
		_attack_direction = direction.normalized() if not direction.is_zero_approx() else Vector2.from_angle(DIRECTIONS.find(facing) * PI / 4.0)
	var previous_flip := flip_h
	var clip := _resolve_clip(action)
	if clip.is_empty():
		return
	if action == current_action and animation == clip and action in [&"walk", &"idle"] and is_playing():
		if previous_flip != flip_h: _refresh_visual_geometry()
		return
	_clear_contact()
	current_action = action
	death_locked = action == &"death"
	_impact_sent = false
	speed_scale = 1.0
	if duration > 0.0:
		var clip_duration := 0.0
		for index in sprite_frames.get_frame_count(clip):
			clip_duration += sprite_frames.get_frame_duration(clip, index) / sprite_frames.get_animation_speed(clip)
		speed_scale = clip_duration / duration
	stop()
	play(clip)
	_on_frame_changed()


func impact_weight() -> int:
	return _attack_profile.get("weight", ATTACK_PROFILES.Weight.MEDIUM)


func play_basic_attack(direction: Vector2, defender: UnitSprite, duration: float) -> void:
	play_action(&"attack", direction, duration)
	if current_action != &"attack" or not _stats.is_melee() or not defender:
		return
	# Navigation separates circles. A narrow side-on sprite may occupy much less
	# space. Estimate the gap from cached silhouettes, with no GPU readback.
	var delta := defender.global_position - global_position
	var axis := delta.normalized()
	var radii := (rest_body_rect.size * axis).length() + (defender.rest_body_rect.size * axis).length()
	var gap := delta.length() - radii * 0.5
	var weight := impact_weight()
	_reach = clampf(gap + 2.0, 0.0, 13.0 + weight * 3.0)


func confirm_melee_contact(finisher := false) -> void:
	if frozen or current_action != &"attack" or not _impact_sent or _contact_frame >= 0:
		return
	if not is_playing() or sprite_frames.get_animation_loop(animation):
		return
	_contact_frame = frame
	if GameSettings.values.get("reduce_motion", false):
		return
	var weight := impact_weight()
	_hold_left = STRIKE_HOLD[weight] + (0.028 if finisher else 0.0)
	_recovery_speed = speed_scale * RECOVERY_RATE[weight]
	# Only the attacker's presentation clock stops. The attack event already
	# fired, so neither the cooldown nor the next target waits on the pose.
	speed_scale = 0.0


func _clear_contact() -> void:
	if _hold_left > 0.0:
		speed_scale = _recovery_speed
	_hold_left = 0.0
	_contact_frame = -1
	_next_facing = Vector2.ZERO
	_reach = 0.0


func react_to_hit(direction: Vector2, weight: int, blocked: bool) -> void:
	if frozen or death_locked or direction.is_zero_approx() or GameSettings.values.get("reduce_motion", false):
		return
	# Never sum impulses. Let the initial push play out during focus fire.
	var distance: float = RECOIL_DISTANCE[weight] * (0.55 if blocked else 1.0)
	if _stats.is_boss:
		distance *= 0.55
	if _recoil_time < _recoil_duration * 0.65 and _recoil_peak.length_squared() + 0.001 >= distance * distance:
		return
	_recoil_peak = direction * distance
	_recoil_duration = RECOIL_DURATION[weight]
	_recoil_time = 0.0
	_recoil = _recoil_peak * 0.65
	_refresh_visual_geometry()


func _clear_recoil() -> void:
	_recoil = Vector2.ZERO
	_recoil_peak = Vector2.ZERO
	_recoil_duration = 0.0


func _advance_recoil(seconds: float) -> void:
	_recoil_time += seconds
	if _recoil_time >= _recoil_duration or GameSettings.values.get("reduce_motion", false):
		_clear_recoil()
		return
	var t := _recoil_time / _recoil_duration
	var push := lerpf(0.65, 1.0, smoothstep(0.0, 0.20, t))
	push -= 1.12 * smoothstep(0.20, 0.76, t)
	push += 0.12 * smoothstep(0.76, 1.0, t)
	_recoil = _recoil_peak * push


func body_motion_offset() -> Vector2:
	return _attack_displacement() + _recoil


func play_cast(direction: Vector2, windup: float) -> void:
	if frozen or death_locked or not sprite_frames:
		return
	_cast_recovery = false
	_cast_pose_held = false
	play_action(&"cast", direction)
	var count := sprite_frames.get_frame_count(animation)
	if count <= 1 or sprite_frames.get_animation_loop(animation):
		return
	var release_frames: Dictionary = sprite_frames.get_meta("impact_frames", {})
	var release_frame := clampi(int(release_frames.get(String(animation), 2)), 1, count - 1)
	var source_windup := 0.0
	for index in release_frame:
		source_windup += sprite_frames.get_frame_duration(animation, index) / sprite_frames.get_animation_speed(animation)
	# Existing skill timers own gameplay. Scale only the pose so its authored
	# release frame coincides with that timer; never emit an ordinary attack hit.
	speed_scale = source_windup / maxf(windup, .001)
	_cast_recovery = true


func sync_cast_release() -> void:
	if frozen or death_locked or not sprite_frames or current_action != &"cast":
		return
	var count := sprite_frames.get_frame_count(animation)
	if count <= 1 or sprite_frames.get_animation_loop(animation):
		return
	var release_frame := clampi(int(sprite_frames.get_meta("impact_frames", {}).get(String(animation), 2)), 1, count - 1)
	# SceneTreeTimer and AnimatedSprite can advance in different frame phases.
	# The existing skill deadline owns the release; catch its pose up without
	# delaying damage, rewinding recovery, or emitting an ordinary attack hit.
	if frame < release_frame:
		set_frame_and_progress(release_frame, 0.0)


func hold_cast_pose() -> void:
	# Only explicitly authored skill artwork can be held; attack fallbacks keep
	# their ordinary one-shot presentation. This emits no gameplay impact.
	if frozen or death_locked or not sprite_frames or current_action != &"cast" or not String(animation).begins_with("cast_"):
		return
	var count := sprite_frames.get_frame_count(animation)
	if count <= 1 or sprite_frames.get_animation_loop(animation):
		return
	var ready := clampi(int(sprite_frames.get_meta("impact_frames", {}).get(String(animation), 2)), 1, count - 1)
	_cast_pose_held = true
	_cast_recovery = true
	set_frame_and_progress(ready, 0.0)
	pause()


func release_cast_pose() -> void:
	if not _cast_pose_held:
		return
	_cast_pose_held = false
	if current_action == &"cast" and not frozen and not death_locked:
		speed_scale = 1.0
		play(animation)


func cancel_cast() -> void:
	_cast_recovery = false
	_cast_pose_held = false
	if current_action == &"cast" and not frozen and not death_locked:
		play_action(&"idle")


func begin_enemy_skill_pose(kind: String, direction: Vector2, windup: float, reactive := false) -> int:
	if frozen or death_locked or not _stats or kind.is_empty():
		return 0
	var pose_facing := facing
	if not direction.is_zero_approx():
		pose_facing = DIRECTIONS[posmod(roundi(direction.angle() / (PI / 4.0)), DIRECTIONS.size())]
	var clip := StringName("skill_%s_%s" % [kind, pose_facing])
	if not _has_enemy_skill_clip(clip):
		return 0
	return _enemy_skill_layer().begin(clip, windup, reactive)


func release_enemy_skill_pose(token: int, sustained := false) -> void:
	if _enemy_skill_pose:
		_enemy_skill_pose.release(token, sustained)


func end_enemy_skill_pose(token: int, interrupted := false) -> void:
	if _enemy_skill_pose:
		_enemy_skill_pose.end(token, interrupted)


func _has_enemy_skill_clip(clip: StringName) -> bool:
	if not sprite_frames or not sprite_frames.has_animation(clip) \
			or sprite_frames.get_frame_count(clip) != ENEMY_SKILL_POSE.POSE_COUNT:
		return false
	for index in ENEMY_SKILL_POSE.POSE_COUNT:
		if not sprite_frames.get_frame_texture(clip, index):
			return false
	return true


func _enemy_skill_layer() -> ENEMY_SKILL_POSE:
	if not _enemy_skill_pose:
		_enemy_skill_pose = ENEMY_SKILL_POSE.new()
		_enemy_skill_pose.name = "EnemySkillPose"
		_enemy_skill_pose.setup(self, _sync_enemy_skill_geometry)
		add_child(_enemy_skill_pose)
	return _enemy_skill_pose


func _sync_enemy_skill_geometry() -> void:
	var texture := _enemy_skill_pose.texture
	var zoom := float(get_meta("view_zoom", 1.0))
	var skill_scale := _stats.get_sprite_scale(texture) * zoom
	var base_scale := maxf(scale.x, 0.001)
	_enemy_skill_pose.scale = Vector2.ONE * (skill_scale / base_scale)
	_enemy_skill_pose.position = (_cell_shift + _recoil) / base_scale
	_enemy_skill_pose.offset = _stats.get_sprite_offset(texture)


func _clear_enemy_skill_pose() -> void:
	if _enemy_skill_pose:
		_enemy_skill_pose.clear()


func play_attack_visual(direction: Vector2, duration := .15, contact_now := true) -> void:
	if frozen or death_locked or not sprite_frames:
		return
	# A command may arrive during an ordinary attack's real windup. Keep that
	# pose and its pending impact; the extra packet still gets its own VFX.
	if _cast_pose_held or is_playing() and (current_action == &"cast" or (current_action == &"attack" and not _impact_sent)):
		return
	# Commanded/secondary packets are already resolved by the combat service.
	# Their pose must never reuse the ordinary attack's impact signal.
	play_action(&"attack_visual", direction, duration)
	if not contact_now:
		return
	var count := sprite_frames.get_frame_count(animation)
	var strike := clampi(int(sprite_frames.get_meta("impact_frames", {}).get(String(animation), 2)), 0, count - 1)
	var recovery := 0.0
	for index in range(strike, count):
		recovery += sprite_frames.get_frame_duration(animation, index) / sprite_frames.get_animation_speed(animation)
	speed_scale = recovery / maxf(duration, .001)
	set_frame_and_progress(strike, 0.0)


func play_support_visual(duration := .22) -> void:
	# The shield has already been applied. Start at its release pose, without
	# a second gameplay windup or an ordinary attack impact signal.
	play_attack_visual(Vector2.ZERO,duration,true)
	_support_recovery = current_action == &"attack_visual" and is_playing()


func freeze(idle_when_alive := false) -> void:
	if frozen: return
	_clear_enemy_skill_pose()
	var review_direction := _next_facing
	_clear_contact()
	_clear_recoil()
	_cast_recovery = false
	_cast_pose_held = false
	_support_recovery = false
	# Freeze combat requests while leaving only a living actor's idle loop active.
	# A corpse retains its exact death pose and cannot be revived by this call.
	if idle_when_alive and not death_locked:
		play_action(&"idle", review_direction)
	frozen = true
	if not idle_when_alive or death_locked:
		pause()
	_refresh_visual_geometry()


func _process(delta: float) -> void:
	if frozen:
		return
	var reacting := _recoil_duration > 0.0
	if _hold_left > 0.0 or reacting:
		# Keep very short visual beats readable at 2x without changing the
		# simulation clock. Scene pause still suspends this node normally.
		var seconds := delta / maxf(1.0, Engine.time_scale)
		if _hold_left > 0.0:
			_hold_left = maxf(0.0, _hold_left - seconds)
			if _hold_left == 0.0:
				speed_scale = _recovery_speed
		if reacting:
			_advance_recoil(seconds)
	# Follow actual frame progress, so pause, slow motion, AS and tier changes
	# cannot desynchronize the lunge from the authored strike frame.
	if reacting or current_action in [&"attack", &"attack_visual"]:
		_refresh_visual_geometry()


func _attack_displacement() -> Vector2:
	if frozen or current_action not in [&"attack", &"attack_visual"] or _attack_profile.is_empty(): return Vector2.ZERO
	if GameSettings.values.get("reduce_motion", false): return Vector2.ZERO
	var count := sprite_frames.get_frame_count(animation)
	var total := 0.0
	var progress := 0.0
	var strike := 0.0
	var strike_frame := clampi(int(sprite_frames.get_meta("impact_frames", {}).get(String(animation), 2)), 0, count-1)
	for index in count:
		var weight := sprite_frames.get_frame_duration(animation,index)
		total += weight
		if index < frame: progress += weight
		elif index == frame: progress += weight * frame_progress
		if index < strike_frame: strike += weight
	var p := progress / maxf(total,.001)
	var impact_at := clampf(strike / maxf(total,.001),.1,.85)
	var weight := impact_weight()
	var anticipation := impact_at * (0.48 + 0.1 * weight)
	var draw_back := -0.19 - 0.10 * weight
	var travel: float
	if p < anticipation:
		travel = lerpf(0.0,draw_back,smoothstep(0.0,anticipation,p))
	elif p < impact_at:
		travel = lerpf(draw_back,1.0,smoothstep(anticipation,impact_at,p))
	else:
		travel = 1.0-smoothstep(impact_at,1.0,p)
	var advance: float = _attack_profile.advance
	var lift: float = _attack_profile.lift
	var motion: String = _attack_profile.motion
	if motion == "brace" and weight == ATTACK_PROFILES.Weight.HEAVY:
		advance *= 1.45
	if travel > 0.0:
		advance = maxf(advance, _reach)
	var result := _attack_direction * advance * travel
	match motion:
		"recoil": result = -_attack_direction * advance * travel
		"cast": result = _attack_direction * advance * travel * .35
		"sweep": result += _attack_direction.orthogonal() * sin(p*TAU) * 2.0
	result.y -= sin(p*PI) * lift
	return result


func _set_direction(direction: Vector2, stabilize := false) -> void:
	if direction.length_squared() < 0.000001:
		return
	var angle := direction.angle()
	var previous := DIRECTIONS.find(facing)
	if stabilize and previous >= 0 and absf(angle_difference(previous * PI / 4.0, angle)) <= PI / 8.0 + TURN_HYSTERESIS:
		return
	facing = DIRECTIONS[posmod(roundi(angle / (PI / 4.0)), DIRECTIONS.size())]


func _resolve_clip(action: StringName) -> StringName:
	if center_in_cell and facing != _anchor_facing:
		_align_to_standing_pose()
	return _clip_for_facing(action)


func _clip_for_facing(action: StringName) -> StringName:
	var actions: Array[StringName] = [action]
	if action == &"cast": actions.append(&"attack")
	if action == &"attack_visual": actions.append(&"attack")
	if action != &"idle": actions.append(&"idle")
	for requested in actions:
		var native := StringName("%s_%s" % [requested, facing])
		if sprite_frames.has_animation(native):
			flip_h = false
			return native
		if MIRRORED.has(facing):
			var mirrored := StringName("%s_%s" % [requested, MIRRORED[facing]])
			if sprite_frames.has_animation(mirrored):
				flip_h = true
				return mirrored
	# Static enemies use three directional clips; animated actors provide five
	# drawn directions and mirror the other three without rotating their artwork.
	var legacy: StringName = &"up" if String(facing).begins_with("up") else &"down" if String(facing).begins_with("down") else &"right"
	for requested in actions:
		var clip := StringName("%s_%s" % [requested, legacy])
		if sprite_frames.has_animation(clip):
			flip_h = facing == &"left"
			return clip
	flip_h = false
	var names := sprite_frames.get_animation_names()
	return names[0] if not names.is_empty() else &""


func _on_frame_changed() -> void:
	_refresh_visual_geometry()
	if frozen or _changing_frames or current_action != &"attack" or _impact_sent or not sprite_frames:
		return
	var impact_frames: Dictionary = sprite_frames.get_meta("impact_frames", {})
	var impact_frame := clampi(int(impact_frames.get(String(animation), 2)), 0, sprite_frames.get_frame_count(animation) - 1)
	if frame >= impact_frame:
		_impact_sent = true
		impact.emit()


func set_on_reserve(enabled: bool) -> void:
	if enabled == _on_reserve: return
	_on_reserve = enabled
	_refresh_cell_alignment(sprite_frames)
	_refresh_visual_geometry()


func _refresh_cell_alignment(frames: SpriteFrames) -> void:
	_cell_shift = Vector2.ZERO
	_anchor_facing = &""
	_reserve_scale = 1.0
	if not center_in_cell or not frames: return
	# Keep a stable reference size for bars, equipment and collision effects.
	_anchor_facing = &"up" if _stats.team == UnitStats.Team.PLAYER else &"down"
	var clip := StringName("idle_%s" % _anchor_facing)
	if not frames.has_animation(clip): clip = frames.get_animation_names()[0]
	var texture := frames.get_frame_texture(clip,0)
	var bounds := _get_painted_pixels(texture)
	var drawing_scale := _stats.get_sprite_scale(texture)
	if _on_reserve:
		# Fit the painted silhouette once per tier, keeping the size contrast
		# between small, medium and large animals as well as their idle motion.
		var limit := minf(42.0, 18.0 + _stats.get_body_extent() * 0.4)
		var extent := maxf(bounds.size.x, bounds.size.y) * drawing_scale
		_reserve_scale = minf(1.0, limit / maxf(1.0, extent))
		drawing_scale *= _reserve_scale
	elif deployment_height_limit > 0.0:
		_reserve_scale = minf(1.0, deployment_height_limit / maxf(1.0, bounds.size.y * drawing_scale))
		drawing_scale *= _reserve_scale
	_cell_shift = _standing_shift(texture, bounds, drawing_scale)
	var body_size := bounds.size * drawing_scale
	rest_body_rect = Rect2(-body_size * 0.5, body_size)
	if frames == sprite_frames and facing != _anchor_facing: _align_to_standing_pose()


func _standing_shift(texture: Texture2D, bounds: Rect2, drawing_scale: float) -> Vector2:
	return (texture.get_size() * 0.5 - bounds.get_center() - _stats.get_sprite_offset(texture)) * drawing_scale


func _align_to_standing_pose() -> void:
	# The eight directions can have different transparent borders. Apply the
	# idle anchor once per turn to every clip, preserving the authored motion.
	var previous_flip := flip_h
	var clip := _clip_for_facing(&"idle")
	var mirrored := flip_h
	flip_h = previous_flip
	_anchor_facing = facing
	if clip.is_empty(): return
	var texture := sprite_frames.get_frame_texture(clip, 0)
	var bounds := _get_painted_pixels(texture, mirrored)
	_cell_shift = _standing_shift(texture, bounds, _stats.get_sprite_scale(texture) * _reserve_scale)


func get_visible_body_rect() -> Rect2:
	# Parent-space silhouette, including the authored padding and facing. The
	# standing reference size deliberately stays fixed even when the actor turns.
	if not sprite_frames or not sprite_frames.has_animation(animation): return rest_body_rect
	var texture := sprite_frames.get_frame_texture(animation, frame)
	if not texture: return rest_body_rect
	var bounds := _get_painted_pixels(texture, flip_h)
	return Rect2((bounds.position - texture.get_size() * .5 + offset) * scale, bounds.size * scale)


static func _get_painted_pixels(texture: Texture2D, mirrored := false) -> Rect2:
	if not _painted_pixels.has(texture):
		_painted_pixels[texture] = Rect2(texture.get_image().get_used_rect())
	var bounds: Rect2 = _painted_pixels[texture]
	# Atlas readback omits its virtual padding, but drawing includes it.
	if texture is AtlasTexture: bounds.position += texture.margin.position
	if mirrored: bounds.position.x = texture.get_width() - bounds.end.x
	return bounds


func _refresh_visual_geometry() -> void:
	if not _stats:
		return
	var texture: Texture2D
	if sprite_frames and sprite_frames.has_animation(animation) and sprite_frames.get_frame_count(animation) > frame:
		texture = sprite_frames.get_frame_texture(animation, frame)
	scale = Vector2.ONE * _stats.get_sprite_scale(texture) * _reserve_scale * float(get_meta("view_zoom", 1.0))
	var displacement := body_motion_offset() + _cell_shift
	# Offset locates the destination rectangle; flip_h only mirrors its texture.
	offset = _stats.get_sprite_offset(texture) + displacement / maxf(scale.x,.001)
	# Authored hop height moves only the picture; navigation and its ground anchor
	# remain fixed. Frame metadata keeps pause, star changes and guide playback in sync.
	if current_action == &"walk" and texture:
		offset.y -= float(texture.get_meta("authored_walk_lift", 0.0))
	_sync_star_appearance(texture)
	_sync_animal_pixels(texture)
	_sync_evolution(texture)


func _sync_evolution(texture: Texture2D) -> void:
	var branch := _stats.evolution_branch if _stats.team == UnitStats.Team.PLAYER and _stats.tier == 3 and not death_locked else -1
	if _appearance_branch != branch:
		_appearance_branch = branch
		var tint := Color.TRANSPARENT
		if branch >= 0:
			var option := preload("res://data/roster/evolutions.gd").effects_for(_stats.get_unit_id(), branch)
			if not option.is_empty():
				var kind := str(option.element)
				tint = preload("res://scenes/ui/evolution_style.gd").color(kind)
				if not _aura:
					_aura = preload("res://custom_nodes/evolution_aura.gd").new()
					_aura.name = "EvolutionAura"
					add_child(_aura)
				_aura.setup(kind)
		if tint.a == 0.0 and _aura:
			_aura.hide()
			_aura.queue_free()
			_aura = null
		if _pixel_material:
			_pixel_material.set_shader_parameter(&"evolution_color", tint)
	if _aura and texture:
		var source_scale := maxf(.001, _stats.get_sprite_scale(texture))
		_aura.position = _cell_shift / maxf(scale.x, .001) + Vector2(0, 15.0 / source_scale)
		_aura.scale = Vector2.ONE * _stats.get_body_extent() / (44.0 * source_scale)


func _sync_animal_pixels(texture: Texture2D) -> void:
	# Other renderers (including the optional star ink) own their own materials.
	if material and material != _pixel_material and material != PIXEL_INK:
		return
	var sheet := texture as AtlasTexture
	if not sheet or not sheet.atlas or not sheet.atlas.resource_path.begins_with("res://assets/animals/"):
		if _pixel_material:
			_pixel_material = null
			_pixel_frame = null
		material = PIXEL_INK if texture else null
		return
	if not _pixel_material:
		_pixel_material = ShaderMaterial.new()
		_pixel_material.shader = ANIMAL_PIXEL_RESOLVE
	if material != _pixel_material:
		material = _pixel_material
	if sheet != _pixel_frame:
		_pixel_frame = sheet
		var rect := sheet.region
		if rect.size == Vector2.ZERO:
			rect.size = sheet.atlas.get_size()
		_pixel_material.set_shader_parameter(&"texel_bounds", Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
		_pixel_material.set_shader_parameter(&"idle_neighbors", _idle_neighbor_offsets(sheet))
	# An attack can move the quad between frame changes. Keep its phase locked
	# to the same authored anchor even when the sheet uses virtual margins.
	var anchor: Vector2 = sheet.get_meta("v13_anchor", _stats.sprite_anchor)
	_pixel_material.set_shader_parameter(&"grid_anchor", offset + sheet.get_size() * (anchor - Vector2(0.5, 0.5)))


func _idle_neighbor_offsets(sheet: AtlasTexture) -> Vector4:
	# Only compare poses from one registered breathing loop. Two-frame poses
	# alternate intentionally, so a neighbour on either side proves nothing.
	if not String(animation).begins_with("idle_") or not sprite_frames.get_animation_loop(animation):
		return Vector4.ZERO
	var count := sprite_frames.get_frame_count(animation)
	if count < 3:
		return Vector4.ZERO
	var before := sprite_frames.get_frame_texture(animation, posmod(frame - 1, count)) as AtlasTexture
	var after := sprite_frames.get_frame_texture(animation, (frame + 1) % count) as AtlasTexture
	for other: AtlasTexture in [before, after]:
		if not other or other.atlas != sheet.atlas or other.region.size != sheet.region.size or other.margin != sheet.margin:
			return Vector4.ZERO
	var a := before.region.position - sheet.region.position
	var b := after.region.position - sheet.region.position
	return Vector4(a.x, a.y, b.x, b.y)


func _sync_star_appearance(texture: Texture2D) -> void:
	var show_stars := star_effects_enabled and _stats.team == UnitStats.Team.PLAYER and _stats.tier >= 2 and not death_locked
	if not show_stars or texture == null:
		if is_instance_valid(_star_appearance):
			_star_appearance.clear()
			_star_appearance = null
		return
	if not is_instance_valid(_star_appearance):
		_star_appearance = preload("res://custom_nodes/unit_star_appearance.gd").new()
		add_child(_star_appearance)
	_star_appearance.sync(self,self,texture,_stats.tier,GameSettings.values.get("reduce_motion",false))


func _on_animation_finished() -> void:
	if frozen: return
	var completed := current_action
	_cast_recovery = false
	_cast_pose_held = false
	_support_recovery = false
	action_finished.emit(completed)
	if completed != &"death" and current_action == completed:
		play_action(&"idle", _next_facing)


func _static_frames(texture: Texture2D) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.clear_all()
	for direction in ["down", "right", "up"]:
		for action in ["idle", "walk", "attack", "cast", "death"]:
			var clip := StringName("%s_%s" % [action, direction])
			frames.add_animation(clip)
			frames.add_frame(clip, texture)
			frames.set_animation_loop(clip, action in ["idle", "walk"])
			frames.set_animation_speed(clip, 4.0)
	return frames
