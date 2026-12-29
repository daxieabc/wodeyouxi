extends RefCounted
const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const SPECIAL := {
	"event_harvest_acorn": {"name":"丰收橡果吊坠", "description":"佩戴者上阵时，正式战斗胜利额外获得1金币。同名效果每战至多一次。"}
}

static func create(id: String) -> Item:
	if not SPECIAL.has(id): return GEAR.create(id)
	var item := GEAR.create("ember_stone")
	item.id = id
	item.name = SPECIAL[id].name
	item.description = SPECIAL[id].description
	item.modifiers.clear()
	item.effect_data.clear()
	return item
