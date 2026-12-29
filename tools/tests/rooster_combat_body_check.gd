extends "res://tools/tests/crow_combat_body_check.gd"
## Reuse only the crow fixture/receipt helpers; all rooster gameplay checks live here.
## Production BattleUnit/Unit/AutoAttackState/CastState, never a playable test scene.
const ROOSTER_OUT := "res://artifacts/animal_combat_animation_20261102/reviews/rooster_native_check_20261108"
const PRESERVED := "res://tools/tests/fixtures/rooster_nonattack_baseline.json"
const PRESERVED_SHA := "8225edb949ffbe234943b64188c3901a4d75c5d5996ada22a168a3398c4207c2"
const ROOSTER_AD := [6, 10, 18]
const ROOSTER_ATLAS := "res://assets/animals/rooster/attack_combat_8dir_20261102.png"
const ROOSTER_FX := {"release":"throw_release", "projectile":"rooster_feather", "impact":"feather_hit",
	"cast_windup":"", "skill_release":"feather_fan", "skill_projectile":"rooster_feather", "skill_impact":"feather_hit"}
var cast_states: Array = []
var skill_links: Array[Dictionary] = []
var nonattack_coverage: Array[Dictionary] = []
var frame_events := {}

func _run() -> void:
	check(OS.get_user_data_dir().contains("rooster_native_check_20261108"), "isolated rooster QA user data")
	if not failures.is_empty():
		finish()
		return
	STATS = load("res://data/units/unit_stats.gd")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	var player = root.get_node("PlayerStats")
	player.hero_id = ""
	player.design_version = "expedition_v0.3"
	player.blessings.clear()
	player.run_id = "rooster_native_isolated_qa"
	player.room_passive_claims.clear()
	player.animal_utility_state.clear()
	player.bench_items_info.clear()
	Engine.max_fps = 120
	await verify_nonattack()
	for tier in [1, 2, 3]:
		var stats = load("res://data/units/rooster.tres").duplicate()
		stats.tier = tier
		for direction in ["right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"]:
			check_installed(stats.get_sprite_frames(), direction)
	if failures.is_empty():
		for tier in [1, 2, 3]:
			for direction in 8:
				await verify_attack(tier, direction)
				await verify_skill(tier, direction, 1)
			await verify_skill(tier, 0, 3, true)
			await verify_skill(tier, 0, 4)
	case_label = "summary"
	check(coverage.filter(func(r):return r.action == "attack").size() == 24, "24 real attack tier/direction cases")
	check(coverage.filter(func(r):return r.action == "skill").size() == 24, "24 real timed cast tier/direction cases")
	check(edge_coverage.size() == 6, "three tiers cover three/four candidates and temporary multiplier")
	check(nonattack_coverage.size() == 27, "three real Unit tiers cover eight walks and rear idle")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOSTER_OUT))
	var output := FileAccess.open(ROOSTER_OUT+"/rooster_combat_event_validation.json", FileAccess.WRITE)
	check(output != null, "report writable")
	if output:
		output.store_string(JSON.stringify({"animal":"rooster", "passed":failures.is_empty(),
			"runtime_body_binding_verified":failures.is_empty(), "actual_visual_review":false, "formal_ai_verified":false,
			"coverage":coverage, "candidate_cap_coverage":edge_coverage, "nonattack":nonattack_coverage,
			"nonattack_baseline_sha256":PRESERVED_SHA, "failures":failures, "user_data_dir":OS.get_user_data_dir()}, "\t"))
		output.close()
	finish()

func check_installed(frames: SpriteFrames, direction: String) -> void:
	var clip := StringName("attack_"+direction)
	check(frames.has_animation(clip), "native attack direction "+direction)
	if not frames.has_animation(clip): return
	check(frames.get_frame_count(clip) == 8 and is_equal_approx(frames.get_animation_speed(clip), 16.0) and not frames.get_animation_loop(clip), "exact8/16 one-shot "+direction)
	check(int(frames.get_meta("impact_frames", {}).get(String(clip), -1)) == 4, "release index4 "+direction)
	check(not frames.has_animation(StringName("cast_"+direction)), "no unapproved dedicated cast body")
	for index in frames.get_frame_count(clip):
		var texture = frames.get_frame_texture(clip, index)
		check(texture is AtlasTexture and texture.atlas.resource_path == ROOSTER_ATLAS, "actual installed rooster atlas")

func setup(tier: int, direction_index: int) -> Dictionary:
	foes.clear()
	extras.clear()
	receipts.clear()
	events.clear()
	hit_packets.clear()
	skill_links.clear()
	frame_events.clear()
	emitted.clear()
	legacy_count = 0
	impacts = 0
	actor = create_unit("rooster")
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	place(actor, Vector2(400, 450))
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle", aim)
	actor.skin.impact.connect(func(): impacts += 1)
	actor.skin.frame_changed.connect(func():
		if actor.skin.current_action in [&"attack", &"cast"]: frame_events[actor.skin.frame] = true)
	var idle := {"clip":actor.skin.animation, "texture":actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, 0),
		"scale":actor.skin.scale, "offset":actor.skin.offset, "rest_rect":actor.skin.rest_body_rect, "center":actor.get_battle_center()}
	var enemy := enemy_at(actor.get_battle_center()+aim*150.0)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(_observe_service)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(not actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.attack_range == 3, "native physical range3")
	check(actor.get_basic_attack_damage() == ROOSTER_AD[tier-1] and is_equal_approx(actor.stats.attack_speed, 1.05), "native tier AD and attack speed retained")
	check(actor.stats.max_mana == 70 and actor.stats.starting_mana == 0, "native70mana")
	check(actor.stats.ranged_attack.resource_path == "res://scenes/_projectiles/rooster_feather.tscn" and actor.stats.ability.resource_path == "res://scenes/_abilities/animal_skill.tscn", "real projectile and ability scenes")
	check(actor.skin.sprite_frames == actor.stats.get_sprite_frames() and not actor.skin.has_node("StarAppearance"), "real BattleUnit uses the requested tier art without a body outline")
	var catalog: Dictionary = FX.catalog_for(actor)
	for slot in ROOSTER_FX: check(catalog.get(slot, "") == ROOSTER_FX[slot], "native FX slot "+slot)
	return {"enemy":enemy, "aim":aim, "direction":direction, "idle":idle}

func prepare() -> void:
	service.prepare_team([actor], foes, "rooster_native_qa:"+case_label)

func _record_ready_effect(id: int) -> void:
	super._record_ready_effect(id)
	var effect = instance_from_id(id)
	if not is_instance_valid(effect) or effect.get_script() != FX: return
	for receipt in receipts:
		if receipt.node_id == id:
			receipt.merge({"path_points":Array(effect.path_points), "lifetime":effect.lifetime}, true)
			break

func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	var packet: Dictionary = target.get_meta("lethal_source", {}) if is_instance_valid(target) else {}
	var reference := packet.get("actor") as WeakRef
	var packet_actor = reference.get_ref() if reference else null
	events.append({"event":event, "at":Time.get_ticks_msec(), "cast_id":int(context.get("cast_id", 0)),
		"target":target.get_instance_id() if is_instance_valid(target) else 0, "duration":float(context.get("duration", 0)),
		"effective":int(context.get("effective", 0)), "shield_damage":int(context.get("shield_damage", 0)),
		"damage_kind":str(context.get("damage_kind", "")), "frame":actor.skin.frame,
		"clip":str(actor.skin.animation), "action":str(actor.skin.current_action),
		"from":context.get("from", Vector2.ZERO), "to":context.get("to", Vector2.ZERO), "follow":bool(context.get("follow", true)),
		"packet_source":packet_actor.get_instance_id() if is_instance_valid(packet_actor) else 0,
		"packet_normal_attack":bool(packet.get("normal_attack", false)), "packet_animal_skill":bool(packet.get("animal_skill", false)),
		"packet_skill_fx_owned":bool(packet.get("skill_fx_owned", false)), "packet_cast_id":int(packet.get("cast_id", 0)),
		"packet_skill_mode":str(packet.get("skill_mode", ""))})
	if event != "skill_link": return
	for effect in live_fx():
		if effect.source_id != actor.get_instance_id() or effect.kind != "skill_link": continue
		if effect.path_points.size() != 2 or not effect.path_points[0].is_equal_approx(context.from) or not effect.path_points[1].is_equal_approx(context.to): continue
		skill_links.append({"node_id":effect.get_instance_id(), "recipient":target.get_instance_id(),
			"source":effect.source_id, "target":effect.target_id, "family":effect.effect_key,
			"points":Array(effect.path_points), "lifetime":effect.lifetime})
		break

func cleanup() -> void:
	for state in cast_states: state.exit()
	cast_states.clear()
	await super.cleanup()

func verify_attack(tier: int, direction: int) -> void:
	case_label = "attack:%d:%d" % [tier, direction]
	var fixture := setup(tier, direction)
	var target: Node = fixture.enemy
	prepare()
	target.hurt_box.collision_layer = 2
	target.hurt_box.collision_mask = 1
	await process_frame
	node_added.connect(observe)
	var before: int = target.stats.health
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, target)
	state.enter()
	actor.attack_timer.stop()
	state._attack()
	frame_events[actor.skin.frame] = true
	check(actor.skin.animation == StringName("attack_"+fixture.direction) and not actor.skin.flip_h, "real state uses native reviewed direction without double mirror")
	check(is_equal_approx(actor.skin.speed_scale, 1.0), "native cooldown retains unscaled0.5second body at16fps")
	var started := Time.get_ticks_msec()
	while not emitted.has("release") and Time.get_ticks_msec()-started < 1000:
		check(target.stats.health == before and hit_packets.is_empty(), "no pre-release damage")
		await process_frame
	var projectiles := get_nodes_in_group("battle_projectiles")
	check(projectiles.size() == 1 and int(emitted.get("release", 0)) == 1, "one real feather released")
	check(target.stats.health == before and not emitted.has("impact"), "release is not remote contact")
	var flight := {"observed":false}
	if projectiles.size() == 1:
		var projectile = projectiles[0]
		var presentation = projectile.get_node_or_null("AttackPresentation")
		check(projectile.scene_file_path == "res://scenes/_projectiles/rooster_feather.tscn" and projectile.speed == 340, "real feather scene speed340")
		check(is_equal_approx(projectile.hitbox.get_node("CollisionShape2D").shape.radius, 4.0) and projectile.hitbox.damage == ROOSTER_AD[tier-1], "unchanged collision and native damage")
		check(is_instance_valid(presentation) and presentation.get_script() == FX and presentation.effect_key == "rooster_feather", "actual physical feather carries assigned art")
		for name in ["Outline", "Feather", "Quill"]: check(not projectile.get_node(name).visible, "legacy feather polygon hidden")
		var origin: Vector2 = projectile.global_position
		var ticks := Engine.get_physics_frames()
		for sample in 2:
			await physics_frame
			await process_frame
		var live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
		check(live and Engine.get_physics_frames()-ticks >= 2 and projectile.global_position.distance_to(origin) > 0.0, "real flight advances across two physics ticks")
		check(target.stats.health == before and hit_packets.is_empty() and not emitted.has("impact"), "flight has no early contact damage")
		flight = {"observed":true, "projectile":projectile.get_instance_id() if live else 0, "physics_before":ticks, "physics_after":Engine.get_physics_frames(), "origin":origin, "position":projectile.global_position if live else Vector2.ZERO}
	started = Time.get_ticks_msec()
	while hit_packets.is_empty() and Time.get_ticks_msec()-started < 1400: await process_frame
	await process_frame
	await check_idle(fixture)
	state.exit()
	var release := receipts.filter(func(r):return r.kind == "release")
	var contact := receipts.filter(func(r):return r.kind == "impact")
	check(impacts == 1 and frame_events.size() == 8, "eight body frames and exactly one normal impact signal")
	check(release.size() == 1 and release[0].frame == 4 and release[0].action == "attack" and release[0].family == "throw_release", "frame4 owns one real release")
	check(contact.size() == 1 and contact[0].family == "feather_hit" and contact[0].target == target.get_instance_id(), "one actual victim contact FX")
	check(receipts.filter(func(r):return r.kind == "projectile" and r.family == "rooster_feather").size() == 1, "one real projectile presentation")
	check(hit_packets.size() == 1 and before-target.stats.health == ROOSTER_AD[tier-1], "one accepted native AD packet")
	if hit_packets.size() == 1 and release.size() == 1:
		check(hit_packets[0].normal_attack and hit_packets[0].source == actor.get_instance_id() and hit_packets[0].at > release[0].at, "actual collision follows release and attributes shooter")
	check(int(service._state(actor).hits) == 1 and actor.stats.mana == STATS.MANA_PER_ATTACK, "one ordinary hit and one native release mana gain")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "contact consumes projectile without duplicate legacy FX")
	check_art()
	coverage.append({"action":"attack", "tier":tier, "direction":fixture.direction, "frames":frame_events.keys(),
		"atlas":ROOSTER_ATLAS, "flight":flight, "receipts":receipts.duplicate(true), "packets":hit_packets.duplicate(true)})
	await cleanup()

func verify_skill(tier: int, direction: int, candidate_count: int, temporary := false) -> void:
	case_label = "skill:%d:%d:candidates%d" % [tier, direction, candidate_count]
	var fixture := setup(tier, direction)
	for index in range(1, candidate_count): enemy_at(fixture.enemy.get_battle_center()+fixture.aim.orthogonal()*float(index*24))
	if temporary: foes[0].set_meta("temporary_unit", true)
	prepare()
	actor.target_finder.target = fixture.enemy
	await process_frame
	node_added.connect(observe)
	var before := {}
	for target in foes: before[target.get_instance_id()] = target.stats.health
	actor.stats.mana = 70
	var state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	cast_states.append(state)
	check(actor.effects.cast_locked and actor.stats.mana == 0, "real CastState spends70mana and locks")
	# Quiet fixture suppresses the deferred AI callback. Use the real spawned ability once.
	var ability = state.ability
	ability.use()
	frame_events[actor.skin.frame] = true
	check(is_equal_approx(float(ability.context.get("cast_time", 0)), .28), "actual native0.28s cast timer")
	var cast_direction: String = fixture.direction if candidate_count == 1 else String(actor.skin.facing)
	check(actor.skin.current_action == &"cast" and actor.skin.animation == StringName("attack_"+cast_direction) and not actor.skin.flip_h, "actual ability uses directional attack fallback as cast")
	check(is_equal_approx(actor.skin.speed_scale, .25/.28), "fallback frame4 is aligned to native0.28s release")
	await create_timer(.14).timeout
	check(foes.all(func(t):return t.stats.health == before[t.get_instance_id()]) and not emitted.has("cast_resolve"), "no skill damage before real timer")
	var started := Time.get_ticks_msec()
	while is_instance_valid(ability) and not ability._released and Time.get_ticks_msec()-started < 900: await process_frame
	check(is_instance_valid(ability) and ability._released, "real ability timer resolved")
	await process_frame
	var starts := events.filter(func(e):return e.event == "cast_start")
	var releases := events.filter(func(e):return e.event == "cast_resolve")
	var accepted := events.filter(func(e):return e.event == "skill_hit")
	var links := events.filter(func(e):return e.event == "skill_link")
	var fan := receipts.filter(func(r):return r.kind == "cast_resolve")
	var hit_fx := receipts.filter(func(r):return r.kind == "skill_hit")
	check(starts.size() == 1 and releases.size() == 1 and fan.size() == 1, "one real cast start and one fan release")
	if starts.size() == 1 and releases.size() == 1:
		check(is_equal_approx(starts[0].duration, .28) and releases[0].at-starts[0].at >= 260, "event timing follows0.28s deadline, not attack0.25s")
		check(releases[0].frame == 4 and releases[0].action == "cast", "release synchronizes fallback contact pose")
	if fan.size() == 1: check(fan[0].family == "feather_fan" and fan[0].source == actor.get_instance_id(), "native caster-owned feather fan")
	check(not emitted.has("cast_start"), "empty windup slot creates no invented effect")
	check(accepted.size() == mini(3, candidate_count) and links.size() == accepted.size() and skill_links.size() == accepted.size() and hit_fx.size() == accepted.size(), "maximum3 actual accepted recipients each own one hit and one link")
	var victim_ids := {}
	for hit in accepted:
		check(not victim_ids.has(hit.target), "no duplicate accepted target")
		victim_ids[hit.target] = true
		var victim = instance_from_id(hit.target)
		var expected := roundi(ROOSTER_AD[tier-1]*1.35*(1.3 if victim.get_meta("temporary_unit", false) else 1.0))
		check(before[hit.target]-victim.stats.health == expected and hit.effective == expected and hit.shield_damage == 0, "accepted native1.35AD and temporary1.3 multiplier")
		check(hit.cast_id == ability.context.cast_id and hit.damage_kind == "physical" and hit.packet_source == actor.get_instance_id() and hit.packet_animal_skill and hit.packet_skill_fx_owned and not hit.packet_normal_attack and hit.packet_cast_id == hit.cast_id and hit.packet_skill_mode == "rooster", "accepted real damage packet owns source, cast id and FX")
		check(hit_fx.filter(func(r):return r.target == hit.target and r.source == actor.get_instance_id() and r.family == "feather_hit").size() == 1, "hit art matches actual accepted victim")
		var matching := links.filter(func(e):return e.target == hit.target and e.cast_id == hit.cast_id)
		check(matching.size() == 1, "one link event per accepted packet")
		if matching.size() == 1:
			var link: Dictionary = matching[0]
			check(link.from.is_equal_approx(actor.get_battle_center()) and link.to.is_equal_approx(victim.get_battle_center()) and is_equal_approx(link.duration, .16) and not link.follow, "native fixed0.16s accepted path snapshot")
			check(skill_links.filter(func(r):return r.recipient == hit.target and r.family == "rooster_feather" and r.points[0].is_equal_approx(link.from) and r.points[1].is_equal_approx(link.to)).size() == 1, "actual feather path matches accepted recipient")
	for target in foes:
		if not victim_ids.has(target.get_instance_id()): check(target.stats.health == before[target.get_instance_id()], "unaccepted fourth target remains untouched")
	check(impacts == 0 and hit_packets.is_empty() and not emitted.has("release") and not emitted.has("impact") and not emitted.has("projectile") and get_nodes_in_group("battle_projectiles").is_empty(), "cast has zero ordinary impact, collision projectile or ordinary contact")
	check(int(service._state(actor).hits) == 0 and actor.stats.mana == 0 and int(service._state(actor).casts) == 1, "skill neither counts normal hits nor grants attack mana")
	check(service._visual_casts.is_empty() and events.any(func(e):return e.event == "skill_end"), "native completion clears tracked cast")
	check_art()
	await check_idle(fixture)
	check(frame_events.size() == 8 and impacts == 0, "full fallback recovery visits8 frames without normal impact")
	var record := {"action":"skill", "tier":tier, "direction":fixture.direction, "candidates":candidate_count,
		"temporary_multiplier_case":temporary, "accepted_targets":victim_ids.keys(), "frames":frame_events.keys(),
		"atlas":ROOSTER_ATLAS, "events":events.duplicate(true), "receipts":receipts.duplicate(true), "links":skill_links.duplicate(true)}
	if candidate_count == 1: coverage.append(record)
	else: edge_coverage.append(record)
	await cleanup()

func compare_preserved(current: SpriteFrames, old: SpriteFrames, clip: StringName) -> void:
	check(current.has_animation(clip), "preserved clip "+String(clip))
	if not current.has_animation(clip): return
	check(current.get_frame_count(clip) == old.get_frame_count(clip) and current.get_animation_speed(clip) == old.get_animation_speed(clip) and current.get_animation_loop(clip) == old.get_animation_loop(clip), "nonattack count/fps/loop preserved")
	for index in mini(current.get_frame_count(clip), old.get_frame_count(clip)):
		var now = current.get_frame_texture(clip, index) as AtlasTexture
		var previous = old.get_frame_texture(clip, index) as AtlasTexture
		check(now != null and previous != null, "real nonattack AtlasTexture")
		if now == null or previous == null: continue
		check(now.atlas == previous.atlas and now.region == previous.region and now.margin == previous.margin and now.filter_clip == previous.filter_clip, "nonattack art reference and region preserved")
		for key in [&"v13_draw_scale", &"v13_anchor"]:
			check(now.has_meta(key) == previous.has_meta(key) and now.get_meta(key, null) == previous.get_meta(key, null), "nonattack actual frame geometry preserved")
		check(current.get_frame_duration(clip, index) == old.get_frame_duration(clip, index), "nonattack duration preserved")

func verify_nonattack() -> void:
	case_label = "nonattack"
	check(FileAccess.get_sha256(PRESERVED) == PRESERVED_SHA, "frozen readiness-derived nonattack baseline")
	if not failures.is_empty(): return
	var baseline_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PRESERVED))
	for path in baseline_data.preserved_files: check(FileAccess.get_sha256(path) == baseline_data.preserved_files[path], "original image/import/portrait/stats hash retained: "+path)
	var units: Array = []
	var trackers: Array[Dictionary] = []
	for row in baseline_data.frames:
		check(FileAccess.get_sha256(row.path) == row.sha256, "original tier baseline unchanged")
		var old: SpriteFrames = load(row.path)
		var stats = load("res://data/units/rooster.tres").duplicate()
		stats.tier = int(row.tier)
		var current: SpriteFrames = stats.get_sprite_frames()
		var kept := 0
		for clip in old.get_animation_names():
			if String(clip).begins_with("attack_"): continue
			compare_preserved(current, old, clip)
			kept += 1
		check(kept == 21, "all21 original nonattack clips preserved")
		var unit = load("res://scenes/unit/unit.tscn").instantiate()
		unit.stats = stats
		root.add_child(unit)
		units.append(unit)
		var slot := trackers.size()
		trackers.append({"visited":{}, "loops":0})
		unit.skin.frame_changed.connect(func(): trackers[slot].visited[unit.skin.frame] = true)
		unit.skin.animation_looped.connect(func(): trackers[slot].loops += 1)
		check(unit.skin.sprite_frames == unit.stats.get_sprite_frames() and not unit.skin.has_node("StarAppearance"), "real Unit uses the requested tier art without a body outline")
	for direction in 9:
		var rear_idle := direction == 8
		var aim := Vector2.UP if rear_idle else Vector2.RIGHT.rotated(direction*PI/4.0)
		var action := &"idle" if rear_idle else &"walk"
		for i in units.size():
			trackers[i] = {"visited":{}, "loops":0}
			units[i].skin.play_action(action, aim)
			trackers[i].visited[units[i].skin.frame] = true
			check(not units[i].skin.flip_h, "native nonattack direction has no double mirror")
		var started := Time.get_ticks_msec()
		while not trackers.all(func(t):return t.loops >= 1) and Time.get_ticks_msec()-started < (5500 if rear_idle else 1400): await process_frame
		for i in units.size():
			var expected := 54 if rear_idle else 16
			check(trackers[i].visited.size() == expected and trackers[i].loops >= 1, "actual Unit full frame coverage and loop")
			nonattack_coverage.append({"tier":i+1, "clip":str(units[i].skin.animation), "frames":trackers[i].visited.size(), "loops":trackers[i].loops})
			units[i].skin.play_action(&"idle", aim)
	for unit in units: unit.queue_free()
	await process_frame
