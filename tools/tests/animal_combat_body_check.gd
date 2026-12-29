extends SceneTree
## Check real installed SpriteFrames through the production UnitSprite component.
var failures: Array[String] = []
var observations: Array = []
var animal := "duck"
var action := "attack"
var impacts := 0
var impact_at := -1

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--animal="): animal = arg.trim_prefix("--animal=")
		if arg.begins_with("--action="): action = arg.trim_prefix("--action=")
	check(OS.get_user_data_dir().contains("animal_combat_animation_20261102"), "isolated QA directory")
	check(action in ["attack", "cast"], "supported reviewed action")
	if not failures.is_empty():
		quit(1)
		return
	Engine.max_fps = 120
	for tier in [1, 2, 3]:
		var sprite = load("res://custom_nodes/unit_sprite.gd").new()
		root.add_child(sprite)
		var stats = load("res://data/units/" + animal + ".tres").duplicate()
		stats.tier = tier
		sprite.configure(stats)
		sprite.impact.connect(func():
			impacts += 1
			impact_at = sprite.frame)
		for index in 8:
			var direction: StringName = sprite.DIRECTIONS[index]
			var clip := StringName(action + "_" + direction)
			var frames: SpriteFrames = sprite.sprite_frames
			check(frames.has_animation(clip), "%s tier %d has %s" % [animal,tier,clip])
			if not frames.has_animation(clip): continue
			check(frames.get_frame_count(clip) == 8, "%s has all eight selected frames" % clip)
			check(not frames.get_animation_loop(clip), "%s is a one-shot" % clip)
			var aim := Vector2.RIGHT.rotated(index * PI / 4.0)
			sprite.play_action(&"idle", aim)
			var standing_scale: Vector2 = sprite.scale
			var standing_bounds: Rect2 = sprite.get_visible_body_rect()
			impacts = 0
			impact_at = -1
			var signaled := {}
			var on_frame := func():
				if sprite.current_action == StringName(action): signaled[sprite.frame] = true
			sprite.frame_changed.connect(on_frame)
			if action == "cast": sprite.play_cast(aim,.14)
			else: sprite.play_action(&"attack",aim,.28)
			var action_scale: Vector2 = sprite.scale
			var framing := float(frames.get_frame_texture(clip,0).get_meta("combat_source_framing_scale",1.0))
			check(action_scale.is_equal_approx(standing_scale/framing), "%s tier %d matches its reviewed source framing" % [clip,tier])
			if framing!=1.0:
				var entry_bounds: Rect2 = sprite.get_visible_body_rect()
				check(entry_bounds.position.distance_to(standing_bounds.position)<=1.5 and entry_bounds.end.distance_to(standing_bounds.end)<=1.5,"smaller source canvas preserves actual on-screen body and foot anchor")
			signaled[sprite.frame] = true
			check(sprite.animation == clip, "%s resolves its native direction rather than a fallback" % clip)
			check(not sprite.flip_h, "%s already contains authored/mirrored pixels" % clip)
			var observed := {}
			var start := Time.get_ticks_msec()
			if tier == 1 and index == 0 and "--probe-frame-events" in OS.get_cmdline_user_args():
				OS.delay_msec(160)
			while sprite.current_action == StringName(action) and Time.get_ticks_msec()-start < 700:
				observed[sprite.frame] = true
				await process_frame
			check(sprite.current_action == &"idle", "%s returns to standing" % clip)
			check(sprite.facing == direction, "%s retains its facing" % clip)
			# A process-frame poll can miss several sprite transitions during a
			# startup hitch. The player's frame_changed events are authoritative.
			check(signaled.has(4), "%s reaches its authored release frame" % clip)
			check(signaled.size() == 8, "%s visits every selected frame" % clip)
			check(impacts == (1 if action == "attack" else 0), "%s emits only its permitted basic-attack hit count" % clip)
			if action == "attack": check(impact_at == 4, "%s emits its normal hit at the authored frame" % clip)
			check(sprite.scale.is_equal_approx(standing_scale), "%s tier %d returns at the same standing scale" % [clip,tier])
			observations.append({"tier":tier,"clip":clip,"observed_frames":signaled.size(),"process_frame_samples":observed.size(),"frame_events":signaled.keys(),"impacts":impacts,"impact_frame":impact_at,"standing_scale":standing_scale.x,"action_scale":action_scale.x})
			sprite.frame_changed.disconnect(on_frame)
		sprite.queue_free()
		await process_frame
	var report := {"animal":animal,"action":action,"passed":failures.is_empty(),"failures":failures,"observations":observations}
	var path := "res://artifacts/animal_combat_animation_20261102/body_installation/%s_%s_validation.json" % [animal,action]
	var output := FileAccess.open(path,FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t"))
	output.close()
	print(JSON.stringify({"animal":animal,"action":action,"cases":observations.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
