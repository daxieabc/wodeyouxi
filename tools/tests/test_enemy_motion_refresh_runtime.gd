extends SceneTree
## Checks formal enemy resources and exercises the real attack, projectile and death paths.

const ACTION_SECONDS := {"idle": 1.0, "walk": 0.5, "attack": 0.5}
const DIRECTIONS := ["right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"]
const NATIVE_DEATH_DIRECTIONS := ["down", "down_right", "right", "up_right", "up"]
const MOTION_SIZE := Vector2(224, 224)
const MOTION_ANCHOR := Vector2(112, 158) / MOTION_SIZE
# World-space neutral heights of the previous combat sprites.
const REST_HEIGHTS := {"goblin_raider": 26.86, "goblin_archer": 26.94, "corpse_hound": 35.12, "skull_boss": 121.14}
# These were originally authored at frame index 3 instead of the default 2.
const LATE_IMPACT_DIRECTIONS := {
	"goblin_bomber": DIRECTIONS,
	"fallen_lumberjack": DIRECTIONS,
	"ancient_treant": ["right", "left"],
	"skull_boss": ["down", "down_right", "down_left"],
	"goblin_king": ["down", "down_right", "down_left", "right", "left"],
}

var failures: Array[String] = []
var checked_clips := 0
var checked_poses := 0
var hit_effects := 0
var arena: Node
var projectile_paths: Array[String] = []
var unit_scene: PackedScene


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(OS.get_user_data_dir().contains("enemy_motion_refresh"), "test requires isolated user data")
	if not failures.is_empty():
		_finish()
		return
	Engine.max_fps = 120
	root.get_node("GameSettings").values["reduce_motion"] = false
	var catalog = load("res://data/enemies/enemy_catalog.gd")
	unit_scene = load("res://scenes/battle_unit/battle_unit.tscn")
	var ids: Array[String] = []
	for chapter in range(3):
		ids.append_array(catalog.ids_for_chapter(chapter))
	var unique := {}
	for id in ids:
		unique[id] = true
		_check_resources(id)
	_check(ids.size() == 114 and unique.size() == 114, "all 114 formal enemy IDs are represented once")
	_check(checked_clips == 2736 and checked_poses == 21888, "all 2,736 native action clips supply their 21,888 poses")
	# PixelFX only paints confirmed hits on an active board. Use the production
	# arena and a local clock so the fixture controls both attacks independently.
	var roster: Array[String] = []
	root.get_node("PlayerStats").start_new_run(load("res://data/character/warrior.tres"), roster, 0, false)
	arena = load("res://scenes/arena/arena.tscn").instantiate()
	var handler = arena.get_node("BattleHandler")
	handler.game_state = handler.game_state.duplicate()
	handler.game_state.current_phase = load("res://data/game_state/game_state.gd").Phase.BATTLE
	root.add_child(arena)
	handler.set_process(false)
	await _check_attack("goblin_raider", false)
	await _check_attack("goblin_archer", true)
	arena.queue_free()
	await process_frame
	_finish()


func _check_resources(id: String) -> void:
	var stats = load("res://data/enemies/%s.tres" % id)
	var frames: SpriteFrames = stats.get_sprite_frames() if stats else null
	_check(frames != null, "%s loads formal SpriteFrames" % id)
	if not frames:
		return
	var folder := "res://assets/units/core/enemies/%s/" % id
	_check(frames.resource_path == folder + "tier1_frames.tres", "%s keeps its stable animation resource path" % id)
	var portrait := stats.skin_texture as AtlasTexture
	_check(portrait != null and portrait.resource_path == folder + "portrait.tres" and portrait.atlas != null,
		"%s keeps an atlas portrait for map and bestiary consumers" % id)
	var neutral := frames.get_frame_texture(&"idle_down", 0) if frames.has_animation(&"idle_down") else null
	var draw_scale := float(neutral.get_meta("v13_draw_scale", 0.0)) if neutral else 0.0
	var anchor := Vector2(neutral.get_meta("v13_anchor", Vector2.ZERO)) if neutral else Vector2.ZERO
	var impacts: Dictionary = frames.get_meta("impact_frames", {})
	for direction: String in DIRECTIONS:
		for action: String in ACTION_SECONDS:
			var clip := StringName("%s_%s" % [action, direction])
			if not frames.has_animation(clip) or frames.get_frame_count(clip) != 8:
				_check(false, "%s %s must have eight native poses" % [id, clip])
				continue
			checked_clips += 1
			var should_loop := action != "attack"
			var seconds := _seconds(frames, clip)
			_check(frames.get_animation_loop(clip) == should_loop and is_equal_approx(seconds, ACTION_SECONDS[action]),
				"%s %s keeps its loop and clip timing" % [id, clip])
			if not should_loop:
				var impact := int(impacts.get(String(clip), -1))
				var late: bool = direction in LATE_IMPACT_DIRECTIONS.get(id, [])
				var expected := 0.6 if late else 0.4
				_check(impact in [3, 5] and is_equal_approx(_seconds(frames, clip, impact), seconds * expected),
					"%s %s keeps its pre-impact timing" % [id, clip])
			for index in range(8):
				var pose := frames.get_frame_texture(clip, index) as AtlasTexture
				var correct := _motion_pose_valid(pose, folder + "motion.png", anchor, draw_scale)
				_check(correct, "%s %s pose %d uses the new atlas and shared anchor/scale" % [id, clip, index])
				if correct:
					checked_poses += 1
	for direction: String in NATIVE_DEATH_DIRECTIONS:
		var clip := StringName("death_" + direction)
		if not frames.has_animation(clip):
			_check(false, "%s preserves %s" % [id, clip])
			continue
		var count := frames.get_frame_count(clip)
		_check(count == 5 and not frames.get_animation_loop(clip) and is_equal_approx(_seconds(frames, clip), 0.625),
			"%s %s preserves the original five-frame death timing" % [id, clip])
		for index in count:
			var pose := frames.get_frame_texture(clip, index) as AtlasTexture
			_check(pose != null and pose.atlas != null and pose.atlas.resource_path == folder + "death.png",
				"%s %s pose %d is stored in the preserved death atlas" % [id, clip, index])
			if id == "sand_viper" and pose:
				_check(pose.get_size() == Vector2(216, 176)
					and Vector2(pose.get_meta("v13_anchor", Vector2.ZERO)).is_equal_approx(Vector2(0.5, 150.0 / 176.0))
					and is_equal_approx(float(pose.get_meta("v13_draw_scale", 0.0)), 0.6788321167883211),
					"sand viper retains its authored death geometry and scale")
	if neutral is AtlasTexture and _motion_pose_valid(neutral, folder + "motion.png", anchor, draw_scale):
		_check_neutral(id, stats, neutral, anchor)


func _motion_pose_valid(texture: AtlasTexture, atlas_path: String, anchor: Vector2, draw_scale: float) -> bool:
	return texture != null and texture.atlas != null and texture.atlas.resource_path == atlas_path \
		and texture.get_size() == MOTION_SIZE and texture.region.has_area() and draw_scale > 0.0 \
		and is_equal_approx(anchor.x, MOTION_ANCHOR.x) and absf(anchor.y - MOTION_ANCHOR.y) * MOTION_SIZE.y <= 6.0 \
		and Vector2(texture.get_meta("v13_anchor", Vector2.ZERO)).is_equal_approx(anchor) \
		and is_equal_approx(float(texture.get_meta("v13_draw_scale", 0.0)), draw_scale)


func _check_neutral(id: String, stats, pose: AtlasTexture, anchor: Vector2) -> void:
	var pixels := pose.get_image()
	_check(pixels != null and not pixels.is_empty(), "%s neutral pose can be decoded" % id)
	if not pixels or pixels.is_empty():
		return
	var opaque := pixels.get_used_rect()
	var baseline := float(opaque.end.y) + pose.margin.position.y
	var scale: float = stats.get_sprite_scale(pose)
	_check(opaque.has_area() and absf(baseline - 158.0) <= 1.0, "%s keeps the approved ground line" % id)
	var offset: Vector2 = stats.get_sprite_offset(pose)
	var ground := (anchor.y * MOTION_SIZE.y - MOTION_SIZE.y * 0.5 + offset.y) * scale
	_check(is_equal_approx(ground, 16.0), "%s keeps the existing destination offset" % id)
	if REST_HEIGHTS.has(id):
		var expected: float = REST_HEIGHTS[id]
		_check(absf(float(opaque.size.y) * scale - expected) <= maxf(1.0, expected * 0.055),
			"%s keeps its previous world-space standing height" % id)


func _seconds(frames: SpriteFrames, clip: StringName, limit := -1) -> float:
	var count := frames.get_frame_count(clip)
	var end := count if limit < 0 else mini(limit, count)
	var fps := frames.get_animation_speed(clip)
	var total := 0.0
	for index in end:
		total += frames.get_frame_duration(clip, index) / fps
	return total


func _make_unit(stats_path: String, position: Vector2):
	var unit = unit_scene.instantiate()
	unit.stats = load(stats_path).duplicate()
	unit.stats.max_health.assign([1000, 1000, 1000])
	unit.stats.attack_damage.assign([10, 10, 10])
	unit.stats.armor = 0
	unit.stats.magic_resist = 0
	unit.position = position
	arena.add_child(unit)
	unit.stats.health = 1000
	unit.add_to_group("enemy_units" if unit.stats.team == 1 else "player_units")
	unit.collision_layer = 0
	return unit


func _check_attack(id: String, ranged: bool) -> void:
	var actor = _make_unit("res://data/enemies/%s.tres" % id, Vector2(400, 240))
	var target = _make_unit("res://data/units/orange_cat.tres", Vector2(240 if ranged else 374, 240))
	actor.hurt_box.collision_layer = 0
	actor.hurt_box.collision_mask = 0
	await physics_frame
	hit_effects = 0
	projectile_paths.clear()
	node_added.connect(_observe)
	var hit_frames: Array[int] = []
	actor.skin.impact.connect(func(): hit_frames.append(actor.skin.frame))
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, target)
	state.enter()
	actor.attack_timer.stop()
	var before: int = target.stats.health
	state._attack()
	_check(actor.skin.animation == &"attack_left" and not actor.skin.flip_h, "%s plays the actual new left-facing attack" % id)
	_check(target.stats.health == before and hit_frames.is_empty(), "%s anticipates before doing damage" % id)
	# Observe a real animation release before moving on to the projectile hit.
	for attempt in 70:
		if not hit_frames.is_empty():
			break
		await create_timer(0.01).timeout
	var clip := String(actor.skin.animation)
	var impacts: Dictionary = actor.skin.sprite_frames.get_meta("impact_frames", {})
	var expected_frame := int(impacts.get(clip, 2))
	_check(hit_frames == [expected_frame], "%s emits exactly one impact at the authored exposure" % id)
	if ranged:
		_check(projectile_paths == [actor.stats.ranged_attack.resource_path], "%s releases the existing projectile scene" % id)
		_check(target.stats.health == before and hit_effects == 0,
			"%s releases its projectile before the target takes damage" % id)
	else:
		_check(projectile_paths.is_empty(), "%s keeps its direct melee hit" % id)
		_check(target.stats.health == before - 10 and hit_effects == 1, "%s lands its hit on the release frame" % id)
	await create_timer(0.80).timeout
	_check(target.stats.health == before - 10 and hit_frames.size() == 1, "%s delivers one gameplay hit during playback" % id)
	_check(hit_effects == 1, "%s still emits one independent hit effect" % id)
	_check(actor.skin.current_action == &"idle", "%s completes attack recovery normally" % id)
	state.exit()
	actor.skin.play_cast(Vector2.LEFT, 0.12)
	await create_timer(0.32).timeout
	_check(hit_frames.size() == 1 and hit_effects == 1 and projectile_paths.size() == int(ranged),
		"%s reuses a cast pose without issuing a basic-attack event" % id)
	node_added.disconnect(_observe)
	actor.stats.health = 0
	_check(actor.is_dying and actor.skin.current_action == &"death" and actor.skin.death_locked
		and actor.skin.animation == &"death_right" and actor.skin.flip_h, "%s retains the original mirrored death playback" % id)
	await create_timer(0.78).timeout
	_check(not is_instance_valid(actor), "%s still removes its body when death playback finishes" % id)
	target.queue_free()
	await process_frame


func _observe(node: Node) -> void:
	var script: Script = node.get_script()
	if script and script.resource_path == "res://components/pixelfx_battle.gd" and node.effect_id == "hit":
		hit_effects += 1
	elif node.is_in_group("battle_projectiles"):
		projectile_paths.append(node.scene_file_path)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _finish() -> void:
	for item in failures.slice(0, 24):
		push_error(item)
	print("ENEMY MOTION REFRESH: ", JSON.stringify({
		"passed": failures.is_empty(), "clips": checked_clips, "poses": checked_poses, "failures": failures.size(),
	}))
	quit(0 if failures.is_empty() else 1)
