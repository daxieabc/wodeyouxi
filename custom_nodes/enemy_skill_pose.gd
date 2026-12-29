extends Sprite2D
## A display layer that leaves the combat sprite's action clock running.

const POSE_COUNT := 8
const RELEASE_POSE := 4
const RECOVERY_SECONDS := 0.25
enum Phase { OFF, WINDUP, HELD, RECOVERY }

var _body: AnimatedSprite2D
var _sync_geometry: Callable
var _phase := Phase.OFF
var _clip: StringName
var _index := -1
var _serial := 0
var _token := 0
var _elapsed := 0.0
var _windup := 0.0


func setup(body: AnimatedSprite2D, sync_geometry: Callable) -> void:
	_body = body
	_sync_geometry = sync_geometry
	hide()
	set_process(false)


func begin(clip: StringName, windup: float, reactive: bool) -> int:
	if reactive and _phase != Phase.OFF:
		return 0
	_serial += 1
	_token = _serial
	_phase = Phase.WINDUP
	_clip = clip
	_index = -1
	_elapsed = 0.0
	_windup = maxf(0.0, windup)
	_display_pose(0)
	show()
	set_process(true)
	return _token


func release(token: int, sustained: bool) -> void:
	if token != _token or _phase != Phase.WINDUP:
		return
	_phase = Phase.HELD if sustained else Phase.RECOVERY
	_elapsed = 0.0
	_display_pose(RELEASE_POSE)


func end(token: int, interrupted: bool) -> void:
	if token <= 0 or token != _token:
		return
	if interrupted or _phase == Phase.WINDUP:
		clear()
	elif _phase == Phase.HELD:
		_phase = Phase.RECOVERY
		_elapsed = 0.0


func clear() -> void:
	if _phase == Phase.OFF:
		return
	_phase = Phase.OFF
	_token = 0
	_index = -1
	hide()
	set_process(false)
	texture = null
	_restore_body_tint()


func _process(delta: float) -> void:
	_elapsed += delta
	match _phase:
		Phase.WINDUP:
			_display_pose(_weighted_pose(0, RELEASE_POSE, _elapsed / maxf(_windup, 0.001)))
		Phase.RECOVERY:
			if _elapsed >= RECOVERY_SECONDS:
				clear()
			else:
				_display_pose(_weighted_pose(RELEASE_POSE, POSE_COUNT, _elapsed / RECOVERY_SECONDS))
		Phase.HELD:
			_display_pose(_index)


func _weighted_pose(first: int, end_index: int, progress: float) -> int:
	var frames := _body.sprite_frames
	var total := 0.0
	for index in range(first, end_index):
		total += frames.get_frame_duration(_clip, index)
	var remaining := clampf(progress, 0.0, 1.0) * total
	for index in range(first, end_index):
		remaining -= frames.get_frame_duration(_clip, index)
		if remaining < 0.0:
			return index
	return end_index - 1


func _display_pose(index: int) -> void:
	if _index != index:
		_index = index
		texture = _body.sprite_frames.get_frame_texture(_clip, index)
	_sync_geometry.call()
	centered = _body.centered
	texture_filter = _body.texture_filter
	material = _body.material
	use_parent_material = _body.use_parent_material
	self_modulate = _body.self_modulate
	# Hide only the base drawable. Keep its tint property, playback and child
	# visibility available to the existing combat, afterimage and UI code.
	var hidden := _body.self_modulate
	hidden.a = 0.0
	RenderingServer.canvas_item_set_self_modulate(_body.get_canvas_item(), hidden)


func _restore_body_tint() -> void:
	if is_instance_valid(_body):
		RenderingServer.canvas_item_set_self_modulate(_body.get_canvas_item(), _body.self_modulate)


func _exit_tree() -> void:
	if _phase != Phase.OFF:
		_restore_body_tint()
