extends SceneTree
## Drive the production sprite synchronously so even short clips visit every frame.

const RESOLVE_PATH := "res://assets/shaders/animal_pixel_resolve.gdshader"
const ORIGIN := Vector2(14.25, 38.75)

var skin: AnimatedSprite2D
var impacts: Array[int] = []
var frame_count := 0
var attack_count := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Load after the project's autoloads are available to UnitSprite.
	skin = load("res://custom_nodes/unit_sprite.gd").new()
	root.add_child(skin)
	skin.position = ORIGIN
	skin.impact.connect(func(): impacts.append(skin.frame))
	var roster: Array = load("res://data/roster/animal_catalog.gd").get_animals()
	_expect(roster.size() == 65, "expected the full playable roster")
	_expect(skin.DIRECTIONS.size() == 8, "expected eight facings")
	for entry: Dictionary in roster:
		var stats := load(entry.resource_path).duplicate()
		skin.configure(stats)
		for tier in range(1, 4):
			stats.tier = tier
			_expect(skin.sprite_frames == stats.get_sprite_frames(), "%s tier %d frames" % [entry.id, tier])
			for direction in skin.DIRECTIONS.size():
				for action in [&"idle", &"walk", &"attack"]:
					_check_clip(stats, direction, action)
	_expect(attack_count == roster.size() * 3 * 8, "missing attack clips")
	_check_reuse()
	skin.free()
	await process_frame
	print("ANIMAL PIXEL RESOLVE ", JSON.stringify({"animals": roster.size(), "frames": frame_count,
		"attack_clips": attack_count, "failures": failures}))
	quit(0 if failures == 0 else 1)


func _check_clip(stats: Resource, direction: int, action: StringName) -> void:
	var facing: StringName = skin.DIRECTIONS[direction]
	var label := "%s tier %d %s_%s" % [stats.unit_id, stats.tier, action, facing]
	impacts.clear()
	skin.play_action(action, Vector2.from_angle(direction * PI / 4.0))
	var frames := skin.sprite_frames
	var clip := skin.animation
	# Some left-facing clips reuse their right-facing atlas region.
	var source: StringName = skin.MIRRORED.get(facing, facing) if skin.flip_h else facing
	_expect(clip == StringName("%s_%s" % [action, source]), label + " wrong clip")
	var count := frames.get_frame_count(clip)
	_expect(count > 0, label + " empty clip")
	for index in count:
		frame_count += 1
		skin.frame = index
		var tile := frames.get_frame_texture(clip, index) as AtlasTexture
		_check_frame(stats, tile, "%s frame %d" % [label, index])
	if action == &"attack":
		var strike := int(frames.get_meta("impact_frames", {}).get(String(clip), -1))
		_expect(impacts == [strike], label + " expected one impact on frame %d, got %s" % [strike, impacts])
		attack_count += 1
	else:
		_expect(impacts.is_empty(), label + " unexpected impact")


func _check_frame(stats: Resource, tile: AtlasTexture, label: String, zoom := 1.0) -> void:
	var material := skin.material as ShaderMaterial
	if not tile or not material or not material.shader or material.shader.resource_path != RESOLVE_PATH:
		_expect(false, label + " missing atlas or resolve shader")
		return
	var region := tile.region
	var bounds := Vector4(region.position.x, region.position.y, region.end.x, region.end.y)
	_expect(material.get_shader_parameter("texel_bounds") == bounds, label + " wrong atlas bounds")
	var neighbors: Variant = material.get_shader_parameter("idle_neighbors")
	var count := skin.sprite_frames.get_frame_count(skin.animation)
	if skin.current_action == &"idle" and count >= 3:
		var first := skin.sprite_frames.get_frame_texture(skin.animation, posmod(skin.frame - 1, count)) as AtlasTexture
		var last := skin.sprite_frames.get_frame_texture(skin.animation, (skin.frame + 1) % count) as AtlasTexture
		var a := first.region.position - region.position
		var b := last.region.position - region.position
		_expect(neighbors == Vector4(a.x, a.y, b.x, b.y), label + " incorrect idle neighbours")
	else:
		_expect(neighbors == Vector4.ZERO, label + " unexpected temporal sampling")
	var scale: float = stats.get_sprite_scale(tile) * zoom
	var offset: Vector2 = stats.get_sprite_offset(tile) + skin._attack_displacement() / scale
	if skin.current_action == &"walk":
		offset.y -= float(tile.get_meta("authored_walk_lift", 0.0))
	_expect(skin.position == ORIGIN and skin.scale.is_equal_approx(Vector2.ONE * scale)
		and skin.offset.is_equal_approx(offset), label + " changed sprite geometry")
	var pivot: Vector2 = tile.get_meta("v13_anchor", stats.sprite_anchor)
	var anchor := offset + tile.get_size() * (pivot - Vector2(0.5, 0.5))
	var actual: Variant = material.get_shader_parameter("grid_anchor")
	_expect(actual is Vector2 and actual.is_equal_approx(anchor), label + " incorrect grid anchor")


func _check_reuse() -> void:
	var enemy := load("res://data/enemies/goblin_raider.tres")
	var animal := load("res://data/units/orange_cat.tres")
	skin.configure(enemy)
	_expect(skin.material == preload("res://assets/shaders/expedition_icon.tres")
		and skin._pixel_material == null and skin._pixel_frame == null,
		"the reused enemy must clear the animal atlas and use only the shared palette")
	skin.set_meta("view_zoom", 1.25)
	skin.configure(animal)
	_expect(skin.material != null, "the reused animal did not regain its material")
	# The attack lunge advances even when the atlas region stays the same.
	skin.play_action(&"attack", Vector2.RIGHT)
	skin.set_frame_and_progress(2, 0.5)
	skin._process(0.0)
	var tile := skin.sprite_frames.get_frame_texture(skin.animation, skin.frame) as AtlasTexture
	_check_frame(animal, tile, "zoomed mid-frame lunge", 1.25)
	var external := CanvasItemMaterial.new()
	skin.material = external
	skin.play_action(&"walk", Vector2.LEFT)
	skin.frame = 3
	_expect(skin.material == external, "the resolver replaced an external material")
	skin.configure(enemy)
	_expect(skin.material == external, "enemy cleanup removed an external material")


func _expect(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		if failures <= 12:
			push_error(detail)
