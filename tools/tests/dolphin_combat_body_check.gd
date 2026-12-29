extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Real projectile contact and native three-recipient healing/cleanse packets.
## Run only with isolated animal_combat_fx user data; formal AI is a separate test.
const OUT := "res://artifacts/animal_combat_animation_20261102/body_installation"
const CLEANSE_KEYS := ["enemy_seal", "enemy_slow", "enemy_sunder", "enemy_blight"]
const FX_FAMILIES := {
	"release":"voice_release", "projectile":"sonic_drop", "impact":"water_hit",
	"skill_release":"water_release", "skill_projectile":"sonic_drop",
	"heal":"water_heal", "cleanse":"cleanse_sign",
}
var actor: Node
var service: Node
var partners: Array[Node] = []
var receipts: Array[Dictionary] = []
var events: Array[Dictionary] = []
var link_visuals: Array[Dictionary] = []
var hit_packets: Array[Dictionary] = []
var coverage: Array[Dictionary] = []
var edge_coverage: Array[Dictionary] = []
var baseline := false
var impacts := 0

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated QA data")
	if not failures.is_empty():
		finish()
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	FX = load("res://components/pixel_combat_fx.gd")
	PROFILES = load("res://data/attack_profiles.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	# These are process-local QA values; no profile/settings are saved.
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
	check(coverage.size() == (2 if baseline else 48), "all expected tier/direction attack and skill fixtures completed")
	for tier in ([1] if baseline else [1, 2, 3]):
		await verify_cleanse_only(tier)
		await verify_unproductive_bounce(tier)
		await verify_range_limits(tier)
	await verify_exact_hop_boundary()
	await verify_empty_and_self()
	await verify_cancelled_windup()
	check(edge_coverage.size() == (6 if baseline else 12), "all support edge fixtures completed")
	var report := {
		"animal":"dolphin", "passed":failures.is_empty(),
		"body_verified":not baseline and failures.is_empty(), "baseline_only":baseline,
		"formal_ai_verified":false, "failures":failures, "coverage":coverage,
		"edge_coverage":edge_coverage, "user_data_dir":OS.get_user_data_dir(),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var suffix := "baseline" if baseline else "validation"
	var output := FileAccess.open(OUT+"/dolphin_combat_event_"+suffix+".json", FileAccess.WRITE)
	check(output != null, "event report can be written")
	if output:
		output.store_string(JSON.stringify(report, "\t"))
		output.close()
	finish()

func _quiet_unit(unit: Node) -> void:
	unit.unit_ai.enabled = false
	unit.unit_ai.set_process(false)
	unit.unit_ai.set_physics_process(false)
	unit.set_physics_process(false)
	unit.effects.set_physics_process(false)
	unit.attack_timer.stop()

func _quiet_team() -> void:
	_quiet_unit(actor)
	for friend in partners: _quiet_unit(friend)

func setup(tier: int, direction_index: int) -> Dictionary:
	actor = make_unit("dolphin", Vector2(400, 450))
	_quiet_unit(actor)
	actor.stats.tier = tier
	actor.skin.configure(actor.stats)
	var aim := Vector2.RIGHT.rotated(direction_index*PI/4.0)
	actor.skin.play_action(&"idle", aim)
	impacts = 0
	actor.skin.impact.connect(func(): impacts += 1)
	var idle := {
		"clip":actor.skin.animation,
		"texture":actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, 0),
		"scale":actor.skin.scale, "offset":actor.skin.offset,
		"rest_rect":actor.skin.rest_body_rect, "center":actor.get_battle_center(),
	}
	var enemy = make_unit("goat", Vector2.ZERO, true)
	enemy.position = actor.get_battle_center()+aim*160.0-Vector2(enemy.stats.footprint-Vector2i.ONE)*32.0
	_quiet_unit(enemy)
	service = load("res://custom_nodes/animal_skills_runtime.gd").new()
	root.add_child(service)
	service.set_physics_process(false)
	service.allow_progression = false
	service.visual_event_emitted.connect(_observe_service)
	partners.clear()
	receipts.clear()
	events.clear()
	link_visuals.clear()
	hit_packets.clear()
	emitted.clear()
	legacy_count = 0
	var direction: String = actor.skin.DIRECTIONS[direction_index]
	check(actor.stats.uses_magic_attack() and not actor.stats.is_melee() and actor.stats.attack_range == 3, "dolphin remains a three-cell magic ranged attacker")
	check(is_equal_approx(service._power(actor), 100.0), "unmodified AP100 fixture")
	var row: Dictionary = FX.catalog_for(actor)
	for slot in FX_FAMILIES:
		check(row.get(slot, "") == FX_FAMILIES[slot], "dolphin catalog slot "+slot)
	check(row.get("skill_impact", "").is_empty(), "support has no invented skill impact family")
	if not baseline:
		var frames: SpriteFrames = actor.skin.sprite_frames
		var clip := StringName("attack_"+direction)
		check(frames.has_animation(clip), "native eight-direction attack exists: "+direction)
		if frames.has_animation(clip):
			check(frames.get_frame_count(clip) == 8 and not frames.get_animation_loop(clip), "eight reviewed nonlooping attack frames")
			check(int(frames.get_meta("impact_frames", {}).get(String(clip), -1)) == 4, "authored ordinary contact is frame4")
			if frames.get_frame_count(clip) > 4:
				var texture = frames.get_frame_texture(clip, 4)
				check(texture is AtlasTexture and texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"), "contact consumes the reviewed dolphin atlas")
	# Preserve the actual dolphin idle resource and geometry; no other animal's
	# standing filename, anchor or scale is imposed on this fixture.
	return {"enemy":enemy, "aim":aim, "direction":direction, "idle":idle}

func observe(node: Node) -> void:
	super.observe(node)
	if node.get_script() != FX: return
	receipts.append({
		"node_id":node.get_instance_id(), "kind":node.kind, "family":node.effect_key,
		"source":node.source_id, "target":node.target_id, "at":Time.get_ticks_msec(),
		"frame":actor.skin.frame, "clip":str(actor.skin.animation),
		"action":str(actor.skin.current_action), "facing":str(node.facing),
	})
	# node_added precedes the caller's final position/path assignment.
	_record_ready_effect.call_deferred(node.get_instance_id())

func _record_ready_effect(id: int) -> void:
	var effect = instance_from_id(id)
	if not is_instance_valid(effect) or effect.get_script() != FX: return
	for receipt in receipts:
		if receipt.node_id != id: continue
		receipt["resource"] = str(effect._descriptor.get("resource", ""))
		receipt["position"] = effect.global_position
		receipt["layers"] = effect.layers.size()
		receipt["rotation"] = effect.global_rotation
		receipt["nearest"] = effect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		receipt["path_points"] = Array(effect.path_points)
		break

func _observe_service(owner: Node, event: String, context: Dictionary) -> void:
	if owner != actor: return
	var target = context.get("target")
	var target_id: int = target.get_instance_id() if is_instance_valid(target) else 0
	events.append({
		"event":event, "key":str(context.get("key", "")), "target":target_id,
		"cast_id":int(context.get("cast_id", 0)), "effective":int(context.get("effective", 0)),
		"frame":actor.skin.frame, "clip":str(actor.skin.animation), "action":str(actor.skin.current_action),
		"from":context.get("from", Vector2.ZERO), "to":context.get("to", Vector2.ZERO),
		"duration":float(context.get("duration", 0.0)), "follow":bool(context.get("follow", true)),
		"health":target.stats.health if is_instance_valid(target) else -1,
		"debuffs":target.effects.debuffs.keys() if is_instance_valid(target) else [],
	})
	if event != "skill_link": return
	var visual := {"recipient":target_id, "found":false}
	for effect in get_nodes_in_group("animal_combat_fx"):
		if effect.is_queued_for_deletion() or effect.source_id != actor.get_instance_id() or effect.kind != "skill_link": continue
		if effect.path_points.size() < 2: continue
		if not effect.path_points[0].is_equal_approx(context.from) or not effect.path_points[-1].is_equal_approx(context.to): continue
		visual.merge({"found":true, "source":effect.source_id, "target":effect.target_id,
			"family":effect.effect_key, "resource":str(effect._descriptor.get("resource", "")),
			"points":Array(effect.path_points), "layers":effect.layers.size(), "lifetime":effect.lifetime}, true)
		break
	link_visuals.append(visual)

func _observe_hurt(damage: float, source: Dictionary) -> void:
	var reference := source.get("actor") as WeakRef
	var source_actor = reference.get_ref() if reference else null
	hit_packets.append({"damage":damage, "source":source_actor.get_instance_id() if is_instance_valid(source_actor) else 0,
		"normal_attack":bool(source.get("normal_attack", false)), "damage_kind":str(source.get("damage_kind", "")),
		"at":Time.get_ticks_msec()})

func cleanup(enemy: Node) -> void:
	if node_added.is_connected(observe): node_added.disconnect(observe)
	_quiet_team()
	service.stop()
	await process_frame
	check(_live_fx().is_empty(), "service stop removes owner and recipient effects")
	check(service._visual_casts.is_empty() and service._visual_effects.is_empty(), "service stop clears visual tracking")
	service.queue_free()
	actor.queue_free()
	enemy.queue_free()
	for friend in partners: friend.queue_free()
	# A failed contact must not leak its projectile into the next independent case.
	for projectile in get_nodes_in_group("battle_projectiles"): projectile.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "fixture teardown leaves no projectile or pixel effect")

func _live_fx() -> Array:
	return get_nodes_in_group("animal_combat_fx").filter(func(effect):return is_instance_valid(effect) and not effect.is_queued_for_deletion())

func _check_idle(fixture: Dictionary) -> void:
	var idle: Dictionary = fixture.idle
	check(actor.skin.current_action == &"idle" and actor.skin.facing == StringName(fixture.direction), "action naturally returns to its standing direction")
	check(actor.skin.sprite_frames.get_frame_texture(idle.clip, 0) == idle.texture, "real idle texture identity is retained")
	check(actor.skin.scale.is_equal_approx(idle.scale) and actor.skin.offset.is_equal_approx(idle.offset), "real idle scale and offset are restored")
	check(actor.skin.rest_body_rect.is_equal_approx(idle.rest_rect) and actor.get_battle_center().is_equal_approx(idle.center), "standing bounds and gameplay anchor remain unchanged")

func _check_receipt_art() -> void:
	for receipt in receipts:
		check(receipt.get("resource", "") == "res://assets/effects/animal_combat/"+receipt.family+".tres", "actual effect uses exported "+receipt.family)
		check(int(receipt.get("layers", 0)) > 0 and bool(receipt.get("nearest", false)) and is_zero_approx(float(receipt.get("rotation", 1.0))), "exported pixel effect has visible layers without atlas rotation")

func verify_attack(tier: int, direction_index: int) -> void:
	var fixture := setup(tier, direction_index)
	var enemy: Node = fixture.enemy
	service.prepare_team([actor], [enemy], "dolphin_attack_qa")
	enemy.hurt_box.collision_layer = 2
	enemy.hurt_box.collision_mask = 1
	enemy.hurt_box.hurt.connect(_observe_hurt)
	await process_frame
	check(actor.detect_range.is_unit_in_range(enemy, actor.global_position), "physical projectile target is in real three-cell reach")
	node_added.connect(observe)
	var before: int = enemy.stats.health
	var raw: float = [.085, .1445, .255][tier-1]*service._power(actor)
	check(is_equal_approx(actor.get_basic_attack_damage(), raw), "tier attack keeps its native AP ratio")
	var expected := roundi(raw)
	var state = load("res://scenes/battle_unit/ai/auto_attack_state.gd").new(actor, enemy)
	state.enter()
	actor.attack_timer.stop()
	actor.skin.play_action(&"attack", fixture.aim, .28)
	var started := Time.get_ticks_msec()
	while int(emitted.get("release", 0)) == 0 and Time.get_ticks_msec()-started < 1000:
		await process_frame
	var projectiles := get_nodes_in_group("battle_projectiles")
	var projectile_id := 0
	var flight_evidence := {"tier":tier, "direction":fixture.direction, "observed":false}
	check(int(emitted.get("release", 0)) == 1 and projectiles.size() == 1, "contact releases exactly one real sonic projectile")
	check(enemy.stats.health == before and hit_packets.is_empty() and not emitted.has("impact"), "release cannot damage or show a hit before collision")
	if projectiles.size() == 1:
		var projectile = projectiles[0]
		projectile_id = projectile.get_instance_id()
		var art = projectile.get_node_or_null("AttackPresentation")
		check(is_instance_valid(art) and art.get_script() == FX and art.effect_key == "sonic_drop", "sonic_drop is a child of the real projectile")
		check(is_equal_approx(projectile.hitbox.damage, raw) and projectile.hitbox.source.get("damage_kind", "") == "magic", "original hitbox carries the magic packet")
		var point: Vector2 = projectile.global_position
		var art_point: Vector2 = art.global_position if is_instance_valid(art) else Vector2.ZERO
		var first_physics_frame := Engine.get_physics_frames()
		var first_process_frame := Engine.get_process_frames()
		var flight_started := Time.get_ticks_msec()
		var samples: Array[Dictionary] = []
		# An idle SceneTreeTimer can resume before a projectile's physics update.
		# physics_frame also fires BEFORE node updates, so cross it and then wait
		# for process_frame before reading completed movement; do this twice.
		for tick in 2:
			await physics_frame
			await process_frame
			var live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
			samples.append({"sample":tick+1, "physics_frame":Engine.get_physics_frames(),
				"process_frame":Engine.get_process_frames(), "at":Time.get_ticks_msec(), "alive":live,
				"position":projectile.global_position if live else Vector2.ZERO,
				"displacement":projectile.global_position.distance_to(point) if live else -1.0,
				"recipient_health":enemy.stats.health, "hit_packet_count":hit_packets.size()})
			if not live: break
		var still_live: bool = is_instance_valid(projectile) and not projectile.is_queued_for_deletion()
		var physics_delta := Engine.get_physics_frames()-first_physics_frame
		var displacement: float = projectile.global_position.distance_to(point) if still_live else -1.0
		flight_evidence.merge({"observed":true, "projectile":projectile_id,
			"physics_frame_before":first_physics_frame, "physics_frame_after":Engine.get_physics_frames(), "physics_frame_delta":physics_delta,
			"process_frame_before":first_process_frame, "process_frame_after":Engine.get_process_frames(), "process_frame_delta":Engine.get_process_frames()-first_process_frame,
			"at_before":flight_started, "at_after":Time.get_ticks_msec(), "elapsed_ms":Time.get_ticks_msec()-flight_started,
			"position_before":point, "position_after":projectile.global_position if still_live else Vector2.ZERO,
			"displacement":displacement, "alive_after":still_live, "samples":samples,
			"art_position_before":art_point, "art_position_after":art.global_position if is_instance_valid(art) else Vector2.ZERO,
			"art_displacement":art.global_position.distance_to(art_point) if is_instance_valid(art) else -1.0,
			"recipient_health_before":before, "recipient_health_after":enemy.stats.health, "hit_packet_count":hit_packets.size()}, true)
		var flight_label := "tier%d %s" % [tier, fixture.direction]
		check(samples.size() == 2 and physics_delta >= 2, flight_label+" samples two completed physics ticks")
		check(still_live and displacement > 0.0, flight_label+" native projectile advances before contact")
		check(enemy.stats.health == before and hit_packets.is_empty() and not emitted.has("impact"), flight_label+" completed precontact physics ticks cause no early damage or hit")
	started = Time.get_ticks_msec()
	while hit_packets.is_empty() and Time.get_ticks_msec()-started < 1400:
		await process_frame
	await process_frame
	var releases := receipts.filter(func(r):return r.kind == "release")
	var flights := receipts.filter(func(r):return r.kind == "projectile")
	var hits := receipts.filter(func(r):return r.kind == "impact")
	check(releases.size() == 1 and flights.size() == 1 and hits.size() == 1, "one release, one flight and one accepted contact")
	if releases.size() == 1:
		check(releases[0].family == "voice_release" and releases[0].source == actor.get_instance_id() and releases[0].facing == fixture.direction, "directional voice release belongs to dolphin")
		if not baseline: check(releases[0].frame == 4 and releases[0].clip == "attack_"+fixture.direction and releases[0].action == "attack", "ordinary release occurs at reviewed contact4")
	if flights.size() == 1:
		check(flights[0].family == "sonic_drop" and flights[0].source == actor.get_instance_id() and flights[0].target == projectile_id, "ordinary sonic flight retains caster ownership and actual projectile target")
	if hits.size() == 1:
		check(hits[0].family == "water_hit" and hits[0].source == enemy.get_instance_id() and hits[0].target == enemy.get_instance_id(), "accepted water_hit belongs to its actual recipient")
	if hit_packets.size() == 1 and releases.size() == 1:
		check(hit_packets[0].source == actor.get_instance_id() and hit_packets[0].normal_attack and hit_packets[0].damage_kind == "magic", "HurtBox source packet attributes recipient-owned impact to dolphin")
		check(hit_packets[0].at > releases[0].at, "real collision occurs after release")
	else: check(false, "exactly one real HurtBox packet")
	check(before-enemy.stats.health == expected and impacts == 1, "one unchanged tier magic damage and one body impact signal")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "collision removes projectile without duplicate legacy art")
	_check_receipt_art()
	_check_idle(fixture)
	state.exit()
	coverage.append({"tier":tier, "direction":fixture.direction, "action":"attack", "recipient":enemy.get_instance_id(), "projectile":projectile_id, "raw_damage":raw,
		"damage":before-enemy.stats.health, "expected":expected, "flight_evidence":flight_evidence, "receipts":receipts.duplicate(true), "hit_packets":hit_packets.duplicate(true)})
	await cleanup(enemy)

func add_partner(aim: Vector2, distance: float, health: int, maximum := 1000) -> Node:
	var friend = make_unit("goat", Vector2.ZERO)
	friend.position = actor.get_battle_center()+aim*distance-Vector2(friend.stats.footprint-Vector2i.ONE)*32.0
	# The inherited factory shallow-duplicates UnitStats. Mutating its shared
	# max_health array with assign let the next goat reset this one's 2000 HP to
	# 1000 HP, making 300/1000 beat the intended 400/2000 first patient.
	# Detach this fixture's caps before another unit is created.
	var health_caps: Array[int] = [maximum, maximum, maximum]
	friend.stats.max_health = health_caps
	friend.stats.health = health
	_quiet_unit(friend)
	partners.append(friend)
	return friend

func apply_cleanse_fixture(friend: Node) -> Dictionary:
	friend.stats.armor = 20
	var prior := {"interval":friend.get_attack_interval(), "armor":friend.get_resistance(false)}
	# Exact ordinary-enemy payload keys from enemy_counter_combat.gd; timers are
	# frozen and last10s, so expiration cannot masquerade as the dolphin cleanse.
	friend.effects.add_debuff("enemy_seal", {"enemy_seal":1.0, "disarmed":1.0, "silenced":1.0}, 10.0)
	friend.effects.add_debuff("enemy_slow", {"attack_slow":.25}, 10.0)
	friend.effects.add_debuff("enemy_sunder", {"armor_reduction":.3}, 10.0)
	friend.effects.add_debuff("enemy_blight", {"healing_reduction":.8}, 10.0)
	friend.effects.add_debuff("qa_unrelated", {"qa_marker":1.0}, 10.0)
	check(not friend.can_act() and not friend.can_auto_attack() and not friend.unit_ai.enabled, "ordinary seal really disables action before cleanse")
	check(friend.get_attack_interval() > prior.interval and friend.get_resistance(false) < prior.armor, "slow and sunder affect actual combat getters")
	return prior

func check_cleansed(friend: Node, prior: Dictionary) -> void:
	for key in CLEANSE_KEYS: check(not friend.effects.debuffs.has(key), "native cleanse removes "+key)
	for key in ["enemy_seal", "disarmed", "silenced", "attack_slow", "armor_reduction", "healing_reduction"]:
		check(is_zero_approx(friend.effects.strongest(key)), "native cleanse restores actual field "+key)
	check(friend.can_act() and friend.can_auto_attack() and friend.unit_ai.enabled, "ordinary seal recovery restores action and AI")
	check(is_equal_approx(friend.get_attack_interval(), prior.interval) and is_equal_approx(friend.get_resistance(false), prior.armor), "real attack interval and armor return to their prior values")
	check(friend.effects.debuffs.has("qa_unrelated"), "unrelated debuff survives whitelist cleanse")

func native_cast() -> Node:
	var ability = load("res://scenes/_abilities/animal_skill.tscn").instantiate()
	actor.add_child(ability)
	ability.caster = actor
	ability.use()
	return ability

func await_release(ability: Node) -> void:
	var started := Time.get_ticks_msec()
	while is_instance_valid(ability) and not ability._released and Time.get_ticks_msec()-started < 1500:
		await process_frame
	check(is_instance_valid(ability) and ability._released, "native animal_skill reaches its own release deadline")

func heal_amount(tier: int, bounce: int) -> int:
	return roundi(9.0*(1.0+.55*(tier-1))*(.65+.35*actor.stats.gold_cost)*service._power(actor)/100.0*pow(.75, bounce))

func _check_support_release(fixture: Dictionary, ability: Node) -> void:
	var releases := receipts.filter(func(r):return r.kind == "cast_resolve")
	check(releases.size() == 1, "one native support release")
	if releases.size() == 1:
		check(releases[0].family == "water_release" and releases[0].source == actor.get_instance_id() and releases[0].target == actor.get_instance_id(), "native release uses dolphin water art on caster")
		check(releases[0].facing == fixture.direction and releases[0].action == "cast", "native release follows the chosen friendly direction")
		if not baseline:
			check(releases[0].clip == "attack_"+fixture.direction and releases[0].frame in [4, 5], "native timer resolves at the authored contact or immediately following phase")
	check(not emitted.has("release") and not emitted.has("impact") and not emitted.has("projectile") and impacts == 0, "support cannot emit an ordinary attack signal or contact")
	check(get_nodes_in_group("battle_projectiles").is_empty() and legacy_count == 0, "accepted support paths create no gameplay projectile or legacy overlay")
	for event in events:
		if event.event in ["heal", "skill_link", "cast_resolve"]:
			check(event.cast_id == ability.context.cast_id, "accepted support packet retains its native cast_id")
	for friend in partners + [actor]:
		check(not friend.has_meta("animal_heal_fx_owned"), "temporary heal visual ownership is restored")

func _check_links(recipients: Array, origin: Vector2) -> void:
	var links := events.filter(func(e):return e.event == "skill_link")
	check(links.size() == recipients.size() and link_visuals.size() == recipients.size(), "one link event per actual benefited recipient")
	var previous := origin
	for index in mini(links.size(), recipients.size()):
		var recipient = recipients[index]
		check(links[index].target == recipient.get_instance_id(), "native benefit order determines link recipient")
		check(links[index].from.is_equal_approx(previous) and links[index].to.is_equal_approx(recipient.get_battle_center()), "link joins last accepted point to actual recipient")
		check(is_equal_approx(links[index].duration, .16) and not links[index].follow, "link is a short static accepted-packet snapshot")
		if index < link_visuals.size():
			var visual: Dictionary = link_visuals[index]
			check(visual.get("found", false) and visual.get("family", "") == "sonic_drop", "accepted nonzero path has actual sonic_drop art")
			check(visual.get("source", 0) == actor.get_instance_id() and visual.get("target", 0) == actor.get_instance_id(), "snapshot node belongs to caster, service target identifies recipient")
			check(int(visual.get("layers", 0)) >= 2 and int(visual.get("layers", 0)) <= 8, "actual snapshot uses bounded path markers")
		previous = recipient.get_battle_center()

func verify_skill(tier: int, direction_index: int) -> void:
	var fixture := setup(tier, direction_index)
	var enemy: Node = fixture.enemy
	var first := add_partner(fixture.aim, 120.0, 400, 2000)
	var second := add_partner(fixture.aim, 180.0, 300)
	var third := add_partner(fixture.aim, 240.0, 600)
	var fourth := add_partner(fixture.aim, 255.0, 700)
	var nearer := add_partner(-fixture.aim, 48.0, 800)
	var far := add_partner(-fixture.aim, 400.0, 1)
	var prior := apply_cleanse_fixture(first)
	service.prepare_team([actor, far, nearer, fourth, third, second, first], [enemy], "dolphin_support_qa")
	await process_frame
	node_added.connect(observe)
	check(first.stats.get_max_health() == 2000 and second.stats.get_max_health() == 1000, "separate fixture health-cap arrays survive later goat creation")
	check(first.stats.health > second.stats.health and first.stats.get_health_percentage() < second.stats.get_health_percentage(), "fixture distinguishes lowest percentage from lowest absolute HP")
	var selection_fixture: Array[Dictionary] = []
	for friend in [first, second, third, fourth, nearer, far, actor]:
		selection_fixture.append({"recipient":friend.get_instance_id(), "health":friend.stats.health,
			"max_health":friend.stats.get_max_health(), "ratio":friend.stats.get_health_percentage(),
			"position":friend.get_battle_center(), "caster_distance":actor.get_battle_center().distance_to(friend.get_battle_center())})
	check(service.can_start_skill(actor), "injured or cleansable ally makes native support legal")
	var ability := native_cast()
	check(not ability.context.is_empty() and service._ref(ability.context.get("target")) == first, "lowest HP percentage wins over lower absolute HP and proximity")
	check(is_equal_approx(float(ability.context.get("cast_time", 0.0)), .28), "native support keeps its .28s windup")
	if not baseline: check(actor.skin.current_action == &"cast" and actor.skin.animation == StringName("attack_"+fixture.direction), "native support uses reviewed directional attack body fallback")
	await create_timer(.08).timeout
	check(first.stats.health == 400 and second.stats.health == 300 and third.stats.health == 600 and first.effects.debuffs.has("enemy_blight"), "windup neither heals nor cleanses early")
	await await_release(ability)
	check_cleansed(first, prior)
	_quiet_team()
	await process_frame
	var expected := [heal_amount(tier, 0), heal_amount(tier, 1), heal_amount(tier, 2)]
	check([first.stats.health-400, second.stats.health-300, third.stats.health-600] == expected, "three native heals independently round 1/.75/.5625 after cleansing blight")
	check(fourth.stats.health == 700 and nearer.stats.health == 800 and far.stats.health == 1 and actor.stats.health == 1000 and enemy.stats.health == 1000, "three-total cap, first-target priority, team and caster range are respected")
	var heals := events.filter(func(e):return e.event == "heal")
	var clean := events.filter(func(e):return e.event == "cleanse")
	var recipients := [first, second, third]
	check(heals.size() == 3 and clean.size() == 1 and clean[0].target == first.get_instance_id(), "actual service reports three heals and one real four-status cleanse")
	check(receipts.filter(func(r):return r.kind == "heal").size() == 3 and receipts.filter(func(r):return r.kind == "cleanse").size() == 1, "no duplicate recipient-owned generic heal or cleanse overlay")
	for index in mini(heals.size(), recipients.size()):
		check(heals[index].target == recipients[index].get_instance_id() and heals[index].effective == expected[index], "service effective healing matches recipient HP delta and bounce order")
		check(receipts.filter(func(r):return r.kind == "heal" and r.family == "water_heal" and r.source == actor.get_instance_id() and r.target == recipients[index].get_instance_id()).size() == 1, "one dolphin-owned water heal per actual recipient")
	if clean.size() == 1 and not heals.is_empty(): check(events.find(clean[0]) < events.find(heals[0]), "blight cleanse precedes same-recipient healing")
	check(receipts.filter(func(r):return r.kind == "cleanse" and r.family == "cleanse_sign" and r.source == actor.get_instance_id() and r.target == first.get_instance_id()).size() == 1, "real cleanse sign belongs to cleansed ally")
	_check_links(recipients, fixture.idle.center)
	_check_support_release(fixture, ability)
	_check_receipt_art()
	var settled := [first.stats.health, second.stats.health, third.stats.health]
	await create_timer(1.1).timeout
	check(_live_fx().is_empty(), "support heal, looped cleanse sign and path all expire naturally")
	check([first.stats.health, second.stats.health, third.stats.health] == settled, "cosmetic playback cannot repeat healing")
	_check_idle(fixture)
	coverage.append({"tier":tier, "direction":fixture.direction, "action":"skill", "healing":expected,
		"selection_fixture":selection_fixture, "receipts":receipts.duplicate(true), "events":events.duplicate(true), "link_visuals":link_visuals.duplicate(true)})
	await cleanup(enemy)

func verify_cleanse_only(tier: int) -> void:
	var fixture := setup(tier, 0)
	var friend := add_partner(Vector2.RIGHT, 160.0, 1000)
	var prior := apply_cleanse_fixture(friend)
	service.prepare_team([actor, friend], [fixture.enemy], "dolphin_cleanse_only_qa")
	await process_frame
	node_added.connect(observe)
	check(service.can_start_skill(actor), "full-health ally with ordinary debuffs is eligible")
	var ability := native_cast()
	await await_release(ability)
	check_cleansed(friend, prior)
	_quiet_team()
	await process_frame
	check(friend.stats.health == 1000 and not emitted.has("heal") and not events.any(func(e):return e.event == "heal"), "cleanse-only recipient receives no invented healing or heal art")
	check(events.filter(func(e):return e.event == "cleanse").size() == 1, "four removed debuffs produce one accepted cleanse event")
	_check_links([friend], actor.get_battle_center())
	_check_support_release(fixture, ability)
	_check_receipt_art()
	edge_coverage.append({"case":"cleanse_only", "tier":tier, "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup(fixture.enemy)

func verify_unproductive_bounce(tier: int) -> void:
	var fixture := setup(tier, 0)
	var first := add_partner(Vector2.RIGHT, 120.0, 200)
	var healthy := add_partner(Vector2.RIGHT, 180.0, 1000)
	var third := add_partner(Vector2.RIGHT, 240.0, 600)
	var fourth := add_partner(Vector2.RIGHT, 250.0, 700)
	service.prepare_team([actor, first, healthy, third, fourth], [fixture.enemy], "dolphin_empty_hop_qa")
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await await_release(ability)
	_quiet_team()
	await process_frame
	check(first.stats.health == 200+heal_amount(tier, 0) and third.stats.health == 600+heal_amount(tier, 2), "healthy intermediate consumes one bounce and third keeps .5625 multiplier")
	check(healthy.stats.health == 1000 and fourth.stats.health == 700, "healthy intermediate and fourth target receive no benefit")
	check(not events.any(func(e):return e.event in ["heal", "cleanse", "skill_link"] and e.target == healthy.get_instance_id()), "unproductive visit has no fabricated support receipt")
	_check_links([first, third], actor.get_battle_center())
	_check_support_release(fixture, ability)
	edge_coverage.append({"case":"unproductive_bounce", "tier":tier, "events":events.duplicate(true), "link_visuals":link_visuals.duplicate(true)})
	await cleanup(fixture.enemy)

func verify_range_limits(tier: int) -> void:
	var fixture := setup(tier, 0)
	var first := add_partner(Vector2.RIGHT, 240.0, 200)
	var second := add_partner(Vector2.RIGHT, 250.0, 400)
	var hop_outside := add_partner(Vector2.RIGHT, 121.0, 600)
	var caster_outside := add_partner(Vector2.RIGHT, 257.0, 100)
	service.prepare_team([actor, first, second, hop_outside, caster_outside], [fixture.enemy], "dolphin_range_qa")
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	check(service._ref(ability.context.get("target")) == first, "lowest-health ally outside caster256 cannot be first target")
	await await_release(ability)
	_quiet_team()
	await process_frame
	check(first.stats.health == 200+heal_amount(tier, 0) and second.stats.health == 400+heal_amount(tier, 1), "two reachable recipients accept their native heals")
	check(hop_outside.stats.health == 600 and caster_outside.stats.health == 100, "129px hop and257px caster candidate remain excluded")
	_check_links([first, second], actor.get_battle_center())
	_check_support_release(fixture, ability)
	edge_coverage.append({"case":"range_limits", "tier":tier, "events":events.duplicate(true)})
	await cleanup(fixture.enemy)

func verify_exact_hop_boundary() -> void:
	var fixture := setup(1, 0)
	var first := add_partner(Vector2.RIGHT, 150.0, 200)
	var second := add_partner(Vector2.RIGHT, 150.0, 400)
	second.position += Vector2(0, 128)
	service.prepare_team([actor, first, second], [fixture.enemy], "dolphin_exact128_qa")
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await await_release(ability)
	_quiet_team()
	await process_frame
	check(second.stats.health == 400+heal_amount(1, 1), "exact128px hop is inclusive within caster256 pool")
	_check_links([first, second], actor.get_battle_center())
	edge_coverage.append({"case":"exact128_hop", "tier":1, "events":events.duplicate(true), "link_visuals":link_visuals.duplicate(true)})
	await cleanup(fixture.enemy)

func verify_empty_and_self() -> void:
	var fixture := setup(1, 0)
	service.prepare_team([actor], [fixture.enemy], "dolphin_self_qa")
	await process_frame
	node_added.connect(observe)
	check(not service.can_start_skill(actor), "no wound or cleansable state means no legal support")
	var empty := native_cast()
	check(empty.context.is_empty() and events.is_empty() and receipts.is_empty(), "empty native use invents no cast or visual")
	actor.stats.health = 999
	check(service.can_start_skill(actor), "self is an eligible injured ally")
	var ability := native_cast()
	await await_release(ability)
	_quiet_team()
	await process_frame
	check(actor.stats.health == 1000, "self healing clamps to one missing HP")
	var heals := events.filter(func(e):return e.event == "heal")
	check(heals.size() == 1 and heals[0].target == actor.get_instance_id() and heals[0].effective == 1, "self receipt records accepted healing rather than raw amount")
	check(receipts.filter(func(r):return r.kind == "heal" and r.source == actor.get_instance_id() and r.target == actor.get_instance_id() and r.family == "water_heal").size() == 1, "self heal has one owned water ring")
	check(receipts.filter(func(r):return r.kind == "heal").size() == 1, "self healing suppresses duplicate generic heal art")
	check(not receipts.any(func(r):return r.kind == "skill_link"), "zero-length self path creates no invented traveling mark")
	check(not service.can_start_skill(actor), "native cast establishes five-second cooldown")
	actor.stats.health = 900
	service.tick(4.99)
	check(not service.can_start_skill(actor), "injured self still cannot recast before minimum interval")
	service.tick(.02)
	check(service.can_start_skill(actor), "real cooldown permits injured self after five seconds")
	_check_support_release(fixture, ability)
	edge_coverage.append({"case":"empty_self_and_cooldown", "tier":1, "events":events.duplicate(true), "receipts":receipts.duplicate(true)})
	await cleanup(fixture.enemy)

func verify_cancelled_windup() -> void:
	var fixture := setup(1, 0)
	var friend := add_partner(Vector2.RIGHT, 160.0, 400)
	friend.effects.add_debuff("enemy_blight", {"healing_reduction":.8}, 10.0)
	service.prepare_team([actor, friend], [fixture.enemy], "dolphin_cancel_qa")
	await process_frame
	node_added.connect(observe)
	var ability := native_cast()
	await create_timer(.08).timeout
	actor.effects.add_debuff("enemy_seal", {"enemy_seal":1.0, "disarmed":1.0, "silenced":1.0}, 10.0)
	await create_timer(.35).timeout
	check(not ability._released and friend.stats.health == 400 and friend.effects.debuffs.has("enemy_blight"), "ordinary seal during windup cancels real heal and cleanse")
	check(events.any(func(e):return e.event == "cancel") and not events.any(func(e):return e.event in ["heal", "cleanse", "skill_link", "cast_resolve"]), "cancel cannot produce accepted support packets")
	check(service._visual_casts.is_empty() and _live_fx().is_empty() and get_nodes_in_group("battle_projectiles").is_empty(), "cancel clears cast tracking without leaked effects")
	edge_coverage.append({"case":"sealed_windup_cancel", "tier":1, "events":events.duplicate(true)})
	await cleanup(fixture.enemy)
