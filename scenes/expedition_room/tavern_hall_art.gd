extends RefCounted
## Coordinates follow the painted surfaces in the 1280 × 720 hall canvas.

const ROOT := "res://assets/art/tavern_pixel/backgrounds_v2/"
const KEYS := ["forest", "desert", "graveyard"]
const TITLES := ["林荫酒馆", "沙铃客栈", "暮钟旅舍"]
const SCENES := [
	{
		"title": Rect2(122, 108, 334, 62), "wallet": Rect2(932, 71, 231, 50),
		"wallet_angle": -3.5, "exit": Rect2(968, 647, 236, 51),
		"ink": Color("efd4a7"), "hint": Color("e5caa4"), "accent": Color("e5bc82"),
		"exit_ink": Color("46311e"), "surround": Color("272720"),
		"counters": [
			{"view": "blacksmith", "hit": Rect2(113, 177, 304, 341), "surface": Rect2(129, 446, 269, 61), "caption": Rect2(207, 444, 192, 61)},
			{"view": "apothecary", "hit": Rect2(511, 205, 321, 313), "surface": Rect2(528, 446, 286, 61), "caption": Rect2(584, 458, 226, 46)},
			{"view": "gambler", "hit": Rect2(924, 222, 290, 297), "surface": Rect2(943, 447, 254, 60), "caption": Rect2(1014, 444, 183, 61)},
		],
	},
	{
		"title": Rect2(119, 87, 331, 71), "wallet": Rect2(930, 64, 236, 54),
		"wallet_angle": -2.6, "exit": Rect2(959, 647, 260, 51),
		"ink": Color("f1d6ad"), "hint": Color("e7cba6"), "accent": Color("e9be84"),
		"exit_ink": Color("492e20"), "surround": Color("372922"),
		"counters": [
			{"view": "blacksmith", "hit": Rect2(62, 178, 395, 339), "surface": Rect2(119, 444, 286, 63), "caption": Rect2(205, 444, 194, 61)},
			{"view": "apothecary", "hit": Rect2(476, 183, 385, 336), "surface": Rect2(531, 444, 276, 63), "caption": Rect2(586, 444, 220, 61)},
			{"view": "gambler", "hit": Rect2(889, 214, 345, 306), "surface": Rect2(936, 444, 247, 62), "caption": Rect2(1007, 444, 174, 61)},
		],
	},
	{
		"title": Rect2(121, 104, 330, 62), "wallet": Rect2(929, 66, 238, 53),
		"wallet_angle": -2.8, "exit": Rect2(950, 648, 247, 50),
		"ink": Color("f0d9bb"), "hint": Color("e4cdb8"), "accent": Color("e8c497"),
		"exit_ink": Color("433024"), "surround": Color("292631"),
		"counters": [
			{"view": "blacksmith", "hit": Rect2(57, 181, 390, 335), "surface": Rect2(104, 446, 307, 62), "caption": Rect2(191, 444, 209, 61)},
			{"view": "apothecary", "hit": Rect2(477, 204, 362, 314), "surface": Rect2(525, 446, 270, 60), "caption": Rect2(583, 444, 218, 61)},
			{"view": "gambler", "hit": Rect2(867, 219, 378, 301), "surface": Rect2(924, 447, 264, 61), "caption": Rect2(1002, 445, 185, 61)},
		],
	},
]


static func chapter(value: int) -> int:
	return clampi(value, 0, TITLES.size() - 1)


static func background(value: int, view := "hall") -> String:
	return ROOT + "%s_%s.png" % [KEYS[chapter(value)], view]


static func mounts(value: int) -> Dictionary:
	return SCENES[chapter(value)]
