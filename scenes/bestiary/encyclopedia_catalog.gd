extends RefCounted
## One category registry for animals, enemies and all equipment.
const UNITS = preload("res://data/roster/animal_catalog.gd")
const EQUIPMENT = preload("res://custom_nodes/equipment_catalog.gd")
const SECTIONS := {
	"animals": {"title":"动物伙伴", "tab":"AnimalTab", "noun":"动物", "search":"搜索名称 / 族群 / 进化"},
	"enemies": {"title":"敌人与首领", "tab":"EnemyTab", "noun":"敌人", "search":"搜索敌人名称 / 类型"},
	"equipment": {"title":"装备", "tab":"EquipmentTab", "noun":"装备", "search":"搜索装备 / 属性 / 效果"},
}
const ROLES := {"physical":"攻击", "defense":"防御", "support":"辅助"}

static func entries(category: String) -> Array[Dictionary]:
	if category == "relics": category = "equipment"
	if category == "animals": return UNITS.get_animals()
	if category == "enemies": return UNITS.get_enemies()
	var result: Array[Dictionary] = []
	if category == "equipment":
		for id: String in EQUIPMENT.CATALOG:
			var definition: Dictionary = EQUIPMENT.CATALOG[id]
			var item: Item = EQUIPMENT.create(id, true)
			# Keep the shared sheets alive while enumerating their regions.
			result.append({"id":id, "name":definition.name, "category":category,
				"grade":definition.grade, "price":definition.price, "icon":item.sprite_texture,
				"description":item.description, "scope": "global" if item.is_global() else "unit",
				"tags":[EQUIPMENT.GRADE_NAMES[definition.grade], ROLES[definition.category], "全队效果" if item.is_global() else "单体效果"]})
	return result
