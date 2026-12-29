extends RefCounted
## Compact, shared UI portraits. Combat sprites and full-size portraits stay independent.

const ANIMALS := "res://assets/ui/unit_portraits/animals.res"
const ENEMIES := "res://assets/ui/unit_portraits/enemies.res"
const EQUIPMENT := "res://assets/ui/unit_portraits/equipment.res"

static var _portraits: Dictionary = {}

static func warm_animals() -> void:
	if not _portraits.has(ANIMALS):
		preload("res://scenes/ui/transition_assets.gd").request(ANIMALS)

static func get_preview(id: String, enemy: bool) -> Texture2D:
	return _lookup(id, ENEMIES if enemy else ANIMALS)

static func get_equipment_preview(id: String) -> Texture2D:
	return _lookup(id, EQUIPMENT)

static func _lookup(id: String, path: String) -> Texture2D:
	if id.is_empty():
		return null
	if not _portraits.has(path):
		_portraits[path] = _load_atlas(path)
	return _portraits[path].get(id)

static func _load_atlas(path: String) -> Dictionary:
	var previews := {}
	if not ResourceLoader.exists(path):
		return previews
	var image := preload("res://scenes/ui/transition_assets.gd").take(path) as Image
	if image == null or image.is_empty():
		return previews
	var sheet := ImageTexture.create_from_image(image)
	var regions: Dictionary = image.get_meta("regions", {})
	for id: String in regions:
		var portrait := AtlasTexture.new()
		portrait.atlas = sheet
		portrait.region = regions[id]
		portrait.filter_clip = true
		previews[id] = portrait
	return previews
