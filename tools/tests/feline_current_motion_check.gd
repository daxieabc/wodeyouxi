extends SceneTree
const OUT := "res://assets/animals_preview/motion_repair_20261101"
const CATS := ["orange_cat","calico_cat","black_cat","ragdoll","lion","tiger","snow_leopard"]
const DIRS := [&"right",&"down_right",&"down",&"down_left",&"left",&"up_left",&"up",&"up_right"]
var failures: Array[String] = []
var hits := 0
var checked := 0
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _run() -> void:
	check(OS.get_user_data_dir().contains("motion_repair_20261101"),"isolated player data")
	if not failures.is_empty(): finish(); return
	var sprite_script = load("res://custom_nodes/unit_sprite.gd")
	for animal in CATS:
		for tier in range(1,4):
			var stats = load("res://data/units/"+animal+".tres").duplicate()
			stats.tier = tier
			var sprite = sprite_script.new()
			root.add_child(sprite)
			sprite.impact.connect(func(): hits+=1)
			sprite.configure(stats)
			var guide = load("res://scenes/bestiary/specimen_sprite.gd").new()
			root.add_child(guide)
			guide.configure_preview(stats,true)
			for i in 8:
				var clip := StringName("attack_"+DIRS[i])
				var frames: SpriteFrames = stats.get_sprite_frames()
				check(frames.has_animation(clip),animal+" missing "+clip)
				if not frames.has_animation(clip):continue
				check(frames.get_frame_count(clip)==8,animal+" current attack must have 8 frames")
				check(not frames.get_animation_loop(clip),animal+" combat attack is one-shot")
				check(frames.get_meta("impact_frames",{}).get(clip,-1)==4,animal+" authored impact index")
				for f in frames.get_frame_count(clip):
					var texture = frames.get_frame_texture(clip,f)
					check(texture is AtlasTexture and texture.atlas.resource_path.get_file().begins_with("attack_"),animal+" still uses retired attack art: "+str(texture.resource_path))
					check(guide.sprite_frames.get_frame_texture(clip,f)==texture,animal+" guide and battle share current attack texture")
				check(guide.sprite_frames.get_animation_loop(clip),animal+" guide loops its own copied animation")
				check(not frames.get_animation_loop(clip),animal+" guide does not change battle one-shot playback")
				hits=0
				sprite.play_action(&"attack",Vector2.from_angle(i*PI/4.0),.5)
				check(sprite.animation==clip and not sprite.flip_h,animal+" correct native direction "+clip)
				for f in frames.get_frame_count(clip):
					sprite.set_frame_and_progress(f,0)
					sprite._on_frame_changed()
				check(hits==1,animal+" one impact for "+clip)
				checked+=1
			sprite.queue_free()
			guide.queue_free()
			await process_frame
	finish()
func finish() -> void:
	var result := {"passed":failures.is_empty(),"checked_star_directions":checked,"failures":failures}
	FileAccess.open(OUT+"/feline_current_check.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
