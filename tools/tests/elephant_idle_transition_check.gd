extends SceneTree
## Actual UnitSprite idle loop and attack recovery in all three tiers.
var failures: Array[String] = []
var results: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
		push_error(reason)

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_animation_20261102"),"isolated player data")
	Engine.max_fps = 120
	for tier in [1,2,3]:
		var sprite = load("res://custom_nodes/unit_sprite.gd").new()
		root.add_child(sprite)
		var stats = load("res://data/units/elephant.tres").duplicate()
		stats.tier = tier
		sprite.configure(stats)
		var sf: SpriteFrames = sprite.sprite_frames
		var idle_seconds := 0.0
		for frame in sf.get_frame_count(&"idle_up"):
			idle_seconds += sf.get_frame_duration(&"idle_up", frame) / sf.get_animation_speed(&"idle_up")
		check(sf.get_frame_count(&"idle_up") == 8 and sf.get_animation_loop(&"idle_up") and is_equal_approx(idle_seconds, 4.5), "eight rear idle frames retain the 4.5-second cycle")
		var track := {"visited":{},"loops":0,"hits":0}
		sprite.frame_changed.connect(func():
			if sprite.current_action==&"idle": track.visited[sprite.frame]=true)
		sprite.animation_looped.connect(func():track.loops+=1)
		sprite.impact.connect(func():track.hits+=1)
		sprite.play_action(&"idle",Vector2.UP)
		var scale_before: Vector2 = sprite.scale
		var offset_before: Vector2 = sprite.offset
		track.visited[0]=true
		await create_timer(4.65).timeout
		check(track.visited.size()==8 and track.loops>=1 and track.hits==0,"tier%d: every idle frame and loop, no attack event"%tier)
		check(sprite.scale.is_equal_approx(scale_before) and sprite.offset.is_equal_approx(offset_before),"idle anchor and scale stable")
		var initial: Texture2D = sf.get_frame_texture(&"idle_up",0)
		var endpoint: Texture2D = sf.get_frame_texture(&"attack_up",7)
		check(initial.get_image().get_data()==endpoint.get_image().get_data(),"rear attack ends in the same corrected gray-heel standing pixels as idle")
		sprite.play_action(&"attack",Vector2.UP,.28)
		await create_timer(.4).timeout
		check(sprite.current_action==&"idle" and sprite.animation==&"idle_up" and track.hits==1,"attack returns to corrected rear idle after one hit")
		check(sprite.scale.is_equal_approx(scale_before) and sprite.offset.is_equal_approx(offset_before),"recovery retains idle geometry")
		results.append({"tier":tier,"idle_frames":track.visited.size(),"loops":track.loops,"attack_impacts":track.hits,"same_endpoint":initial.get_image().get_data()==endpoint.get_image().get_data()})
		sprite.queue_free()
		await process_frame
	var report := {"passed":failures.is_empty(),"failures":failures,"coverage":results}
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/body_installation/elephant_idle_transition_validation.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
