class_name UnitStats
extends Resource

signal health_reached_zero
signal mana_bar_filled

enum Rarity {COMMON, UNCOMMON, RARE, EPIC, LEGENDARY}
enum Team {PLAYER, ENEMY}
enum BodySize {AUTO = -1, SMALL = 0, MEDIUM = 1, LARGE = 2}

const RARITY_NAMES := ["普通", "优秀", "稀有", "史诗", "传说"]


const TARGET := {
	Team.PLAYER: "enemy_units",
	Team.ENEMY: "player_units"
}

const MAX_ATTACK_RANGE := 5
const MANA_PER_ATTACK := 10
const MELEE_CONTACT_GAP := 6.0
const LARGE_BODY_EXTENT := 60.0
const PORTRAITS := preload("res://data/roster/unit_portraits.gd")
const WARMUP := preload("res://scenes/ui/transition_assets.gd")

@export var name: String
@export var unit_id: String

func get_unit_id() -> String:
	return unit_id if not unit_id.is_empty() else resource_path.get_file().get_basename()

@export_category("Data")
@export var rarity: Rarity 
@export var gold_cost := 1
@export var purchase_discount := 0
@export_range(1, 3) var tier := 1 : set = _set_tier
# Per-piece state. Saved and duplicated with the animal, never with its species.
@export_storage var evolution_branch: int = -1:
	set(value):
		if value not in [-1, 0, 1] or evolution_branch == value: return
		evolution_branch = value
		emit_changed()
@export var traits: Array[Trait]:
	get:
		# Runtime lookup replaces saved tags with current species and specialties
		# or duplicating canonical Trait keys used by preparation trackers.
		var links = load("res://data/roster/animal_links.gd")
		if team == Team.PLAYER and links.has_animal(get_unit_id()):
			return links.get_traits_for(get_unit_id())
		return traits

@export_category("Visuals")
# Templates, save files and duplicate() only need the paths. Resolving a full
# SpriteFrames resource also decodes every sheet in that star's animation set.
@export_file("*.tres") var skin_texture_path := ""
@export_file("*.tres") var sprite_frames_path := ""
@export_file("*.tres") var tier2_frames_path := ""
@export_file("*.tres") var tier3_frames_path := ""
@export var animation_texture: Texture2D
# Explicit overrides are still used for generated units such as training dummies.
@export_storage var _skin_override: Texture2D
@export_storage var _base_override: SpriteFrames
@export_storage var _second_override: SpriteFrames
@export_storage var _third_override: SpriteFrames
var skin_texture: Texture2D:
	get:
		if _skin_override or skin_texture_path.is_empty(): return _skin_override
		if team == Team.PLAYER:
			var preview := PORTRAITS.get_preview(get_unit_id(), false)
			if preview: return preview
		return load(skin_texture_path) as Texture2D
	set(value): _skin_override = value
var sprite_frames: SpriteFrames:
	get: return _base_override if _base_override else _frames_at(sprite_frames_path)
	set(value): _base_override = value
var tier2_frames: SpriteFrames:
	get: return _second_override if _second_override else _frames_at(tier2_frames_path)
	set(value): _second_override = value
var tier3_frames: SpriteFrames:
	get: return _third_override if _third_override else _frames_at(tier3_frames_path)
	set(value): _third_override = value
@export var visual_scale := 1.0
@export var body_size: BodySize = BodySize.AUTO
# Extents describe the opaque subject, measured with the same scale across
# every action/direction of one star. Transparent canvas dimensions are not size.
@export var sprite_content_extent := 0.0
@export var tier2_content_extent := 0.0
@export var tier3_content_extent := 0.0
# New sheets share a normalized foot anchor. The center default reads old art.
@export var sprite_anchor := Vector2(0.5, 0.5)

@export_category("Battle")
@export var team: Team
@export var footprint := Vector2i.ONE
@export var is_boss := false
@export var stationary := false
@export var counter_skills_enabled := true
@export var max_health: Array[int]
@export var max_mana: int
@export var starting_mana: int
@export var attack_damage: Array[int]
# Fractions of current AP, per star. Skill bases remain independent of auto attacks.
@export var magic_attack_ratio: Array[float] = []
@export var magic_skill_ratio: Array[float] = []
@export var permanent_attack: int = 0
@export var permanent_health: int = 0
@export var permanent_healing: int = 0
@export var permanent_power: int = 0
@export var personal_training: Dictionary = {}
@export var ability_power: int
@export var attack_speed: float
@export var armor: int
@export var magic_resist: int
@export_range(1, MAX_ATTACK_RANGE) var attack_range: int
@export var melee_attack: PackedScene = preload("res://scenes/_effects/attack_smear_effect.tscn")
@export var ranged_attack: PackedScene
@export var ability: PackedScene
@export var auto_attack_sound: AudioStream

@export_category("Loot")
@export var drop_items: Array[Item] = []

var health: int : set = _set_health
var mana: int : set = _set_mana

# Canonical templates are read-only. Encounter stats, shop copies and preview
# tiers must be duplicated before mutating them. No textures are loaded here.
static var _templates: Dictionary[String, UnitStats] = {}

static func get_template(id: String, enemy := false) -> UnitStats:
	if id.is_empty() or id != id.get_file().get_basename(): return null
	var path := "res://data/%s/%s.tres" % ["enemies" if enemy else "units", id]
	if not _templates.has(path):
		if not ResourceLoader.exists(path): return null
		_templates[path] = load(path) as UnitStats
	return _templates[path]


func reset_health() -> void:
	health = get_max_health()


func reset_mana() -> void:
	mana = starting_mana


func get_combined_unit_count() -> int:
	return 3 ** (tier-1)


# Keep just the recent formations warm. Live sprites retain their own references.
const RECENT_FRAME_LIMIT := 12
static var _recent_frames: Dictionary[String, SpriteFrames] = {}

static func _frames_at(path: String) -> SpriteFrames:
	if path.is_empty(): return null
	var frames := _recent_frames.get(path) as SpriteFrames
	if not frames:
		frames = WARMUP.take(path) as SpriteFrames
		if not frames: return null
		if _recent_frames.size() >= RECENT_FRAME_LIMIT:
			_recent_frames.erase(_recent_frames.keys()[0])
	_recent_frames[path] = frames
	return frames


func get_sprite_frames() -> SpriteFrames:
	if tier >= 3 and (_third_override or not tier3_frames_path.is_empty()):
		return tier3_frames
	if tier >= 2 and (_second_override or not tier2_frames_path.is_empty()):
		return tier2_frames
	return sprite_frames


func get_portrait(portrait_tier: int = tier) -> Texture2D:
	# Keep the base portrait intact when units are copied or promoted.
	if team == Team.ENEMY and not _skin_override and not skin_texture_path.is_empty():
		var preview := PORTRAITS.get_preview(skin_texture_path.get_base_dir().get_file(), true)
		if preview: return preview
	if portrait_tier not in [2, 3]:
		return skin_texture
	var frames_path := tier3_frames_path if portrait_tier == 3 else tier2_frames_path
	if not frames_path.begins_with("res://assets/animals/"):
		return skin_texture
	var path := frames_path.get_base_dir().path_join("tier%d/portrait.png" % portrait_tier)
	return load(path) as Texture2D if ResourceLoader.exists(path) else skin_texture


func get_sprite_scale(texture: Texture2D = null) -> float:
	if texture and texture.has_meta("papercraft_extent"):
		return get_body_extent() / maxf(1.0,float(texture.get_meta("papercraft_extent")))
	var extent := get_sprite_content_extent()
	if extent > 0.0:
		var drawing_scale := float(texture.get_meta("v13_draw_scale", 1.0)) if texture else 1.0
		return get_body_extent() / extent * drawing_scale
	# Atlas cells can retain their original generated resolution. World size,
	# collision and shield radius remain independent of source-image dimensions.
	var frames := get_sprite_frames()
	if not frames: return visual_scale
	var clip: StringName = &"idle_down"
	if not frames.has_animation(clip):
		var names := frames.get_animation_names()
		if names.is_empty(): return visual_scale
		clip = names[0]
	if frames.get_frame_count(clip) == 0: return visual_scale
	var dimensions := frames.get_frame_texture(clip, 0).get_size()
	return visual_scale * 64.0 / maxf(1.0, maxf(dimensions.x, dimensions.y))


func get_sprite_content_extent() -> float:
	if tier >= 3 and (_third_override or not tier3_frames_path.is_empty()):
		return tier3_content_extent if tier3_content_extent > 0.0 else sprite_content_extent
	if tier >= 2 and (_second_override or not tier2_frames_path.is_empty()):
		return tier2_content_extent if tier2_content_extent > 0.0 else sprite_content_extent
	return sprite_content_extent


func get_body_extent() -> float:
	if is_boss or footprint != Vector2i.ONE:
		return 64.0 * maxf(visual_scale, float(maxi(footprint.x, footprint.y)))
	var size := body_size
	if size == BodySize.AUTO:
		var id := get_unit_id()
		if id in ["gecko","mouse","squirrel","rabbit","duck","turtle","frog","crow","owl","parrot"]:
			size = BodySize.SMALL
		elif id in ["crocodile","black_bear","pig","deer","zebra","panda","alpaca","dolphin","cow","lion","brown_bear","rhino","gorilla","hippo","tiger","polar_bear","orca","giraffe","elephant"]:
			size = BodySize.LARGE
		else:
			size = BodySize.MEDIUM
	return [30.0, 44.0, LARGE_BODY_EXTENT][clampi(size, BodySize.SMALL, BodySize.LARGE)]


func get_body_collision_size() -> Vector2:
	if is_boss or footprint != Vector2i.ONE:
		return Vector2(36, 36) + Vector2(footprint - Vector2i.ONE) * 64.0
	# Physical boxes fit within the visible body's avoidance circle. The sweep
	# also enforces that circle, so large neighboring animals cannot overlap.
	return Vector2.ONE * (get_body_extent() / sqrt(2.0))


func get_body_radius() -> float:
	if is_boss or footprint != Vector2i.ONE:
		return get_body_collision_size().length() * 0.5 + 0.5
	return get_body_extent() * 0.5 + 0.5


func get_shield_radius() -> float:
	return get_body_extent() * 0.5 + 5.0


func get_sprite_offset(texture: Texture2D = null) -> Vector2:
	var anchor: Vector2 = texture.get_meta("v13_anchor", sprite_anchor) if texture else sprite_anchor
	if anchor.is_equal_approx(Vector2(0.5, 0.5)):
		return Vector2.ZERO
	var dimensions := texture.get_size() if texture else Vector2.ZERO
	if dimensions == Vector2.ZERO:
		var frames := get_sprite_frames()
		if frames and frames.has_animation(&"idle_down") and frames.get_frame_count(&"idle_down") > 0:
			dimensions = frames.get_frame_texture(&"idle_down", 0).get_size()
	# Keep the ground line fixed while changing tiers or species. Root/attack
	# anchors stay at their original world positions and never scale with art.
	return dimensions * (Vector2(0.5, 0.5) - anchor) + Vector2(0, 16.0 / get_sprite_scale(texture))


func get_rarity_name() -> String:
	return RARITY_NAMES[rarity]


func get_gold_value() -> int:
	# Classic Dota Auto Chess non-druid resale: base cost, base + 2, base + 4.
	var bonus := 0
	if team == Team.PLAYER:
		bonus = preload("res://data/roster/animal_utility_rules.gd").sale_bonus(get_unit_id(), tier)
	return maxi(0, gold_cost + 2 * (clampi(tier, 1, 3) - 1) + bonus - maxi(0, purchase_discount))


func get_max_health() -> int:
	return max_health[tier-1] + permanent_health

func get_health_percentage() -> float:
	return health / float(get_max_health())


func get_attack_damage() -> int:
	return attack_damage[tier-1] + permanent_attack if uses_physical_attack() else 0

func uses_magic_attack() -> bool:
	return team == Team.PLAYER and uses_ability_power()

func uses_physical_attack() -> bool:
	return uses_attack_stats() and not uses_magic_attack()

func get_magic_attack_ratio() -> float:
	return magic_attack_ratio[tier-1] if magic_attack_ratio.size() >= tier and uses_attack_stats() else 0.0

func get_magic_skill_base() -> float:
	return magic_skill_ratio[tier-1] * 100.0 if magic_skill_ratio.size() >= tier else 0.0

func get_basic_attack_damage(attack := -1.0, power := -1.0) -> float:
	if not uses_attack_stats(): return 0.0
	if uses_magic_attack(): return get_magic_attack_ratio() * (get_ability_power() if power < 0.0 else maxf(0.0,power))
	return maxf(0.0,get_attack_damage() if attack < 0.0 else attack)

func get_attack_damage_kind() -> String:
	return "magic" if uses_magic_attack() else "physical"

func get_attack_type_text() -> String:
	if not uses_attack_stats(): return "不普攻"
	return "魔法普攻" if uses_magic_attack() else "物理普攻"

func get_attack_description() -> String:
	if not uses_attack_stats(): return "不进行普通攻击。"
	if uses_magic_attack(): return "普攻造成%s%%法强的魔法伤害，受目标魔抗影响。" % String.num(get_magic_attack_ratio()*100.0, 2)
	return "普攻造成100%攻击力的物理伤害，受目标护甲影响。"

func get_ability_power() -> int:
	return ability_power + permanent_power

func uses_attack_stats() -> bool:
	return team == Team.ENEMY or preload("res://data/roster/animal_passive_rules.gd").can_attack(get_unit_id())

func uses_ability_power() -> bool:
	return team == Team.ENEMY or preload("res://data/roster/animal_passive_rules.gd").uses_ability_power(get_unit_id())


func merge_personal_training(other: UnitStats) -> void:
	# Sum each contributor's investments once, including repeated camp visits.
	var combined := personal_training.duplicate(true)
	for kind in other.personal_training:
		combined[kind] = maxi(0, int(combined.get(kind, 0))) + maxi(0, int(other.personal_training[kind]))
	personal_training = combined


func get_time_between_attacks() -> float:
	# Non-attacking animals have no attack cycle.
	return 1.0 / attack_speed if attack_speed > 0.0 else 0.0


func get_team_collision_layer() -> int:
	return team + 1


func get_team_collision_mask() -> int:
	return 2 - team


func is_melee() -> bool:
	return attack_range == 1


func get_attack_radius(range_unit := 64.0) -> float:
	# A melee attack reaches just beyond its body, not one deployment tile.
	return get_body_radius() + MELEE_CONTACT_GAP if is_melee() else range_unit * attack_range


func get_attack_range_text() -> String:
	return "贴身近战" if is_melee() else "射程 %d格" % attack_range


func _set_tier(value: int) -> void:
	tier = clampi(value, 1, 3)
	if tier < 3: evolution_branch = -1
	emit_changed()


func _set_health(value: int) -> void:
	health = value
	emit_changed()
	
	if health <= 0:
		health_reached_zero.emit()


func _set_mana(value: int) -> void:
	mana = clampi(value, 0, max_mana)
	emit_changed()
	
	if mana >= max_mana and max_mana > 0:
		mana_bar_filled.emit()


func _to_string() -> String:
	return name
