extends RefCounted
## Current identities are stable. No legacy animal substitutions.
const VISUAL_FIELDS := ["skin_texture_path", "animation_texture", "sprite_frames_path", "tier2_frames_path", "tier3_frames_path", "visual_scale", "body_size", "sprite_content_extent", "tier2_content_extent", "tier3_content_extent", "sprite_anchor"]

static func canonical_id(id: String) -> String:
	return id

static func map_ids(ids: Array) -> Array[String]:
	var result: Array[String] = []
	for id in ids: result.append(canonical_id(str(id)))
	return result

static func remap_keys(values: Dictionary, _sum_counts := false, _merge_records := false) -> Dictionary:
	return values.duplicate(true)

static func migrate_stats(stats):
	return stats

static func migrate_player(_player: Node) -> void:
	pass



static func migrate_room(room) -> void:
	if room != null and room.battle_stats:
		for enemy in room.battle_stats.enemies: refresh_saved_visuals(enemy)

static func refresh_saved_visuals(stats) -> void:
	# Called from save restoration, never from a UnitStats getter or the hot
	# inventory path. Preserve the resource's custom encounter/base statistics.
	if stats == null: return
	var id: String = canonical_id(stats.get_unit_id()) if stats.team == 0 else stats.get_unit_id()
	if id.is_empty() or id != id.get_file().get_basename(): return
	var current = UnitStats.get_template(id, stats.team != 0)
	if current == null or current.team != stats.team or current.get_unit_id() != id or current.sprite_frames_path.is_empty(): return
	for field in VISUAL_FIELDS: stats.set(field, current.get(field))
