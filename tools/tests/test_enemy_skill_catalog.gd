extends SceneTree
## Checks skill poses through the actual enemy stat and sprite resource paths.

const DIRECTIONS := ["down", "down_right", "right", "up_right", "up", "up_left", "left", "down_left"]
const BOSS_SKILLS := {
	"skull_boss": ["王杖重击"],
	"briar_matriarch": ["荆棘花圃"],
	"goblin_king": ["通缉令"],
	"sand_priest": ["沙棺封葬", "黄沙归葬"],
	"dune_devourer": ["吞沙引潮"],
	"scarab_pharaoh": ["王陵裁决"],
	"plague_king": ["疫种播撒", "疫冕汲取"],
	"bell_abomination": ["镇魂钟鸣", "余音回荡"],
	"pale_archivist": ["禁狱复写"],
}
var failures: Array[String] = []
var counts := {"enemies": 0, "with_bodies": 0, "death_bursts": 0, "clips": 0, "poses": 0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var catalogue := load("res://data/enemies/enemy_catalog.gd")
	var rules := load("res://data/enemies/enemy_counter_rules.gd")
	for chapter in range(3):
		for id: String in catalogue.ids_for_chapter(chapter):
			_check_unit(id, rules.rules_for_id(id))
	_expect(counts == {"enemies": 114, "with_bodies": 110, "death_bursts": 4, "clips": 1024, "poses": 8192},
		"all formal enemies' skill resources are accounted for")
	print("ENEMY SKILL CATALOG ", JSON.stringify(counts), ", failures=", failures.size())
	quit(0 if failures.is_empty() else 1)


func _check_unit(id: String, rules: Dictionary) -> void:
	counts.enemies += 1
	var kinds := {}
	for action: Dictionary in rules.get("actions", []):
		kinds[action.kind] = true
	for kind: String in BOSS_SKILLS.get(id, []):
		kinds[kind] = true
	for kind: String in ["summon", "reflect", "revive", "reanimate"]:
		if rules.has(kind):
			kinds[kind] = true
	if rules.has("death_burst"):
		counts.death_bursts += 1
	if kinds.is_empty():
		_expect(rules.has("death_burst"), id + " with no body pose has a death burst")
		return
	counts.with_bodies += 1
	var stats = load("res://data/enemies/%s.tres" % id)
	var frames: SpriteFrames = stats.get_sprite_frames() if stats else null
	if not _expect(frames != null, id + " loads its formal sprite frames"):
		return
	var actual := 0
	for animation: String in frames.get_animation_names():
		if animation.begins_with("skill_"):
			actual += 1
	_expect(actual == kinds.size() * DIRECTIONS.size(), id + " has exactly the skill clips in use")
	for kind: String in kinds:
		for direction: String in DIRECTIONS:
			_check_clip(id, frames, kind, direction)


func _check_clip(id: String, frames: SpriteFrames, kind: String, direction: String) -> void:
	var clip := StringName("skill_%s_%s" % [kind, direction])
	var scope := "%s/%s" % [id, clip]
	if not _expect(frames.has_animation(clip) and frames.get_frame_count(clip) == 8
		and not frames.get_animation_loop(clip), scope + " has an eight-pose release"):
		return
	counts.clips += 1
	var rest := frames.get_frame_texture(StringName("idle_" + direction), 0)
	_expect(frames.get_frame_texture(clip, 0) == rest and frames.get_frame_texture(clip, 7) == rest,
		scope + " has the exact normal rest on both ends")
	var distinct := {}
	var folder := "res://assets/units/core/enemies/%s/" % id
	for index in 8:
		var pose := frames.get_frame_texture(clip, index) as AtlasTexture
		var atlas := "motion.png" if index in [0, 7] else "skills.png"
		if _expect(pose != null and pose.atlas != null
			and pose.atlas.resource_path == folder + atlas and pose.region.has_area()
			and pose.get_size() == Vector2(224, 224)
			and pose.get_meta("v13_anchor") == rest.get_meta("v13_anchor")
			and pose.get_meta("v13_draw_scale") == rest.get_meta("v13_draw_scale"),
			"%s pose %d has the authored plate and normal ground pivot" % [scope, index]):
			counts.poses += 1
			distinct[pose] = true
	_expect(distinct.size() >= 6 and frames.get_frame_texture(clip, 4) != rest,
		scope + " has distinct motion and a distinct fifth-frame release")


func _expect(ok: bool, detail: String) -> bool:
	if not ok:
		failures.append(detail)
		if failures.size() <= 20:
			push_error(detail)
	return ok
