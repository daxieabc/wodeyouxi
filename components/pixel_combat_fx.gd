extends Node2D
## Cosmetic, owner-bound pixel overlays. This component never resolves combat.
const CATALOG_PATH := "res://data/roster/animal_fx_catalog.json"
const MANIFEST_PATH := "res://assets/effects/animal_combat/manifest.json"
const POSE_OUTLINE := preload("res://components/pixel_pose_echo.gdshader")
const ANIMAL_TETHER := preload("res://components/animal_fx_tether.gd")
const BODY_STATUS := preload("res://components/combat_body_status.gd")
const DIRECTIONS := [&"right", &"down_right", &"down", &"down_left", &"left", &"up_left", &"up", &"up_right"]
const MAX_EFFECTS := 80
const MAX_LIFETIME := 120.0
const MAX_LINK_MARKS := 8
const MAX_LINK_POINTS := 32
const BADGE_EVENTS := ["status", "stack", "kill_buff", "guard", "cleanse"]
const BADGE_SLOTS := &"animal_combat_badge_slots"
const BADGE_PAINTED_SIZE := 13.0
const BADGE_PITCH := 21.0
const BADGES_PER_COLUMN := 3
const DEFAULT_EFFECT := {"claw": "claw_swipe", "hit": "hit_spark", "heal": "heal_ring"}
const EVENT_SLOTS := {
	"cast_start": "skill", "cast_resolve": "skill", "skill_hit": "impact",
	"passive_hit": "impact", "reflect": "impact", "heal": "heal", "shield": "shield",
	"status": "status", "zone": "skill", "stack": "status", "movement": "skill", "kill_buff": "status",
	"guard": "guard", "evade": "evade", "cleanse": "cleanse",
	"escape": "evade", "skill_link": "skill_projectile", "area_burst": "zone",
}
const PERSISTENT_EVENTS := ["cast_start", "shield", "status", "zone", "stack", "kill_buff"]
static var _data_loaded := false
static var _catalog: Dictionary = {}
static var _manifest: Dictionary = {}
static var _frame_cache: Dictionary = {}
var kind := ""
var effect_key := ""
var token := ""
var facing: StringName = &"right"
var layers: Array[AnimatedSprite2D] = []
var elapsed := 0.0
var lifetime := 0.4
var source_id := 0
var target_id := 0
var stack_count := 0
var path_points := PackedVector2Array()
var _source: WeakRef
var _owner: WeakRef
var _target: WeakRef
var _descriptor: Dictionary = {}
var _loop := false
var _essential := false
var _reduced := false
var _dedupe := ""
var _shield_registered := false
var _status_badge := false
var _afterimage: Sprite2D
var _afterimage_alpha := 0.18
var _path_alpha := 1.0

static func _load_data() -> void:
	if _data_loaded: return
	_data_loaded = true
	_catalog = _read_json(CATALOG_PATH).get("animals", {})
	_manifest = _read_json(MANIFEST_PATH).get("effects", {})

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

static func catalog_for(actor: Node) -> Dictionary:
	_load_data()
	if not is_instance_valid(actor) or not actor is BattleUnit or not actor.stats or actor.stats.team != UnitStats.Team.PLAYER:
		return {}
	var id: String = preload("res://data/roster/animal_replacements.gd").canonical_id(actor.stats.get_unit_id())
	return _catalog.get(id, {})

static func enabled(context: Node) -> bool:
	if not is_instance_valid(context) or not context.is_inside_tree(): return false
	var settings := context.get_tree().root.get_node_or_null("GameSettings")
	return settings == null or not settings.values.get("reduce_motion", false)

static func has_shield_overlay(actor: Node) -> bool:
	return is_instance_valid(actor) and enabled(actor) and int(actor.get_meta("pixel_shield_fx_count", 0)) > 0

static func _live(actor: Node) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and (not actor is BattleUnit or (not actor.is_dying and not actor.combat_finished))

static func _make_room(context: Node, essential: bool) -> bool:
	var effects := context.get_tree().get_nodes_in_group("battle_attack_effects").filter(func(node: Node): return not node.is_queued_for_deletion())
	if effects.size() < MAX_EFFECTS: return true
	if essential:
		# Actual projectiles stay readable during a dense support burst.
		for old: Node in effects:
			if old.get_script() == load("res://components/pixel_combat_fx.gd") and not old._essential:
				old.queue_free()
				return true
	return false

## key is a roster slot ("release") or an exact exported manifest key.
## options: target/parent, follow, duration, loop, scale, token, event, essential,
## dedupe (shared target key), refresh. Ownership never changes combat state.
static func emit_named(actor: Node2D, key: String, world_position: Vector2, aim := Vector2.RIGHT, options: Dictionary = {}) -> Node2D:
	if not _live(actor): return null
	var event: String = str(options.get("event", key))
	# The native shield indicator is the static reduced-motion fallback.
	var essential := bool(options.get("essential", false)) and event != "shield"
	if not essential and not enabled(actor): return null
	var row := catalog_for(actor)
	var resolved: String = str(row.get(key, key))
	if resolved.is_empty() or not _manifest.has(resolved): return null
	var target := options.get("target", actor) as Node2D
	if event == "status" and target is BattleUnit and (key in BODY_STATUS.SLOTS or resolved in BODY_STATUS.ART):
		return null
	var descriptor: Dictionary = _manifest[resolved]
	var path: String = str(descriptor.get("resource", ""))
	if path.is_empty() or not ResourceLoader.exists(path): return null
	if not _frame_cache.has(path): _frame_cache[path] = load(path)
	if not _frame_cache[path] is SpriteFrames: return null
	var parent := options.get("parent", target) as Node2D
	if not _live(target) or not _live(parent): return null
	var effect_token: String = str(options.get("token", ""))
	var dedupe: String = str(options.get("dedupe", ""))
	if not effect_token.is_empty() and dedupe.is_empty():
		dedupe = "token:%d:%s" % [target.get_instance_id(), effect_token]
	for old: Node in actor.get_tree().get_nodes_in_group("animal_combat_fx"):
		if not dedupe.is_empty() and old._dedupe == dedupe and not old.is_queued_for_deletion():
			if bool(options.get("refresh", false)):
				if old.effect_key != resolved:
					old.queue_free()
					continue
				old.elapsed = 0.0
				old.lifetime = clampf(float(options.get("duration", old.lifetime)), 0.04, MAX_LIFETIME)
				old._source = weakref(actor)
				old.source_id = actor.get_instance_id()
				old.stack_count = clampi(int(options.get("stacks", old.stack_count)), 0, 8)
				old.modulate.a = clampf(float(options.get("opacity", old.modulate.a)), 0.0, 1.0)
				old.queue_redraw()
			return old
	if not _make_room(actor, essential): return null
	var effect = new()
	effect.kind = event
	effect.effect_key = resolved
	effect.token = effect_token
	effect._descriptor = descriptor
	effect._source = weakref(actor)
	effect._owner = weakref(parent)
	effect._target = weakref(target)
	effect.source_id = actor.get_instance_id()
	effect.target_id = target.get_instance_id()
	effect.stack_count = clampi(int(options.get("stacks", 0)), 0, 8)
	effect._essential = essential
	effect.modulate.a = clampf(float(options.get("opacity", 1.0)), 0.0, 1.0)
	effect._dedupe = dedupe
	effect._status_badge = target is BattleUnit and event in BADGE_EVENTS and descriptor.get("category") == "status"
	effect._loop = bool(options.get("loop", descriptor.get("loop", false)))
	effect.lifetime = clampf(float(options.get("duration", descriptor.get("duration", 0.4))), 0.04, MAX_LIFETIME)
	effect.facing = DIRECTIONS[posmod(roundi(aim.angle() / (PI / 4.0)), 8)]
	var factor := float(options.get("scale", row.get(key + "_scale", 1.0)))
	var radius := float(options.get("radius", 0.0))
	var painted_span := _painted_span(descriptor)
	var body_shield := target is BattleUnit and descriptor.has("body_radius") and (event in ["shield", "guard", "cast_resolve"] or event in BADGE_EVENTS)
	if body_shield:
		# New facets extend farther than the retired atlas radius. Fit the
		# actual painted diameter to the same target body instead.
		factor *= target.stats.get_body_extent() * 1.1 / painted_span
		if event in BADGE_EVENTS and not options.has("position"):
			world_position = target.skin.global_position + target.skin.rest_body_rect.get_center()
	if radius > 0.0:
		factor *= radius / maxf(1.0, float(descriptor.get("ground_radius", 28.0)))
	elif effect._status_badge:
		factor = minf(factor, BADGE_PAINTED_SIZE / painted_span)
	elif target is BattleUnit and not descriptor.get("ground", false):
		var category := str(descriptor.get("category", ""))
		if category in ["release", "impact"]:
			var limit := 34.0 if category == "impact" else 42.0
			var body_limit := clampf(target.stats.get_body_extent() * 0.80, 22.0, limit)
			factor = minf(factor, body_limit / painted_span)
	effect.scale = Vector2.ONE * clampf(factor, 0.25, 12.0 if options.has("radius") else 3.0)
	# A world zone is still owned by a scene actor, so room changes free it too.
	effect.top_level = not bool(options.get("follow", true)) or event == "projectile"
	parent.add_child(effect)
	effect.global_position = world_position.round()
	effect.global_rotation = 0.0
	if effect._status_badge: effect._position_badge(target)
	return effect

static func _painted_span(descriptor: Dictionary) -> float:
	var bounds: Array = descriptor.get("bounds", [])
	if bounds.size() != 4:
		return 32.0
	return maxf(1.0, maxf(float(bounds[2]) - float(bounds[0]), float(bounds[3]) - float(bounds[1])))

static func visual_event(actor: Node2D, event: String, context: Dictionary = {}) -> Node2D:
	if not is_instance_valid(actor) or not actor.is_inside_tree(): return null
	if event in ["cancel", "skill_end", "status_end", "zone_end", "battle_end"]:
		_clear_event(actor, event, context)
		return null
	if not EVENT_SLOTS.has(event): return null
	if event == "skill_link": return _emit_skill_link(actor, context)
	var target := (actor if event == "area_burst" else context.get("target", actor)) as Node2D
	if not _live(actor) or not _live(target): return null
	var row := catalog_for(actor)
	var slot: String = str(context.get("key", event if row.has(event) and not str(row[event]).is_empty() else EVENT_SLOTS[event]))
	var at: Vector2 = context.get("position", _center(actor) if event == "cast_resolve" else _center(target))
	if event == "heal" and not context.has("position") and target is BattleUnit:
		at = target.skin.global_position + Vector2(0, target.skin.rest_body_rect.end.y - 3.0)
	elif event == "shield" and not context.has("position") and target is BattleUnit:
		at = target.skin.global_position + target.skin.rest_body_rect.get_center()
	var aim: Vector2 = context.get("aim", _center(target) - _center(actor))
	if aim.is_zero_approx(): aim = Vector2.RIGHT
	if event == "cast_resolve" and not context.has("position") and actor is BattleUnit and row.get("projectile_style", "") == "tongue":
		at += aim.normalized() * minf(22.0, actor.stats.get_body_extent() * .38)
	var options := context.duplicate()
	options["event"] = event
	options["target"] = actor if event == "cast_resolve" else target
	options["follow"] = bool(context.get("follow", event != "zone"))
	if event == "area_burst":
		options["follow"] = false
		options["loop"] = false
		options["duration"] = clampf(float(context.get("duration", 0.35)), 0.04, 1.0)
	if event in PERSISTENT_EVENTS and float(context.get("duration", 0.0)) > 0.0:
		options["loop"] = true
		options["refresh"] = true
	if event == "heal": options["dedupe"] = "heal:%d" % target.get_instance_id()
	if event in ["shield", "status", "zone", "stack", "kill_buff"] and not options.has("token"):
		options["token"] = event
	if event == "cast_resolve":
		_clear_event(actor, "skill_end", context)
		# A synchronous skill completion ends the windup token, not the burst
		# which was just released. The latter owns its short, finite lifetime.
		if options.has("token"): options["token"] = str(options.token) + ":release"
	var body_echo := _uses_body_echo(actor, event, row, context)
	if body_echo:
		options["follow"] = false
		options["duration"] = clampf(float(context.get("duration", 0.24)), 0.06, 0.28)
	var effect = emit_named(actor, slot, at, aim, options)
	if is_instance_valid(effect) and body_echo:
		effect._capture_pose(actor, str(row.get("body_afterimage_style", "silhouette")), float(row.get("body_afterimage_opacity", 0.14)), float(row.get("body_afterimage_rear_offset", 0.0)))
	return effect

static func _uses_body_echo(actor: Node2D, event: String, row: Dictionary, context: Dictionary) -> bool:
	if not actor is BattleUnit or not bool(row.get("body_afterimage", false)) or event not in row.get("body_afterimage_events", []): return false
	var required_buff: String = str(row.get("body_afterimage_buff", ""))
	if required_buff.is_empty() or bool(context.get("afterimage", false)): return true
	return actor.effects != null and float(actor.effects.buffs.get(required_buff, {}).get("time", 0.0)) > 0.0

## An accepted instantaneous skill packet leaves a brief path snapshot. These
## marks never travel, retarget, delay a hit, or create a collision component.
static func _emit_skill_link(actor: Node2D, context: Dictionary) -> Node2D:
	if not _live(actor) or not enabled(actor): return null
	var raw = context.get("points", [context.get("from"), context.get("to")])
	if not (raw is Array or raw is PackedVector2Array) or raw.size() < 2 or raw.size() > MAX_LINK_POINTS: return null
	var points := PackedVector2Array()
	for point in raw:
		if not point is Vector2 or not point.is_finite(): return null
		if points.is_empty() or points[-1].distance_squared_to(point) > 0.01: points.append(point)
	if points.size() < 2: return null
	# Tongue art starts at the mouth, like the ordinary projectile tether.
	# Keep accepted damage/target snapshots intact; adjust only this copied path.
	if actor is BattleUnit and catalog_for(actor).get("projectile_style", "") == "tongue" and points[0].is_equal_approx(actor.get_battle_center()):
		var reach := points[0].distance_to(points[1])
		var mouth_offset := minf(minf(22.0, actor.stats.get_body_extent() * .38), reach * .5)
		points[0] += points[0].direction_to(points[1]) * mouth_offset
	var options := context.duplicate()
	options["event"] = "skill_link"
	# Recipient identity is deliberately not retained: an accepted lethal hit
	# can show its snapshot, and later recipient motion cannot bend the path.
	options["target"] = actor
	options["parent"] = actor
	options["follow"] = false
	options["essential"] = false
	options["loop"] = true
	options["duration"] = clampf(float(context.get("duration", 0.16)), 0.12, 0.20)
	var effect = emit_named(actor, str(context.get("key", "skill_projectile")), points[0], points[-1] - points[0], options)
	if is_instance_valid(effect): effect._configure_skill_path(points)
	return effect

func _configure_skill_path(points: PackedVector2Array) -> void:
	path_points = points.duplicate()
	_path_alpha = modulate.a
	# Tiling a long tongue-tip sprite puts its rear half across the caster.
	# Use the same crisp tether + one endpoint tip as an ordinary tongue shot.
	var actor := _source.get_ref() as Node2D if _source else null
	if effect_key == "tongue_tip" and catalog_for(actor).get("projectile_style", "") == "tongue" and points.size() == 2 and not layers.is_empty():
		var tether := ANIMAL_TETHER.new()
		tether.name = "SkillTongueTether"
		tether.prepare(Color(str(catalog_for(actor).get("tongue_color", "#c98d9d"))))
		tether.z_index = 1
		add_child(tether)
		tether.set_path(to_local(points[0].round()), to_local(points[1].round()))
		layers[0].play(facing)
		layers[0].global_position = points[1].round()
		layers[0].z_index = 2
		return
	var distances: Array[float] = []
	var total := 0.0
	for index in points.size() - 1:
		var distance := points[index].distance_to(points[index + 1])
		distances.append(distance)
		total += distance
	var spacing := maxf(24.0, float(_descriptor.get("frame_size", [40, 40])[0]) * 0.75)
	var count := clampi(ceili(total / spacing) + 1, 2, MAX_LINK_MARKS)
	for index in count:
		var segment := 0
		var along := total * index / float(count - 1)
		while segment < distances.size() - 1 and along > distances[segment]:
			along -= distances[segment]
			segment += 1
		var aim := points[segment + 1] - points[segment]
		var clip: StringName = DIRECTIONS[posmod(roundi(aim.angle() / (PI / 4.0)), 8)] if bool(_descriptor.get("directional", false)) else &"default"
		if index >= layers.size(): _add_layer(_frame_cache[_descriptor.resource], clip, 2, _descriptor)
		var mark := layers[index]
		mark.play(clip)
		mark.global_position = points[segment].lerp(points[segment + 1], clampf(along / distances[segment], 0.0, 1.0)).round()
		mark.z_index = 2

static func _center(actor: Node2D) -> Vector2:
	return actor.get_battle_center() if actor.has_method("get_battle_center") else actor.global_position

static func _clear_event(actor: Node2D, event: String, context: Dictionary) -> void:
	var requested: String = str(context.get("token", ""))
	var target := context.get("target") as Node2D
	for effect: Node in actor.get_tree().get_nodes_in_group("animal_combat_fx"):
		var owned: bool = effect.source_id == actor.get_instance_id()
		if event == "battle_end": owned = owned or effect.target_id == actor.get_instance_id()
		# Gameplay status ids include recipient+bucket; refreshed statuses may
		# change caster, so ending that exact id clears the old owner's visual.
		if event in ["status_end", "zone_end"] and not requested.is_empty(): owned = true
		if not owned or effect.is_queued_for_deletion(): continue
		if target and event != "skill_end" and effect.target_id != target.get_instance_id(): continue
		if not requested.is_empty():
			if effect.token == requested: effect.queue_free()
		elif event == "battle_end" or (event == "cancel" and effect.kind in ["cast_start", "cast_resolve", "movement"]) or (event == "skill_end" and effect.kind in ["cast_start", "movement"]) or (event == "status_end" and effect.kind in ["status", "shield", "stack", "kill_buff"]) or (event == "zone_end" and effect.kind == "zone"):
			effect.queue_free()

## Compatibility entry points for the confirmed feline and healing overlays.
static func emit_on(actor: BattleUnit, effect_kind: String, at: Vector2, aim := Vector2.RIGHT) -> Node2D:
	if not is_instance_valid(actor): return null
	var slot: String = {"claw": "release", "hit": "impact"}.get(effect_kind, effect_kind)
	var options := {"event": effect_kind}
	if effect_kind == "heal": options["dedupe"] = "heal:%d" % actor.get_instance_id()
	var effect = emit_named(actor, slot, at, aim, options)
	if effect or (effect_kind != "heal" and not catalog_for(actor).is_empty()): return effect
	var fallback: String = DEFAULT_EFFECT.get(effect_kind, "")
	return emit_named(actor, fallback, at, aim, options) if not fallback.is_empty() else null

static func healed(actor: BattleUnit) -> void:
	# Skill helpers suppress this only around a real heal and then use the
	# caster's catalog. Every other effective heal still enters this one hook.
	if actor.get_meta("animal_heal_fx_owned", false): return
	var foot := actor.skin.rest_body_rect.end.y - 3.0
	emit_on(actor, "heal", actor.skin.global_position + Vector2(0, foot))

func _ready() -> void:
	name = "PixelFX_" + kind
	add_to_group("battle_attack_effects")
	add_to_group("animal_combat_fx")
	add_to_group("pixelfx_trial")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var clip: StringName = facing if bool(_descriptor.get("directional", false)) else &"default"
	var behind_body: bool = bool(_descriptor.get("ground", false)) or (kind == "cast_start" and _descriptor.get("category") == "charge")
	var depth := int(_descriptor.get("depth", -1 if behind_body else 3))
	_add_layer(_frame_cache[_descriptor.resource], clip, depth, _descriptor)
	if kind == "area_burst":
		for sprite in layers:
			var duration := 0.0
			for index in sprite.sprite_frames.get_frame_count(sprite.animation):
				duration += sprite.sprite_frames.get_frame_duration(sprite.animation, index) / sprite.sprite_frames.get_animation_speed(sprite.animation)
			sprite.speed_scale = duration / lifetime
	_read_motion_setting()
	if _status_badge:
		var receiver := _target.get_ref() as BattleUnit
		var slots: Array = receiver.get_meta(BADGE_SLOTS, [])
		slots.append(self)
		receiver.set_meta(BADGE_SLOTS, slots)
	if kind == "shield" and not is_queued_for_deletion() and not layers.is_empty():
		var target_actor := _target.get_ref() as Node2D
		target_actor.set_meta("pixel_shield_fx_count", int(target_actor.get_meta("pixel_shield_fx_count", 0)) + 1)
		target_actor.queue_redraw()
		_shield_registered = true

func _exit_tree() -> void:
	var target_actor := _target.get_ref() as Node2D if _target else null
	if not is_instance_valid(target_actor): return
	if _status_badge:
		var slots: Array = target_actor.get_meta(BADGE_SLOTS, [])
		slots.erase(self)
		if slots.is_empty(): target_actor.remove_meta(BADGE_SLOTS)
	if _shield_registered:
		target_actor.set_meta("pixel_shield_fx_count", maxi(0, int(target_actor.get_meta("pixel_shield_fx_count", 0)) - 1))
		target_actor.queue_redraw()

func _position_badge(receiver: BattleUnit) -> void:
	var slots: Array = receiver.get_meta(BADGE_SLOTS, [])
	var slot := slots.find(self)
	if slot < 0: return
	var skin := receiver.skin
	var silhouette := skin.get_visible_body_rect()
	var side := skin.position.x + maxf(skin.rest_body_rect.end.x, silhouette.end.x)
	var top := skin.position.y + skin.rest_body_rect.position.y
	var bar := receiver.health_bar
	var y := maxf(top, bar.position.y + bar.size.y)
	var anchor := Vector2(side + 10.0, y + 7.0)
	var slot_offset := Vector2(floori(float(slot) / BADGES_PER_COLUMN), slot % BADGES_PER_COLUMN)
	global_position = receiver.to_global(anchor + slot_offset * BADGE_PITCH).round()

func _draw() -> void:
	# Seed-sized pigment marks count the current stacks.
	if stack_count <= 1: return
	for index in stack_count:
		var row := floori(float(index) / 4.0)
		var count := mini(4, stack_count - row * 4)
		var at := Vector2((index % 4 - (count - 1) * 0.5) * 6.0 - 2.0, 14.0 + row * 5.0).round()
		draw_rect(Rect2(at, Vector2(4, 4)), Color("625c47"))
		draw_rect(Rect2(at + Vector2(1, 0), Vector2(2, 2)), Color("d6cf9e"))

func _capture_pose(actor: BattleUnit, style: String, opacity: float, rear_offset: float) -> void:
	# Only catalog-scoped real events request an echo. Snapshot the current
	# frame; never substitute a dummy, guessed tail crop, pose or second actor.
	if is_instance_valid(_afterimage) or not actor.skin.sprite_frames: return
	_afterimage = Sprite2D.new()
	_afterimage.name = "PoseAfterimage"
	_afterimage.texture = actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, actor.skin.frame)
	_afterimage.centered = actor.skin.centered
	_afterimage.offset = actor.skin.offset
	_afterimage.flip_h = actor.skin.flip_h
	_afterimage.flip_v = actor.skin.flip_v
	_afterimage.z_index = -1
	_afterimage.self_modulate = actor.skin.self_modulate
	_afterimage_alpha = actor.skin.self_modulate.a * clampf(opacity, 0.0, 0.35)
	_afterimage.self_modulate = _afterimage.self_modulate.lerp(Color("b1bda5"), .38)
	_afterimage.self_modulate.a = _afterimage_alpha
	add_child(_afterimage)
	_afterimage.global_transform = actor.skin.global_transform
	# A small catalog-authored rear offset exposes the escape silhouette even
	# when the actor remains planted. This shifts only the translucent copy.
	var direction_index := maxi(0, DIRECTIONS.find(actor.skin.facing))
	_afterimage.global_position -= (Vector2.from_angle(direction_index * PI / 4.0) * clampf(rear_offset, 0.0, 4.0)).round()
	if style == "outline":
		var ink := ShaderMaterial.new()
		ink.shader = POSE_OUTLINE
		ink.set_shader_parameter("edge_width", 1.25 / maxf(0.01, minf(absf(actor.skin.global_scale.x), absf(actor.skin.global_scale.y))))
		if _afterimage.texture is AtlasTexture:
			var atlas := _afterimage.texture as AtlasTexture
			var size := atlas.atlas.get_size()
			var region := Rect2(atlas.region.position / size, atlas.region.size / size)
			ink.set_shader_parameter("uv_region", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))
		_afterimage.material = ink

func _add_layer(frames: SpriteFrames, clip: StringName, depth: int, descriptor: Dictionary) -> void:
	if not frames.has_animation(clip) or frames.get_frame_count(clip) == 0:
		queue_free()
		return
	var sprite := AnimatedSprite2D.new()
	if frames.get_animation_loop(clip) != _loop:
		frames = frames.duplicate() as SpriteFrames
		frames.set_animation_loop(clip, _loop)
	sprite.sprite_frames = frames
	sprite.centered = false
	var pivot = descriptor.get("pivot", frames.get_meta("pivot", Vector2.ZERO))
	sprite.offset = -Vector2(float(pivot[0]), float(pivot[1])) if pivot is Array else -Vector2(pivot)
	sprite.z_index = depth
	add_child(sprite)
	layers.append(sprite)
	if not _loop: sprite.animation_finished.connect(queue_free)
	sprite.play(clip)

func face_direction(aim: Vector2) -> void:
	if kind == "skill_link": return
	if not bool(_descriptor.get("directional", false)) or aim.is_zero_approx(): return
	var next: StringName = DIRECTIONS[posmod(roundi(aim.angle() / (PI / 4.0)), 8)]
	if next == facing: return
	facing = next
	for sprite in layers:
		var progress := sprite.frame_progress
		var frame_index := sprite.frame
		sprite.play(facing)
		sprite.set_frame_and_progress(mini(frame_index, sprite.sprite_frames.get_frame_count(facing) - 1), progress)
		if _reduced: sprite.pause()

func _read_motion_setting() -> void:
	var reduced := not enabled(self)
	if reduced and not _essential:
		queue_free()
		return
	if reduced == _reduced: return
	_reduced = reduced
	for sprite in layers:
		if reduced:
			sprite.set_frame_and_progress(sprite.sprite_frames.get_frame_count(sprite.animation) / 2, 0.0)
			sprite.pause()
		else:
			sprite.play()

func _process(delta: float) -> void:
	elapsed += delta
	var parent_actor: Node = _owner.get_ref() if _owner else null
	var target_actor: Node = _target.get_ref() if _target else null
	var source_actor: Node = _source.get_ref() if _source else null
	if elapsed >= lifetime or not _live(parent_actor) or not _live(target_actor):
		queue_free()
		return
	# Launched projectiles can outlive casters; their gameplay node owns them.
	if (kind != "projectile" and not _live(source_actor)) or (source_actor is BattleUnit and source_actor.combat_finished):
		queue_free()
		return
	if _status_badge:
		_position_badge(target_actor as BattleUnit)
	if is_instance_valid(_afterimage):
		_afterimage.self_modulate.a = _afterimage_alpha * maxf(0.0, 1.0 - elapsed / lifetime)
	if kind == "skill_link":
		modulate.a = _path_alpha * (1.0 - smoothstep(0.0, 1.0, elapsed / lifetime))
	_read_motion_setting()
