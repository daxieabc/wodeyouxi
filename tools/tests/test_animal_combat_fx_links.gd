extends SceneTree
## Accepted skill paths are instantaneous visual snapshots, never projectiles.
var FX
var UNIT
var failures: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func make_unit(id: String, at: Vector2):
	var actor = UNIT.instantiate()
	actor.stats = load("res://data/units/" + id + ".tres").duplicate()
	root.add_child(actor)
	actor.stats.health = actor.stats.get_max_health()
	actor.position = at
	actor.collision_layer = 0
	actor.hurt_box.collision_layer = 0
	actor.hurt_box.collision_mask = 0
	return actor

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "isolated skill-path test data")
	if not failures.is_empty(): finish(); return
	FX = load("res://components/pixel_combat_fx.gd")
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	root.get_node("GameSettings").values["reduce_motion"] = false
	Engine.max_fps = 120
	var target = make_unit("cow", Vector2(500, 220))
	for fixture: Array in [["duck", "water_orb"], ["giraffe", "seed_pod"], ["seal", "water_wave"], ["dolphin", "sonic_drop"]]:
		var actor = make_unit(fixture[0], Vector2(100, 200))
		var before := [actor.stats.health, target.stats.health, actor.stats.mana, target.stats.mana, actor.position, target.position, target.effects.shield_total()]
		# from is a previous accepted victim, deliberately different from caster.
		var from := Vector2(270, 200)
		var to := Vector2(450, 260)
		var link = FX.visual_event(actor, "skill_link", {"key": "skill_projectile", "target": target, "from": from, "to": to, "duration": 0.18})
		check(is_instance_valid(link), "accepted skill packet consumes its payload resource: " + fixture[0])
		if is_instance_valid(link):
			check(link.layers.size() >= 2 and link.layers.size() <= 8, "instantaneous path uses a bounded number of marks")
			check(link.layers[0].sprite_frames.resource_path == "res://assets/effects/animal_combat/" + fixture[1] + ".tres", "visible marks use the selected exported payload: " + fixture[0])
			check(link.layers[0].global_position == from and link.layers[-1].global_position == to, "chain path uses exact previous-recipient and current-recipient snapshots")
			check(link.layers[0].global_rotation == 0.0 and link.layers[0].animation == &"right", "path keeps baked directional pixels")
			check(get_nodes_in_group("battle_projectiles").is_empty(), "instantaneous skill marks create no gameplay projectile")
			check(before == [actor.stats.health, target.stats.health, actor.stats.mana, target.stats.mana, actor.position, target.position, target.effects.shield_total()], "drawing a path cannot change combat or actor motion")
			actor.position += Vector2(25, 0)
			target.position += Vector2(-25, 0)
			await process_frame
			check(link.layers[0].global_position == from and link.layers[-1].global_position == to, "path snapshot never follows or retargets moving units")
			await create_timer(0.07).timeout
			check(is_instance_valid(link) and link.modulate.a < 1.0, "accepted path fades quickly without moving its endpoints")
		await create_timer(0.22).timeout
		check(not is_instance_valid(link), "accepted skill path expires promptly")
		actor.queue_free()
		await process_frame
	var chain_actor = make_unit("duck", Vector2(100, 400))
	var tongue_actor = make_unit("frog", Vector2(100, 300))
	var tongue_release = FX.visual_event(tongue_actor,"cast_resolve",{"key":"skill_release","target":target,"aim":Vector2.RIGHT})
	check(is_instance_valid(tongue_release),"tongue skill release flash exists")
	if is_instance_valid(tongue_release):
		check(tongue_release.global_position.x-tongue_actor.get_battle_center().x>8.0,"skill release flash also starts forward at mouth")
		tongue_release.queue_free()
	for distance in [12.0, 100.0]:
		var origin: Vector2 = tongue_actor.get_battle_center()
		var destination: Vector2 = origin + Vector2.RIGHT * distance
		var context := {"key":"tongue_tip", "from":origin, "to":destination}
		var tongue = FX.visual_event(tongue_actor, "skill_link", context)
		check(is_instance_valid(tongue), "frog cosmetic path exists at close and ranged distance")
		if is_instance_valid(tongue):
			check(tongue.path_points[0].x > origin.x and tongue.path_points[0].x < destination.x, "mouth stays between caster and close target")
			check(tongue.path_points[-1].is_equal_approx(destination), "frog visual endpoint retains accepted victim")
			check(context.from == origin and context.to == destination, "drawing mouth offset does not mutate accepted event")
			var tether := tongue.get_node_or_null("SkillTongueTether") as Line2D
			check(tether != null and tongue.layers.size()==1,"one tongue tip and continuous tether instead of repeated overlapping tips")
			if tether:
				check(not tether.antialiased and is_equal_approx(tether.width,2.0),"skill tether keeps crisp two-pixel width")
				check(tether.to_global(tether.get_point_position(0)).distance_to(tongue.path_points[0])<1.0,"tether begins at reviewed mouth origin")
				check(tether.to_global(tether.get_point_position(1)).distance_to(destination)<1.0,"skill tether reaches accepted target")
			tongue.queue_free()
	tongue_actor.queue_free()
	var polyline = FX.visual_event(chain_actor, "skill_link", {"points": [Vector2(100, 400), Vector2(200, 400), Vector2(200, 500)], "target": target})
	if is_instance_valid(polyline):
		check(polyline.layers[-1].global_position == Vector2(200, 500) and polyline.layers[-1].animation == &"down", "chain marks follow the actual accepted polyline")
		for mark in polyline.layers:
			check(is_equal_approx(mark.global_position.y, 400.0) or is_equal_approx(mark.global_position.x, 200.0), "polyline never draws a diagonal shortcut across unselected ground")
	FX.visual_event(chain_actor, "battle_end", {})
	await process_frame
	check(not is_instance_valid(polyline), "battle end clears accepted path snapshots")
	root.get_node("GameSettings").values["reduce_motion"] = true
	check(FX.visual_event(chain_actor, "skill_link", {"from": Vector2(100, 400), "to": Vector2(200, 400)}) == null, "reduced motion suppresses skill path flashes")
	root.get_node("GameSettings").values["reduce_motion"] = false
	chain_actor.queue_free()
	await _area_burst()
	await _afterimage("red_panda", "evade", true)
	await _afterimage("gecko", "escape", false)
	target.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("animal_combat_fx").is_empty(), "skill-path and evade effects leave no detached nodes")
	finish()

func _area_burst() -> void:
	var whale = make_unit("blue_whale", Vector2(100, 100))
	var burst = FX.visual_event(whale, "area_burst", {"position": Vector2(400, 400), "radius": 136.0, "duration": 0.35})
	check(is_instance_valid(burst), "locked whale area resolves one ground burst even with no recipient")
	if is_instance_valid(burst):
		check(burst.effect_key == "tide_burst" and is_equal_approx(burst.scale.x * 51.0, 136.0), "area artwork matches the actual locked gameplay radius")
		whale.position += Vector2(100, 50)
		check(burst.global_position == Vector2(400, 400) and burst.layers[0].z_index < 0, "resolved area stays on its locked ground position")
	await create_timer(0.45).timeout
	check(not is_instance_valid(burst), "resolved area burst is finite, not an invented persistent zone")
	whale.queue_free()
	await process_frame

func _afterimage(id: String, event: String, outline: bool) -> void:
	var actor = make_unit(id, Vector2(500, 400))
	var texture = actor.skin.sprite_frames.get_frame_texture(actor.skin.animation, actor.skin.frame)
	var echo = FX.visual_event(actor, event, {"key": "evade", "duration": 0.24})
	check(is_instance_valid(echo), "actual evade/escape has a catalog visual: " + id)
	if is_instance_valid(echo):
		var pose := echo.get_node_or_null("PoseAfterimage") as Sprite2D
		check(pose != null and pose.texture == texture, "evade/escape snapshots the actual current animal pose: " + id)
		if pose:
			check((pose.material is ShaderMaterial) == outline, "red-panda outline and faithful gecko silhouette have distinct treatments")
			if id == "gecko":
				var visible_offset: float = pose.global_position.distance_to(actor.skin.global_position)
				check(visible_offset >= 2.0 and visible_offset <= 4.0, "stationary gecko echo has a tiny rear contour outside its opaque source body")
			var at := pose.global_position
			actor.position.x += 20
			check(pose.global_position == at, "evade/escape echo stays at the actual trigger position")
	await create_timer(0.32).timeout
	check(not is_instance_valid(echo), "evade/escape echo has a short finite lifetime")
	# Ordinary movement must not make these defensive animals continuously ghost.
	var ordinary = FX.visual_event(actor, "movement", {"key": "evade", "duration": 0.12})
	if is_instance_valid(ordinary): check(ordinary.get_node_or_null("PoseAfterimage") == null, "body-afterimage events are explicitly scoped: " + id)
	actor.queue_free()
	await process_frame

func finish() -> void:
	print(JSON.stringify({"passed": failures.is_empty(), "failures": failures}))
	quit(0 if failures.is_empty() else 1)
