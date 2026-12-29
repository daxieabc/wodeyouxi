extends RefCounted
## Shared native pixel UI. Keeps existing control sizes and gameplay unchanged.
const KEYS := ["forest", "desert", "graveyard"]
const ACCENTS := [Color("a5ad91"), Color("c6a77d"), Color("a4aabc")]
const BASE_FONT := preload("res://assets/font/unifont/unifont-18.0.01.otf")
const FONT := preload("res://assets/font/game_font.tres")
const FONT_GRID := 16
static var _cache: Dictionary = {}

static func font(_weight := 550.0) -> Font:
	if not _cache.has("font"):
		var result := FontVariation.new()
		result.base_font = FONT
		_cache["font"] = result
	return _cache["font"]

static func font_at(_font_size: int) -> Font:
	return font()

static func native_font_size(requested: int) -> int:
	# A full 16px CJK grid keeps complex Chinese strokes readable at body size.
	# Use whole pixels at 16/32/48px, never shrink dense copy below its native grid.
	return maxi(FONT_GRID, roundi(float(requested) / FONT_GRID) * FONT_GRID)

static func smaller_font_size(current: int) -> int:
	# Fitting must always step down; rounding current - 1 could round back up.
	return maxi(FONT_GRID, (ceili(float(current) / FONT_GRID) - 1) * FONT_GRID)

static func is_pixel_font(face: Font) -> bool:
	if face == FONT or face == BASE_FONT: return true
	if face is FontVariation: return is_pixel_font(face.base_font)
	return false

static func atlas(path: String, region := Rect2()) -> AtlasTexture:
	var key := path + str(region)
	if not _cache.has(key):
		var result := AtlasTexture.new()
		result.atlas = load(path)
		result.region = region if region.has_area() else Rect2(Vector2.ZERO,result.atlas.get_size())
		result.filter_clip = true
		_cache[key] = result
	return _cache[key]

static func frame(chapter := 0) -> Texture2D:
	return texture(chapter,Vector2(512,512))

static func texture(chapter: int, dimensions := Vector2(512,256), kind := "panel") -> AtlasTexture:
	chapter = clampi(chapter,0,2)
	if kind == "book": return atlas("res://assets/ui/profiles/open_journal.png")
	if kind == "ticket": return atlas("res://assets/ui/expedition_ticket/permit.png")
	if kind == "crest": return atlas("res://assets/ui/main_menu/trail_signs.png",Rect2(570,607,392,283))
	var fill := Color("e9e2d2")
	if kind == "primary": fill = Color("d6bb85")
	elif kind == "delete": fill = Color("c7a299")
	elif kind == "dark": fill = [Color("717e75"),Color("927d69"),Color("757e94")][chapter]
	elif kind == "stone": fill = ACCENTS[chapter].lightened(.12)
	elif kind == "ally": fill = [Color("eee7cd"),Color("efdfc7"),Color("dce5e3")][chapter]
	elif kind == "enemy": fill = [Color("bfc9c7"),Color("c0b9ab"),Color("a9b5c8")][chapter]
	elif kind in ["header","rail"]: fill = ACCENTS[chapter].lightened(.42)
	var size := Vector2i(maxi(16,roundi(dimensions.x)),maxi(16,roundi(dimensions.y)))
	var key := "panel/%s/%s/%s" % [chapter,size,kind]
	if not _cache.has(key):
		var image := _panel(size,fill,fill.darkened(.25))
		var result := AtlasTexture.new()
		result.atlas = ImageTexture.create_from_image(image)
		result.region = Rect2(Vector2.ZERO,Vector2(size))
		result.filter_clip = true
		_cache[key] = result
	return _cache[key]

static func _panel(size: Vector2i, fill: Color, edge: Color) -> Image:
	var image := Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(4,0,size.x-8,size.y),edge)
	image.fill_rect(Rect2i(0,4,size.x,size.y-8),edge)
	image.fill_rect(Rect2i(4,2,size.x-8,size.y-4),fill)
	image.fill_rect(Rect2i(2,4,size.x-4,size.y-8),fill)
	image.fill_rect(Rect2i(4,2,size.x-8,2),fill.lightened(.15))
	image.fill_rect(Rect2i(4,size.y-4,size.x-8,2),fill.darkened(.12))
	return image

static func fill_chamfer(image: Image, bounds: Rect2i, cut: int, color: Color) -> void:
	for row in bounds.size.y:
		var inset := maxi(0, cut - mini(row, bounds.size.y - 1 - row))
		image.fill_rect(Rect2i(bounds.position + Vector2i(inset, row), Vector2i(bounds.size.x - inset * 2, 1)), color)

static func surface(fill := Color("eee8da"), edge := Color("aaa691"), _radius := 8) -> StyleBoxTexture:
	var key := "surface/%s/%s" % [fill,edge]
	if not _cache.has(key):
		var box := StyleBoxTexture.new()
		box.texture = ImageTexture.create_from_image(_panel(Vector2i(32,32),fill,edge))
		box.set_texture_margin_all(8)
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		_cache[key] = box
	return _cache[key]

static func icon(kind: String, tint := Color("626c61"), pixels := 2) -> Texture2D:
	var keep_palette := kind in ["battle","training","campfire","tavern","boss","event","elite"]
	var key := "icon/%s/%s/%d" % [kind,Color.WHITE if keep_palette else tint,pixels]
	if _cache.has(key): return _cache[key]
	var path := "res://assets/ui/pixel/%s.svg" % kind
	if keep_palette:
		path = "res://assets/environments/scenes/icons/%s.svg" % kind
	elif kind in ["sword","heart","relic"]:
		path = {"sword":"res://assets/ui/compact/attack.svg","heart":"res://assets/ui/compact/health.svg","relic":"res://assets/ui/compact/specialty.svg"}[kind]
	if not ResourceLoader.exists(path): path = "res://assets/ui/pixel/paw.svg"
	var image := (load(path) as Texture2D).get_image()
	image.resize(11*pixels,11*pixels,Image.INTERPOLATE_NEAREST)
	if not keep_palette:
		for y in image.get_height():
			for x in image.get_width():
				var color := image.get_pixel(x,y)
				if color.a > 0.0: image.set_pixel(x,y,Color(tint,color.a))
	_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]
