extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real ordinary magic projectile and native1.1s active charge; no playable scene.
const OUT := "res://artifacts/animal_combat_animation_20261102/reviews/owl_native_check_20261107"
const ATTACK_RATIOS := [.054, .09, .153]
const SKILL_BASE := [6.0, 10.0, 17.0]
const FAMILIES := {"release":"magic_release", "projectile":"moon_feather", "impact":"magic_hit",
	"cast_windup":"moon_charge", "skill_release":"magic_release", "skill_projectile":"moon_feather", "skill_impact":"magic_hit"}
var STATS
var actor: Node
var service: Node
var foes: Array[Node] = []
var friends: Array[Node] = []
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var waves: Array[Dictionary] = []
var hitbox_packets: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var edge_coverage: Array[Dictionary] = []
var cast_states: Array = []
var impacts := 0
var baseline := false
var case_label := "bootstrap"

func check(ok: bool, message: String) -> void:
	super.check(ok, case_label+": "+message)

func _run() -> void:
	check(OS.get_user_data_dir().contains("owl_native_check_20261107"), "isolated QA data")
	if not failures.is_empty():
		finish()
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	# Deferred runtime load avoids early custom-class/autoload dependency failures.
	STATS = load("res://data/units/unit_stats.gd")
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	var player = root.get_node("PlayerStats")
	player.hero_id = ""
	player.design_version = "expedition_v0.3"
	player.blessings.clear()
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		for direction in ([0] if baseline else range(8)):
			await verify_attack(tier, direction)
			await verify_skill(tier, direction)
		for variant in ["repeated_melee", "shield_only", "zero_ap", "ap_snapshot", "magic_resistance"]:
			await verify_skill_edge(tier, variant)
	for variant in ["current_changed", "range_fallback", "range_no_fallback", "target_dead", "caster_sealed"]:
		await verify_target_edge(variant)
	for variant in ["ranged_normal", "non_normal", "reflection", "extra_attack", "shielded_melee", "zero_damage"]:
		await verify_disturbance_filter(variant)
	await verify_precast_disturbance()
	await verify_empty_and_cooldown()
	case_label = "summary"
	check(coverage.size() == (6 if baseline else 48), "expected three-tier attack and active-charge cases completed")
	check(edge_coverage.size() == 28, "all owl boundary cases completed")
	var report := {"animal":"owl", "passed":failures.is_empty(), "baseline_only":baseline,
		"body_verified":not baseline and failures.is_empty(), "formal_ai_verified":false,
		"coverage":coverage, "edge_coverage":edge_coverage, "failures":failures, "user_data_dir":OS.get_user_data_dir()}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var output := FileAccess.open(OUT+"/owl_combat_event_"+("baseline" if baseline else "validation")+".json", FileAccess.WRITE)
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
	# Fresh arrays avoid changing another shallow-duplicated fixture's caps.
	var caps: Array[int] = [1000, 1000, 1000]
	var attack: Array[int] = unit.stats.attack_damage.duplicate()
	unit.stats.max_health = caps
	unit.stats.attack_damage = attack
	unit.stats.armor = 0
	unit.stats.magic_resist = 0
	unit.stats.permanent_health = 0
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
	enemy.hurt_box.hurt.connect(_observe_hurt_box.bind(enemy))
	foes.append(enemy)
	return enemy


func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() != FX: return
	receipts.append({"node_id":node.get_instance_id(), "kind":node.kind, "family":node.effect_key,
		"source":node.source_id, "target":node.target_id, "at":Time.get_ticks_msec(),
		"frame":actor.skin.frame, "clip":str(actor.skin.animation), "action":str(actor.skin.current_action), "facing":str(node.facing)})
	_record_ready_effect.call_deferred(node.get_instance_id())


func _record_ready_effect(id: int) -> void:
	var effect = instance_from_id(id)
	if not is_instance_valid(effect) or effect.get_script() != FX: return
	for receipt in receipts:
		if receipt.node_id != id: continue
		receipt.merge({"resource":str(effect._descriptor.get("resource", "")), "position":effect.global_position,
			"layers":effect.layers.size(), "rotation":effect.global_rotation, "opacity":effect.modulate.a,
			"nearest":effect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "path_points":Array(effect.path_points)}, true)
		break


func _observe_hurt_box(damage: float, source: Dictionary, recipient: Node) -> void:
	var reference := source.get("actor") as WeakRef
	var owner = reference.get_ref() if reference else null
	hitbox_packets.append({"damage":damage, "recipient":recipient.get_instance_id(),
		"source":owner.get_instance_id() if is_instance_valid(owner) else 0,
		"normal_attack":bool(source.get("normal_attack", false)), "damage_kind":str(source.get("damage_kind", "")), "at":Time.get_ticks_msec()})


func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	var packet: Dictionary = target.get_meta("lethal_source", {}) if is_instance_valid(target) else {}
	var reference := packet.get("actor") as WeakRef
	var packet_actor = reference.get_ref() if reference else null
	events.append({"event":event, "target":target.get_instance_id() if is_instance_valid(target) else 0,
		"key":str(context.get("key", "")), "cast_id":int(context.get("cast_id", 0)), "token":str(context.get("token", "")), "opacity":float(context.get("opacity", 1.0)),
		"effective":int(context.get("effective", 0)), "shield_damage":int(context.get("shield_damage", 0)),
		"damage_kind":str(context.get("damage_kind", "")), "frame":actor.skin.frame,
		"clip":str(actor.skin.animation), "action":str(actor.skin.current_action),
		"from":context.get("from", Vector2.ZERO), "to":context.get("to", Vector2.ZERO),
		"points":context.get("points", []), "duration":float(context.get("duration", 0.0)), "follow":bool(context.get("follow", true)),
		"health":target.stats.health if is_instance_valid(target) else -1,
		"shields":target.effects.shield_total() if is_instance_valid(target) else -1,
		"packet_source":packet_actor.get_instance_id() if is_instance_valid(packet_actor) else 0,
		"packet_normal_attack":bool(packet.get("normal_attack", false)), "packet_animal_skill":bool(packet.get("animal_skill", false)),
		"packet_skill_fx_owned":bool(packet.get("skill_fx_owned", false)), "packet_cast_id":int(packet.get("cast_id", 0)),
		"packet_skill_mode":str(packet.get("skill_mode", "")), "packet_damage_kind":str(packet.get("damage_kind", ""))})
	if event != "skill_link": return
	for effect in live_fx():
		if effect.source_id != actor.get_instance_id() or effect.kind != "skill_link": continue
		if effect.path_points.size() != 2 or not effect.path_points[0].is_equal_approx(context.from) or not effect.path_points[-1].is_equal_approx(context.to): continue
		waves.append({"node_id":effect.get_instance_id(), "source":effect.source_id, "target":effect.target_id,
			"recipient":target.get_instance_id(), "family":effect.effect_key, "resource":str(effect._descriptor.get("resource", "")),
			"points":Array(effect.path_points), "layers":effect.layers.size(), "lifetime":effect.lifetime})
		break


func live_fx() -> Array:
	return get_nodes_in_group("animal_combat_fx").filter(func(effect):return is_instance_valid(effect) and not effect.is_queued_for_deletion())


func check_art() -> void:
	for receipt in receipts:
		check(receipt.get("resource", "") == "res://assets/effects/animal_combat/"+receipt.family+".tres", "real exported effect resource: "+receipt.family)
		check(int(receipt.get("layers", 0)) > 0 and bool(receipt.get("nearest", false)) and is_zero_approx(float(receipt.get("rotation", 1.0))), "pixel effect has nearest layers without rotating the baked atlas")


func flight_sample(projectile: Node, target: Node) -> Dictionary:
	var start: Vector2 = projectile.global_position
	var physics_before := Engine.get_physics_frames()
	var process_before := Engine.get_process_frames()
	var at := Time.get_ticks_msec()
	var samples: Array[Dictionary] = []
	# physics_frame fires before node updates; process_frame observes their result.
	for index in 2:
		await physics_frame
		await process_frame
		var tick_live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
		samples.append({"sample":index+1, "physics_frame":Engine.get_physics_frames(), "process_frame":Engine.get_process_frames(),
			"alive":tick_live, "position":projectile.global_position if tick_live else Vector2.ZERO,
			"displacement":projectile.global_position.distance_to(start) if tick_live else -1.0,
			"health":target.stats.health, "hit_packets":hitbox_packets.size()})
		if not tick_live: break
	var live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
	var moved: float = projectile.global_position.distance_to(start) if live else -1.0
	var delta := Engine.get_physics_frames()-physics_before
	check(samples.size() == 2 and delta >= 2 and live and moved > 0.0, "native projectile advances across two completed physics ticks")
	check(target.stats.health == 1000 and hitbox_packets.is_empty() and not emitted.has("impact"), "precontact physical flight has no early damage or contact art")
	return {"physics_before":physics_before, "physics_after":Engine.get_physics_frames(), "physics_delta":delta,
		"process_before":process_before, "process_after":Engine.get_process_frames(), "elapsed_ms":Time.get_ticks_msec()-at,
		"position_before":start, "position_after":projectile.global_position if live else Vector2.ZERO, "displacement":moved, "samples":samples}



func setup(tier: int, direction_index: int) -> Dictionary:
	foes.clear()
	friends.clear()
	receipts.clear()
	events.clear()
	waves.clear()
	hitbox_packets.clear()
	emitted.clear()
	legacy_count = 0
	impacts = 0
	actor = create_unit("owl")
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
	var frames: SpriteFrames = actor.skin.sprite_frames
	var clip := StringName("attack_"+direction)
	var cast_clip := StringName("cast_"+direction)
	if not frames.has_animation(cast_clip): cast_clip = clip
	check(actor.stats.uses_magic_attack() and not actor.stats.is_melee() and actor.stats.attack_range == 5, "native five-cell magic ranged profile")
	check(actor.stats.max_mana == 80 and actor.stats.starting_mana == 0 and is_equal_approx(service._power(actor), 100.0), "native80mana and AP100")
	check(actor.stats.ability.resource_path == "res://scenes/_abilities/animal_skill.tscn", "moon charge is a real active ability")
	check(actor.stats.ranged_attack.resource_path == "res://scenes/_projectiles/animal_magic.tscn", "ordinary feather retains native magic projectile scene")
	var row: Dictionary = FX.catalog_for(actor)
	for key in FAMILIES: check(row.get(key, "") == FAMILIES[key], "catalog slot "+key)
	if not baseline:
		check(frames.has_animation(clip), "reviewed native attack direction exists")
		if frames.has_animation(clip):
			check(frames.get_frame_count(clip) == 8 and not frames.get_animation_loop(clip), "eight reviewed nonlooping frames")
			check(int(frames.get_meta("impact_frames", {}).get(String(clip), -1)) == 4, "authored projectile release is frame4")
			if frames.get_frame_count(clip) > 4:
				var texture = frames.get_frame_texture(clip, 4)
				check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"), "reviewed owl attack atlas actually consumed")
	return {"enemy":enemy, "aim":aim, "direction":direction, "idle":idle, "cast_clip":cast_clip}

func prepare() -> void:
	var allies: Array = [actor]
	allies.append_array(friends)
	service.prepare_team(allies, foes, "owl_native_qa:"+case_label)

func set_caps(unit: Node, cap: int, health: int) -> void:
	var values: Array[int] = [cap, cap, cap]
	unit.stats.max_health = values
	unit.stats.health = health

func charges() -> Array:
	return live_fx().filter(func(f):return f.kind == "cast_start" and f.effect_key == "moon_charge")

func cleanup() -> void:
	if node_added.is_connected(observe): node_added.disconnect(observe)
	for state in cast_states: state.exit()
	cast_states.clear()
	service.stop()
	await process_frame
	check(live_fx().is_empty() and service._visual_casts.is_empty() and service._visual_effects.is_empty(), "native exit and service stop clear charge, connector and hit art")
	service.queue_free()
	for unit in [actor]+foes+friends:
		if is_instance_valid(unit): unit.queue_free()
	for projectile in get_nodes_in_group("battle_projectiles"): projectile.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "fixture has no leaked effect or projectile")

func check_idle(fixture: Dictionary) -> void:
	var started := Time.get_ticks_msec()
	while actor.skin.current_action != &"idle" and Time.get_ticks_msec()-started < 1600: await process_frame
	var idle: Dictionary = fixture.idle
	check(actor.skin.current_action == &"idle" and actor.skin.facing == StringName(fixture.direction), "body returns to actual idle facing")
	check(actor.skin.sprite_frames.get_frame_texture(idle.clip, 0) == idle.texture, "original standing texture identity retained")
	check(actor.skin.scale.is_equal_approx(idle.scale) and actor.skin.offset.is_equal_approx(idle.offset), "original idle scale and offset restored")
	check(actor.skin.rest_body_rect.is_equal_approx(idle.rest_rect) and actor.get_battle_center().is_equal_approx(idle.center), "standing bounds and gameplay center preserved")

func verify_attack(tier: int, direction: int) -> void:
	case_label = "attack:%d:%d" % [tier, direction]
	var fixture := setup(tier, direction)
	var enemy: Node = fixture.enemy
	prepare()
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	node_added.connect(observe)
	var raw: float = ATTACK_RATIOS[tier-1]*100.0
	check(is_equal_approx(actor.get_basic_attack_damage(), raw), "native AP ratio defines ordinary magic damage")
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack", fixture.aim, .28)
	var started := Time.get_ticks_msec()
	while int(emitted.get("release", 0)) == 0 and Time.get_ticks_msec()-started < 1200:
		check(enemy.stats.health == 1000 and actor.stats.mana == 0, "no attack damage or mana before body release")
		await process_frame
	var projectiles := get_nodes_in_group("battle_projectiles")
	check(projectiles.size() == 1 and int(emitted.get("release", 0)) == 1, "one actual projectile per body release")
	check(enemy.stats.health == 1000 and hitbox_packets.is_empty() and not emitted.has("impact"), "release does not pretend ranged contact")
	check(actor.stats.mana == STATS.MANA_PER_ATTACK, "native mana granted at release")
	var flight := {"observed":false}
	var projectile_id := 0
	if projectiles.size() == 1:
		var projectile = projectiles[0]
		projectile_id = projectile.get_instance_id()
		check(projectile.scene_file_path == "res://scenes/_projectiles/animal_magic.tscn" and projectile.speed == 340, "original scene and speed340")
		check(is_equal_approx(projectile.hitbox.get_node("CollisionShape2D").shape.radius, 4.0) and is_equal_approx(projectile.hitbox.damage, raw), "unchanged physical hitbox carries native magic amount")
		var art = projectile.get_node_or_null("AttackPresentation")
		check(is_instance_valid(art) and art.get_script() == FX and art.effect_key == "moon_feather", "actual feather presentation attached to native projectile")
		for child_name in ["Outline", "Body", "Highlight"]: check(not projectile.get_node(child_name).visible, "old polygon art hidden after replacement exists")
		flight = await flight_sample(projectile, enemy)
		flight["observed"] = true
	started = Time.get_ticks_msec()
	while hitbox_packets.is_empty() and Time.get_ticks_msec()-started < 1800: await process_frame
	await process_frame
	var release := receipts.filter(func(r):return r.kind == "release")
	var flight_art := receipts.filter(func(r):return r.kind == "projectile")
	var hit := receipts.filter(func(r):return r.kind == "impact")
	check(release.size() == 1 and flight_art.size() == 1 and hit.size() == 1 and hitbox_packets.size() == 1 and impacts == 1, "one real release, flight, collision and accepted contact")
	if release.size() == 1:
		check(release[0].family == "magic_release" and release[0].source == actor.get_instance_id() and release[0].facing == fixture.direction, "ordinary release belongs to owl and aimed direction")
		if not baseline: check(release[0].frame == 4 and release[0].clip == "attack_"+fixture.direction, "reviewed contact4 owns ordinary release")
	if flight_art.size() == 1: check(flight_art[0].source == actor.get_instance_id() and flight_art[0].target == projectile_id and flight_art[0].facing == fixture.direction, "feather follows real projectile and direction")
	if hit.size() == 1: check(hit[0].family == "magic_hit" and hit[0].source == enemy.get_instance_id() and hit[0].target == enemy.get_instance_id(), "ordinary impact art is victim-owned")
	if hitbox_packets.size() == 1:
		check(hitbox_packets[0].source == actor.get_instance_id() and hitbox_packets[0].recipient == enemy.get_instance_id() and hitbox_packets[0].normal_attack and hitbox_packets[0].damage_kind == "magic", "actual collision packet attributes original magic attack")
		if release.size() == 1: check(hitbox_packets[0].at > release[0].at, "damage follows physical flight")
	check(1000-enemy.stats.health == roundi(raw) and int(service._state(actor).hits) == 1, "one5/9/15 accepted original hit")
	check(events.is_empty() and enemy.effects.debuffs.is_empty() and charges().is_empty(), "ordinary hit does not invent charge, status or passive damage")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "collision removes projectile without duplicate legacy art")
	check_art()
	await check_idle(fixture)
	state.exit()
	coverage.append({"action":"attack", "tier":tier, "direction":fixture.direction, "damage":1000-enemy.stats.health,
		"expected":roundi(raw), "flight":flight, "receipts":receipts.duplicate(true), "hitbox_packets":hitbox_packets.duplicate(true)})
	await cleanup()

func native_cast() -> Node:
	# Real CastState owns mana and lock. Its deferred AI use is disabled by the
	# quiet fixture; invoke the actual spawned ability exactly once ourselves.
	actor.stats.mana = 80
	var state = load("res://scenes/battle_unit/ai/cast_state.gd").new(actor)
	state.enter()
	cast_states.append(state)
	check(actor.effects.cast_locked and actor.stats.mana == 0, "real CastState consumes mana and locks charge")
	var ability = state.ability
	ability.use()
	return ability

func await_release(ability: Node) -> void:
	var started := Time.get_ticks_msec()
	while is_instance_valid(ability) and not ability._released and Time.get_ticks_msec()-started < 2300: await process_frame
	check(is_instance_valid(ability) and ability._released, "real1.1second ability timer resolves")
	await process_frame

func skill_damage(tier: int, weakened := false, power := 100.0, resistance := 0.0) -> int:
	return roundi(SKILL_BASE[tier-1]*(1.8+.3*(tier-1))*(1.1 if weakened else 2.0)*power/100.0*100.0/(100.0+resistance))

func check_skill(ability: Node, fixture: Dictionary, recipient: Node, expected: int, weakened := false, shield_only := false, check_direction := true) -> void:
	var release := receipts.filter(func(r):return r.kind == "cast_resolve")
	var hit := receipts.filter(func(r):return r.kind == "skill_hit")
	var links := events.filter(func(e):return e.event == "skill_link")
	var service_hits := events.filter(func(e):return e.event == "skill_hit")
	check(release.size() == 1, "one native skill release")
	if release.size() == 1:
		check(release[0].family == "magic_release" and release[0].source == actor.get_instance_id() and release[0].target == actor.get_instance_id(), "skill release is caster-owned")
		check(is_equal_approx(release[0].get("opacity", -1.0), .55 if weakened else 1.0), "real release opacity matches disturbed state")
		if check_direction: check(release[0].facing == fixture.direction, "skill release faces its actual recipient direction")
		if not baseline: check(release[0].action == "cast" and release[0].clip == String(fixture.cast_clip) and release[0].frame in [4, 5], "native timer aligns real cast/fallback body with reviewed release frame")
	check(hit.size() == (1 if expected > 0 else 0) and service_hits.size() == hit.size() and links.size() == hit.size() and waves.size() == hit.size(), "only accepted damage creates one hit and one cosmetic connector")
	if hit.size() == 1:
		check(hit[0].family == "magic_hit" and hit[0].source == actor.get_instance_id() and hit[0].target == recipient.get_instance_id(), "skill hit belongs to actual caster and victim")
		var packet: Dictionary = service_hits[0]
		check(packet.target == recipient.get_instance_id() and packet.cast_id == ability.context.cast_id and packet.damage_kind == "magic", "accepted event carries actual recipient, magic kind and cast id")
		check(packet.effective == (0 if shield_only else expected) and packet.shield_damage == (expected if shield_only else 0), "real health and shield loss are reported separately")
		if not shield_only: check(packet.packet_source == actor.get_instance_id() and packet.packet_animal_skill and packet.packet_skill_fx_owned and not packet.packet_normal_attack and packet.packet_cast_id == ability.context.cast_id and packet.packet_skill_mode == "owl" and packet.packet_damage_kind == "magic", "native skill packet attributes damage without duplicating ordinary-hit art")
	if links.size() == 1 and waves.size() == 1:
		var link: Dictionary = links[0]
		var wave: Dictionary = waves[0]
		check(link.target == recipient.get_instance_id() and link.from.is_equal_approx(actor.get_battle_center()) and link.to.is_equal_approx(recipient.get_battle_center()), "service connector describes actual accepted endpoints")
		check(is_equal_approx(link.duration, .16) and not link.follow and link.cast_id == ability.context.cast_id, "connector is a fixed0.16second result snapshot")
		check(wave.family == "moon_feather" and wave.source == actor.get_instance_id() and wave.target == actor.get_instance_id() and wave.layers >= 2 and wave.layers <= 8, "real cosmetic feather path is caster-owned and bounded")
		check(wave.points.size() == 2 and wave.points[0].is_equal_approx(link.from) and wave.points[1].is_equal_approx(link.to), "rendered connector matches accepted path")
	check(impacts == 0 and hitbox_packets.is_empty() and not emitted.has("release") and not emitted.has("impact") and not emitted.has("projectile") and get_nodes_in_group("battle_projectiles").is_empty(), "active skill is immediate accepted damage, not a second collision projectile or ordinary body signal")
	check(int(service._state(actor).hits) == 0 and actor.stats.mana == 0, "skill does not add ordinary hit count or attack mana")
	check(charges().is_empty() and service._visual_casts.is_empty() and events.any(func(e):return e.event == "skill_end"), "completion clears actual charge and tracking")
	check_art()

func verify_skill(tier: int, direction: int) -> void:
	case_label = "skill:%d:%d" % [tier, direction]
	var fixture := setup(tier, direction)
	var target: Node = fixture.enemy
	set_caps(target, 2000, 400)
	var near := enemy_at(actor.get_battle_center()+fixture.aim*95.0)
	set_caps(near, 1000, 900)
	var outside := enemy_at(actor.get_battle_center()+fixture.aim*300.0)
	set_caps(outside, 3000, 2000)
	prepare()
	actor.target_finder.target = near
	await process_frame
	node_added.connect(observe)
	service.tick(1.2)
	check(events.is_empty() and charges().is_empty(), "standing alone does not start a passive charge")
	var ability := native_cast()
	check(service._ref(ability.context.target) == target and is_equal_approx(float(ability.context.cast_time), 1.1), "highest maximum-HP in-range enemy wins over healthier/current/nearer enemy")
	check(actor.skin.current_action == &"cast" and actor.skin.animation == fixture.cast_clip, "real active ability selects actual directional cast or attack fallback")
	check(charges().size() == 1 and charges()[0].source_id == actor.get_instance_id() and charges()[0].target_id == actor.get_instance_id(), "one real moon charge belongs to owl")
	await create_timer(.10).timeout
	check(target.stats.health == 400 and near.stats.health == 900 and not emitted.has("cast_resolve") and get_nodes_in_group("battle_projectiles").is_empty(), "charge has no premature damage or flying projectile")
	await await_release(ability)
	var expected := skill_damage(tier)
	check(400-target.stats.health == expected and near.stats.health == 900 and outside.stats.health == 2000, "one22/42/82 magic hit reaches chosen maximum-HP target only")
	check_skill(ability, fixture, target, expected)
	check(int(service._state(actor).casts) == 1, "native spawned ability was used once")
	await check_idle(fixture)
	check(target.stats.health == 400-expected, "cosmetic moon feather never schedules another damage packet")
	coverage.append({"action":"skill", "tier":tier, "direction":fixture.direction, "damage":400-target.stats.health, "expected":expected,
		"selection":{"chosen_max_hp":2000,"chosen_hp_before":400,"near_max_hp":1000,"near_hp":900,"outside_max_hp":3000},
		"receipts":receipts.duplicate(true), "events":events.duplicate(true), "links":waves.duplicate(true)})
	await cleanup()

func incoming_melee(intruder: Node) -> void:
	check(intruder.detect_range.is_unit_in_range(actor, intruder.global_position), "actual disturbing attacker is in melee reach")
	var proof := {"impacts":0}
	intruder.skin.impact.connect(func(): proof.impacts += 1)
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(intruder, actor)
	state.enter()
	intruder.attack_timer.stop()
	intruder.skin.play_action(&"attack", actor.get_battle_center()-intruder.get_battle_center(), .12)
	var started := Time.get_ticks_msec()
	while proof.impacts == 0 and Time.get_ticks_msec()-started < 800: await process_frame
	await process_frame
	check(proof.impacts == 1, "one genuine incoming melee body impact")
	state.exit()

func verify_skill_edge(tier: int, variant: String) -> void:
	case_label = variant+":"+str(tier)
	var fixture := setup(tier, 0)
	var target: Node = fixture.enemy
	var intruder: Node
	if variant == "repeated_melee":
		intruder = enemy_at(actor.get_battle_center()+Vector2(40, 0))
		set_caps(intruder, 500, 500)
	if variant == "shield_only": check(target.effects.add_shield("qa_plain", 500, 10.0, target), "real shield available")
	if variant == "zero_ap": actor.stats.ability_power = 0
	if variant == "magic_resistance": target.stats.magic_resist = 100; target.stats.armor = 999
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	var dims: Array[Dictionary] = []
	if variant == "ap_snapshot":
		check(is_equal_approx(float(ability.context.power), 100.0), "cast snapshots AP100")
		actor.stats.ability_power = 300
		actor.stats.permanent_attack = 999
	if variant == "repeated_melee":
		var charge_id: int = charges()[0].get_instance_id() if charges().size() == 1 else 0
		for repeat in 2:
			service.tick(.2)
			await incoming_melee(intruder)
			var starts := events.filter(func(e):return e.event == "cast_start")
			check(bool(service._state(actor).get("owl_disturbed", false)) and charges().size() == 1, "real melee hit flags and preserves active charge")
			if charges().size() == 1:
				check(charges()[0].get_instance_id() == charge_id and is_equal_approx(charges()[0].modulate.a, .55), "repeat disturbance dims the same real charge to55percent")
				dims.append({"node_id":charge_id, "opacity":charges()[0].modulate.a, "remaining":charges()[0].lifetime})
			check(starts.size() == repeat+2 and is_equal_approx(starts[-1].opacity, .55) and is_equal_approx(starts[-1].duration, 1.1-.2*(repeat+1)) and starts[-1].token == starts[0].token, "refresh token and remaining simulation duration survive repeated hit")
	await await_release(ability)
	var weak: bool = variant == "repeated_melee"
	var expected := skill_damage(tier, weak, 0.0 if variant == "zero_ap" else 100.0, 100.0 if variant == "magic_resistance" else 0.0)
	check(1000-target.stats.health == (0 if variant == "shield_only" else expected), "native edge damage formula")
	if variant == "shield_only": check(target.effects.shield_total() == 500-expected, "accepted shield-only magic damage")
	check_skill(ability, fixture, target, expected, weak, variant == "shield_only")
	check(not bool(service._state(actor).get("owl_disturbed", false)), "resolution consumes disturbed flag once")
	edge_coverage.append({"case":variant, "tier":tier, "expected":expected, "hp_loss":1000-target.stats.health, "shield_remaining":target.effects.shield_total(),
		"context_power":ability.context.power, "current_power":service._power(actor), "charge_refresh":dims,
		"events":events.duplicate(true), "receipts":receipts.duplicate(true), "links":waves.duplicate(true)})
	await cleanup()

func verify_target_edge(variant: String) -> void:
	case_label = variant
	var fixture := setup(1, 0)
	var original: Node = fixture.enemy
	set_caps(original, 2000, 1000)
	place(original, actor.get_battle_center()+Vector2(256, 0))
	var fallback: Node
	if variant != "range_no_fallback":
		fallback = enemy_at(actor.get_battle_center()+Vector2(0, 90))
		set_caps(fallback, 1000, 1000)
	prepare()
	actor.target_finder.target = original
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	check(service._ref(ability.context.target) == original, "exact256px maximum-HP target is selected")
	if variant in ["current_changed", "range_fallback"]: actor.target_finder.target = fallback
	if variant in ["range_fallback", "range_no_fallback"]: place(original, actor.get_battle_center()+Vector2(257, 0))
	if variant == "target_dead": original.stats.health = 0
	if variant == "caster_sealed": actor.effects.add_debuff("qa_seal", {"enemy_seal":1.0}, 10.0)
	if variant in ["target_dead", "caster_sealed"]:
		await create_timer(1.3).timeout
		check(not ability._released and fallback.stats.health == 1000, "dead captured target or sealed caster cancels without retarget damage")
		check(events.any(func(e):return e.event == "cancel") and not events.any(func(e):return e.event in ["cast_resolve", "skill_hit", "skill_link"]), "cancel path has no accepted release/hit/connector")
		check(charges().is_empty() and service._visual_casts.is_empty(), "cancel removes charge")
	else:
		await await_release(ability)
		if variant == "range_no_fallback":
			check(original.stats.health == 1000 and not events.any(func(e):return e.event in ["cast_resolve", "skill_hit", "skill_link"]), "living out-of-range target with no fallback completes empty")
			check(events.any(func(e):return e.event == "skill_end") and charges().is_empty(), "empty resolution ends charge without false cancel or projectile")
		else:
			var target: Node = fallback if variant == "range_fallback" else original
			var expected := skill_damage(1, variant == "range_fallback")
			check(1000-target.stats.health == expected, "only actual range fallback reduces to55percent")
			check_skill(ability, fixture, target, expected, variant == "range_fallback", false, variant != "range_fallback")
			if variant == "current_changed": check(fallback.stats.health == 1000, "changing current target alone does not replace captured living in-range target")
			else: check(original.stats.health == 1000 and receipts.filter(func(r):return r.kind == "cast_resolve")[0].facing == "down", "fallback release art aims at actual replacement while body retains initial pose direction")
	edge_coverage.append({"case":variant, "ability_released":ability._released, "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup()

func verify_disturbance_filter(variant: String) -> void:
	case_label = "disturbance:"+variant
	var fixture := setup(1, 0)
	var intruder := enemy_at(actor.get_battle_center()+Vector2(40, 0))
	set_caps(intruder, 500, 500)
	if variant == "ranged_normal": intruder.stats.attack_range = 4
	if variant == "shielded_melee": actor.effects.add_shield("qa_actor_shield", 500, 10.0, actor)
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	service.tick(.2)
	var source: Dictionary = intruder.combat_source()
	source.merge({"normal_attack":variant != "non_normal", "damage_kind":"physical"}, true)
	if variant in ["reflection", "extra_attack"]: source[variant] = true
	actor._on_hurt(0.0 if variant == "zero_damage" else 10.0, source)
	var weak: bool = variant in ["extra_attack", "shielded_melee"]
	check(bool(service._state(actor).get("owl_disturbed", false)) == weak, "disturbance uses normal melee gate, not original-hit or positive-health-loss gate")
	if variant == "shielded_melee": check(actor.stats.health == 1000 and actor.effects.shield_total() == 490, "absorbed melee damage still disturbs charge")
	var starts := events.filter(func(e):return e.event == "cast_start")
	check(starts.size() == (2 if weak else 1), "only accepted disturbance refreshes charge visual")
	await await_release(ability)
	var expected := skill_damage(1, weak)
	check(1000-fixture.enemy.stats.health == expected, "disturbance filter changes actual release damage")
	check_skill(ability, fixture, fixture.enemy, expected, weak)
	edge_coverage.append({"case":"disturbance_"+variant, "weakened":weak, "damage":expected, "events":events.duplicate(true)})
	await cleanup()

func verify_precast_disturbance() -> void:
	case_label = "precast_disturbance_and_consumption"
	var fixture := setup(1, 0)
	var intruder := enemy_at(actor.get_battle_center()+Vector2(40, 0))
	set_caps(intruder, 500, 500)
	prepare()
	await process_frame
	node_added.connect(observe)
	var source: Dictionary = intruder.combat_source()
	source.merge({"normal_attack":true, "damage_kind":"physical"}, true)
	actor._on_hurt(10.0, source)
	check(bool(service._state(actor).get("owl_disturbed", false)) and charges().is_empty(), "current implementation retains melee disturbance even before a cast")
	var ability := native_cast()
	await await_release(ability)
	check(1000-fixture.enemy.stats.health == skill_damage(1, true), "precast flag weakens next charge despite its initially bright start")
	check_skill(ability, fixture, fixture.enemy, skill_damage(1, true), true)
	var first_events := events.duplicate(true)
	receipts.clear()
	events.clear()
	waves.clear()
	emitted.clear()
	service.tick(5.01)
	var hp_before: int = fixture.enemy.stats.health
	var next := native_cast()
	await await_release(next)
	check(hp_before-fixture.enemy.stats.health == skill_damage(1) and not bool(service._state(actor).get("owl_disturbed", false)), "consumed flag does not weaken following undisturbed cast")
	check_skill(next, fixture, fixture.enemy, skill_damage(1))
	edge_coverage.append({"case":"precast_disturbance_and_consumption", "first_damage":skill_damage(1, true), "next_damage":skill_damage(1), "first_events":first_events, "next_events":events.duplicate(true)})
	await cleanup()

func verify_empty_and_cooldown() -> void:
	case_label = "empty_cooldown_and_locks"
	var fixture := setup(1, 0)
	place(fixture.enemy, actor.get_battle_center()+Vector2(257, 0))
	prepare()
	await process_frame
	node_added.connect(observe)
	check(not service.can_start_skill(actor), "no eligible target beyond256px")
	var empty := native_cast()
	await process_frame
	check(empty.context.is_empty() and events.is_empty() and receipts.is_empty(), "empty active use creates no charge or hit")
	place(fixture.enemy, actor.get_battle_center()+Vector2(180, 0))
	var ability := native_cast()
	await await_release(ability)
	check(not service.can_start_skill(actor), "minimum five-second interval active")
	service.tick(4.99)
	check(not service.can_start_skill(actor), "cannot start again before simulation deadline")
	service.tick(.02)
	check(service.can_start_skill(actor), "eligible target allows cast after five seconds")
	actor.effects.cast_locked = true
	check(not service.can_start_skill(actor), "cast lock prevents overlapping charge")
	actor.effects.cast_locked = false
	actor.effects.add_debuff("qa_silence", {"silenced":1.0}, 10.0)
	check(not service.can_start_skill(actor), "silence prevents new active cast")
	actor.effects.debuffs.erase("qa_silence")
	edge_coverage.append({"case":"empty_cooldown_and_locks", "events":events.duplicate(true)})
	await cleanup()
