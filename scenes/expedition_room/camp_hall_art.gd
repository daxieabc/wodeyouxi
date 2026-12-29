extends RefCounted
## Chapter-specific paintings for the camp and its activities.
const ROOT := "res://assets/art/camp_hall/backgrounds_v2/"
const KEYS := ["forest", "desert", "graveyard"]
const TITLES := ["林间营地", "绿洲营地", "遗迹营地"]

static func background(chapter: int, view := "home") -> String:
	var activity := "" if view == "home" else "_" + view
	return ROOT + KEYS[clampi(chapter, 0, 2)] + activity + ".png"
