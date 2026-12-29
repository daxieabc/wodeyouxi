extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real melee contact and native lock bite; no separate playable scene.
## --baseline keeps all mechanism cases and skips the pending reviewed-body contract.
const OUT := "res://artifacts/animal_combat_animation_20261102/reviews/crocodile_native_check_20261107"
const AD := [17, 28, 48]
const FAMILIES := {"release":"wide_bite", "projectile":"", "impact":"blunt_hit",
	"skill_release":"wide_bite", "skill_projectile":"", "skill_impact":"wide_bite", "slow":"slow_sign"}
var STATS
var actor: Node
var service: Node
var foes: Array[Node] = []
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var edge_coverage: Array[Dictionary] = []
var impacts := 0
var baseline := false
var case_label := "bootstrap"

func check(ok: bool, message: String) -> void:
	super.check(ok, case_label+": "+message)

func _run() -> void:
	check(OS.get_user_data_dir().contains("crocodile_native_check_20261107"), "isolated QA user data")
	if not failures.is_empty():
		finish()
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	# The inherited _initialize defers _run until autoloads exist. No early
	# custom-class annotations, enums or preloads may pull their dependency graph in.
	STATS = load("res://data/units/unit_stats.gd")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	var player_stats = root.get_node("PlayerStats")
	player_stats.hero_id = ""
	player_stats.design_version = "expedition_v0.3"
	player_stats.blessings.clear()
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		for direction in 8:
			await verify_attack(tier, direction)
			await verify_skill(tier, direction)
		for variant in ["boss", "immune", "shield", "zero_ad", "live_ad"]:
			await verify_skill_edge(tier, variant)
	await verify_target_selection()
	await verify_empty_and_cooldown()
	for variant in ["caster_sealed", "target_dead"]: await verify_cancel(variant)
	for variant in ["out_of_reach", "disarmed"]: await verify_attack_guard(variant)
	await verify_status_replacement()
	case_label = "summary"
	check(coverage.size() == 48, "all 3 tiers x 8 directions x attack/skill completed")
	check(edge_coverage.size() == 22, "all native boundary fixtures completed")
	var report := {"animal":"crocodile", "passed":failures.is_empty(), "baseline_only":baseline,
		"body_verified":not baseline and failures.is_empty(), "formal_ai_verified":false,
		"coverage":coverage, "edge_coverage":edge_coverage, "failures":failures,
		"body_checks_skipped":baseline, "user_data_dir":OS.get_user_data_dir()}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var suffix := "baseline" if baseline else "validation"
	var output := FileAccess.open(OUT+"/crocodile_combat_event_"+suffix+".json", FileAccess.WRITE)
	check(output != null, "event report can be written")
	if output:
		output.store_string(JSON.stringify(report, "\t"))
		output.close()
	finish()

func quiet(unit: Node) -> void:
	unit.unit_ai.enabled = false
	unit.unit_ai.set_process(false)
	unit.unit_ai.set_physics_process(false)
	unit.set_physics_process(false)
	unit.effects.set_physics_process(false)
	unit.attack_timer.stop()

func create_unit(id: String, enemy := false) -> Node:
	var unit = UNIT.instantiate()
	unit.stats = load("res://data/units/"+id+".tres").duplicate()
	unit.stats.team = STATS.Team.ENEMY if enemy else STATS.Team.PLAYER
	# Fresh arrays preserve the shared resource's native AD and other fixtures.
	var caps: Array[int] = [1000, 1000, 1000]
	unit.stats.max_health = caps
	unit.stats.attack_damage = unit.stats.attack_damage.duplicate()
	unit.stats.armor = 0
	unit.stats.magic_resist = 0
	unit.stats.permanent_health = 0
	unit.stats.permanent_attack = 0
	unit.stats.permanent_power = 0
	root.add_child(unit)
	unit.stats.health = 1000
	unit.stats.mana = 0
	unit.add_to_group("enemy_units" if enemy else "player_units")
	unit.collision_layer = 0
	unit.hurt_box.collision_layer = 0
	unit.hurt_box.collision_mask = 0
	quiet(unit)
	return unit

func place(unit: Node, center: Vector2) -> void:
	unit.position = center-Vector2(unit.stats.footprint-Vector2i.ONE)*32.0

func enemy_at(center: Vector2) -> Node:
	var enemy := create_unit("goat", true)
	place(enemy, center)
	foes.append(enemy)
	return enemy

func setup(tier: int, direction_index: int) -> Dictionary:
	foes.clear()
	receipts.clear()
	events.clear()
	emitted.clear()
	legacy_count = 0
	impacts = 0
	actor = create_unit("crocodile")
	place(actor, Vector2(400, 450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle", aim)
	actor.skin.impact.connect(func(): impacts += 1)
	var idle := {"clip":actor.skin.animation, "texture":actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, 0),
		"scale":actor.skin.scale, "offset":actor.skin.offset, "rest_rect":actor.skin.rest_body_rect, "center":actor.get_battle_center()}
	var enemy := enemy_at(actor.get_battle_center()+aim*40.0)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(_observe_service)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	var frames: SpriteFrames = actor.skin.sprite_frames
	var clip := StringName("attack_"+direction)
	var cast_clip := StringName("cast_"+direction)
	if not frames.has_animation(cast_clip): cast_clip = clip
	check(actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.attack_range == 1, "native one-cell physical melee profile")
	check(actor.get_basic_attack_damage() == AD[tier-1] and actor.stats.max_mana == 80 and actor.stats.starting_mana == 0, "native AD and mana contract")
	var row: Dictionary = FX.catalog_for(actor)
	for key in FAMILIES: check(row.get(key, "") == FAMILIES[key], "catalog slot "+key)
	for key in ["heal", "shield", "zone", "cleanse", "armor_break", "disarm"]:
		check(row.get(key, "").is_empty(), "no invented "+key+" effect")
	if not baseline:
		check(frames.has_animation(clip), "native reviewed attack direction exists")
		if frames.has_animation(clip):
			check(frames.get_frame_count(clip) == 8 and not frames.get_animation_loop(clip), "eight nonlooping reviewed frames")
			check(int(frames.get_meta("impact_frames", {}).get(String(clip), -1)) == 4, "contact metadata is frame4")
			if frames.get_frame_count(clip) > 4:
				var texture = frames.get_frame_texture(clip, 4)
				check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"), "actual reviewed attack atlas consumed")
	return {"enemy":enemy, "aim":aim, "direction":direction, "idle":idle, "cast_clip":cast_clip}

func prepare() -> void:
	service.prepare_team([actor], foes, "crocodile_native_qa")

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() != FX: return
	receipts.append({"node_id":node.get_instance_id(), "kind":node.kind, "family":node.effect_key,
		"source":node.source_id, "target":node.target_id, "at":Time.get_ticks_msec(), "physics_frame":Engine.get_physics_frames(),
		"frame":actor.skin.frame, "clip":str(actor.skin.animation), "action":str(actor.skin.current_action), "facing":str(node.facing)})
	_record_ready_effect.call_deferred(node.get_instance_id())

func _record_ready_effect(id: int) -> void:
	var effect = instance_from_id(id)
	if not is_instance_valid(effect) or effect.get_script() != FX: return
	for receipt in receipts:
		if receipt.node_id != id: continue
		receipt.merge({"resource":str(effect._descriptor.get("resource", "")), "position":effect.global_position,
			"layers":effect.layers.size(), "rotation":effect.global_rotation,
			"nearest":effect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST}, true)
		break

func packet_of(target: Node) -> Dictionary:
	var packet: Dictionary = target.get_meta("lethal_source", {})
	var reference := packet.get("actor") as WeakRef
	var owner = reference.get_ref() if reference else null
	return {"source":owner.get_instance_id() if is_instance_valid(owner) else 0,
		"normal_attack":bool(packet.get("normal_attack", false)), "animal_skill":bool(packet.get("animal_skill", false)),
		"skill_fx_owned":bool(packet.get("skill_fx_owned", false)), "cast_id":int(packet.get("cast_id", 0)),
		"skill_mode":str(packet.get("skill_mode", "")), "damage_kind":str(packet.get("damage_kind", ""))}

func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	events.append({"event":event, "target":target.get_instance_id() if is_instance_valid(target) else 0,
		"key":str(context.get("key", "")), "cast_id":int(context.get("cast_id", 0)), "token":str(context.get("token", "")),
		"effective":int(context.get("effective", 0)), "shield_damage":int(context.get("shield_damage", 0)),
		"damage_kind":str(context.get("damage_kind", "")), "duration":float(context.get("duration", 0.0)),
		"frame":actor.skin.frame, "clip":str(actor.skin.animation), "action":str(actor.skin.current_action),
		"health":target.stats.health if is_instance_valid(target) else -1,
		"attack_slow":target.effects.strongest("attack_slow") if is_instance_valid(target) else 0.0,
		"packet":packet_of(target) if is_instance_valid(target) else {}})

func live_fx() -> Array:
	return get_nodes_in_group("animal_combat_fx").filter(func(effect):return is_instance_valid(effect) and not effect.is_queued_for_deletion())

func cleanup() -> void:
	if node_added.is_connected(observe): node_added.disconnect(observe)
	quiet(actor)
	service.stop()
	await process_frame
	check(live_fx().is_empty() and service._visual_casts.is_empty() and service._visual_effects.is_empty(), "service stop clears tracked and rendered effects")
	service.queue_free()
	actor.queue_free()
	for unit in foes: unit.queue_free()
	for projectile in get_nodes_in_group("battle_projectiles"): projectile.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "no leaked effect or projectile after teardown")

func check_art() -> void:
	for receipt in receipts:
		check(receipt.get("resource", "") == "res://assets/effects/animal_combat/"+receipt.family+".tres", "real exported effect resource: "+receipt.family)
		check(int(receipt.get("layers", 0)) > 0 and bool(receipt.get("nearest", false)) and is_zero_approx(float(receipt.get("rotation", 1.0))), "nearest pixel layers without rotating the baked atlas")

func check_idle(fixture: Dictionary) -> void:
	var started := Time.get_ticks_msec()
	while actor.skin.current_action != &"idle" and Time.get_ticks_msec()-started < 1200: await process_frame
	var idle: Dictionary = fixture.idle
	check(actor.skin.current_action == &"idle" and actor.skin.facing == StringName(fixture.direction), "returns to actual idle facing")
	check(actor.skin.sprite_frames.get_frame_texture(idle.clip, 0) == idle.texture, "original standing texture identity retained")
	check(actor.skin.scale.is_equal_approx(idle.scale) and actor.skin.offset.is_equal_approx(idle.offset), "original idle scale and offset restored")
	check(actor.skin.rest_body_rect.is_equal_approx(idle.rest_rect) and actor.get_battle_center().is_equal_approx(idle.center), "standing bounds and gameplay center unchanged")

func verify_attack(tier: int, direction_index: int) -> void:
	case_label = "attack:%d:%d" % [tier, direction_index]
	var fixture := setup(tier, direction_index)
	var enemy: Node = fixture.enemy
	prepare()
	await process_frame
	node_added.connect(observe)
	check(actor.detect_range.is_unit_in_range(enemy, actor.global_position), "real enemy inside melee reach")
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, enemy)
	state.enter()
	actor.attack_timer.stop()
	check(enemy.stats.health == 1000 and actor.stats.mana == 0 and receipts.is_empty(), "no packet before action begins")
	actor.skin.play_action(&"attack", fixture.aim, .28)
	var started := Time.get_ticks_msec()
	var precontact_samples := 0
	while int(emitted.get("release", 0)) == 0 and Time.get_ticks_msec()-started < 1000:
		check(enemy.stats.health == 1000 and actor.stats.mana == 0 and not emitted.has("impact"), "no damage, mana or contact before body impact")
		precontact_samples += 1
		await process_frame
	await process_frame
	var releases := receipts.filter(func(r):return r.kind == "release")
	var hits := receipts.filter(func(r):return r.kind == "impact")
	check(releases.size() == 1 and hits.size() == 1 and impacts == 1, "one real melee release, accepted impact and body signal")
	if releases.size() == 1:
		check(releases[0].family == "wide_bite" and releases[0].source == actor.get_instance_id() and releases[0].facing == fixture.direction, "caster owns directional wide-bite release")
		if not baseline: check(releases[0].frame == 4 and releases[0].clip == "attack_"+fixture.direction and releases[0].action == "attack" and precontact_samples > 0, "reviewed contact4 owns the damage deadline")
	if hits.size() == 1:
		check(hits[0].family == "blunt_hit" and hits[0].source == enemy.get_instance_id() and hits[0].target == enemy.get_instance_id(), "ordinary contact art is victim-owned")
		if releases.size() == 1: check(hits[0].physics_frame == releases[0].physics_frame and hits[0].frame == releases[0].frame, "melee contact is synchronous with release, without flight")
	var packet := packet_of(enemy)
	check(packet.source == actor.get_instance_id() and packet.normal_attack and not packet.animal_skill and packet.damage_kind == "physical", "actual accepted packet attributes physical attack to crocodile")
	check(1000-enemy.stats.health == AD[tier-1] and actor.stats.mana == STATS.MANA_PER_ATTACK and int(service._state(actor).hits) == 1, "one native tier damage packet, original-hit count and release mana")
	check(enemy.effects.debuffs.is_empty() and events.is_empty() and actor.effects.buffs.is_empty(), "ordinary bite invents no lock-bite slow or passive")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "melee has no projectile or duplicate legacy effect")
	check_art()
	await check_idle(fixture)
	state.exit()
	coverage.append({"tier":tier, "direction":fixture.direction, "action":"attack", "damage":1000-enemy.stats.health,
		"expected":AD[tier-1], "precontact_samples":precontact_samples, "packet":packet, "receipts":receipts.duplicate(true)})
	await cleanup()

func native_cast() -> Node:
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	return ability

func await_release(ability: Node) -> void:
	var started := Time.get_ticks_msec()
	while is_instance_valid(ability) and not ability._released and Time.get_ticks_msec()-started < 1500: await process_frame
	check(is_instance_valid(ability) and ability._released, "real native ability reaches release deadline")
	await process_frame

func skill_damage(tier: int, attack: float) -> int:
	return roundi(attack*(1.8+.3*(tier-1)))

func check_skill_contract(ability: Node, fixture: Dictionary, target: Node, expected: int, slow: float, shield_only := false) -> void:
	var releases := receipts.filter(func(r):return r.kind == "cast_resolve")
	var hits := receipts.filter(func(r):return r.kind == "skill_hit")
	var statuses := receipts.filter(func(r):return r.kind == "status")
	check(releases.size() == 1, "one native cast release")
	if releases.size() == 1:
		check(releases[0].family == "wide_bite" and releases[0].source == actor.get_instance_id() and releases[0].target == actor.get_instance_id() and releases[0].facing == fixture.direction, "native release art belongs to caster and aimed direction")
		if not baseline: check(releases[0].clip == String(fixture.cast_clip) and releases[0].action == "cast" and releases[0].frame in [4, 5], "native deadline uses reviewed cast or attack fallback contact/recovery frame")
	check(hits.size() == (1 if expected > 0 else 0), "skill hit exists only for accepted health or shield damage")
	if hits.size() == 1:
		check(hits[0].family == "wide_bite" and hits[0].source == actor.get_instance_id() and hits[0].target == target.get_instance_id(), "skill bite belongs to actual caster and recipient")
	var hit_events := events.filter(func(e):return e.event == "skill_hit")
	check(hit_events.size() == hits.size(), "rendered skill contacts match accepted service packets")
	if hit_events.size() == 1:
		var hit: Dictionary = hit_events[0]
		check(hit.target == target.get_instance_id() and hit.cast_id == ability.context.cast_id and hit.damage_kind == "physical", "accepted service hit carries target, cast id and physical type")
		check(hit.effective == (0 if shield_only else expected) and hit.shield_damage == (expected if shield_only else 0), "service reports actual health and shield loss separately")
		if not shield_only:
			check(hit.packet.source == actor.get_instance_id() and not hit.packet.normal_attack and hit.packet.animal_skill and hit.packet.skill_fx_owned and hit.packet.cast_id == ability.context.cast_id and hit.packet.skill_mode == "crocodile" and hit.packet.damage_kind == "physical", "real damage source suppresses duplicate ordinary-hit art")
	check(is_equal_approx(target.effects.strongest("attack_slow"), slow) and is_zero_approx(target.effects.strongest("move_slow")), "native slow changes attack speed only")
	check(statuses.size() == (1 if slow > 0.0 else 0), "slow art follows an actually accepted control status")
	if slow > 0.0:
		check(is_equal_approx(target.effects.debuffs.get("animal_crocodile", {}).get("time", 0.0), 2.0), "lock-bite status retains two-second duration")
		if statuses.size() == 1: check(statuses[0].family == "slow_sign" and statuses[0].source == actor.get_instance_id() and statuses[0].target == target.get_instance_id(), "status marker follows the actual recipient")
	for event in events:
		if event.event in ["cast_resolve", "skill_hit"]: check(event.cast_id == ability.context.cast_id, "release and damage share native cast_id")
	check(impacts == 0 and not emitted.has("release") and not emitted.has("impact") and not emitted.has("projectile") and not emitted.has("skill_link"), "cast creates no ordinary impact, projectile or invented link")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0 and int(service._state(actor).hits) == 0 and actor.stats.mana == 0, "skill does not duplicate normal-hit count, mana or legacy art")
	check_art()

func expire_slow(target: Node, original_interval: float) -> void:
	target.effects.tick(1.99)
	service.tick(1.99)
	check(target.effects.debuffs.has("animal_crocodile") and live_fx().any(func(f):return f.kind == "status"), "real slow and marker persist before their deadline")
	target.effects.tick(.02)
	service.tick(.02)
	await process_frame
	check(not target.effects.debuffs.has("animal_crocodile") and is_zero_approx(target.effects.strongest("attack_slow")) and is_equal_approx(target.get_attack_interval(), original_interval), "two-second expiry restores attack interval")
	check(events.any(func(e):return e.event == "status_end") and not live_fx().any(func(f):return f.kind == "status") and service._visual_effects.is_empty(), "status_end removes real marker and tracking")

func verify_skill(tier: int, direction_index: int) -> void:
	case_label = "skill:%d:%d" % [tier, direction_index]
	var fixture := setup(tier, direction_index)
	var enemy: Node = fixture.enemy
	prepare()
	await process_frame
	node_added.connect(observe)
	var interval: float = enemy.get_attack_interval()
	var ability := native_cast()
	check(actor.skin.current_action == &"cast" and actor.skin.animation == fixture.cast_clip, "real ability starts the resolved directional body clip")
	await create_timer(.08).timeout
	check(enemy.stats.health == 1000 and enemy.effects.debuffs.is_empty() and not emitted.has("cast_resolve") and not emitted.has("skill_hit"), "windup has no premature damage, status or release")
	await await_release(ability)
	var expected := skill_damage(tier, AD[tier-1])
	check(1000-enemy.stats.health == expected, "native tier180/210/240percent physical damage")
	check(is_equal_approx(enemy.get_attack_interval(), interval/.8), "20percent slow has the actual reciprocal attack-interval effect")
	check_skill_contract(ability, fixture, enemy, expected, .20)
	check(not service.can_start_skill(actor), "actual five-second minimum interval already active")
	await check_idle(fixture)
	await expire_slow(enemy, interval)
	coverage.append({"tier":tier, "direction":fixture.direction, "action":"skill", "damage":1000-enemy.stats.health,
		"expected":expected, "initial_attack_interval":interval, "receipts":receipts.duplicate(true), "events":events.duplicate(true)})
	await cleanup()

func verify_skill_edge(tier: int, variant: String) -> void:
	case_label = variant+":"+str(tier)
	var fixture := setup(tier, 0)
	var enemy: Node = fixture.enemy
	var original_ad: float = actor.get_basic_attack_damage()
	var expected := skill_damage(tier, original_ad)
	var slow := .20
	if variant == "boss": enemy.stats.is_boss = true; slow = .15
	if variant == "immune": enemy.effects.add_buff("qa_immunity", {"control_immune":1.0}, 10.0); slow = 0.0
	if variant == "shield": check(enemy.effects.add_shield("qa_plain_shield", 500, 10.0, enemy), "plain real shield applied")
	if variant == "zero_ad": actor.stats.attack_damage[tier-1] = 0; expected = 0
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	if variant == "live_ad":
		check(is_equal_approx(float(ability.context.damage), original_ad), "start context records original AD")
		actor.stats.attack_damage[tier-1] += 11
		expected = skill_damage(tier, original_ad+11)
		# Crocodile uses live _ad at resolution, and physical damage ignores AP.
		actor.stats.ability_power = 999
	await await_release(ability)
	check(1000-enemy.stats.health == (0 if variant == "shield" else expected), "native boundary accepted health damage")
	if variant == "shield": check(enemy.effects.shield_total() == 500-expected, "shield-only bite consumes real shield and keeps HP")
	if variant == "immune": check(not enemy.effects.debuffs.has("animal_crocodile") and service._visual_effects.is_empty(), "immunity rejects both control keys and tracking")
	check_skill_contract(ability, fixture, enemy, expected, slow, variant == "shield")
	edge_coverage.append({"case":variant, "tier":tier, "expected":expected, "health_loss":1000-enemy.stats.health,
		"shields":enemy.effects.shield_total(), "context_damage":ability.context.damage, "live_ad":service._ad(actor),
		"slow":enemy.effects.strongest("attack_slow"), "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup()

func verify_target_selection() -> void:
	case_label = "target_selection_and_live_recipient"
	var fixture := setup(1, 0)
	var origin: Vector2 = actor.get_battle_center()
	var near: Node = fixture.enemy
	var selected := enemy_at(origin+Vector2(96, 0))
	prepare()
	actor.target_finder.target = selected
	check(service._current(actor, 96.0) == selected, "current enemy at exact96px wins over nearer enemy")
	place(selected, origin+Vector2(96.1, 0))
	check(service._current(actor, 96.0) == near, "current enemy just beyond96px falls back to nearest live enemy")
	place(selected, origin+Vector2(96, 0))
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	check(service._ref(ability.context.target) == selected, "native ability captures current target reference")
	place(selected, origin+Vector2(300, 0))
	actor.target_finder.target = near
	await await_release(ability)
	check(near.stats.health == 1000 and 1000-selected.stats.health == skill_damage(1, AD[0]), "resolution retains captured living target even after leaving range and changing current target")
	check_skill_contract(ability, fixture, selected, skill_damage(1, AD[0]), .20)
	var hits := receipts.filter(func(r):return r.kind == "skill_hit")
	if hits.size() == 1: check(hits[0].position.distance_to(selected.get_battle_center()) < 80.0, "recipient art follows current target location, not start point")
	edge_coverage.append({"case":"target_selection_and_live_recipient", "range":96, "release_distance":300,
		"captured_target":selected.get_instance_id(), "new_current_target":near.get_instance_id(), "events":events.duplicate(true)})
	await cleanup()

func verify_empty_and_cooldown() -> void:
	case_label = "empty_cooldown_and_locks"
	var fixture := setup(1, 0)
	service.prepare_team([actor], [], "crocodile_empty_qa")
	actor.target_finder.target = null
	await process_frame
	node_added.connect(observe)
	check(not service.can_start_skill(actor), "empty encounter has no legal skill")
	var empty := native_cast()
	check(empty.context.is_empty() and events.is_empty() and receipts.is_empty(), "empty use invents no cast packet")
	place(fixture.enemy, actor.get_battle_center()+Vector2(97, 0))
	prepare()
	check(not service.can_start_skill(actor), "outside96px blocks current and fallback candidates")
	place(fixture.enemy, actor.get_battle_center()+Vector2(40, 0))
	var ability := native_cast()
	await await_release(ability)
	check(not service.can_start_skill(actor), "successful skill establishes minimum interval")
	service.tick(4.99)
	check(not service.can_start_skill(actor), "cannot recast before five simulation seconds")
	service.tick(.02)
	check(service.can_start_skill(actor), "live in-range target permits recast after five seconds")
	actor.effects.cast_locked = true
	check(not service.can_start_skill(actor), "cast lock prevents new start")
	actor.effects.cast_locked = false
	actor.effects.add_debuff("qa_silence", {"silenced":1.0}, 10.0)
	check(not service.can_start_skill(actor), "real silence prevents new start")
	actor.effects.debuffs.erase("qa_silence")
	edge_coverage.append({"case":"empty_cooldown_and_locks", "events":events.duplicate(true)})
	await cleanup()

func verify_cancel(variant: String) -> void:
	case_label = variant
	var fixture := setup(1, 0)
	var alternate := enemy_at(actor.get_battle_center()+Vector2(55, 0))
	prepare()
	actor.target_finder.target = fixture.enemy
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	if variant == "caster_sealed": actor.effects.add_debuff("qa_seal", {"enemy_seal":1.0}, 10.0)
	else: fixture.enemy.stats.health = 0
	await create_timer(.4).timeout
	check(not ability._released and alternate.stats.health == 1000, "invalid windup cancels without choosing another victim")
	if variant == "caster_sealed": check(fixture.enemy.stats.health == 1000, "sealed caster never commits skill damage")
	check(events.any(func(e):return e.event == "cancel") and not events.any(func(e):return e.event in ["cast_resolve", "skill_hit", "status"]), "cancel produces no release, accepted hit or status")
	check(live_fx().is_empty() and service._visual_casts.is_empty() and service._visual_effects.is_empty(), "cancel leaves no cosmetic ownership")
	edge_coverage.append({"case":variant, "events":events.duplicate(true)})
	await cleanup()

func verify_attack_guard(variant: String) -> void:
	case_label = "attack_guard:"+variant
	var fixture := setup(1, 0)
	prepare()
	await process_frame
	node_added.connect(observe)
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, fixture.enemy)
	state.enter()
	actor.attack_timer.stop()
	# Old one-frame placeholder emits synchronously. Baseline moves/blocks before
	# that signal; reviewed full mode applies the same change during windup.
	if not baseline: actor.skin.play_action(&"attack", fixture.aim, .28)
	if variant == "out_of_reach": place(fixture.enemy, actor.get_battle_center()+Vector2(400, 0))
	else: actor.effects.add_debuff("qa_disarm", {"disarmed":1.0}, 10.0)
	if baseline: actor.skin.play_action(&"attack", fixture.aim, .28)
	await check_idle(fixture)
	check(impacts == 1 and fixture.enemy.stats.health == 1000 and actor.stats.mana == 0 and receipts.is_empty(), "real contact gate refuses unreachable or disarmed attack")
	check(int(service._state(actor).hits) == 0, "cancelled ordinary contact does not count as a hit")
	state.exit()
	edge_coverage.append({"case":"attack_guard_"+variant, "change_timing":"before_placeholder_signal" if baseline else "during_reviewed_windup", "impacts":impacts})
	await cleanup()

func verify_status_replacement() -> void:
	case_label = "strongest_slow_and_cleanse"
	var fixture := setup(1, 0)
	var enemy: Node = fixture.enemy
	enemy.effects.add_debuff("qa_stronger_slow", {"attack_slow":.35}, 10.0)
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await await_release(ability)
	check(is_equal_approx(enemy.effects.debuffs.animal_crocodile.values.attack_slow, .20) and is_equal_approx(enemy.effects.strongest("attack_slow"), .35), "lock bite retains its own20percent entry without stacking over stronger slow")
	check(enemy.effects.cleanse(), "real cleanse removes existing slow entries")
	service.tick(.01)
	await process_frame
	check(enemy.effects.debuffs.is_empty() and service._visual_effects.is_empty() and not live_fx().any(func(f):return f.kind == "status"), "actual cleanse removes status marker before timed expiry")
	edge_coverage.append({"case":"strongest_slow_and_cleanse", "events":events.duplicate(true)})
	await cleanup()
