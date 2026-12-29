extends SceneTree
## Read-only staging check on the real UnitSprite, never an installation claim.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("animal_combat_fx_kangaroo_qa"))
	var path := "res://tools/tests/fixtures/kangaroo_strip.png"
	var source := Image.load_from_file(path)
	var atlas := ImageTexture.create_from_image(source)
	var checks: Array = []
	for tier in [1,2,3]:
		var stats = load("res://data/units/kangaroo.tres").duplicate(true)
		stats.tier=tier
		var sprite=load("res://custom_nodes/unit_sprite.gd").new()
		root.add_child(sprite)
		sprite.configure(stats)
		sprite.play_action(&"idle",Vector2.RIGHT)
		var before: Rect2=sprite.get_visible_body_rect()
		var idle_texture: Texture2D=sprite.sprite_frames.get_frame_texture(&"idle_right",0)
		var staged: SpriteFrames=sprite.sprite_frames.duplicate(true)
		staged.remove_animation(&"attack_right")
		staged.add_animation(&"attack_right")
		for index in 8:
			var texture=AtlasTexture.new()
			texture.atlas=atlas
			texture.region=Rect2(index*128,0,128,128)
			texture.set_meta("v13_draw_scale",float(idle_texture.get_meta("v13_draw_scale"))/.78)
			texture.set_meta("v13_anchor",idle_texture.get_meta("v13_anchor"))
			staged.add_frame(&"attack_right",texture)
		sprite.sprite_frames=staged
		sprite.play_action(&"attack",Vector2.RIGHT,.28)
		var after: Rect2=sprite.get_visible_body_rect()
		var position_error: float=before.position.distance_to(after.position)
		var end_error: float=before.end.distance_to(after.end)
		checks.append({"tier":tier,"before":str(before),"after":str(after),"position_error":position_error,"end_error":end_error,"passed":maxf(position_error,end_error)<=1.5})
		sprite.queue_free()
		await process_frame
	var passed: bool=checks.all(func(c):return c.passed)
	FileAccess.open("res://artifacts/animal_combat_animation_20261102/reviews/kangaroo_staged_framing.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"staged_only":true,"installed":false},"\t"))
	print(JSON.stringify({"passed":passed,"checks":checks}))
	quit(0 if passed else 1)
