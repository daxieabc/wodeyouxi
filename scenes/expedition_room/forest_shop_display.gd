extends RefCounted
## Stained wooden price plates and their lettering for the tavern stores.

const PIXELS := preload("res://scenes/ui/pixel_style.gd")
const STYLE := preload("res://scenes/expedition_room/forest_tavern_style.gd")
const ART := preload("res://scenes/expedition_room/tavern_enamel_art.gd")
const DISPLAY := "res://assets/art/tavern_pixel/display.png"
const SIGN_PARTS := [Rect2(48, 144, 928, 24), Rect2(48, 168, 928, 182), Rect2(48, 350, 928, 26)]
const RISER_PARTS := [Rect2(48, 634, 928, 87), Rect2(48, 721, 928, 46), Rect2(48, 767, 928, 82)]
const BACKREST := Rect2(148, 1034, 727, 485)
const QUALITY_STAINS := [Color("b5c098"), Color("a7bdc9"), Color("d7b980")]
const TITLE_INK := Color("392d26")
const PRICE_INK := Color("604738")
const MUTED_INK := Color("625849")
const HOVER_TINT := Color(1.07, 1.06, 1.04)
const CAPTION_INSET := 13.0
const COMPACT_INSET := 10.0
const DESCRIPTION_Y := 40.0
const DESCRIPTION_BOTTOM := 9.0
const DESCRIPTION_SPACING := 2

# Use one identifying effect on the narrow desert and graveyard boards.
# Basic stat-only items already have a single line in the catalog.
const SHORT_EFFECTS := {
	"dawn_bell": "开场全队护盾8%",
	"spring_flask": "每5秒自愈4%",
	"hunter_knife": "普攻吸血15%",
	"storm_clasp": "每4击连雷",
	"arcane_lens": "每秒法力+2",
	"thorn_shell": "反伤近6远3",
	"moon_ward": "低血免控3秒",
	"rally_banner": "全队攻击+8%",
	"herb_lantern": "每6秒治疗8%",
	"clearwater_pendant": "每8秒净化2人",
	"dawn_edge": "攻击+35%",
	"tempest_pinion": "闪跃攻速+35%",
	"archmage_crown": "法强+40",
	"bastion_heart": "每次减伤4点",
	"guardian_standard": "全队双抗+5",
	"life_blossom": "全队生命+12%",
	"eclipse_orb": "敌方魔抗-10%",
	"lionheart_seal": "全队攻速+8%",
}

static func short_effect(id: String, description: String) -> String:
	return GameLocale.text(SHORT_EFFECTS.get(id, description)).trim_suffix("。")

# Extend the shop's painted timber along the safe 16:9 composition on tall screens.
static func fit_beams(surround: Control, height: float) -> void:
	for edge in ["TopBeam", "BottomBeam"]:
		var beam := surround.get_node_or_null(edge) as TextureRect
		if height <= 0:
			if beam: beam.hide()
			continue
		if not beam:
			beam = _paint(surround, Rect2(), Rect2(100, 709, 824, 59))
			beam.name = edge
			beam.flip_v = edge == "TopBeam"
			beam.modulate = Color("988d87")
		beam.position.y = 0.0 if edge == "TopBeam" else surround.size.y - height
		beam.size = Vector2(surround.size.x, height)
		beam.show()


static var _stain_shader: Shader
static var _quality_finishes: Dictionary = {}

static func sign_bounds(slot: Vector2, summary: String, potion: bool, compact := false) -> Rect2:
	var wide := GameLocale.uses_wide_layout()
	var width := slot.x - 4.0
	if not compact: width = minf(width, 224.0 if wide else (194.0 if potion else 200.0))
	var height := 66.0 if compact else (64.0 if potion else 84.0)
	if not summary.is_empty():
		var pixels := 12 if wide else 16
		var font: Font = STYLE.TYPE.NATIVE_COMPACT_FONT if pixels == 12 else PIXELS.FONT
		var inset := COMPACT_INSET if compact else CAPTION_INSET
		var paragraph := TextParagraph.new()
		paragraph.width = width - 2.0 * inset
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.add_string(summary, font, pixels)
		var body_height := 0.0
		for line in paragraph.get_line_count():
			body_height += maxf(paragraph.get_line_size(line).y, font.get_height(pixels))
		body_height += maxi(0, paragraph.get_line_count() - 1) * DESCRIPTION_SPACING
		height = maxf(height, ceilf(_description_top(compact) + body_height + DESCRIPTION_BOTTOM))
	return Rect2(floorf((slot.x - width) * 0.5), slot.y - 3.0 - height, width, height)

static func nameplate(parent: Control, bounds: Rect2, tier: int) -> Control:
	var sign := _sliced_wood(parent, bounds, SIGN_PARTS, Vector2(6, 5))
	sign.name = "OfferSign"
	var finish := _quality_finish(tier)
	for index in SIGN_PARTS.size():
		var paint: TextureRect = sign.get_child(index)
		paint.self_modulate = Color("e8e9e4")
		# The shallow foot keeps its original dark wood. The dye covers the face and bevel.
		if index < 2: paint.material = finish
	return sign

static func offer_text(sign: Control, product_name: String, amount: int, summary: String, potion: bool, disabled: bool, compact := false) -> void:
	var prefix := "Potion" if potion else "Equipment"
	var width := sign.size.x
	var inset := COMPACT_INSET if compact else CAPTION_INSET
	var wrap_title := compact and GameLocale.uses_wide_layout()
	var minimum_title_size := 12 if GameLocale.uses_wide_layout() else 20
	var title_bounds := Rect2(inset, 5, width - 61, 36 if wrap_title else 28)
	var title := STYLE.caption(sign, product_name, title_bounds, 12 if wrap_title else 20, TITLE_INK, minimum_title_size)
	title.name = prefix + "Name"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if wrap_title:
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_constant_override("line_spacing", 1)
	if disabled:
		var chip := Panel.new()
		chip.name = "UnavailablePrice"
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.position = Vector2(width - 52, 6)
		chip.size = Vector2(44, 24)
		chip.add_theme_stylebox_override("panel", PIXELS.surface(Color("6c3f32"), Color("482d26")))
		sign.add_child(chip)
	var price_ink := Color("ffecce") if disabled else PRICE_INK
	var price := STYLE.caption(sign, str(amount), Rect2(width - 59, 7, 30, 22), 16, price_ink)
	price.name = prefix + "Price"
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.accessibility_name = GameLocale.format("%d 金币", amount)
	var coin := TextureRect.new()
	coin.name = "OfferCoin"
	coin.texture = PIXELS.icon("lock", Color("ffdab0"), 1) if disabled else ART.prop("coin")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign.add_child(coin)
	coin.position = Vector2(width - 26, 12)
	coin.size = Vector2(12, 12)
	var body_top := _description_top(compact)
	var body_rect := Rect2(inset, body_top, width - 2.0 * inset, sign.size.y - body_top - DESCRIPTION_BOTTOM)
	var effect := STYLE.caption(sign, summary, body_rect, 12 if GameLocale.uses_wide_layout() else 16, STYLE.PARCHMENT_INK)
	effect.name = prefix + "Effect"
	effect.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	effect.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	effect.add_theme_constant_override("line_spacing", DESCRIPTION_SPACING)

static func _description_top(compact: bool) -> float:
	if not compact: return DESCRIPTION_Y
	return 42.0 if GameLocale.uses_wide_layout() else 35.0

static func platform(parent: Control, sign: Rect2, shelf_y: float, width: float, tint := Color("a49487")) -> float:
	var top := sign.position.y - 33.0
	var bounds := Rect2(floorf(sign.get_center().x - width * 0.5), top, width, shelf_y - top)
	var stand := _sliced_wood(parent, bounds, RISER_PARTS, Vector2(24, 12))
	stand.name = "DisplayPlatform"
	stand.modulate = tint
	return top + 24.0

static func backrest(parent: Control, bounds: Rect2) -> void:
	var support := _paint(parent, bounds, BACKREST)
	support.name = "EquipmentBackrest"
	support.modulate = Color("b9ac9c")

static func _sliced_wood(parent: Control, bounds: Rect2, parts: Array, caps: Vector2) -> Control:
	# Keep the bevel and feet small when the translated description needs a taller face.
	var object := Control.new()
	object.position = bounds.position
	object.size = bounds.size
	object.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(object)
	var heights := [caps.x, bounds.size.y - caps.x - caps.y, caps.y]
	var y := 0.0
	for index in parts.size():
		var height: float = heights[index]
		_paint(object, Rect2(0, y, bounds.size.x, height), parts[index])
		y += height
	return object

static func _paint(parent: Control, bounds: Rect2, region: Rect2) -> TextureRect:
	var paint := TextureRect.new()
	paint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paint.stretch_mode = TextureRect.STRETCH_SCALE
	paint.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	paint.texture = PIXELS.atlas(DISPLAY, region)
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(paint)
	paint.position = bounds.position
	paint.size = bounds.size
	return paint

static func _quality_finish(tier: int) -> ShaderMaterial:
	tier = clampi(tier, 0, QUALITY_STAINS.size() - 1)
	if _quality_finishes.has(tier): return _quality_finishes[tier]
	if _stain_shader == null:
		_stain_shader = Shader.new()
		_stain_shader.code = """
shader_type canvas_item;
uniform vec4 stain : source_color;
void fragment() {
	vec3 reference = vec3(0.702, 0.609, 0.460);
	vec3 luminance = vec3(0.299, 0.587, 0.114);
	vec3 wood = COLOR.rgb;
	float shade = dot(wood, luminance);
	float ref_shade = dot(reference, luminance);
	vec3 fibers = (wood - reference) - vec3(shade - ref_shade);
	vec3 stained = stain.rgb * (shade / ref_shade) + 0.18 * fibers;
	COLOR.rgb = mix(wood, clamp(stained, vec3(0.0), vec3(1.0)), 0.94);
}
"""
	var finish := ShaderMaterial.new()
	finish.shader = _stain_shader
	finish.set_shader_parameter("stain", QUALITY_STAINS[tier])
	_quality_finishes[tier] = finish
	return finish
