extends RefCounted
## Matte sage, cool shadows, and flax from the Pixel Gouache Storybook palette.

const PROFILE_STYLE = preload("res://scenes/main/profile_journal_style.gd")
const TYPOGRAPHY = preload("res://scenes/ui/pixel_typography.gd")
const BODY_SIZE := TYPOGRAPHY.PROPORTIONAL_BODY_SIZE
const TITLE_SIZE := TYPOGRAPHY.PROPORTIONAL_TITLE_SIZE
const INK := Color("2d4439")
const BODY := Color("38483e")
const MUTED := Color("536458")
const RULE := Color("aebbab")
const LIGHT := Color("f4f1e6")
const PAPER := Color("e9e9dc")
const SAGE := Color("d2ddcf")
const SAGE_SHADE := Color("aab9aa")
const TILE := Color("e0e7dc")
const LINEN := Color("dfd1b9")
const OCHRE := Color("cfa37c")
const WARM_LIGHT := Color("e5b994")
const WARM_INK := Color("684b36")
const FOREST := Color("476858")
const FOREST_SHADE := Color("335349")
const LOCKED := Color("e1e5db")
const LOCKED_SHADE := Color("c3ccbf")
const LOCKED_INK := Color("58675e")
const FOCUS := Color("426b60")

const DAY := {
	"ink": INK, "body": BODY, "muted": Color("495c51"), "warm": WARM_INK,
	"rule": Color("506b585c"), "focus": FOCUS,
	"tile": TILE, "paper": Color("e7e1d2"), "edge": SAGE_SHADE,
	"primary": FOREST, "primary_edge": FOREST_SHADE,
	"locked": LOCKED, "locked_edge": LOCKED_SHADE, "locked_ink": LOCKED_INK,
}

static var _papers: Dictionary = {}
static var _font: FontVariation

static func font() -> FontVariation:
	if not _font:
		_font = FontVariation.new()
		_font.base_font = load(TYPOGRAPHY.PROPORTIONAL_FONT_PATH)
		_font.spacing_top = -2
		_font.spacing_bottom = -3
	return _font

static func theme() -> Theme:
	var result := PROFILE_STYLE.theme()
	result.set_stylebox("panel", "AcceptDialog", paper(PAPER, SAGE_SHADE))
	result.set_stylebox("panel", "TooltipPanel", paper(PAPER, SAGE_SHADE))
	for theme_type in ["Button", "Label", "TooltipLabel"]:
		result.set_color("font_color", theme_type, INK)
	result.set_font("font", "TooltipLabel", font())
	result.set_font_size("font_size", "TooltipLabel", BODY_SIZE)
	return result

static func scene_palette(wash: Color, dark: bool) -> Dictionary:
	if not dark:
		return DAY

	var shadow := Color(wash, 1.0)
	var tile := shadow.lerp(Color("a7b8af"), 0.16)
	var primary := shadow.lerp(Color("82ac95"), 0.42)
	return {
		"ink": LIGHT, "body": Color("e7e9df"), "muted": Color("cbd5cb"), "warm": Color("ebcfab"),
		"rule": Color("cfddd454"), "focus": Color("e4c998"),
		"tile": tile, "paper": shadow.lerp(LINEN, 0.13), "edge": shadow,
		"primary": primary, "primary_edge": primary.darkened(0.16),
		"locked": shadow.lerp(tile, 0.32), "locked_edge": shadow, "locked_ink": Color("b2c0b7"),
	}

static func paper(fill: Color, shade: Color) -> StyleBoxTexture:
	var key := "%s/%s" % [fill, shade]
	if _papers.has(key):
		return _papers[key]

	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(2, 0, 12, 16), fill)
	image.fill_rect(Rect2i(0, 2, 16, 12), fill)
	image.fill_rect(Rect2i(2, 0, 12, 1), fill.lerp(LIGHT, 0.22))
	image.fill_rect(Rect2i(0, 3, 1, 10), fill.lerp(shade, 0.45))
	image.fill_rect(Rect2i(15, 3, 1, 10), fill.lerp(shade, 0.55))
	image.fill_rect(Rect2i(2, 14, 12, 2), shade)

	var style := StyleBoxTexture.new()
	style.texture = ImageTexture.create_from_image(image)
	style.set_texture_margin_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	_papers[key] = style
	return style
