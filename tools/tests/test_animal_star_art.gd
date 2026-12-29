extends SceneTree
## Verify promoted art on the cards, portraits and battle reports players see.
var failures: Array[String] = []
var num_icons := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value and failures.size() < 10:
		failures.append(message)
		push_error(message)


func _run() -> void:
	var catalog: Array = load("res://data/roster/animal_catalog.gd").get_animals()
	var tooltip = load("res://scenes/tooltips/unit_tooltip.tscn").instantiate()
	var card = load("res://scenes/unit_card/unit_card.tscn").instantiate()
	var guide = load("res://scenes/bestiary/bestiary.tscn").instantiate()
	var entries := {}
	var available: Array[String] = []
	for entry in load("res://scenes/bestiary/encyclopedia_catalog.gd").entries("animals"):
		available.append(entry.id)
		entries[entry.id] = entry
	root.add_child(guide)
	root.add_child(card)
	guide.hide()
	guide.set_process(false)
	guide._unlocked_ids = available
	card.hide()
	var actor = load("res://scenes/battle_unit/battle_unit.gd").new()
	var ledger = load("res://custom_nodes/combat_statistics.gd").new()
	ledger.begin_battle()
	root.add_child(tooltip)
	tooltip.hide()
	for entry in catalog:
		var stats := load(entry.resource_path).duplicate(true)
		var original: Texture2D = stats.skin_texture
		tooltip.stats = stats
		card.unit_stats = stats
		guide._copy_counts[entry.id] = 1
		guide._create_entry_button(entries[entry.id])
		var listing: TextureRect = guide.entry_buttons[entry.id].get_node("Portrait")
		_check(listing.texture == original and listing.visible, "bestiary listing " + entry.id)
		for tier in [1, 2, 3, 1]:
			stats.tier = tier
			var icon: Texture2D = stats.get_portrait()
			var label := "%s %d" % [entry.id, tier]
			_check(is_instance_valid(icon), "missing portrait " + label)
			if not icon: continue
			_check(stats.skin_texture == original, "base portrait overwritten " + label)
			_check(tooltip.portrait.texture == icon, "wrong tooltip " + label)
			card.update(available)
			_check(card.unit_icon.texture == icon, "wrong shop card " + label)
			actor.stats = stats
			ledger.register_unit(actor, null)
			_check(ledger.records[actor.combat_id].portrait == icon, "wrong combat record " + label)
			if tier == 1:
				_check(original == icon, "tier one mismatch " + label)
			else:
				var folder := "res://assets/animals/%s/tier%d/" % [entry.id, tier]
				_check(icon.resource_path == folder + "portrait.png", "wrong portrait " + label)
				_check(icon.get_size() == Vector2(256, 256), "wrong resolution " + label)
				var frames: SpriteFrames = stats.get_sprite_frames()
				_check(frames.get_frame_count(&"idle_up") == 8 and frames.get_animation_loop(&"idle_up"), "rear breathing " + label)
				for direction in ["down", "down_right", "right", "up_right", "up"]:
					var fall := StringName("death_" + direction)
					_check(frames.has_animation(fall) and not frames.get_animation_loop(fall), "missing knockout " + label + " " + direction)
				for clip in frames.get_animation_names():
					for index in frames.get_frame_count(clip):
						var atlas := frames.get_frame_texture(clip, index) as AtlasTexture
						_check(atlas != null and atlas.atlas.resource_path.begins_with(folder), "wrong animation " + label + " " + clip)
				num_icons += 1
	actor.free()
	ledger.free()
	tooltip.stats = null
	tooltip.queue_free()
	card.queue_free()
	guide.queue_free()
	await process_frame
	var dummy: Resource = load("res://data/units/unit_stats.gd").new()
	_check(dummy.get_portrait(3) == dummy.skin_texture, "no tier art fallback")
	_check(num_icons == 2 * catalog.size() and num_icons > 0, "skipped portraits")
	print("STAR ART ", JSON.stringify({"animals":catalog.size(),"portraits":num_icons,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
