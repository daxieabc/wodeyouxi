extends RefCounted
## Visual identities only. Damage, range, collision and cooldown stay in combat.
const GROUPS := {
	"claw": "orange_cat calico_cat lion tiger snow_leopard black_cat red_panda raccoon crab claw_zombie night_stalker gecko sloth",
	"bite": "beagle wolf shiba husky corgi beaver chinchilla briar_crawler marsh_leech dune_worm corpse_hound bone_swarm dune_devourer crocodile",
	"ram": "goat pig cow rhino alpaca sheep rot_beetle dune_beetle scarab_swarm scarab_guard",
	"slam": "black_bear brown_bear polar_bear panda gorilla elephant hippo turtle koala macaque zombie zombie_brute moss_zombie mummy rotten_stump ancient_treant clay_sentinel sandstone_golem buried_juggernaut goblin_king",
	"kick": "zebra kangaroo ostrich",
	"peck": "carrion_watcher",
	"tail": "orca manatee",
	"stone": "mouse meerkat goblin_slinger",
	"seed": "squirrel giraffe",
	"carrot": "rabbit lop_rabbit",
	"feather": "crow rooster parrot red_crowned_crane",
	"water": "duck seal dolphin otter blue_whale",
	"leaf": "deer capybara golden_monkey",
	"sting": "hedgehog thorn_zombie cactus_spitter scorpion_zombie glass_scorpion",
	"tongue": "frog",
	"ice": "arctic_fox penguin glass_colossus",
	"magic": "owl fennec ragdoll goblin_shaman goblin_herbalist sand_priest mummy_scribe mummy_bannerbearer sand_medic sun_acolyte scarab_hierophant scarab_pharaoh crypt_medic grave_acolyte grave_hexer grave_bannerbearer ash_monk pale_archivist",
	"slash": "sickle_zombie goblin_raider fallen_lumberjack goblin_warlord mummy_dancer sand_bandit dune_assassin dune_reaver skeleton_swordsman spectral_duelist headless_guard haunted_armor revenant_knight thorn_mantis",
	"thrust": "goblin_spearman mummy_spearman skeleton_pikeman",
	"shield": "bark_guard tomb_guard coffin_guard goblin_shieldbearer mummy_shieldbearer obsidian_guard bone_shieldbearer",
	"arrow": "sand_archer mummy_archer goblin_archer desert_marksman bone_archer bone_crossbowman",
	"venom": "zombie_spitter urn_zombie venom_slime sand_viper plague_king plague_carrier",
	"spore": "fungal_zombie mushroom_spitter sporeling",
	"vine": "rootling thorn_vine briar_matriarch",
	"spirit": "grave_wraith ghost_bride soul_jar candle_wraith soul_collector",
	"fire": "forest_wisp desert_wisp lantern_zombie cinder_zombie",
	"chain": "chain_zombie spectral_jailer",
	"sound": "bell_zombie goblin_drummer desert_drummer bone_chanter funeral_drummer crypt_conductor bell_abomination",
	"bomb": "goblin_bomber mummy_alchemist",
	"web": "goblin_trapper web_spider tomb_spider",
	"sand": "grave_digger bog_slime sand_slime grave_slime",
	"bone": "skull_boss",
}
# kind: [primary color, motion, advance in world pixels, lift in world pixels]
const STYLES := {
	"claw": ["ffe5ad", "sweep", 7.0, 2.0], "bite": ["fff0cb", "pounce", 9.0, 3.0],
	"ram": ["e7bf84", "lunge", 10.0, 0.0], "slam": ["f7ce81", "brace", 6.0, 3.0],
	"kick": ["ffdda0", "hop", 8.0, 6.0], "peck": ["ffe5a4", "lunge", 7.0, 1.0],
	"tail": ["7cdef2", "sweep", 7.0, 2.0], "stone": ["d9bf8a", "throw", 5.0, 2.0],
	"seed": ["c89b56", "throw", 5.0, 2.0], "carrot": ["ffa650", "hop", 5.0, 4.0],
	"feather": ["cceaf4", "hop", 4.0, 4.0], "water": ["65d6f5", "recoil", 5.0, 2.0],
	"leaf": ["a4da73", "cast", 3.0, 2.0], "sting": ["ffde83", "lunge", 7.0, 2.0],
	"tongue": ["f895ad", "recoil", 5.0, 1.0], "ice": ["92eaff", "cast", 4.0, 2.0],
	"magic": ["c6a4ff", "cast", 3.0, 3.0], "slash": ["e3edeb", "sweep", 6.0, 1.0],
	"thrust": ["ead8ac", "lunge", 8.0, 0.0], "shield": ["b3d0cc", "brace", 6.0, 0.0],
	"arrow": ["e7c997", "recoil", 4.0, 0.0], "venom": ["afe263", "recoil", 5.0, 1.0],
	"spore": ["c8c77a", "cast", 4.0, 2.0], "vine": ["94bc65", "sweep", 7.0, 1.0],
	"spirit": ["8ce1ce", "cast", 5.0, 4.0], "fire": ["ffad5e", "cast", 4.0, 2.0],
	"chain": ["a5b5cf", "sweep", 6.0, 1.0], "sound": ["e5c47d", "brace", 4.0, 1.0],
	"bomb": ["ffb369", "throw", 5.0, 3.0], "web": ["d2ded1", "throw", 4.0, 1.0],
	"sand": ["d7b680", "brace", 5.0, 1.0], "bone": ["e5e3c5", "cast", 4.0, 2.0],
}
const COLORS := {
	"crow":"9bafd0", "rooster":"f8c181", "parrot":"9be49a", "red_crowned_crane":"f2e6dd", "polar_bear":"b0eaff", "tiger":"ffc975", "snow_leopard":"d9efff", "calico_cat":"ffd3b5",
	"forest_wisp":"8de4b3", "lantern_zombie":"91e3b0", "sand_priest":"f8da88",
	"sun_acolyte":"ffe68b", "scarab_pharaoh":"f7d378", "plague_king":"b4d965",
	"spectral_duelist":"92e1d4", "revenant_knight":"94cce0", "grave_hexer":"c3a0e8",
}
static var _ids: Dictionary = {}
static var _visual_rows: Dictionary = {}
static var _visual_loaded := false

# Shared by the pose, the contact mark and the sound mixer. A small, fast
# claw or bite should stay light even when its attack damage is upgraded.
enum Weight { LIGHT, MEDIUM, HEAVY }
const LIGHT_STRIKES := ["orange_cat", "black_cat", "calico_cat", "gecko", "crab",
	"corgi", "beagle", "chinchilla", "rabbit", "lop_rabbit", "crow", "parrot",
	"rooster", "squirrel", "mouse", "duck", "meerkat", "goblin_slinger", "bone_swarm"]
const HEAVY_STRIKES := ["elephant", "hippo", "rhino", "black_bear", "brown_bear",
	"polar_bear", "panda", "gorilla", "cow", "orca", "blue_whale", "zombie_brute",
	"clay_sentinel", "sandstone_golem", "buried_juggernaut", "ancient_treant"]

static func impact_weight(stats: Resource) -> int:
	if stats.is_boss:
		return Weight.HEAVY
	var id: String = stats.get_unit_id()
	if id in HEAVY_STRIKES:
		return Weight.HEAVY
	if id in LIGHT_STRIKES or stats.get_body_extent() <= 30.0:
		return Weight.LIGHT
	return Weight.MEDIUM

static func for_unit(stats: Resource) -> Dictionary:
	if _ids.is_empty():
		for kind: String in GROUPS:
			for id: String in String(GROUPS[kind]).split(" "): _ids[id] = kind
	var id: String = stats.get_unit_id()
	# The four original enemy resources predate unit_id. Duplication and old
	# saves lose their resource path, but retain this stable external art folder.
	if not _ids.has(id) and not stats.sprite_frames_path.is_empty():
		var art_id: String = stats.sprite_frames_path.get_base_dir().get_file()
		if _ids.has(art_id): id = art_id
	# Player identities follow the current roster.
	if stats.team == 0: id = preload("res://data/roster/animal_replacements.gd").canonical_id(id)
	var kind: String = _ids.get(id,"slam" if stats.is_melee() else "magic")
	var style: Array = STYLES[kind]
	var profile := {"kind":kind, "color":Color(COLORS.get(id,style[0])), "motion":style[1],
		"weight":impact_weight(stats),
		"advance":style[2], "lift":style[3], "size":clampf(stats.get_body_extent()/48.0,.8,1.45) * (1.2 if stats.is_boss else 1.0),
		"variant":posmod(id.hash(),3), "authored":_ids.has(id)}
	# This is presentation metadata only; AutoAttackState still owns range,
	# damage type and release time. Enemies retain their existing fallback art.
	if stats.team == 0:
		if not _visual_loaded:
			_visual_loaded = true
			var path := "res://data/roster/animal_fx_catalog.json"
			if FileAccess.file_exists(path):
				var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
				if parsed is Dictionary: _visual_rows = parsed.get("animals", {})
		profile["animal_id"] = id
		profile["animal_fx"] = _visual_rows.get(id, {})
		profile["attack_enabled"] = id != "pig"
	return profile
