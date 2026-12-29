extends RefCounted

const ILLUSTRATIONS := preload("res://assets/ui/blessings/expedition_icons.png")
const RETIRED_BADGES := preload("res://assets/ui/traits/animal-traits-atlas.png")

# The atlas has one row per campaign chapter, in the same order as these cells.
const CELLS := {
	"compound_interest": 0,
	"departure_pack": 1,
	"lone_pioneer": 2,
	"unburdened": 3,
	"light_purse": 4,
	"woodland_cache": 5,
	"warm_nest": 6,
	"traveling_garden": 7,
	"familiar_faces": 8,
	"coordinated_rush": 9,
	"neighbor_watch": 10,
	"orderly_retreat": 11,
	"extra_supplies": 12,
	"danger_bounty": 13,
	"diverse_company": 14,
	"big_and_small": 15,
	"scar_journal": 16,
	"distant_visitors": 17,
	"boundless_company": 18,
	"final_horn": 19,
	"unbroken_line": 20,
	"final_funds": 21,
	"armor_rend": 22,
	"succession": 23,
	"last_stand": 24,
	"command_echo": 25,
	"mist_blessing": 26,
}

static func for_definition(definition: Dictionary) -> Texture2D:
	if definition.get("portrait") is Texture2D: return definition.portrait
	var index: int = CELLS.get(definition.id, -1)
	var grid := Vector2i(9, 3)
	var icon := AtlasTexture.new()
	icon.atlas = ILLUSTRATIONS
	if index < 0:
		icon.atlas = RETIRED_BADGES
		grid = Vector2i(5, 4)
		index = int(definition.badge)

	var cell_size := icon.atlas.get_size() / Vector2(grid)
	var cell := Vector2(index % grid.x, floori(float(index) / grid.x))
	icon.region = Rect2(cell * cell_size, cell_size)
	icon.filter_clip = true
	return icon
