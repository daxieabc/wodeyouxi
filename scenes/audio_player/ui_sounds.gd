extends Node
## Interface and management cues, with frame-coalesced celebration priority.

signal cue_played(cue: StringName)

const SOUNDS := {
	&"click": preload("res://assets/sfx/interface/click.wav"),
	&"page_turn": preload("res://assets/sfx/interface/page_turn.wav"),
	&"card_slide": preload("res://assets/sfx/interface/card_slide.wav"),
	&"pencil_stop": preload("res://assets/sfx/interface/pencil_stop.wav"),
	&"shop_latch": preload("res://assets/sfx/interface/shop_latch.wav"),
	&"back": preload("res://assets/sfx/interface/back.wav"),
	&"confirm": preload("res://assets/sfx/interface/confirm.wav"),
	&"buy": preload("res://assets/sfx/interface/buy.wav"),
	&"reroll": preload("res://assets/sfx/interface/reroll.wav"),
	&"unit_place": preload("res://assets/sfx/interface/unit_place.wav"),
	&"combine": preload("res://assets/sfx/interface/combine.wav"),
	&"xp_buy": preload("res://assets/sfx/interface/xp_buy.wav"),
	&"xp_mark": preload("res://assets/sfx/expedition_v2/xp_mark.wav"),
	&"sell": preload("res://assets/sfx/interface/sell.wav"),
	&"equip": preload("res://assets/sfx/interface/equip.wav"),
	&"discard": preload("res://assets/sfx/interface/discard.wav"),
	&"error": preload("res://assets/sfx/interface/error.wav"),
	&"victory": preload("res://assets/sfx/interface/victory.wav"),
	&"defeat": preload("res://assets/sfx/interface/defeat.wav"),
	&"route": preload("res://assets/sfx/interface/route.wav"),
	&"rest": preload("res://assets/sfx/interface/rest.wav"),
	&"training": preload("res://assets/sfx/interface/training.wav"),
	&"reward": preload("res://assets/sfx/interface/reward.wav"),
	&"save": preload("res://assets/sfx/interface/save.wav"),
	&"arrival": preload("res://assets/sfx/interface/arrival.wav"),
	&"upgrade_three": preload("res://assets/sfx/soundscape_v1/upgrade_three_01.wav"),
	&"rare_reward": preload("res://assets/sfx/soundscape_v1/rare_reward_01.wav"),
	&"boss_victory": preload("res://assets/sfx/soundscape_v1/boss_victory_01.wav"),
	&"expedition_victory": preload("res://assets/sfx/soundscape_v1/expedition_victory_01.wav"),
}
const VOLUME_DB := -8.0
const SOFT_CUE_COOLDOWN_MS := {
	&"page_turn": 220,
	&"card_slide": 150,
	&"pencil_stop": 120,
	&"shop_latch": 130,
}
var _pending: Dictionary = {}
var _last_frame := -1
var _last_priority := -1
var _last_played_ms: Dictionary = {}
var _last_voice: AudioStreamPlayer
var _voice_index := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index in 4:
		var voice := AudioStreamPlayer.new()
		voice.name = "InterfaceVoice%d" % index
		voice.bus = &"Interface"
		voice.volume_db = VOLUME_DB
		add_child(voice)
	get_tree().node_added.connect(_observe)

func _observe(node: Node) -> void:
	if node is BaseButton or node is Slider:
		_bind.call_deferred(node.get_instance_id())

func _bind(instance_id: int) -> void:
	var node := instance_from_id(instance_id)
	if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion(): return
	if node is BaseButton:
		var callback := _button_pressed.bind(node)
		if not node.pressed.is_connected(callback): node.pressed.connect(callback)
		if node is OptionButton:
			node.item_selected.connect(func(_index: int): play(&"click"))
	elif node is Slider:
		node.drag_ended.connect(func(changed: bool):
			if changed: play(&"click"))
		node.gui_input.connect(func(event: InputEvent):
			if event is InputEventKey and not event.pressed and (event.is_action_released("ui_left") or event.is_action_released("ui_right")):
				play(&"click"))

func _button_pressed(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled: return
	# Resolve by stable node names, independent of the current translation.
	var cue: StringName = button.get_meta("ui_sound", &"click")
	if not button.has_meta("ui_sound"):
		var node_name := String(button.name).to_lower()
		for word in ["back", "cancel", "close", "return"]:
			if word in node_name: cue = &"back"; break
	if not cue.is_empty(): play(cue)

func play(cue: StringName) -> void:
	if SOUNDS.has(cue): _request(cue, SOUNDS[cue])

func play_stream(stream: AudioStream) -> void:
	if stream: _request(StringName(stream.resource_path.get_file().get_basename()), stream)

func _priority(cue: StringName) -> int:
	if cue == &"expedition_victory": return 60
	if cue == &"boss_victory": return 50
	if cue == &"upgrade_three": return 35
	if cue == &"xp_buy": return 20
	if cue == &"rare_reward": return 25
	if cue in [&"click", &"back"]: return 0
	if SOFT_CUE_COOLDOWN_MS.has(cue): return 5
	if cue in [&"victory", &"defeat"]: return 40
	if cue in [&"combine", &"error"]: return 30
	return 10

func _request(cue: StringName, stream: AudioStream) -> void:
	var priority := _priority(cue)
	if not _pending.is_empty() and int(_pending.priority) >= priority: return
	var schedule := _pending.is_empty()
	_pending = {"cue": cue, "stream": stream, "priority": priority}
	if schedule: _flush.call_deferred()

func _flush() -> void:
	if _pending.is_empty(): return
	var request := _pending
	_pending = {}
	var frame := Engine.get_process_frames()
	var cue: StringName = request.cue
	var now := Time.get_ticks_msec()
	var cooldown := 65 if cue == &"click" else int(SOFT_CUE_COOLDOWN_MS.get(cue, 0))
	if now - int(_last_played_ms.get(cue, -1000)) < cooldown: return
	if frame == _last_frame:
		if int(request.priority) <= _last_priority: return
		# A deferred merge may arrive after a purchase within this same frame.
		if is_instance_valid(_last_voice): _last_voice.stop()
	if cooldown > 0: _last_played_ms[cue] = now
	var voice := get_child(_voice_index) as AudioStreamPlayer
	_voice_index = (_voice_index + 1) % get_child_count()
	voice.stream = request.stream
	voice.volume_db = VOLUME_DB - (4.0 if cue == &"click" or SOFT_CUE_COOLDOWN_MS.has(cue) else 0.0)
	voice.play()
	if request.cue in [&"victory", &"defeat", &"boss_victory", &"expedition_victory", &"upgrade_three", &"rare_reward"]:
		MusicPlayer.duck(1.8 if "victory" in str(request.cue) else 1.1, 6.0)
	_last_voice = voice
	_last_frame = frame
	_last_priority = int(request.priority)
	cue_played.emit(request.cue)

func upgrade(tier: int) -> void:
	play(&"upgrade_three" if tier >= 3 else &"combine")

func loot(item: Resource) -> void:
	if item != null: play(&"rare_reward" if item.grade >= 2 else &"reward")
