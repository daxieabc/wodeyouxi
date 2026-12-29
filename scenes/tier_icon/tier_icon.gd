class_name TierIcon
extends Control

const GAME_STATE := preload("res://data/game_state/game_state.tres")
const SILVER := Color("dcecf0")
const GOLD := Color("f4d17b")
const STAR_SPACING := 12.0
const STAR_OUTLINE := Color("51453a")
# Each tier uses the same hand-drawn outline and upper-left light.
const STAR_PIXELS := [
	".....#.....",
	"....#h#....",
	"....#h#....",
	".###hhh###.",
	"#hhmmmmmmm#",
	".#hhmmmmm#.",
	"..#hmmmm#..",
	"..#mmmss#..",
	"..#ms#ss#..",
	".#ms#.#ss#.",
	".#.......#.",
]
# Draw a shorter star in the narrow margin over tall pieces. Downsampling
# the regular glyph with nearest filtering loses its outline and points.
const SHORT_STAR_PIXELS := [
	"....#....",
	"...#h#...",
	"###hhh###",
	".#hmmms#.",
	"..#mms#..",
	"..#m#s#..",
	".##...##.",
]
const PALETTES := [
	[Color("e3aa8b"), Color("b46e50"), Color("87513f")],
	[Color("eef2ec"), Color("b9c9c7"), Color("7f9294")],
	[Color("ffefb2"), Color("ebc75f"), Color("b38b3d")],
]

static var _glyphs: Array[ImageTexture] = []
static var _short_glyphs: Array[ImageTexture] = []
var compact := false:
	set(value):
		if compact == value: return
		compact = value
		queue_redraw()
@export var stats: UnitStats : set = _set_stats
var _promotion_progress := 1.0
var _display_enabled := true


func _ready() -> void:
	GAME_STATE.changed.connect(_update_visibility)
	_update_visibility()


func _set_stats(value: UnitStats) -> void:
	if stats == value:
		return
	if stats and stats.changed.is_connected(_on_stats_changed):
		stats.changed.disconnect(_on_stats_changed)
	stats = value
	_promotion_progress = 1.0
	
	if stats == null:
		hide()
		return
	
	stats.changed.connect(_on_stats_changed)
	_on_stats_changed()


func _on_stats_changed() -> void:
	size = Vector2(15.0 + (stats.tier - 1) * STAR_SPACING, 14.0)
	queue_redraw()
	_update_visibility()


func disable_display() -> void:
	_display_enabled = false
	hide()


func _update_visibility() -> void:
	visible = _display_enabled and stats != null and stats.team == UnitStats.Team.PLAYER and not stats.is_boss and not GAME_STATE.is_battling()


func uses_promotion_style() -> bool:
	return stats != null and stats.team == UnitStats.Team.PLAYER and stats.tier >= 2 and stats.get_unit_id() == "orange_cat"


func set_promotion_progress(value: float) -> void:
	_promotion_progress = value
	queue_redraw()


func _draw() -> void:
	if not stats: return
	var glyph := _glyph_for_tier(stats.tier, compact)
	var three_stars := stats.tier == 3
	for index in stats.tier:
		var middle := three_stars and index == 1
		var start := 0.49
		if three_stars:
			start = [0.27, 0.61, 0.39][index]
		var step := smoothstep(start, start + 0.30, _promotion_progress)
		if step <= 0.0: continue
		var at := Vector2(2.0 + index * STAR_SPACING, (0.0 if middle else 2.0) - (1.0 - step) * 6.0)
		if compact: at = Vector2(3.0 + index * STAR_SPACING, -(1.0 - step) * 6.0)
		draw_texture(glyph, at.round(), Color(Color.WHITE, step))


static func _glyph_for_tier(tier: int, short := false) -> ImageTexture:
	var glyphs := _short_glyphs if short else _glyphs
	if glyphs.is_empty():
		var pattern := SHORT_STAR_PIXELS if short else STAR_PIXELS
		for palette: Array in PALETTES:
			var image := Image.create_empty(pattern[0].length(), pattern.size(), false, Image.FORMAT_RGBA8)
			var colors := {"#": STAR_OUTLINE, "h": palette[0], "m": palette[1], "s": palette[2]}
			for y in pattern.size():
				var row: String = pattern[y]
				for x in row.length():
					if row[x] != ".":
						image.set_pixel(x, y, colors[row[x]])
			glyphs.append(ImageTexture.create_from_image(image))
	return glyphs[tier - 1]
