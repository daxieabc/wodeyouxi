extends RefCounted
## Animal characteristic + actual skill effect, transparent pixel atlas.
const MANIFEST := "res://assets/art/skill_icons/manifest.json"
static var _cells: Dictionary = {}
static var _textures: Dictionary = {}

static func for_animal(id: String) -> Texture2D:
	if _textures.has(id): return _textures[id]
	if _cells.is_empty():
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		for sheet: Dictionary in manifest.atlases:
			for cell: Dictionary in sheet.animals:
				_cells[cell.id] = {"file": sheet.file, "region": cell.region}
	if not _cells.has(id): return preload("res://assets/ui/compact/damage.svg")
	var cell: Dictionary = _cells[id]
	var path := "res://assets/art/skill_icons/" + str(cell.file)
	if not ResourceLoader.exists(path): return preload("res://assets/ui/compact/damage.svg")
	var texture := AtlasTexture.new()
	texture.atlas = load(path)
	var region: Array = cell.region
	texture.region = Rect2(region[0],region[1],region[2],region[3])
	texture.filter_clip = true
	_textures[id] = texture
	return texture
