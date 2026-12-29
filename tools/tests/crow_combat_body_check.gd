extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Native feather collision, on-hit healing reduction and settlement-only salvage.
## --baseline checks three tiers in one direction; no reviewed-body claim.
const OUT := "res://artifacts/animal_combat_animation_20261102/reviews/crow_native_check_20261107"
const AD := [7, 12, 21]
const REDUCTION := [.30, .50, .70]
const FAMILIES := {"release":"throw_release", "projectile":"crow_feather", "impact":"feather_hit",
	"healing_reduction":"wither_feather_sign", "status":"wither_feather_sign"}
var STATS
var actor: Node
var service: Node
var foes: Array[Node] = []
var extras: Array[Node] = []
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var hit_packets: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var edge_coverage: Array[Dictionary] = []
var impacts := 0
var baseline := false
var case_label := "bootstrap"

func check(ok: bool, message: String) -> void:
	super.check(ok, case_label+": "+message)

func _run() -> void:
	check(OS.get_user_data_dir().contains("crow_native_check_20261107"), "isolated QA user data")
	if not failures.is_empty():
		finish()
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	# Inherited _initialize calls _run deferred; custom-class dependencies must
	# load after autoloads, never through early enum references or annotations.
	STATS = load("res://data/units/unit_stats.gd")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	var player = root.get_node("PlayerStats")
	player.hero_id = ""
	player.design_version = "expedition_v0.3"
	player.blessings.clear()
	player.run_id = "crow_native_isolated_qa"
	player.room_passive_claims.clear()
	player.animal_utility_state.clear()
	player.bench_items_info.clear()
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		for direction in ([0] if baseline else range(8)): await verify_attack(tier, direction)
		for variant in ["shield_only", "refresh", "zero_ad"]: await verify_hit_edge(tier, variant)
	for variant in ["control_immune", "owner_sealed_in_flight"]: await verify_hit_edge(3, variant)
	for variant in ["non_normal", "extra_attack", "animal_proc", "reflection", "companion_link"]: await verify_source_filter(variant)
	await verify_lower_tier_replacement()
	await verify_cleanse()
	for variant in ["positive", "normal_room", "unmarked", "other_killer", "temporary", "defeat", "missing_party"]: await verify_salvage(variant)
	case_label = "summary"
	check(coverage.size() == (3 if baseline else 24), "all expected native attack tier/direction cases completed")
	check(edge_coverage.size() == 25, "all crow boundary and settlement cases completed")
	var report := {"animal":"crow", "passed":failures.is_empty(), "baseline_only":baseline,
		"body_verified":not baseline and failures.is_empty(), "formal_ai_verified":false,
		"active_skill_present":false, "coverage":coverage, "edge_coverage":edge_coverage,
		"failures":failures, "user_data_dir":OS.get_user_data_dir()}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var output := FileAccess.open(OUT+"/crow_combat_event_"+("baseline" if baseline else "validation")+".json", FileAccess.WRITE)
	check(output != null, "report can be written")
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
	enemy.stats.health = 800
	enemy.hurt_box.hurt.connect(_observe_hurt.bind(enemy))
	foes.append(enemy)
	return enemy

func setup(tier: int, direction_index: int) -> Dictionary:
	foes.clear()
	extras.clear()
	receipts.clear()
	events.clear()
	hit_packets.clear()
	emitted.clear()
	legacy_count = 0
	impacts = 0
	actor = create_unit("crow")
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	place(actor, Vector2(400, 450))
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle", aim)
	actor.skin.impact.connect(func(): impacts += 1)
	var idle := {"clip":actor.skin.animation, "texture":actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, 0),
		"scale":actor.skin.scale, "offset":actor.skin.offset, "rest_rect":actor.skin.rest_body_rect, "center":actor.get_battle_center()}
	var enemy := enemy_at(actor.get_battle_center()+aim*180.0)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(_observe_service)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(not actor.stats.is_melee() and not actor.stats.uses_magic_attack() and actor.stats.attack_range == 4, "native four-cell physical ranged profile")
	check(actor.get_basic_attack_damage() == AD[tier-1], "unmodified native tier AD")
	check(actor.stats.max_mana == 0 and actor.stats.starting_mana == 0 and actor.stats.ability == null, "crow has passive only, no active ability or mana")
	check(actor.stats.ranged_attack.resource_path == "res://scenes/_projectiles/crow_feather.tscn", "real feather collision scene retained")
	var row: Dictionary = FX.catalog_for(actor)
	for key in FAMILIES: check(row.get(key, "") == FAMILIES[key], "catalog slot "+key)
	for key in ["skill", "cast_windup", "skill_release", "skill_projectile", "skill_impact", "zone", "income"]:
		check(row.get(key, "").is_empty(), "no invented active or settlement combat effect: "+key)
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.has_animation(clip), "native reviewed direction exists")
		if frames.has_animation(clip):
			check(frames.get_frame_count(clip) == 8 and not frames.get_animation_loop(clip), "eight reviewed nonlooping attack frames")
			check(int(frames.get_meta("impact_frames", {}).get(String(clip), -1)) == 4, "authored release is contact4")
			if frames.get_frame_count(clip) > 4:
				var texture = frames.get_frame_texture(clip, 4)
				check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"), "actual reviewed crow atlas consumed")
	return {"enemy":enemy, "aim":aim, "direction":direction, "idle":idle}

func prepare() -> void:
	var allies: Array = [actor]
	allies.append_array(extras)
	service.prepare_team(allies, foes, "crow_native_qa:"+case_label)

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() != FX: return
	receipts.append({"node_id":node.get_instance_id(), "kind":node.kind, "family":node.effect_key,
		"source":node.source_id, "target":node.target_id, "token":node.token, "at":Time.get_ticks_msec(),
		"frame":actor.skin.frame, "clip":str(actor.skin.animation), "action":str(actor.skin.current_action), "facing":str(node.facing)})
	_record_ready_effect.call_deferred(node.get_instance_id())

func _record_ready_effect(id: int) -> void:
	var effect = instance_from_id(id)
	if not is_instance_valid(effect) or effect.get_script() != FX: return
	for receipt in receipts:
		if receipt.node_id != id: continue
		receipt.merge({"resource":str(effect._descriptor.get("resource", "")), "position":effect.global_position,
			"layers":effect.layers.size(), "rotation":effect.global_rotation, "scale":effect.scale,
			"nearest":effect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST}, true)
		break

func _observe_hurt(damage: float, source: Dictionary, target: Node) -> void:
	var reference := source.get("actor") as WeakRef
	var owner = reference.get_ref() if reference else null
	hit_packets.append({"damage":damage, "recipient":target.get_instance_id(), "source":owner.get_instance_id() if is_instance_valid(owner) else 0,
		"normal_attack":bool(source.get("normal_attack", false)), "damage_kind":str(source.get("damage_kind", "")),
		"health_after":target.stats.health, "shields_after":target.effects.shield_total(),
		"reduction_after":target.effects.strongest("healing_reduction"), "at":Time.get_ticks_msec()})

func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	var target = context.get("target")
	events.append({"event":event, "source":owner.get_instance_id() if is_instance_valid(owner) else 0,
		"target":target.get_instance_id() if is_instance_valid(target) else 0, "key":str(context.get("key", "")),
		"duration":float(context.get("duration", 0.0)), "token":str(context.get("token", "")),
		"health":target.stats.health if is_instance_valid(target) else -1,
		"reduction":target.effects.strongest("healing_reduction") if is_instance_valid(target) else 0.0})

func live_fx() -> Array:
	return get_nodes_in_group("animal_combat_fx").filter(func(f):return is_instance_valid(f) and not f.is_queued_for_deletion())

func status_fx() -> Array:
	return live_fx().filter(func(f):return f.kind == "status" and f.effect_key == "wither_feather_sign")

func cleanup() -> void:
	if node_added.is_connected(observe): node_added.disconnect(observe)
	service.stop()
	await process_frame
	check(live_fx().is_empty() and service._visual_casts.is_empty() and service._visual_effects.is_empty(), "service stop clears actual effect ownership")
	service.queue_free()
	for unit in [actor]+extras+foes:
		if is_instance_valid(unit): unit.queue_free()
	for projectile in get_nodes_in_group("battle_projectiles"): projectile.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "fixture teardown leaves no art or projectile")

func check_art() -> void:
	for receipt in receipts:
		check(receipt.get("resource", "") == "res://assets/effects/animal_combat/"+receipt.family+".tres", "actual exported resource: "+receipt.family)
		check(int(receipt.get("layers", 0)) > 0 and bool(receipt.get("nearest", false)) and is_zero_approx(float(receipt.get("rotation", 1.0))), "nearest effect layers do not rotate baked atlas")

func check_idle(fixture: Dictionary) -> void:
	var started := Time.get_ticks_msec()
	while actor.skin.current_action != &"idle" and Time.get_ticks_msec()-started < 1200: await process_frame
	var idle: Dictionary = fixture.idle
	check(actor.skin.current_action == &"idle" and actor.skin.facing == StringName(fixture.direction), "returns to true idle facing")
	check(actor.skin.sprite_frames.get_frame_texture(idle.clip, 0) == idle.texture, "original standing texture retained")
	check(actor.skin.scale.is_equal_approx(idle.scale) and actor.skin.offset.is_equal_approx(idle.offset), "original idle scale and offset retained")
	check(actor.skin.rest_body_rect.is_equal_approx(idle.rest_rect) and actor.get_battle_center().is_equal_approx(idle.center), "original standing bounds and gameplay center retained")

func shot(target: Node, aim: Vector2, seal_owner := false) -> Dictionary:
	var health_before: int = target.stats.health
	var shields_before: int = target.effects.shield_total()
	var reduction_before: float = target.effects.strongest("healing_reduction")
	var packet_before := hit_packets.size()
	var release_before: int = int(emitted.get("release", 0))
	var impact_before: int = int(emitted.get("impact", 0))
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, target)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack", aim, .28)
	var started := Time.get_ticks_msec()
	while int(emitted.get("release", 0)) == release_before and Time.get_ticks_msec()-started < 1200:
		check(target.stats.health == health_before and is_equal_approx(target.effects.strongest("healing_reduction"), reduction_before), "no damage or passive before body release")
		await process_frame
	var projectiles := get_nodes_in_group("battle_projectiles")
	check(projectiles.size() == 1 and int(emitted.get("release", 0)) == release_before+1, "one real projectile on native release")
	check(target.stats.health == health_before and target.effects.shield_total() == shields_before and hit_packets.size() == packet_before and int(emitted.get("impact", 0)) == impact_before, "release is not ranged contact")
	var flight := {"observed":false}
	if projectiles.size() == 1:
		var projectile = projectiles[0]
		var presentation = projectile.get_node_or_null("AttackPresentation")
		check(projectile.scene_file_path == "res://scenes/_projectiles/crow_feather.tscn" and projectile.speed == 370, "original feather scene and speed370 preserved")
		check(is_equal_approx(projectile.hitbox.get_node("CollisionShape2D").shape.radius, 4.0), "original four-pixel physical hitbox retained")
		check(projectile.hitbox.damage == actor.get_basic_attack_damage() and projectile.hitbox.source.get("damage_kind", "") == "physical", "real projectile carries native physical AD")
		check(is_instance_valid(presentation) and presentation.get_script() == FX and presentation.effect_key == "crow_feather" and presentation.scale.is_equal_approx(Vector2(.9, .9)), "actual projectile uses approved crow feather at catalog scale")
		for child_name in ["Outline", "Feather", "Quill"]: check(not projectile.get_node(child_name).visible, "legacy scene polygon hidden after replacement exists")
		if seal_owner: actor.effects.add_debuff("qa_owner_seal", {"enemy_seal":1.0}, 10.0)
		var start: Vector2 = projectile.global_position
		var physics_before := Engine.get_physics_frames()
		var process_before := Engine.get_process_frames()
		var samples: Array[Dictionary] = []
		for index in 2:
			await physics_frame
			await process_frame
			var tick_live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
			samples.append({"physics_frame":Engine.get_physics_frames(), "process_frame":Engine.get_process_frames(),
				"alive":tick_live, "position":projectile.global_position if tick_live else Vector2.ZERO,
				"health":target.stats.health, "packets":hit_packets.size()})
			if not tick_live: break
		var live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
		var moved: float = projectile.global_position.distance_to(start) if live else -1.0
		check(live and samples.size() == 2 and Engine.get_physics_frames()-physics_before >= 2 and moved > 0.0, "feather advances across two completed physics ticks")
		check(target.stats.health == health_before and target.effects.shield_total() == shields_before and hit_packets.size() == packet_before and is_equal_approx(target.effects.strongest("healing_reduction"), reduction_before), "precontact flight has no early damage, absorption or healing reduction")
		flight = {"observed":true, "projectile_id":projectile.get_instance_id() if live else 0,
			"physics_before":physics_before, "physics_after":Engine.get_physics_frames(), "process_before":process_before,
			"process_after":Engine.get_process_frames(), "position_before":start, "displacement":moved, "samples":samples}
	started = Time.get_ticks_msec()
	while hit_packets.size() == packet_before and Time.get_ticks_msec()-started < 1800: await process_frame
	await process_frame
	check(hit_packets.size() == packet_before+1, "one actual HurtBox collision packet")
	check(get_nodes_in_group("battle_projectiles").is_empty(), "actual collision removes its projectile")
	state.exit()
	return {"health_before":health_before, "shields_before":shields_before, "flight":flight}

func verify_attack(tier: int, direction: int) -> void:
	case_label = "attack:%d:%d" % [tier, direction]
	var fixture := setup(tier, direction)
	var enemy: Node = fixture.enemy
	prepare()
	check(not service.can_gain_mana(actor) and not service.can_start_skill(actor) and service.start_skill(actor).is_empty(), "passive-only crow cannot invent a native cast")
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy, actor.global_position), "target inside real ranged reach")
	node_added.connect(observe)
	var result := await shot(enemy, fixture.aim)
	var release := receipts.filter(func(r):return r.kind == "release")
	var flight := receipts.filter(func(r):return r.kind == "projectile")
	var impact := receipts.filter(func(r):return r.kind == "impact")
	var status := receipts.filter(func(r):return r.kind == "status")
	check(release.size() == 1 and flight.size() == 1 and impact.size() == 1 and status.size() == 1 and impacts == 1, "one release, feather, accepted contact, passive marker and body signal")
	if release.size() == 1:
		check(release[0].family == "throw_release" and release[0].source == actor.get_instance_id() and release[0].facing == fixture.direction, "release belongs to crow and its target direction")
		if not baseline: check(release[0].frame == 4 and release[0].clip == "attack_"+fixture.direction and release[0].action == "attack", "reviewed frame4 releases the feather")
	if flight.size() == 1: check(flight[0].family == "crow_feather" and flight[0].source == actor.get_instance_id() and flight[0].target == result.flight.get("projectile_id", -1) and flight[0].facing == fixture.direction, "feather art follows actual projectile ownership and direction")
	if impact.size() == 1: check(impact[0].family == "feather_hit" and impact[0].source == enemy.get_instance_id() and impact[0].target == enemy.get_instance_id(), "ordinary hit art is victim-owned")
	if status.size() == 1: check(status[0].family == "wither_feather_sign" and status[0].source == actor.get_instance_id() and status[0].target == enemy.get_instance_id(), "passive mark attributes crow and actual victim")
	if hit_packets.size() == 1:
		check(hit_packets[0].source == actor.get_instance_id() and hit_packets[0].recipient == enemy.get_instance_id() and hit_packets[0].normal_attack and hit_packets[0].damage_kind == "physical", "real collision source is original physical crow attack")
		if release.size() == 1: check(hit_packets[0].at > release[0].at, "real contact happens after flight, not at release frame")
	check(result.health_before-enemy.stats.health == AD[tier-1] and int(service._state(actor).hits) == 1 and actor.stats.mana == 0, "one native tier hit, one hit count and no invented mana")
	check(enemy.effects.debuffs.size() == 1 and enemy.effects.debuffs.has("animal_crow") and is_equal_approx(enemy.effects.strongest("healing_reduction"), REDUCTION[tier-1]), "correct tier healing reduction, no poison or extra debuff")
	check(is_equal_approx(enemy.effects.debuffs.get("animal_crow", {}).get("time", 0.0), 4.0), "actual four-second passive timer")
	check(events.size() == 1 and events[0].event == "status" and events[0].key == "healing_reduction" and is_equal_approx(events[0].duration, 4.0), "only accepted passive status event, no active skill")
	check(legacy_count == 0, "no duplicate legacy visuals")
	check_art()
	await check_idle(fixture)
	node_added.disconnect(observe)
	var hp_after_hit: int = enemy.stats.health
	var reduced_heal: int = enemy.heal(100.0)
	check(reduced_heal == roundi(100.0*(1.0-REDUCTION[tier-1])), "real heal100 is reduced to70/50/30")
	var hp_after_heal: int = enemy.stats.health
	enemy.effects.tick(3.99)
	service.tick(3.99)
	check(enemy.effects.debuffs.has("animal_crow") and enemy.stats.health == hp_after_heal and status_fx().size() == 1, "status persists until deadline without poison ticks")
	enemy.effects.tick(.02)
	service.tick(.02)
	await process_frame
	check(enemy.effects.debuffs.is_empty() and status_fx().is_empty() and service._visual_effects.is_empty(), "four-second expiry clears real debuff and marker")
	var restored_heal: int = enemy.heal(100.0)
	check(restored_heal == 100 and events.any(func(e):return e.event == "status_end"), "expired status restores full actual healing and emits status_end")
	coverage.append({"tier":tier, "direction":fixture.direction, "damage":result.health_before-hp_after_hit, "expected":AD[tier-1],
		"reduced_heal":reduced_heal, "restored_heal":restored_heal, "flight_evidence":result.flight,
		"hit_packets":hit_packets.duplicate(true), "receipts":receipts.duplicate(true), "events":events.duplicate(true)})
	await cleanup()

func verify_hit_edge(tier: int, variant: String) -> void:
	case_label = variant+":"+str(tier)
	var fixture := setup(tier, 0)
	var enemy: Node = fixture.enemy
	if variant == "shield_only": check(enemy.effects.add_shield("qa_plain", 500, 10.0, enemy), "real plain shield applied")
	if variant == "zero_ad": actor.stats.attack_damage[tier-1] = 0
	if variant == "control_immune": enemy.effects.add_buff("qa_control_immunity", {"control_immune":1.0}, 10.0)
	prepare()
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	node_added.connect(observe)
	var result := await shot(enemy, fixture.aim, variant == "owner_sealed_in_flight")
	var blocked: bool = variant in ["zero_ad", "owner_sealed_in_flight"]
	var expected_damage: int = 0 if variant in ["zero_ad", "shield_only"] else AD[tier-1]
	check(result.health_before-enemy.stats.health == expected_damage, "native edge health loss")
	check(is_equal_approx(enemy.effects.strongest("healing_reduction"), 0.0 if blocked else REDUCTION[tier-1]), "accepted original-hit gate controls passive application")
	check(int(service._state(actor).hits) == (0 if blocked else 1), "zero damage and inactive attacker do not increment passive hit count")
	if variant == "shield_only": check(enemy.effects.shield_total() == 500-AD[tier-1], "shield-only accepted hit still applies passive with no HP loss")
	if variant == "control_immune": check(enemy.effects.debuffs.has("animal_crow"), "healing reduction is not a control-immunity key")
	if blocked: check(status_fx().is_empty() and not events.any(func(e):return e.event == "status"), "rejected passive has no fictitious marker")
	if variant == "zero_ad": check(not emitted.has("impact"), "zero packet collides but causes no accepted impact art")
	var refresh := {}
	if variant == "refresh":
		var marker_id: int = status_fx()[0].get_instance_id() if status_fx().size() == 1 else 0
		enemy.effects.tick(3.5)
		service.tick(3.5)
		check(is_equal_approx(enemy.effects.debuffs.animal_crow.time, .5), "first mark approaches expiry")
		await shot(enemy, fixture.aim)
		check(is_equal_approx(enemy.effects.debuffs.animal_crow.time, 4.0) and is_equal_approx(enemy.effects.strongest("healing_reduction"), REDUCTION[tier-1]), "repeat hit refreshes duration without adding reduction")
		check(status_fx().size() == 1 and status_fx()[0].get_instance_id() == marker_id and receipts.filter(func(r):return r.kind == "status").size() == 1, "same-owner refresh reuses one actual marker")
		check(events.filter(func(e):return e.event == "status").size() == 2 and int(service._state(actor).hits) == 2, "two accepted packets produce two refresh events and hit counts")
		check(800-enemy.stats.health == 2*AD[tier-1], "repeat passive creates no extra damage")
		refresh = {"marker_id":marker_id, "remaining":enemy.effects.debuffs.animal_crow.time}
	check_art()
	edge_coverage.append({"case":variant, "tier":tier, "health_loss":800-enemy.stats.health, "shields":enemy.effects.shield_total(),
		"reduction":enemy.effects.strongest("healing_reduction"), "refresh":refresh,
		"flight":result.flight, "packets":hit_packets.duplicate(true), "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup()

func verify_source_filter(variant: String) -> void:
	case_label = "source_filter:"+variant
	var fixture := setup(3, 0)
	prepare()
	await process_frame
	node_added.connect(observe)
	var source: Dictionary = actor.combat_source()
	source.merge({"normal_attack":true, "damage_kind":"physical"}, true)
	if variant == "non_normal": source.normal_attack = false
	else: source[variant] = true
	fixture.enemy._on_hurt(10.0, source)
	await process_frame
	check(fixture.enemy.stats.health == 790 and fixture.enemy.effects.debuffs.is_empty() and int(service._state(actor).hits) == 0, "accepted non-original damage does not trigger crow passive")
	check(events.is_empty() and status_fx().is_empty(), "filtered packet has no false status event")
	edge_coverage.append({"case":"source_filter_"+variant, "damage":10, "events":events.duplicate(true)})
	await cleanup()

func verify_lower_tier_replacement() -> void:
	case_label = "lower_tier_replaces_same_status_key"
	var fixture := setup(3, 0)
	var senior: Node = actor
	var junior := create_unit("crow")
	place(junior, actor.get_battle_center()-Vector2(30, 0))
	extras.append(junior)
	prepare()
	fixture.enemy.hurt_box.collision_layer = 2
	fixture.enemy.hurt_box.collision_mask = 1
	await process_frame
	node_added.connect(observe)
	await shot(fixture.enemy, Vector2.RIGHT)
	check(is_equal_approx(fixture.enemy.effects.strongest("healing_reduction"), .70), "senior crow first applies70percent")
	actor = junior
	extras.clear()
	extras.append(senior)
	await shot(fixture.enemy, Vector2.RIGHT)
	check(is_equal_approx(fixture.enemy.effects.strongest("healing_reduction"), .30) and is_equal_approx(fixture.enemy.effects.debuffs.animal_crow.time, 4.0), "current implementation overwrites animal_crow key with latest lower-tier30percent")
	check(status_fx().size() == 1 and status_fx()[0].source_id == junior.get_instance_id(), "replacement marker ownership moves to latest actual crow")
	node_added.disconnect(observe)
	fixture.enemy.stats.health = 500
	var healed: int = fixture.enemy.heal(100.0)
	check(healed == 70, "latest lower-tier overwrite affects actual healing")
	edge_coverage.append({"case":"lower_tier_replaces_same_status_key", "reduction":.30, "heal100":healed, "events":events.duplicate(true)})
	await cleanup()

func verify_cleanse() -> void:
	case_label = "actual_cleanse"
	var fixture := setup(2, 0)
	prepare()
	fixture.enemy.hurt_box.collision_layer = 2
	fixture.enemy.hurt_box.collision_mask = 1
	await process_frame
	node_added.connect(observe)
	await shot(fixture.enemy, fixture.aim)
	check(fixture.enemy.effects.cleanse(), "real effects.cleanse removes crow debuff")
	service.tick(.01)
	await process_frame
	check(status_fx().is_empty() and service._visual_effects.is_empty() and is_zero_approx(fixture.enemy.effects.strongest("healing_reduction")), "cleanse clears marker immediately through status tracking")
	node_added.disconnect(observe)
	var healed: int = fixture.enemy.heal(100.0)
	check(healed == 100, "cleanse restores actual full healing")
	edge_coverage.append({"case":"actual_cleanse", "heal100":healed, "events":events.duplicate(true)})
	await cleanup()

func verify_salvage(variant: String) -> void:
	case_label = "salvage:"+variant
	var fixture := setup(1, 0)
	var enemy: Node = fixture.enemy
	var player = root.get_node("PlayerStats")
	player.animal_utility_state.clear()
	player.room_passive_claims.clear()
	player.bench_items_info.clear()
	if variant != "missing_party": actor.set_meta("party_id", "crow_qa_owner")
	service.set_meta("encounter_kind", "normal" if variant == "normal_room" else "elite")
	service.allow_progression = true
	service.defer_settlement_income = true
	if variant != "unmarked": enemy.set_meta("elite_loot", true)
	if variant == "temporary": enemy.set_meta("temporary_unit", true)
	var killer: Node = actor
	if variant in ["positive", "other_killer"]:
		var partner := create_unit("crow" if variant == "positive" else "goat")
		partner.set_meta("party_id", "crow_qa_partner" if variant == "positive" else "goat_qa_partner")
		place(partner, actor.get_battle_center()-Vector2(30, 0))
		extras.append(partner)
		if variant == "other_killer": killer = partner
	if variant == "positive":
		var second := enemy_at(actor.get_battle_center()+Vector2(180, 100))
		second.set_meta("elite_loot", true)
	prepare()
	await process_frame
	node_added.connect(observe)
	if variant == "positive":
		enemy.stats.health = 1
		enemy.hurt_box.collision_layer = 2
		enemy.hurt_box.collision_mask = 1
		await shot(enemy, fixture.aim)
		var second_source: Dictionary = extras[0].combat_source()
		second_source.merge({"normal_attack":true, "damage_kind":"physical"}, true)
		foes[1]._on_hurt(10000.0, second_source)
	else:
		var source: Dictionary = killer.combat_source()
		source.merge({"normal_attack":true, "damage_kind":"physical"}, true)
		enemy._on_hurt(10000.0, source)
	var receipt: Dictionary = service._utilities._room()
	var eligible: bool = variant in ["positive", "defeat"]
	check(bool(receipt.salvage) == eligible, "salvage requires owned non-temporary kill of elite_loot enemy in elite encounter")
	check(player.bench_items_info.is_empty() and service._utilities.pending_rewards.is_empty(), "kill alone never grants an item")
	service.settle(variant != "defeat")
	check(service._utilities.pending_rewards.size() == (1 if variant == "positive" else 0), "only a won eligible room queues one salvage reward")
	service.settle(true)
	check(service._utilities.pending_rewards.size() == (1 if variant == "positive" else 0), "duplicate settle cannot add rewards or convert defeat in same service")
	service.flush_settlement_rewards()
	service.flush_settlement_rewards()
	check(player.bench_items_info.size() == (1 if variant == "positive" else 0), "actual offboard delivery is once per room even with multiple crows and kills")
	var item_id := ""
	if variant == "positive" and player.bench_items_info.size() == 1:
		var item = player.bench_items_info[0].item
		item_id = str(item.id)
		check(item.grade == 0 and int(receipt.kills.size()) == 2 and bool(receipt.settled), "two crow kills yield exactly one real grade0 item with committed receipt")
	check(service.settlement_income == 0 and not events.any(func(e):return e.event in ["income", "cast_resolve", "skill_hit", "status"]), "salvage has no gold or invented combat skill/status effect on lethal targets")
	if variant == "positive":
		# Recreate the service's encounter state while retaining the same isolated
		# room receipt. This exercises the per-room gate beyond _settled alone.
		var participants: Array = [actor]
		participants.append_array(extras)
		service.prepare_team(participants, [], "crow_native_qa:"+case_label)
		service.settle(true)
		service.flush_settlement_rewards()
		check(player.bench_items_info.size() == 1 and service._utilities.pending_rewards.is_empty(), "same-room reprepare cannot reclaim persisted salvage receipt")
	edge_coverage.append({"case":"salvage_"+variant, "receipt":receipt.duplicate(true), "delivered_items":player.bench_items_info.size(), "item_id":item_id, "events":events.duplicate(true)})
	await cleanup()
