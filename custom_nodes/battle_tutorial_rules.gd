extends RefCounted
## Temporary lesson restrictions. The formal run snapshot never contains these flags.
static func active() -> bool:
	return bool(PlayerStats.guidance_state.get("battle_tutorial_active", false))

static func step() -> String:
	return str(PlayerStats.guidance_state.get("battle_tutorial_step", "buy"))

static func stage() -> int:
	return clampi(int(PlayerStats.guidance_state.get("battle_tutorial_stage", 0)), 0, 2)

static func allows(action: String, animal_id := "") -> bool:
	if not active(): return true
	var lesson := step()
	match action:
		"buy":
			if stage() == 0 and lesson in ["buy", "merge"]: return animal_id == "orange_cat" and int(PlayerStats.recruit_state.get("owned_copies", {}).get(animal_id, 0)) < (1 if lesson == "buy" else 3)
			if stage() == 1 and lesson == "team": return animal_id in ["duck", "crow"] and int(PlayerStats.recruit_state.get("owned_copies", {}).get(animal_id, 0)) == 0
			return stage() == 2 and lesson == "spare" and animal_id == "turtle" and int(PlayerStats.recruit_state.get("owned_copies", {}).get(animal_id, 0)) == 0
		"refresh": return stage() == 1 and lesson == "refresh"
		"lock": return stage() == 1 and lesson in ["lock", "unlock"]
		"xp": return stage() == 1 and lesson == "level" and PlayerStats.level < 3
		"sell": return stage() == 2 and lesson == "sell" and animal_id == "turtle"
		"start": return lesson == "start"
		"continue": return false
	return true
