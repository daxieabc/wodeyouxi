extends RefCounted
## Extra deployment slots belong to the expedition, independently of XP and shop odds.
const COST := 80

static func available() -> bool:
	return PlayerStats.is_max_level() and PlayerStats.POPULATION_BLESSING_ID in PlayerStats.blessings

static func purchase() -> bool:
	if not available() or PlayerStats.run_finished or ItemHandler.preparation_locked() or PlayerStats.gold < COST:
		return false
	# Commit the capacity first so wallet listeners/checkpoints see the whole purchase.
	var key: String = PlayerStats.EXTRA_POPULATION_KEY
	PlayerStats.chapter_blessing_choices[key] = maxi(0, int(PlayerStats.chapter_blessing_choices.get(key, 0))) + 1
	PlayerStats.gold -= COST
	PlayerStats.player_population_changed.emit()
	return true
