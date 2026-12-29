extends RefCounted
## Enemy facts and encounter weights are shared by the campaign and bestiary.

const DATA_PATH := "res://data/enemies/enemy_expansion.json"
const NORMAL_IDS := [
	["zombie", "zombie_spitter", "moss_zombie", "fungal_zombie", "claw_zombie", "grave_digger", "goblin_raider", "goblin_slinger", "goblin_shaman", "goblin_spearman", "goblin_archer", "goblin_bomber", "goblin_drummer", "goblin_trapper", "goblin_herbalist", "goblin_shieldbearer", "rootling", "mushroom_spitter", "briar_crawler", "sporeling", "thorn_vine", "rotten_stump", "bog_slime", "venom_slime", "forest_wisp", "marsh_leech", "thorn_mantis", "rot_beetle", "web_spider", "fallen_lumberjack"],
	["mummy", "sickle_zombie", "urn_zombie", "sand_archer", "scarab_guard", "mummy_archer", "mummy_spearman", "mummy_scribe", "mummy_alchemist", "mummy_dancer", "mummy_shieldbearer", "mummy_bannerbearer", "sand_bandit", "desert_marksman", "dune_assassin", "desert_drummer", "sand_medic", "dune_beetle", "scarab_swarm", "sand_viper", "dune_worm", "cactus_spitter", "sand_slime", "glass_scorpion", "desert_wisp", "clay_sentinel", "sandstone_golem", "obsidian_guard", "buried_juggernaut", "sun_acolyte"],
	["chain_zombie", "lantern_zombie", "night_stalker", "cinder_zombie", "grave_wraith", "skeleton_swordsman", "skeleton_pikeman", "bone_archer", "bone_crossbowman", "bone_shieldbearer", "grave_bannerbearer", "crypt_medic", "grave_acolyte", "bone_chanter", "grave_hexer", "ghost_bride", "spectral_duelist", "headless_guard", "funeral_drummer", "soul_jar", "candle_wraith", "haunted_armor", "tomb_spider", "corpse_hound", "bone_swarm", "grave_slime", "carrion_watcher", "spectral_jailer", "plague_carrier", "ash_monk"]
]
const ELITE_IDS := [
	["zombie_brute", "bark_guard", "thorn_zombie", "goblin_warlord", "ancient_treant"],
	["scorpion_zombie", "tomb_guard", "dune_reaver", "scarab_hierophant", "glass_colossus"],
	["coffin_guard", "bell_zombie", "revenant_knight", "crypt_conductor", "soul_collector"]
]
const BOSS_POOLS := [
	["skull_boss", "briar_matriarch", "goblin_king"],
	["sand_priest", "dune_devourer", "scarab_pharaoh"],
	["plague_king", "bell_abomination", "pale_archivist"],
]
const BIOMES := ["forest", "desert", "graveyard"]
const EXPANDED_FORMATIONS := "res://data/enemies/encounters_v2.json"
# The first two hard forest battles introduce a ranged caster behind guards.
# Every starting enemy retains its own mechanic, including reinforcements.
const FOREST_TACTICAL_ENCOUNTERS := [
	["forest_guided_volley", "火罐投手护卫", ["goblin_raider", "moss_zombie", "goblin_bomber"], ["zombie", "goblin_raider"]],
	["forest_guided_healer", "草药师护卫", ["goblin_raider", "moss_zombie", "goblin_herbalist"], ["zombie", "goblin_raider"]],
]
# Each entry has a stable id, player-facing title, mandatory core and a
# reinforcement rotation. A room is a recognizable encounter rather than a
# bag of independently rolled enemies. Original formations remain stable;
# encounters_v38 adds biome-specific formations and two boss alternatives.
static var _entries: Array[Dictionary] = []
static var _formations: Dictionary = {}
static var _costs: Dictionary = {}
static var _difficulty_tiers: Dictionary = {}

# Omitted difficulty exposes the full authored catalogue for the bestiary and
# asset audits. Every production encounter supplies its expedition difficulty.
static func encounter_pool(chapter: int, band: String, difficulty: int = -1) -> Array:
	var act := clampi(chapter, 0, 2)
	if _formations.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPANDED_FORMATIONS))
		if parsed is Dictionary: _formations = parsed
	var result: Array = []
	for config: Dictionary in _formations.get(BIOMES[act], {}).get(band, []):
		if difficulty >= 0 and int(config.get("minimum_difficulty", 0)) > difficulty: continue
		result.append([str(config.id), str(config.name), config.core.duplicate(), config.reinforcements.duplicate()])
	return result

static func encounter_config(id: String) -> Dictionary:
	if _formations.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPANDED_FORMATIONS))
		if parsed is Dictionary: _formations = parsed
	for biome: Dictionary in _formations.values():
		for band: Array in biome.values():
			for config: Dictionary in band:
				if str(config.id) != id: continue
				var result: Dictionary = config.duplicate(true)
				var positions: Array[Vector2i] = []
				for position: Array in config.placements: positions.append(Vector2i(int(position[0]),int(position[1])))
				result["placements"] = positions
				result["tempo_actor_index"] = -1
				result["tempo_kind"] = ""
				result["tempo_label"] = ""
				if band == biome.get("easy", []): return result
				var counter_rules = preload("res://data/enemies/enemy_counter_rules.gd")
				for index: int in config.core.size():
					var enemy_id := str(config.core[index])
					var mechanics: Dictionary = counter_rules.rules_for_id(enemy_id)
					var actions: Array = mechanics.get("actions", [])
					var kind := str(actions[0].kind) if not actions.is_empty() else "summon" if mechanics.has("summon") and not mechanics.summon.has("mana") else ""
					if kind.is_empty(): continue
					result["tempo_actor_index"] = index
					result["tempo_kind"] = kind
					result["tempo_label"] = str(counter_rules.LABELS.get(kind,kind))
					break
				return result
	return {}

static func minimum_difficulty(id: String) -> int:
	return 0 if preload("res://data/enemies/enemy_counter_rules.gd").expanded_rules().has(id) else 4

static func filter_encounters(formations: Array, difficulty: int) -> Array:
	var result: Array = []
	var level := clampi(difficulty, 0, 5)
	for original: Array in formations:
		var config := encounter_config(str(original[0]))
		if difficulty >= 0 and int(config.get("minimum_difficulty", 0)) > level: continue
		var formation: Array = original.duplicate(true)
		# All authored difficulty pools retain reinforcements. Reject a malformed
		# future formation instead of borrowing a locked enemy or an empty rotation.
		if formation[2].is_empty():
			continue
		result.append(formation)
	return result

static func ids_for_chapter(chapter: int, role := "", difficulty: int = -1) -> Array[String]:
	var act := clampi(chapter, 0, 2)
	var result: Array[String] = []
	if role in ["", "普通"]: result.assign(NORMAL_IDS[act])
	if role in ["", "精英"]: result.append_array(ELITE_IDS[act])
	if role in ["", "首领"]: result.append_array(BOSS_POOLS[act])
	if difficulty >= 0:
		result = result.filter(func(id): return minimum_difficulty(id) <= clampi(difficulty, 0, 5))
	return result

static func get_expansion() -> Array[Dictionary]:
	if _entries.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if not parsed is Array:
			push_error("Enemy expansion catalog is invalid")
			return []
		# This list feeds encounter costs and names too. Only the inspected
		# bestiary entry needs its skill text evaluated with live unit stats.
		_entries.assign(parsed)
	return _entries.duplicate(true)

static func get_cost(id: String) -> float:
	# Encounter generation asks this once per core/reinforcement. Avoid copying
	# the whole expanded bestiary for every budget calculation on every map node.
	if _costs.is_empty():
		_costs["zombie_brute"] = 1.45
		for entry: Dictionary in get_expansion():
			_costs[str(entry.id)] = float(entry.encounter_cost)
	return float(_costs.get(id, 1.0))

static func candidates(chapter: int, depth: int, elite: bool = false, difficulty: int = -1) -> Array[String]:
	var act := clampi(chapter, 0, 2)
	var result: Array[String] = []
	if act == 0 and depth <= 3 and not elite:
		result.assign(["zombie", "moss_zombie", "claw_zombie"])
	else:
		result.assign(ids_for_chapter(act, "普通", difficulty))
		if elite or depth >= 9:
			result.append_array(ids_for_chapter(act, "精英", difficulty))
	return result
