extends RefCounted
## Fixed mounts on the painted shelves, in the production 1280 x 720 canvas.
const BOTTLES := "res://assets/art/tavern_pixel/bottles.png"
const TITLES := ["青苔草药屋","沙露药坊","月露药房"]
const TITLE_RECTS := [Rect2(80, 25, 361, 65), Rect2(66, 31, 276, 70), Rect2(75, 34, 278, 70)]
const SHELF_Y := [Vector2(328, 526), Vector2(330, 528), Vector2(328, 527)]
static var _bottles: Dictionary = {}
static var _contact_shadow: GradientTexture2D

static func chapter(value: int) -> int: return clampi(value,0,2)

static func mount(value: int, slot: int) -> Rect2:
	var row := 0 if slot < 3 else 1
	var x := 477 + slot * 256 if row == 0 else 605 + (slot - 3) * 256
	return Rect2(x, SHELF_Y[chapter(value)][row] - 164, 236, 164)

static func bottle(index: int) -> Texture2D:
	index = clampi(index,0,7)
	if _bottles.has(index): return _bottles[index]
	var atlas := preload("res://scenes/ui/transition_assets.gd").take(BOTTLES) as Texture2D
	# Include the pixel outline and the transparent gutter around each bottle.
	var regions := [
		Rect2(72, 46, 320, 391), Rect2(522, 40, 300, 406),
		Rect2(935, 46, 352, 392), Rect2(1416, 40, 282, 410),
		Rect2(54, 482, 354, 378), Rect2(528, 466, 294, 402),
		Rect2(973, 462, 284, 408), Rect2(1382, 476, 348, 384),
	]
	var result := AtlasTexture.new()
	result.atlas = atlas
	result.region = regions[index]
	result.filter_clip = true
	_bottles[index] = result
	return result

static func contact_shadow() -> Texture2D:
	if _contact_shadow == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
		gradient.colors = PackedColorArray([Color("221607a0"), Color("22160753"), Color("22160700")])
		_contact_shadow = GradientTexture2D.new()
		_contact_shadow.gradient = gradient
		_contact_shadow.fill = GradientTexture2D.FILL_RADIAL
		_contact_shadow.fill_from = Vector2(0.5, 0.5)
		_contact_shadow.fill_to = Vector2(1.0, 0.5)
	return _contact_shadow
