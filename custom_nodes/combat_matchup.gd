extends RefCounted
## Preparation-only, read-only matchup context. Raw unit ratings remain untouched.
## Serializable inputs also let offline battle observations calibrate this view.
const POWER := preload("res://custom_nodes/combat_power.gd")
const BLESSINGS := preload("res://data/campaign/blessing_service.gd")
const INSPECT := preload("res://custom_nodes/unit_inspection.gd")
const SPECIES := preload("res://data/roster/animal_species.gd")
const LINKS := preload("res://data/roster/leader_links.gd")
const LEADER := preload("res://custom_nodes/leader_active_skill.gd")
const TERRAIN := preload("res://data/campaign/battlefield_terrain_rules.gd")
const WINDOW := 20.0
# Display-only centers fitted on 108 production battles (POWER-A, 2026-10-23),
# with entire encounter/roster groups held out; frozen before POWER-B validation.
# Neutral target ratings underrate early team support and overrate late armies
# against more complex encounters. Never apply these to progression/raw ratings.
const CHAPTER_CENTERS := [1.10, 0.90, 0.80]

static func evaluate(arena: Node, include_analysis := true) -> Dictionary:
	if not is_instance_valid(arena): return from_profiles([], [], {}, include_analysis)
	var allies := _grid_profiles(arena.arena_unit_grid)
	var enemies := _grid_profiles(arena.unit_spawner.enemy_grid)
	var context := {"hero_id": PlayerStats.hero_id, "hero_level": PlayerStats.level, "chapter": arena.chapter_index,
		"blessings": PlayerStats.blessings.duplicate(), "terrain": [], "is_boss": false}
	for profile: Dictionary in enemies:
		if profile.is_boss: context.is_boss = true
	var terrain := arena.get_node_or_null("BattlefieldTerrain")
	if terrain:
		for cell: Vector2i in terrain.cells:
			context.terrain.append({"position": [cell.x, cell.y], "kind": str(terrain.cells[cell])})
	return from_profiles(allies, enemies, context, include_analysis)

static func _grid_profiles(grid: UnitGrid) -> Array:
	var result: Array = []
	for cell: Vector2i in grid.units:
		var actor: Node = grid.units[cell]
		if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor is Unit: continue
		var values := INSPECT.snapshot(actor.stats, actor.item_handler, actor)
		var score := POWER.estimate_snapshot(actor.stats, values)
		var ehp := POWER.effective_health(values)
		result.append({"id": actor.stats.get_unit_id(), "tier": actor.stats.tier,
			"team": actor.stats.team, "position": [cell.x, cell.y],
			"attack_range": actor.stats.attack_range, "is_boss": actor.stats.is_boss,
			"counter_skills_enabled": actor.stats.counter_skills_enabled,
			"power": score, "effective_health": ehp, "implied_output": score * score / (100.0 * ehp),
			"values": values})
		if actor.stats.team == UnitStats.Team.PLAYER and is_instance_valid(actor.item_handler):
			result.back()["unburdened_eligible"] = BLESSINGS.unburdened_eligible(actor.item_handler.equipped_items)
	return result

static func from_profiles(ally_profiles: Array, enemy_profiles: Array, context: Dictionary = {}, include_analysis := true) -> Dictionary:
	var allies := _prepare(ally_profiles, "player")
	var enemies := _prepare(enemy_profiles, "enemy")
	var ids: Array = allies.map(func(profile: Dictionary): return str(profile.id))
	var species := SPECIES.active_species_for_ids(ids)
	_apply_species(allies, species)
	_apply_position(allies, enemies, context)
	_apply_position(enemies, allies, context, false)
	_apply_leader(allies, enemies, context, LINKS.count_deployed(str(context.get("hero_id", "")), ids) >= LINKS.REQUIRED)
	var ally := _aggregate(allies)
	var enemy := _aggregate(enemies)
	var chapter := int(context.get("chapter", -1))
	var calibration: float = CHAPTER_CENTERS[chapter] if chapter >= 0 and chapter < CHAPTER_CENTERS.size() else 1.0
	var result := {"allies": roundi(ally.pooled * calibration), "enemies": roundi(enemy.pooled),
		"raw_allies": roundi(ally.raw), "raw_enemies": roundi(enemy.raw)}
	# The live balance only reads totals. Keep the larger, replayable diagnostic
	# snapshot for offline callers without deep-copying both teams every 300 ms.
	if include_analysis:
		result.debug = {"ally": ally, "enemy": enemy, "calibration": calibration,
			"species": species.map(func(entry: Dictionary): return entry.id)}
		result.profiles = {"allies": ally_profiles.duplicate(true), "enemies": enemy_profiles.duplicate(true)}
		result.context = context.duplicate(true)
	return result

static func _prepare(profiles: Array, team: String) -> Array:
	var result: Array = []
	for source: Dictionary in profiles:
		var profile := source.duplicate(true)
		var values: Dictionary = profile.get("values", {})
		if values.is_empty(): continue
		var row: Dictionary = POWER.entries().get("%s:%s:%d" % [team, str(profile.get("id", "")), int(profile.get("tier", 1))], {})
		var ehp := maxf(1.0, float(profile.get("effective_health", POWER.effective_health(values))))
		var score := maxf(0.0, float(profile.get("power", 0.0)))
		var output := maxf(0.0, float(profile.get("implied_output", score * score / (100.0 * ehp))))
		var baseline: Dictionary = row.get("baseline", values)
		var seconds := maxf(1.0, float(row.get("seconds", WINDOW)))
		var basic := maxf(0.0, float(values.get("basic_attack", values.get("attack", 0.0))) * float(values.get("attack_speed", 0.0)))
		var base_basic := maxf(0.0, float(baseline.get("basic_attack", baseline.get("attack", 0.0))) * float(baseline.get("attack_speed", 0.0)))
		var damage := float(row.get("damage", basic * seconds)) / seconds + 0.3 * base_basic
		var heal := 0.9 * float(row.get("healing", 0.0)) / seconds
		var shield := 0.6 * float(row.get("absorbed", 0.0)) / seconds
		if team == "enemy" and not profile.get("counter_skills_enabled", true):
			damage = basic
			heal = 0.0
			shield = 0.0
		var total := damage + heal + shield
		profile.merge({"raw_score": score, "ehp": ehp, "base_ehp": ehp,
			"damage_output": output * damage / total if total > 0.0 else 0.0,
			"heal_output": output * heal / total if total > 0.0 else 0.0,
			"shield_output": output * shield / total if total > 0.0 else 0.0,
			"basic_share": clampf(base_basic / maxf(0.01, damage), 0.0, 1.0),
			"attack_range": int(profile.get("attack_range", 1)), "tier": int(profile.get("tier", 1))}, true)
		result.append(profile)
	return result

static func _apply_species(profiles: Array, species: Array) -> void:
	var amounts := {}
	for entry: Dictionary in species:
		amounts[entry.effect] = float(amounts.get(entry.effect, 0.0)) + float(entry.amount)
	for profile: Dictionary in profiles:
		var values: Dictionary = profile.values
		var before := POWER.effective_health(values)
		values.armor += float(amounts.get("armor", 0.0))
		values.magic_resist += float(amounts.get("magic_resist", 0.0))
		profile.ehp *= POWER.effective_health(values) / before
		profile.ehp /= 1.0 - minf(0.8, float(amounts.get("damage_reduction", 0.0)))
		# Short opening shields may expire or land on an untouched backline.
		profile.ehp *= 1.0 + 0.65 * float(amounts.get("opening_shield", 0.0))
		var speed := float(amounts.get("attack_speed", 0.0)) if float(values.get("attack_speed", 0.0)) > 0.0 else 0.0
		var attack := float(amounts.get("attack_damage", 0.0)) if float(values.get("attack", 0.0)) > 0.0 else 0.0
		var critical := 0.5 * float(amounts.get("critical", 0.0))
		profile.damage_output *= 1.0 + profile.basic_share * ((1.0 + speed) * (1.0 + attack) * (1.0 + critical) - 1.0)
		values.attack_speed *= 1.0 + speed
		profile.heal_output *= 1.0 + float(amounts.get("healing_shield", 0.0))
		profile.shield_output *= 1.0 + float(amounts.get("healing_shield", 0.0))

static func _apply_position(profiles: Array, opponents: Array, context: Dictionary, friendly := true) -> void:
	var blessings: Array = context.get("blessings", []) if friendly else []
	for profile: Dictionary in profiles:
		var cell := _position(profile)
		var values: Dictionary = profile.values
		var before := POWER.effective_health(values)
		if friendly and str(context.get("hero_id", "")) == "warrior" and int(cell.y) in [3, 4]:
			values.armor += 4.0
			values.magic_resist += 4.0
		var adjacent := ("neighbor_watch" in blessings or "lone_pioneer" in blessings) and profiles.any(
			func(other: Dictionary): return other != profile and absf(_position(other).x-cell.x)+absf(_position(other).y-cell.y) == 1.0)
		if "neighbor_watch" in blessings and adjacent:
			values.armor += 5.0
			values.magic_resist += 5.0
		# Estimate opening bonuses on the copied profile. Raw route scores stay unchanged.
		var attack_bonus := 0.0
		var speed_bonus := 0.0
		if "lone_pioneer" in blessings and not adjacent:
			if float(values.get("attack", 0.0)) > 0.0: attack_bonus = BLESSINGS.PIONEER_ATTACK
			speed_bonus += BLESSINGS.PIONEER_SPEED
		if "unburdened" in blessings and profile.get("unburdened_eligible", false):
			values.max_health += BLESSINGS.UNBURDENED_HEALTH
			speed_bonus += BLESSINGS.UNBURDENED_SPEED
		if "coordinated_rush" in blessings:
			speed_bonus += BLESSINGS.RUSH_SPEED * BLESSINGS.RUSH_SECONDS / WINDOW
		var residency := 0.5 if profile.attack_range >= 3 else 0.25
		for ground: Dictionary in context.get("terrain", []):
			if _position(ground) != cell: continue
			match str(ground.get("kind", "")):
				TERRAIN.GRASS:
					var basic_share := _opposing_basic_share(opponents)
					profile.ehp /= 1.0 - TERRAIN.GRASS_MISS_CHANCE * residency * basic_share
				TERRAIN.SAND:
					values.armor += TERRAIN.SAND_DEFENSE_BONUS * residency
					values.magic_resist += TERRAIN.SAND_DEFENSE_BONUS * residency
					profile.damage_output *= 1.0 - (1.0-TERRAIN.SAND_ATTACK_MULTIPLIER) * residency * profile.basic_share
				TERRAIN.SPRING:
					if friendly and float(values.get("max_mana", 0.0)) > 0.0:
						var gain := minf(0.12, TERRAIN.SPRING_MANA_PER_SECOND * residency / 20.0)
						profile.damage_output *= 1.0 + gain * (1.0-profile.basic_share)
						profile.heal_output *= 1.0 + gain
						profile.shield_output *= 1.0 + gain
		profile.ehp *= POWER.effective_health(values) / before
		if speed_bonus > 0.0:
			profile.damage_output *= 1.0 + ((1.0 + attack_bonus) * (1.0 + speed_bonus) - 1.0) * profile.basic_share
		if "final_horn" in blessings and context.get("is_boss", false):
			# The battle grants +12% AD and +12 flat AP. In particular, an
			# already high-AP animal receives a smaller relative benefit.
			var attack := float(values.get("attack", 0.0))
			var ability_power := float(values.get("power", 0.0))
			var ad_ratio := 1.12 if attack > 0.0 else 1.0
			var ap_ratio := (ability_power + 12.0) / ability_power if ability_power > 0.0 else 1.0
			var ad_share := float(profile.basic_share) if attack > 0.0 and ability_power > 0.0 else 1.0 if attack > 0.0 else 0.0
			profile.damage_output *= lerpf(ap_ratio, ad_ratio, ad_share)
			profile.heal_output *= ap_ratio
			profile.shield_output *= ap_ratio

static func _apply_leader(profiles: Array, opponents: Array, context: Dictionary, linked: bool) -> void:
	if profiles.is_empty() or opponents.is_empty(): return
	match str(context.get("hero_id", "")):
		"warrior":
			for profile: Dictionary in profiles: profile.ehp *= 1.0 + LEADER.guard_ratio(linked) * 0.65
		"ranger":
			for profile: Dictionary in profiles: profile.damage_output *= 1.0 + 0.4 * 6.0 / WINDOW * profile.basic_share
		"wizard":
			var hits := 1
			for center: Dictionary in opponents:
				var clustered := 0
				for other: Dictionary in opponents:
					if _position(center).distance_to(_position(other)) <= 1.5: clustered += 1
				hits = maxi(hits, clustered)
			var damage := LEADER.meteor_damage(int(context.get("hero_level", 1)), linked)
			profiles[0].damage_output += float(damage * hits) * 0.75 / WINDOW
			for profile: Dictionary in profiles:
				if float(profile.values.get("max_mana", 0.0)) > 0.0:
					profile.damage_output *= 1.0 + 0.05 * (1.0-profile.basic_share)
					profile.heal_output *= 1.05
					profile.shield_output *= 1.05
		"priest":
			var target := profiles[0] as Dictionary
			for profile: Dictionary in profiles:
				profile.heal_output *= 1.25
				if profile.ehp > target.ehp: target = profile
			target.ehp += target.base_ehp * 0.4 * 1.25 * 0.65
			if linked:
				var second: Dictionary = {}
				for profile: Dictionary in profiles:
					if not is_same(profile, target) and (second.is_empty() or profile.ehp > second.ehp): second = profile
				if not second.is_empty(): second.ehp += second.base_ehp * LEADER.BONUS_HEAL * 1.25 * 0.65

static func _aggregate(profiles: Array) -> Dictionary:
	var result := {"raw": 0.0, "additive": 0.0, "pooled": 0.0, "ehp": 0.0,
		"output": 0.0, "damage_output": 0.0, "support_output": 0.0, "count": profiles.size()}
	for profile: Dictionary in profiles:
		var support := float(profile.heal_output) + float(profile.shield_output)
		var output := float(profile.damage_output) + support
		result.raw += profile.raw_score
		result.ehp += profile.ehp
		result.damage_output += profile.damage_output
		result.support_output += support
		result.output += output
		result.additive += 10.0 * sqrt(maxf(0.0, profile.ehp * output))
	# Healing cannot win a fight on its own. It contributes only alongside damage.
	if result.damage_output > 0.0:
		result.pooled = 10.0 * sqrt(result.ehp * result.output)
	else:
		result.additive = 0.0
	return result

static func _position(profile: Dictionary) -> Vector2:
	var point: Array = profile.get("cell", profile.get("position", [-100, -100]))
	return Vector2(float(point[0]), float(point[1])) if point.size() >= 2 else Vector2(-100, -100)

static func _opposing_basic_share(profiles: Array) -> float:
	var total := 0.0
	var basic := 0.0
	for profile: Dictionary in profiles:
		total += profile.damage_output
		basic += profile.damage_output * profile.basic_share
	return basic / total if total > 0.0 else 0.0
