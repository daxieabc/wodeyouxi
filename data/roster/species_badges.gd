extends RefCounted
## Shared species emblems for build, combat and animal detail views.

const ATLAS := preload("res://assets/ui/traits/animal-species-crests.png")
const BADGE_SIZE := Vector2(216, 216)
# Each square frames its crest with a small transparent margin.
const BADGE_ORIGINS: Dictionary[String, Vector2] = {
	"species_feline": Vector2(100, 48),
	"species_canine": Vector2(439, 48),
	"species_bird": Vector2(783, 48),
	"species_bear": Vector2(1143, 48),
	"species_glires": Vector2(1500, 48),
	"species_ungulate": Vector2(1854, 48),
	"species_giant": Vector2(100, 379),
	"species_primate": Vector2(443, 378),
	"species_herpetile": Vector2(787, 378),
	"species_marine": Vector2(1143, 379),
	"species_rare": Vector2(1499, 378),
}

static var _badges: Dictionary[String, Texture2D] = {}


static func for_species(id: String) -> Texture2D:
	if _badges.has(id):
		return _badges[id]
	if not BADGE_ORIGINS.has(id):
		return null
	var badge := AtlasTexture.new()
	badge.atlas = ATLAS
	badge.region = Rect2(BADGE_ORIGINS[id], BADGE_SIZE)
	badge.filter_clip = true
	_badges[id] = badge
	return badge
