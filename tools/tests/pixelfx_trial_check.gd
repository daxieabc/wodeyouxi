extends SceneTree
## Formal menu → leader → roster → map → arena; all player data is isolated.
const OUT := "res://artifacts/pixelfx_trial_20261101"
var failures: Array[String] = []
var seen := {}
var captured := {}
var visual := false
var animal := "calico_cat"

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	visual = "--capture-fx" in OS.get_cmdline_user_args()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--animal="):
			animal = argument.trim_prefix("--animal=")
	_check(animal in ["orange_cat", "calico_cat", "black_cat", "lion", "tiger", "snow_leopard"], "a current claw-attack feline")
	_check(OS.get_user_data_dir().contains("pixelfx_trial_20261101"), "isolated data directory")
	if not failures.is_empty():
		_finish()
		return
	var settings = root.get_node("GameSettings")
	settings.values["reduce_motion"] = false
	root.size = Vector2i(1280,800)
	if visual: root.mode = Window.MODE_WINDOWED
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://pixelfx_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	_check(slots.create_profile(0,"特效检查") == OK, "create QA profile")
	_check(slots.select(0) == OK, "select QA profile")
	Engine.max_fps = 60
	load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false)
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	current_scene.start_button.pressed.emit()
	await scene_changed
	current_scene.start_button.pressed.emit()
	await process_frame
	var roster = current_scene.get_node("RosterSelector")
	_check(not roster.start_button.disabled, "formal roster can start")
	if not failures.is_empty():
		_finish()
		return
	roster.start_button.pressed.emit()
	await scene_changed
	await create_timer(.8).timeout
	var run = current_scene
	_check(run.map.visible, "formal map opened")
	if run.has_node("ChapterBlessing"):
		var picker = run.get_node("ChapterBlessing").get_child(0)
		picker.select_blessing(picker.offers[0].id)
		picker.confirm_button.pressed.emit()
		await process_frame
	var room_script = load("res://data/room/room.gd")
	var selected_room: Node = null
	for room in run.map.rooms.get_children():
		if room.available and room.room.type == room_script.Type.MONSTER:
			selected_room = room
			break
	_check(selected_room != null, "available formal combat room")
	if not selected_room:
		_finish()
		return
	var click := InputEventAction.new()
	click.action = &"select"
	click.pressed = true
	selected_room._on_input_event(root,click,0)
	await create_timer(.8).timeout
	var arena = run._current_arena()
	Engine.max_fps = 60
	_check(arena != null, "formal arena opened")
	if not arena:
		_finish()
		return
	# Supply one fixed QA animal through the existing spawner, inside this real room.
	var stats = load("res://data/units/" + animal + ".tres").duplicate()
	stats.max_health.assign([3000,3000,3000])
	stats.attack_damage.assign([8,8,8])
	var tile = arena.arena_unit_grid.get_first_empty_tile()
	var player = arena.unit_spawner.spawn_player_unit(stats,arena.game_area.get_global_from_tile(tile)-arena.HALF_CELL_SIZE)
	_check(player != null, "cat deployed on normal board")
	await process_frame
	arena.get_node("UI/StartBattleButton").pressed.emit()
	await create_timer(.6).timeout
	var actors := get_nodes_in_group("player_units")
	_check(not actors.is_empty(), "formal combat started")
	if actors.is_empty():
		_finish()
		return
	var cat = actors[0]
	for actor in actors:
		if actor.stats.get_unit_id() == animal: cat = actor
	_check(cat.skin.sprite_frames.get_frame_count(&"attack_down") in [8,16], "AI uses the current reviewed attack frames")
	var attack_texture = cat.skin.sprite_frames.get_frame_texture(&"attack_down", 4)
	_check(attack_texture is AtlasTexture and attack_texture.atlas.resource_path.get_file().begins_with("attack_"), "AI impact uses current artwork")
	var fx = load("res://components/pixel_combat_fx.gd")
	for index in 8:
		var effect: Node2D = fx.emit_on(cat,"claw",cat.get_battle_center(),Vector2.from_angle(index*PI/4.0))
		_check(effect != null and effect.layers[0].animation == fx.DIRECTIONS[index], "baked pixel direction %d" % index)
		_check(effect.rotation == 0.0 and effect.scale == Vector2.ONE, "no fractional runtime rotation or scale")
		effect.queue_free()
	await process_frame
	var before_health = cat.stats.health
	var fx_only = fx.emit_on(cat,"hit",cat.get_battle_center())
	_check(cat.stats.health == before_health, "visual alone cannot damage actor")
	fx_only.queue_free()
	settings.values["reduce_motion"] = true
	_check(fx.emit_on(cat,"claw",cat.get_battle_center()) == null, "reduced motion disables new effects")
	settings.values["reduce_motion"] = false
	cat.stats.health -= 100
	var heal_before = cat.stats.health
	var restored: int = cat.heal(20)
	_check(cat.stats.health-heal_before == restored and restored > 0, "healing keeps combat result")
	cat.heal(1)
	var rings := 0
	for child in cat.get_children():
		if child.get_script() == fx and child.kind == "heal":
			rings += 1
			_check(child.layers[0].z_index < cat.skin.z_index and child.layers[1].z_index > cat.skin.z_index, "heal behind and in front of animal")
	_check(rings == 1, "repeated heal ticks do not stack rings")
	# Observe actual AI attacks, not manually triggered hit markers.
	for i in 330:
		await create_timer(.025).timeout
		for effect in get_nodes_in_group("pixelfx_trial"):
			seen[effect.kind] = true
			if visual and not captured.has(effect.kind) and effect.layers[0].frame >= (3 if effect.kind == "heal" else 1):
				captured[effect.kind] = true
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OUT+"/battle_"+effect.kind+".png")
	_check(seen.has("release") and seen.has("impact"), "AI release and accepted hit trigger the catalog effects")
	_check(seen.has("heal"), "effective heal triggers ring")
	# Check finite lifetime in the real arena without combat creating new instances.
	for actor in get_nodes_in_group("player_units") + get_nodes_in_group("enemy_units"):
		actor.unit_ai.enabled = false
		actor.attack_timer.stop()
		actor.skin.stop()
	var temporary: Node2D = fx.emit_on(cat,"hit",cat.get_battle_center())
	await create_timer(float(temporary.lifetime) + .1).timeout
	_check(not is_instance_valid(temporary), "one-shot removes itself")
	var ring: Node2D = fx.emit_on(cat,"heal",cat.get_battle_center())
	cat.freeze_after_battle()
	await process_frame
	await process_frame
	_check(not is_instance_valid(ring), "combat end clears attached effect")
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await process_frame
	_check(get_nodes_in_group("pixelfx_trial").is_empty(), "scene exit leaves no effects")
	_finish()

func _finish() -> void:
	var report := {"passed":failures.is_empty(),"formal_flow":true,"animal":animal,"visual":visual,"seen":seen.keys(),"captures":captured.keys(),"failures":failures}
	var suffix := "" if animal == "calico_cat" else "_" + animal
	FileAccess.open(OUT+("/visual_check" if visual else "/checks")+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
