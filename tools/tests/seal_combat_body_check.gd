extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Production seal: one water-orb projectile and an instantaneous three-hit line.
## Components only; the formal menu/map/battle AI route is validated separately.
const OUT := "res://artifacts/animal_combat_animation_20261102/body_installation"
const ATTACK_RATIOS := [.054, .09, .153]
const SKILL_RATIOS := [.108, .21, .408]
const FAMILIES := {"release":"water_release", "projectile":"water_orb", "impact":"water_hit",
	"skill_release":"water_release", "skill_projectile":"water_wave", "skill_impact":"water_hit"}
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
var impacts := 0
var baseline := false

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA data")
	if not failures.is_empty():
		finish()
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	# Resolve script constants only after the inherited deferred _run starts;
	# static UnitStats references pull autoload-dependent scripts in too early.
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
			if baseline: break
		if baseline: break
	check(coverage.size() == (2 if baseline else 48), "all tier/direction attack and skill cases completed")
	for tier in ([1] if baseline else [1, 2, 3]):
		await verify_shield_only(tier)
		await verify_zero_damage(tier)
		await verify_power_snapshot(tier)
	await verify_line_boundaries()
	await verify_live_axis_and_snapshot()
	await verify_empty_and_cooldown()
	await verify_cancelled_windup()
	check(edge_coverage.size() == (7 if baseline else 13), "all seal boundary cases completed")
	var report := {"animal":"seal", "passed":failures.is_empty(), "baseline_only":baseline,
		"body_verified":not baseline and failures.is_empty(), "formal_ai_verified":false,
		"coverage":coverage, "edge_coverage":edge_coverage, "failures":failures,
		"user_data_dir":OS.get_user_data_dir()}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var suffix := "baseline" if baseline else "validation"
	var output := FileAccess.open(OUT+"/seal_combat_event_"+suffix+".json", FileAccess.WRITE)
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
	# Fresh arrays avoid changing another shallow-duplicated fixture's caps.
	var caps: Array[int] = [1000, 1000, 1000]
	var attack: Array[int] = [10, 10, 10]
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
	actor = create_unit("seal")
	place(actor, Vector2(400, 450))
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle", aim)
	actor.skin.impact.connect(func(): impacts += 1)
	var idle := {"clip":actor.skin.animation,
		"texture":actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, 0),
		"scale":actor.skin.scale, "offset":actor.skin.offset, "rest_rect":actor.skin.rest_body_rect,
		"center":actor.get_battle_center()}
	var enemy := enemy_at(actor.get_battle_center()+aim*180.0)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(_observe_service)
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	var frames: SpriteFrames = actor.skin.sprite_frames
	var cast_clip := StringName("cast_"+direction)
	if not frames.has_animation(cast_clip): cast_clip = StringName("attack_"+direction)
	check(actor.stats.uses_magic_attack() and not actor.stats.is_melee() and actor.stats.attack_range == 4, "seal remains a four-cell ranged magic attacker")
	check(actor.stats.max_mana == 70 and actor.stats.starting_mana == 0 and is_equal_approx(service._power(actor), 100.0), "native mana and unmodified AP100 fixture")
	var row: Dictionary = FX.catalog_for(actor)
	for key in FAMILIES: check(row.get(key, "") == FAMILIES[key], "seal catalog slot "+key)
	for key in ["heal", "shield", "status", "slow", "cleanse", "armor_break"]:
		check(row.get(key, "").is_empty(), "seal has no invented "+key+" effect")
	if not baseline:
		var attack_clip := StringName("attack_"+direction)
		check(frames.has_animation(attack_clip), "native attack direction exists: "+direction)
		if frames.has_animation(attack_clip):
			check(frames.get_frame_count(attack_clip) == 8 and not frames.get_animation_loop(attack_clip), "eight reviewed nonlooping attack frames")
			check(int(frames.get_meta("impact_frames", {}).get(String(attack_clip), -1)) == 4, "ordinary contact metadata is frame4")
			if frames.get_frame_count(attack_clip) > 4:
				var texture = frames.get_frame_texture(attack_clip, 4)
				check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"), "actual contact consumes reviewed seal atlas")
	return {"enemy":enemy, "aim":aim, "direction":direction, "idle":idle, "cast_clip":cast_clip}

func prepare() -> void:
	var allies: Array = [actor]
	allies.append_array(friends)
	service.prepare_team(allies, foes, "seal_native_qa")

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
			"layers":effect.layers.size(), "rotation":effect.global_rotation,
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
		"key":str(context.get("key", "")), "cast_id":int(context.get("cast_id", 0)),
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

func cleanup() -> void:
	if node_added.is_connected(observe): node_added.disconnect(observe)
	quiet(actor)
	service.stop()
	await process_frame
	check(live_fx().is_empty() and service._visual_casts.is_empty() and service._visual_effects.is_empty(), "service stop clears real cast and recipient effect ownership")
	service.queue_free()
	actor.queue_free()
	for unit in foes + friends: unit.queue_free()
	for projectile in get_nodes_in_group("battle_projectiles"): projectile.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "fixture teardown leaves no effect or projectile")

func check_idle(fixture: Dictionary) -> void:
	var idle: Dictionary = fixture.idle
	check(actor.skin.current_action == &"idle" and actor.skin.facing == StringName(fixture.direction), "action returns to its true idle facing")
	check(actor.skin.sprite_frames.get_frame_texture(idle.clip, 0) == idle.texture, "original seal standing texture identity retained")
	check(actor.skin.scale.is_equal_approx(idle.scale) and actor.skin.offset.is_equal_approx(idle.offset), "original idle scale and offset restored")
	check(actor.skin.rest_body_rect.is_equal_approx(idle.rest_rect) and actor.get_battle_center().is_equal_approx(idle.center), "original standing bounds and gameplay center unchanged")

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

func verify_attack(tier: int, direction_index: int) -> void:
	var fixture := setup(tier, direction_index)
	var enemy: Node = fixture.enemy
	prepare()
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy, actor.global_position), "target is inside actual four-cell attack reach")
	node_added.connect(observe)
	var raw: float = ATTACK_RATIOS[tier-1]*service._power(actor)
	check(is_equal_approx(actor.get_basic_attack_damage(), raw), "native tier attack AP ratio")
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack", fixture.aim, .28)
	var started := Time.get_ticks_msec()
	while int(emitted.get("release", 0)) == 0 and Time.get_ticks_msec()-started < 1000: await process_frame
	var projectiles := get_nodes_in_group("battle_projectiles")
	var projectile_id := 0
	var flight := {"observed":false}
	check(projectiles.size() == 1 and int(emitted.get("release", 0)) == 1, "contact4 releases one actual projectile")
	check(enemy.stats.health == 1000 and hitbox_packets.is_empty() and not emitted.has("impact"), "release is not ranged contact")
	check(actor.stats.mana == STATS.MANA_PER_ATTACK, "one ordinary release gains native attack mana")
	if projectiles.size() == 1:
		var projectile = projectiles[0]
		projectile_id = projectile.get_instance_id()
		var art = projectile.get_node_or_null("AttackPresentation")
		check(is_instance_valid(art) and art.get_script() == FX and art.effect_key == "water_orb", "actual projectile uses water_orb art despite legacy scene filename")
		check(is_equal_approx(projectile.hitbox.damage, raw) and projectile.hitbox.source.get("damage_kind", "") == "magic", "real hitbox carries native magic packet")
		flight = await flight_sample(projectile, enemy)
		flight["observed"] = true
	started = Time.get_ticks_msec()
	while hitbox_packets.is_empty() and Time.get_ticks_msec()-started < 1500: await process_frame
	await process_frame
	var release := receipts.filter(func(r):return r.kind == "release")
	var payload := receipts.filter(func(r):return r.kind == "projectile")
	var hit := receipts.filter(func(r):return r.kind == "impact")
	check(release.size() == 1 and payload.size() == 1 and hit.size() == 1 and hitbox_packets.size() == 1, "exactly one release, flight, real contact packet and impact")
	if release.size() == 1:
		check(release[0].family == "water_release" and release[0].source == actor.get_instance_id() and release[0].facing == fixture.direction, "directional water release belongs to seal")
		if not baseline: check(release[0].frame == 4 and release[0].clip == "attack_"+fixture.direction and release[0].action == "attack", "ordinary hit signal uses reviewed contact4")
	if payload.size() == 1: check(payload[0].family == "water_orb" and payload[0].source == actor.get_instance_id() and payload[0].target == projectile_id, "water payload is bound to the actual projectile")
	if hit.size() == 1: check(hit[0].family == "water_hit" and hit[0].source == enemy.get_instance_id() and hit[0].target == enemy.get_instance_id(), "ordinary impact art is recipient-owned")
	if hitbox_packets.size() == 1 and release.size() == 1:
		check(hitbox_packets[0].source == actor.get_instance_id() and hitbox_packets[0].recipient == enemy.get_instance_id() and hitbox_packets[0].normal_attack and hitbox_packets[0].damage_kind == "magic", "real HurtBox packet attributes impact to seal")
		check(hitbox_packets[0].at > release[0].at, "physical contact occurs after release")
	check(1000-enemy.stats.health == roundi(raw) and impacts == 1, "one native tier magic damage packet and one body impact")
	check(int(service._state(actor).hits) == 1 and actor.stats.mana == STATS.MANA_PER_ATTACK, "one accepted original attack count and no extra mana")
	check(enemy.effects.debuffs.is_empty() and actor.effects.buffs.is_empty() and events.is_empty(), "seal ordinary hit has no invented poison or combat passive")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "contact removes projectile without duplicate legacy effects")
	check_art()
	check_idle(fixture)
	state.exit()
	coverage.append({"tier":tier, "direction":fixture.direction, "action":"attack", "raw_damage":raw,
		"damage":1000-enemy.stats.health, "expected":roundi(raw), "flight_evidence":flight,
		"receipts":receipts.duplicate(true), "hitbox_packets":hitbox_packets.duplicate(true)})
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
	check(is_instance_valid(ability) and ability._released, "native ability reaches its own release deadline")

func skill_damage(tier: int, index: int, power := 100.0) -> int:
	return roundi(SKILL_RATIOS[tier-1]*power*pow(.8, index))

func check_skill_contract(ability: Node, fixture: Dictionary, check_direction := true) -> void:
	var releases := receipts.filter(func(r):return r.kind == "cast_resolve")
	check(releases.size() == 1 and releases[0].family == "water_release" and releases[0].source == actor.get_instance_id() and releases[0].target == actor.get_instance_id(), "native skill releases water art on caster")
	if releases.size() == 1:
		check(releases[0].action == "cast", "native deadline retains cast action")
		if check_direction: check(releases[0].facing == fixture.direction, "skill release follows selected target direction")
		if not baseline: check(releases[0].clip == String(fixture.cast_clip) and releases[0].frame in [4, 5], "native cast uses its actual reviewed clip contract at contact/recovery boundary")
	for event in events:
		if event.event in ["cast_resolve", "skill_hit", "skill_link"]: check(event.cast_id == ability.context.cast_id, "native skill packets share cast_id")
	check(impacts == 0 and hitbox_packets.is_empty() and not emitted.has("release") and not emitted.has("impact") and not emitted.has("projectile"), "instant skill creates no ordinary attack signal or gameplay projectile contact")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "water_wave is cosmetic rather than a second collision projectile")
	check(int(service._state(actor).hits) == 0 and actor.stats.mana == 0, "skill packets do not increment original attack count or gain attack mana")

func check_wave(recipient: Node, origin: Vector2, endpoint: Vector2) -> void:
	var links := events.filter(func(e):return e.event == "skill_link")
	check(links.size() == 1 and waves.size() == 1 and receipts.filter(func(r):return r.kind == "skill_link").size() == 1, "one straight wave for all accepted penetration packets")
	if links.size() == 1:
		check(links[0].target == recipient.get_instance_id() and links[0].from.is_equal_approx(origin) and links[0].to.is_equal_approx(endpoint), "wave endpoint uses furthest accepted projection and correct recipient")
		check(links[0].points.size() == 2 and links[0].points[0].is_equal_approx(origin) and links[0].points[1].is_equal_approx(endpoint), "native wave is an explicit two-point straight axis")
		check(is_equal_approx(links[0].duration, .16) and not links[0].follow, "wave is a finite static accepted-result snapshot")
	if waves.size() == 1:
		check(waves[0].family == "water_wave" and waves[0].source == actor.get_instance_id() and waves[0].target == actor.get_instance_id(), "real wave node is caster-owned while service identifies recipient")
		check(waves[0].resource == "res://assets/effects/animal_combat/water_wave.tres" and waves[0].layers >= 2 and waves[0].layers <= 8, "real exported water wave has bounded visible marks")
		check(waves[0].points.size() == 2 and waves[0].points[0].is_equal_approx(origin) and waves[0].points[1].is_equal_approx(endpoint), "actual rendered path agrees with the accepted straight-axis snapshot")

func line_geometry(origin: Vector2, aim: Vector2) -> Array:
	var result: Array = []
	for enemy in foes:
		var delta: Vector2 = enemy.get_battle_center()-origin
		result.append({"recipient":enemy.get_instance_id(), "center":enemy.get_battle_center(), "distance":delta.length(),
			"projection":delta.dot(aim), "cross_distance":absf(delta.cross(aim)), "half_width":30.0+enemy.stats.get_body_radius()})
	return result

func verify_skill(tier: int, direction_index: int) -> void:
	var fixture := setup(tier, direction_index)
	var origin: Vector2 = actor.get_battle_center()
	var aim: Vector2 = fixture.aim
	var first: Node = fixture.enemy
	place(first, origin+aim*100.0)
	# Distance104 is after the first enemy at100, although projection96 is
	# before it: this distinguishes native radial order from projection order.
	var second := enemy_at(origin+aim*96.0+aim.orthogonal()*40.0)
	var third := enemy_at(origin+aim*220.0-aim.orthogonal()*16.0)
	var fourth := enemy_at(origin+aim*245.0)
	var outside := enemy_at(origin+aim*140.0+aim.orthogonal()*(38.0+first.stats.get_body_radius()))
	var behind := enemy_at(origin-aim*80.0)
	var far := enemy_at(origin+aim*260.0)
	var friend := create_unit("goat")
	place(friend, origin+aim*180.0)
	friends.append(friend)
	actor.target_finder.target = first
	prepare()
	var geometry := line_geometry(origin, aim)
	check(second.get_battle_center().distance_to(origin) > first.get_battle_center().distance_to(origin) and (second.get_battle_center()-origin).dot(aim) < (first.get_battle_center()-origin).dot(aim), "fixture distinguishes radial penetration order from projected order")
	await process_frame
	node_added.connect(observe)
	check(service.can_start_skill(actor), "legal current enemy enables native skill")
	var ability := native_cast()
	check(not ability.context.is_empty() and service._ref(ability.context.get("target")) == first, "native skill retains current enemy despite closer rear enemy")
	check(is_equal_approx(float(ability.context.get("cast_time", 0.0)), .28), "native .28-second windup")
	if not baseline: check(actor.skin.current_action == &"cast" and actor.skin.animation == fixture.cast_clip and not actor.skin.flip_h, "native cast follows actual dedicated/fallback clip without extra mirroring")
	await create_timer(.08).timeout
	check(foes.all(func(unit):return unit.stats.health == 1000) and not emitted.has("skill_hit"), "windup cannot apply early line damage")
	await await_release(ability)
	await process_frame
	var expected := [skill_damage(tier, 0), skill_damage(tier, 1), skill_damage(tier, 2)]
	check([1000-first.stats.health, 1000-second.stats.health, 1000-third.stats.health] == expected, "native 1/.8/.64 penetration damage rounds independently per tier")
	check([fourth.stats.health, outside.stats.health, behind.stats.health, far.stats.health, friend.stats.health, actor.stats.health] == [1000, 1000, 1000, 1000, 1000, 1000], "three-target cap, forward line width, range and team are respected")
	var hits := events.filter(func(e):return e.event == "skill_hit")
	var recipients := [first, second, third]
	check(hits.size() == 3 and receipts.filter(func(r):return r.kind == "skill_hit").size() == 3, "three accepted packets have exactly three impact effects")
	for index in mini(hits.size(), 3):
		check(hits[index].target == recipients[index].get_instance_id() and hits[index].effective == expected[index] and hits[index].shield_damage == 0, "service impact order matches real radial ordering and HP loss")
		check(hits[index].damage_kind == "magic" and hits[index].packet_source == actor.get_instance_id() and hits[index].packet_animal_skill and hits[index].packet_skill_fx_owned and not hits[index].packet_normal_attack, "real BattleUnit damage source marks owned magic skill rather than basic attack")
		check(hits[index].packet_skill_mode == "seal" and hits[index].packet_cast_id == ability.context.cast_id and hits[index].packet_damage_kind == "magic", "actual damage packet retains seal identity and cast_id")
		check(receipts.filter(func(r):return r.kind == "skill_hit" and r.family == "water_hit" and r.source == actor.get_instance_id() and r.target == recipients[index].get_instance_id()).size() == 1, "skill water_hit has caster source and actual enemy target")
	check_wave(third, origin, origin+aim*220.0)
	check_skill_contract(ability, fixture)
	check(foes.all(func(unit):return unit.effects.debuffs.is_empty()) and actor.effects.buffs.is_empty(), "seal line adds no invented poison, control or passive state")
	check_art()
	var settled := [first.stats.health, second.stats.health, third.stats.health]
	await create_timer(.5).timeout
	check(live_fx().is_empty() and [first.stats.health, second.stats.health, third.stats.health] == settled, "wave and impacts expire without delayed damage")
	check_idle(fixture)
	coverage.append({"tier":tier, "direction":fixture.direction, "action":"skill", "expected_damage":expected,
		"cast_clip":String(fixture.cast_clip), "geometry":geometry, "events":events.duplicate(true), "receipts":receipts.duplicate(true), "waves":waves.duplicate(true)})
	await cleanup()

func verify_shield_only(tier: int) -> void:
	var fixture := setup(tier, 0)
	var enemy: Node = fixture.enemy
	enemy.effects.add_shield("qa_absorb", 100, 10.0)
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await await_release(ability)
	await process_frame
	var expected := skill_damage(tier, 0)
	var hits := events.filter(func(e):return e.event == "skill_hit")
	check(enemy.stats.health == 1000 and enemy.effects.shield_total() == 100-expected, "fully shielded native hit still accepts real shield damage")
	check(hits.size() == 1 and hits[0].effective == 0 and hits[0].shield_damage == expected, "shield-only receipt distinguishes HP and shield damage")
	check_wave(enemy, actor.get_battle_center(), enemy.get_battle_center())
	check_skill_contract(ability, fixture)
	check_art()
	edge_coverage.append({"case":"shield_only", "tier":tier, "shield_damage":expected, "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup()

func verify_zero_damage(tier: int) -> void:
	var fixture := setup(tier, 0)
	actor.stats.ability_power = 0
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await await_release(ability)
	await process_frame
	check(fixture.enemy.stats.health == 1000 and not events.any(func(e):return e.event in ["skill_hit", "skill_link"]), "zero native AP accepts no damage and invents no impact or wave")
	check(not receipts.any(func(r):return r.kind in ["skill_hit", "skill_link"]), "rejected damage cannot create a cosmetic accepted hit")
	check_skill_contract(ability, fixture)
	edge_coverage.append({"case":"zero_damage", "tier":tier, "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup()

func verify_power_snapshot(tier: int) -> void:
	var fixture := setup(tier, 0)
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	actor.stats.ability_power = 200
	await await_release(ability)
	await process_frame
	check(is_equal_approx(float(ability.context.power), 100.0) and is_equal_approx(service._power(actor), 200.0), "fixture changes live AP after native cast snapshot")
	check(1000-fixture.enemy.stats.health == skill_damage(tier, 0), "seal uses start-snapshotted AP exactly once")
	check_skill_contract(ability, fixture)
	edge_coverage.append({"case":"power_snapshot", "tier":tier, "snapshot_power":ability.context.power, "live_power":service._power(actor), "events":events.duplicate(true)})
	await cleanup()

func verify_line_boundaries() -> void:
	var fixture := setup(1, 0)
	var origin: Vector2 = actor.get_battle_center()
	var first: Node = fixture.enemy
	place(first, origin+Vector2(80, 0))
	var width: float = 30.0+first.stats.get_body_radius()
	var edge := enemy_at(origin+Vector2(160, width))
	var outside := enemy_at(origin+Vector2(190, width+1.0))
	var last := enemy_at(origin+Vector2(256, 0))
	var far := enemy_at(origin+Vector2(257, 0))
	var behind := enemy_at(origin+Vector2(-30, 0))
	actor.target_finder.target = first
	prepare()
	var geometry := line_geometry(origin, Vector2.RIGHT)
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await await_release(ability)
	await process_frame
	check([1000-first.stats.health, 1000-edge.stats.health, 1000-last.stats.health] == [11, 9, 7], "body-width boundary and exact256 radial range are inclusive")
	check(outside.stats.health == 1000 and far.stats.health == 1000 and behind.stats.health == 1000, "width+1,257px and rear enemies are excluded")
	check_wave(last, origin, origin+Vector2(256, 0))
	check_skill_contract(ability, fixture)
	edge_coverage.append({"case":"line_boundaries", "tier":1, "geometry":geometry, "events":events.duplicate(true)})
	await cleanup()

func verify_live_axis_and_snapshot() -> void:
	var fixture := setup(1, 0)
	var origin: Vector2 = actor.get_battle_center()
	var first: Node = fixture.enemy
	place(first, origin+Vector2(100, 0))
	var right := enemy_at(origin+Vector2(160, 0))
	var down := enemy_at(origin+Vector2(0, 160))
	actor.target_finder.target = first
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	place(first, origin+Vector2(0, 100))
	await await_release(ability)
	await process_frame
	check(ability.context.point.is_equal_approx(origin+Vector2(100, 0)), "cast context keeps original selection point")
	check(first.stats.health == 989 and down.stats.health == 991 and right.stats.health == 1000, "seal line follows live selected target at resolve, not stored point")
	check_wave(down, origin, origin+Vector2(0, 160))
	check_skill_contract(ability, fixture, false)
	if waves.size() == 1:
		var wave = instance_from_id(int(waves[0].node_id))
		check(is_instance_valid(wave), "accepted wave exists for snapshot movement check")
		if is_instance_valid(wave):
			var points: PackedVector2Array = wave.path_points.duplicate()
			var marks: Array = wave.layers.map(func(layer):return layer.global_position)
			actor.position.x += 20
			first.position.x += 50
			down.position.x += 80
			await process_frame
			check(is_instance_valid(wave) and wave.path_points == points and wave.layers.map(func(layer):return layer.global_position) == marks, "accepted wave points and rendered marks do not follow later unit motion")
			await create_timer(.22).timeout
			check(not is_instance_valid(wave) and first.stats.health == 989 and down.stats.health == 991, "snapshot expires without delayed or repeated hits")
	edge_coverage.append({"case":"live_axis_then_static_snapshot", "tier":1, "events":events.duplicate(true), "waves":waves.duplicate(true)})
	await cleanup()

func verify_empty_and_cooldown() -> void:
	var fixture := setup(1, 0)
	service.prepare_team([actor], [], "seal_empty_qa")
	actor.target_finder.target = null
	await process_frame
	node_added.connect(observe)
	check(not service.can_start_skill(actor), "no enemy means no legal cast")
	var empty := native_cast()
	check(empty.context.is_empty() and events.is_empty() and receipts.is_empty(), "empty native use invents no cast or wave")
	place(fixture.enemy, actor.get_battle_center()+Vector2(300, 0))
	prepare()
	check(not service.can_start_skill(actor), "out-of-range current and fallback candidates cannot cast")
	place(fixture.enemy, actor.get_battle_center()+Vector2(180, 0))
	var ability := native_cast()
	await await_release(ability)
	await process_frame
	check(not service.can_start_skill(actor), "native cast establishes minimum interval")
	service.tick(4.99)
	check(not service.can_start_skill(actor), "cannot recast before five seconds")
	service.tick(.02)
	check(service.can_start_skill(actor), "live target permits recast after five seconds")
	actor.effects.cast_locked = true
	check(not service.can_start_skill(actor), "cast lock blocks another native start")
	actor.effects.cast_locked = false
	actor.effects.add_debuff("qa_silence", {"silenced":1.0}, 10.0)
	check(not service.can_start_skill(actor), "real silence field blocks native start")
	actor.effects.debuffs.erase("qa_silence")
	edge_coverage.append({"case":"empty_range_cooldown_and_lock", "tier":1, "events":events.duplicate(true)})
	await cleanup()

func verify_cancelled_windup() -> void:
	var fixture := setup(1, 0)
	prepare()
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await create_timer(.08).timeout
	actor.effects.add_debuff("enemy_seal", {"enemy_seal":1.0, "disarmed":1.0, "silenced":1.0}, 10.0)
	await create_timer(.35).timeout
	check(not ability._released and fixture.enemy.stats.health == 1000, "ordinary seal during windup cancels real line damage")
	check(events.any(func(e):return e.event == "cancel") and not events.any(func(e):return e.event in ["cast_resolve", "skill_hit", "skill_link"]), "cancel emits no accepted release, hit or wave")
	check(live_fx().is_empty() and service._visual_casts.is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "cancel clears cast tracking without leaked effects")
	edge_coverage.append({"case":"sealed_windup_cancel", "tier":1, "events":events.duplicate(true)})
	await cleanup()
