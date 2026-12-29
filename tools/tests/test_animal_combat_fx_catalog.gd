extends SceneTree
## Validates real exported resources against the approved roster and combat data.
const DIRECTIONS := [&"right", &"down_right", &"down", &"down_left", &"left", &"up_left", &"up", &"up_right"]
var failures: Array[String] = []
var checked_effects := 0
var checked_animals := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func read_json(path: String):
	check(FileAccess.file_exists(path), "resource exists: " + path)
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}

func _run() -> void:
	check(OS.get_user_data_dir().contains("animal_combat_fx"), "catalog test uses isolated user data")
	var plan = read_json("res://tools/pixelfx/plan_data.json")
	var catalog = read_json("res://data/roster/animal_fx_catalog.json")
	var manifest = read_json("res://assets/effects/animal_combat/manifest.json")
	check(plan is Array and plan.size() == 65, "approved roster has 65 animals")
	check(catalog is Dictionary and catalog.has("animals"), "roster visual catalog is loadable")
	check(manifest is Dictionary and manifest.has("effects"), "pixel effect manifest is loadable")
	if not failures.is_empty():
		finish()
		return
	var rows: Dictionary = catalog.animals
	var effects: Dictionary = manifest.effects
	var profiles = load("res://data/attack_profiles.gd")
	check(rows.size() == 65, "every approved animal has exactly one visual record")
	for approved: Array in plan:
		var id: String = approved[0]
		check(rows.has(id), "approved animal is covered: " + id)
		if not rows.has(id): continue
		var row: Dictionary = rows[id]
		var stats = load("res://data/units/" + id + ".tres")
		var profile: Dictionary = profiles.for_unit(stats)
		check(not profile.get("animal_fx", {}).is_empty(), "real attack profile resolves " + id)
		check(int(row.get("attack_range", -1)) == stats.attack_range, "catalog does not misrepresent range for " + id)
		if id == "pig":
			check(not bool(profile.get("attack_enabled", true)) and row.get("damage_kind", "") == "none" and row.get("release", "") == "" and row.get("projectile", "") == "" and row.get("impact", "") == "", "pig has no ordinary attack visuals")
		else:
			check(row.get("damage_kind", "") == stats.get_attack_damage_kind(), "catalog preserves physical/magic identity for " + id)
			check(row.get("release", "") != "" and row.get("impact", "") != "", "attack has separate release and real contact: " + id)
			check((row.get("projectile", "") == "") == stats.is_melee(), "only genuine ranged attacks have projectile art: " + id)
		for field: String in catalog.event_fields:
			var key: String = str(row.get(field, ""))
			if not key.is_empty(): check(effects.has(key), "catalog event resolves: %s.%s -> %s" % [id, field, key])
		checked_animals += 1
	for key: String in effects:
		var info: Dictionary = effects[key]
		var path: String = info.get("resource", "")
		check(ResourceLoader.exists(path), "manifest resource is importable: " + key)
		if not ResourceLoader.exists(path): continue
		var frames = load(path)
		check(frames is SpriteFrames, "effect is animation frames: " + key)
		if not frames is SpriteFrames: continue
		check(frames.get_meta("art_style", "") == "pixel_gouache_storybook", "effect uses the replacement artwork: " + key)
		var clips: Array = DIRECTIONS if info.get("directional", false) else [&"default"]
		for clip: StringName in clips:
			check(frames.has_animation(clip), "%s has required direction %s" % [key, clip])
			if not frames.has_animation(clip): continue
			check(frames.get_frame_count(clip) == 8, "%s/%s has eight painted exposures" % [key, clip])
			check(frames.get_animation_speed(clip) > 0 and float(info.get("duration", 0)) > 0, "effect has finite time: " + key)
			check(is_equal_approx(8.0 / frames.get_animation_speed(clip), float(info.duration)),
				"%s/%s matches its declared playback time" % [key, clip])
			check(frames.get_animation_loop(clip) == bool(info.get("loop", false)), "resource loop matches owner lifetime contract: " + key)
			for index in frames.get_frame_count(clip):
				var texture = frames.get_frame_texture(clip, index)
				check(texture is AtlasTexture and texture.atlas != null and texture.region.size.x > 0 and texture.region.size.y > 0, "%s/%s/%d loads transparent atlas region" % [key, clip, index])
		# An opaque rectangle or entirely empty atlas must never reach combat.
		var first_frame := frames.get_frame_texture(clips[0], 0) as AtlasTexture
		var atlas_image: Image = first_frame.atlas.get_image() if first_frame and first_frame.atlas else null
		check(atlas_image != null and not atlas_image.is_empty(), "effect atlas pixels can be read: " + key)
		if atlas_image and not atlas_image.is_empty():
			check(atlas_image.get_pixel(0, 0).a == 0.0 and atlas_image.get_used_rect().has_area(), "effect has transparent background and visible content: " + key)
		checked_effects += 1
	finish()

func finish() -> void:
	print(JSON.stringify({"passed": failures.is_empty(), "animals": checked_animals, "effects": checked_effects, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
