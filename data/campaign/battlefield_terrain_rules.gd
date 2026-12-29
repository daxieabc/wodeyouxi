extends RefCounted
## Terrain uses an independent room seed; coordinates are relative to the board.
const GRASS := "grass"
const SAND := "quicksand"
const SPRING := "spring"
const GRAVE := "grave"
const GRASS_MISS_CHANCE := 0.20
const SAND_MOVE_MULTIPLIER := 0.80
const SAND_ATTACK_MULTIPLIER := 0.80
const SAND_DEFENSE_BONUS := 15.0
const SPRING_MANA_PER_SECOND := 3.0
const GRAVE_DELAY := 6.0
const GRAVE_HEALTH := 30
const GRAVE_ENEMY := "res://data/enemies/zombie.tres"
const BOARD := Rect2i(0, 0, 8, 6)

static func generate(chapter: int, rng: RandomNumberGenerator, excluded: Array[Vector2i] = []) -> Dictionary:
	var result := {}
	if chapter == 2:
		var available: Array[Vector2i] = []
		for y in 6:
			for x in 8:
				var cell := Vector2i(x, y)
				if not excluded.has(cell): available.append(cell)
		var candidates: Array[Vector2i] = available.duplicate()
		for _index in 3:
			if available.is_empty(): break
			# Prefer space between graves, but keep three on a crowded legal board.
			if candidates.is_empty(): candidates.assign(available)
			var cell: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size()-1))
			result[cell] = GRAVE
			available.erase(cell)
			candidates = candidates.filter(func(other: Vector2i): return abs(other.x-cell.x)+abs(other.y-cell.y) > 1)
	else:
		for half in 2:
			var candidates: Array[Vector2i] = []
			for y in range(half*3, half*3+3):
				for x in 8: candidates.append(Vector2i(x, y))
			for index in 2:
				var cell: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size()-1))
				result[cell] = GRASS if chapter == 0 else SPRING if half == 1 and index == 1 else SAND
	return result

static func description(kind: String) -> String:
	match kind:
		GRASS: return "草地 · 闪避\n双方棋子站在格内时，有20%概率闪避近战或远程普攻；技能与持续伤害不受影响。"
		SAND: return "流沙 · 沙甲\n双方棋子站在格内时，攻速、移速降低20%，护甲、魔抗各增加15。离开即失效。"
		SPRING: return "泉水 · 回蓝\n我方动物站在格内时，每秒额外回复3法力。离开即失效。"
		GRAVE: return "墓碑 · 亡者苏醒\n全场随机3座，不可部署动物。30生命；开战6秒后，未摧毁的墓碑各生成1只普通僵尸并消失。"
	return ""
