extends RefCounted
## Mount coordinates authored against the approved 1672 x 941 paintings,
## in the same 1280 x 720 canvas as the production tavern interface.

const TITLES := ["林间装备铺", "沙海装备铺", "旧城装备铺"]
const TITLE_RECTS := [Rect2(75, 55, 333, 66), Rect2(101, 31, 250, 70), Rect2(58, 64, 248, 70)]
const MOUNTS := [
	[Vector2(662,192), Vector2(852,192), Vector2(1042,192), Vector2(662,364), Vector2(852,364), Vector2(1042,364)],
	[Vector2(706,118), Vector2(974,118), Vector2(706,258), Vector2(974,258), Vector2(706,400), Vector2(974,400)],
	[Vector2(637,136), Vector2(831,128), Vector2(1038,136), Vector2(641,376), Vector2(854,376), Vector2(1054,378)],
]
const WALL_SLOT_WIDTH := [172.0, 204.0, 172.0]
const STONE_SILLS := Vector2(267, 500)
const PAPER := [Color("ecdfc6"), Color("e8d3ad"), Color("ddd1d6")]
const EDGES := [Color("947458"), Color("9f7752"), Color("887783")]

static func chapter(index: int) -> int:
	return clampi(index, 0, 2)

static func mount(index: int, slot: int) -> Rect2:
	var region := chapter(index)
	var anchor: Vector2 = MOUNTS[region][slot]
	var width: float = WALL_SLOT_WIDTH[region]
	var height := 132.0 if region == 1 else 152.0
	if region == 2:
		height = (STONE_SILLS.x if slot < 3 else STONE_SILLS.y) - anchor.y
	return Rect2(anchor.x + (172.0 - width) * 0.5, anchor.y, width, height)
