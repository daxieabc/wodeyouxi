extends SceneTree

const OUT := "res://assets/animals_preview/motion_repair_20261101/"
const ANIMALS := ["penguin","beaver","rabbit","elephant","turtle","frog","gecko","seal","dolphin","kangaroo","orange_cat"]
const DIRS := {"right":Vector2.RIGHT,"down_right":Vector2(1,1),"down":Vector2.DOWN,"down_left":Vector2(-1,1),"left":Vector2.LEFT,"up_left":Vector2(-1,-1),"up":Vector2.UP,"up_right":Vector2(1,-1)}
const WALK_FRAME_COUNT := 8
const WALK_FPS := 10.0
var failures: Array[String] = []
var records: Array = []
var units: Array = []
var trackers: Array = []

func _initialize() -> void: _run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func check_geometry(unit, label: String) -> void:
	var skin = unit.skin
	var tex = skin.sprite_frames.get_frame_texture(skin.animation, skin.frame)
	var expected: Vector2 = unit.stats.get_sprite_offset(tex) + skin._cell_shift / skin.scale.x
	if skin.current_action == &"walk": expected.y -= float(tex.get_meta("authored_walk_lift",0.0))
	check(skin.offset.is_equal_approx(expected),label+": authored frame offset")
	check(is_equal_approx(skin.scale.x,unit.stats.get_sprite_scale(tex)),label+": frame draw scale")

func _run() -> void:
	check(OS.get_user_data_dir().contains("motion_repair_20261101"),"isolated user data")
	if not failures.is_empty(): finish(); return
	var unit_scene = load("res://scenes/unit/unit.tscn")
	for animal in ANIMALS:
		for tier in range(1,4):
			var stats = load("res://data/units/"+animal+".tres").duplicate()
			stats.tier = tier
			var unit = unit_scene.instantiate()
			unit.stats = stats
			root.add_child(unit)
			units.append(unit)
			var label: String = animal+" tier "+str(tier)
			var frames: SpriteFrames = unit.skin.sprite_frames
			var baseline_path: String = OUT+"before/assets/animals/"+animal+"/tier%d_frames.tres"%tier
			# Definition backups exist for metadata changes; image-only replacements
			# retain the original definitions, checked separately by publication audit.
			var baseline: SpriteFrames = frames
			if FileAccess.file_exists(baseline_path): baseline = load(baseline_path) as SpriteFrames
			for direction in DIRS:
				var clip := StringName("walk_"+direction)
				check(frames.has_animation(clip),label+": native "+clip)
				check(frames.get_frame_count(clip)==WALK_FRAME_COUNT,label+": expected walk frame count")
				check(frames.get_animation_loop(clip),label+": looping")
				check(is_equal_approx(frames.get_animation_speed(clip),WALK_FPS),label+": playback speed")
				var original: Texture2D
				if animal!="orange_cat": original = baseline.get_frame_texture(clip,0)
				var total_weight := 0.0
				for f in WALK_FRAME_COUNT:
					total_weight += frames.get_frame_duration(clip,f)
					var tex = frames.get_frame_texture(clip,f)
					check(tex.get_size()==Vector2(128,128),label+": 128px")
					check(tex.get_meta("v13_anchor")==Vector2(0.5,0.875),label+": anchor")
					if animal!="orange_cat":
						var compensated: float = float(tex.get_meta("v13_draw_scale"))*float(tex.get_meta("motion_repair_render_scale",1.0))
						check(is_equal_approx(compensated,float(original.get_meta("v13_draw_scale"))),label+": preserved world size")
				check(is_equal_approx(total_weight/WALK_FPS,.8),label+": preserved walking cycle time")
			var slot := trackers.size()
			trackers.append({"loops":0,"visited":{}})
			unit.skin.animation_looped.connect(func(): trackers[slot]["loops"]+=1)
			unit.skin.frame_changed.connect(func():
				if unit.skin.current_action==&"walk": trackers[slot]["visited"][unit.skin.frame]=true)
			check(unit.skin.animation==&"idle_up",label+": board rear idle")
			check(unit.skin.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,label+": nearest filter")
			records.append({"animal":animal,"tier":tier,"directions":[]})
	for direction in DIRS:
		var origins: Array = []
		var skin_origins: Array = []
		for i in units.size():
			origins.append(units[i].position)
			skin_origins.append(units[i].skin.position)
			trackers[i]={"loops":0,"visited":{}}
			units[i].skin.play_action(&"walk",DIRS[direction])
			check(units[i].skin.animation==StringName("walk_"+direction),str(i)+": native facing")
			check(not units[i].skin.flip_h,str(i)+": no double mirror")
		for sample in range(44):
			await create_timer(.025).timeout
			for i in units.size():
				units[i].skin.play_action(&"walk",DIRS[direction])
				check_geometry(units[i],str(i)+" "+direction)
		for i in units.size():
			var label: String = str(records[i]["animal"])+" tier "+str(records[i]["tier"])+" "+direction
			check(trackers[i]["visited"].size()==WALK_FRAME_COUNT and trackers[i]["loops"]>=1,label+": continuous complete cycle")
			check(units[i].position==origins[i] and units[i].skin.position==skin_origins[i],label+": ground anchors remain fixed")
			units[i].skin.play_action(&"idle",DIRS[direction])
			check(units[i].skin.animation==StringName("idle_"+direction),label+": returns to idle")
			check_geometry(units[i],label+" idle")
			records[i]["directions"].append({"direction":direction,"observed_frames":trackers[i]["visited"].size(),"loops":trackers[i]["loops"]})
	for unit in units: unit.queue_free()
	await process_frame
	finish()

func finish() -> void:
	var report := {"passed":failures.is_empty(),"failures":failures,"units":records,"unit_directions":records.size()*8,"user_data":OS.get_user_data_dir()}
	FileAccess.open(OUT+"playback_verification.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify({"passed":failures.is_empty(),"failures":failures,"unit_directions":records.size()*8}))
	quit(0 if failures.is_empty() else 1)
