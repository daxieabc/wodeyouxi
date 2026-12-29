extends RefCounted
## Shared sidebar geometry and chapter-specific paper finishes.

const FRAME := preload("res://assets/ui/battle_stone/forest_leaf_sidebar.png")
const STONE := preload("res://scenes/arena/battle_stone_style.gd")
const DESERT := preload("res://scenes/arena/desert_battle_art.gd")
const GRAVEYARD := preload("res://scenes/arena/graveyard_battle_art.gd")
const WIDTH := 220.0
const INSET := 13.0
const TITLE_INSET := INSET + 5.0
const TITLE_RIGHT_INSET := 40.0
const HEADER_TOP := 14.0
const HEADER_BOTTOM := 46.0
const TITLE_CENTER_Y := (HEADER_TOP + HEADER_BOTTOM) * 0.5
const BODY_TOP := HEADER_BOTTOM + 6.0
const PAPER := Color("d9debd")
const HEADER_PAPER := Color("e5e9ca")
const BADGE_SURFACE := Color("e5ebca")
const INK := Color("344330")
const MUTED := Color("536647")
const EDGE := Color("a1ab83")
const TRACK := Color("bbc99b")
const ACCENT := Color("698149")
const SOURCE := Rect2(58, 20, 1014, 1349)
const SOURCE_MARGINS := Vector4(62, 126, 58, 76)
const FRAME_TOP_PADDING := 38.0
const COLORS := {
	"paper": PAPER, "ink": INK, "muted": MUTED, "edge": EDGE,
	"track": TRACK, "accent": ACCENT, "badge": BADGE_SURFACE,
}

static func colors(chapter: int) -> Dictionary:
	match chapter:
		1: return DESERT.SIDEBAR
		2: return GRAVEYARD.SIDEBAR
		_: return COLORS

static func draw_panel(canvas: Control, chapter := 0, align_top := false) -> void:
	if chapter == 1:
		DESERT.draw_sidebar(canvas, HEADER_BOTTOM)
		return
	if chapter == 2:
		GRAVEYARD.draw_panel(canvas, HEADER_BOTTOM, true)
		return
	var size := canvas.size
	var inset := Rect2(Vector2(4, 9), size - Vector2(8, 13))
	canvas.draw_rect(Rect2(inset.position + Vector2(7, 0), inset.size - Vector2(14, 0)), PAPER)
	canvas.draw_rect(Rect2(inset.position + Vector2(0, 7), inset.size - Vector2(0, 14)), PAPER)
	canvas.draw_rect(inset.grow(-3), PAPER)
	var ratio := size.x / SOURCE.size.x
	var margin := SOURCE_MARGINS
	var sx := [SOURCE.position.x, SOURCE.position.x + margin.x, SOURCE.end.x - margin.z, SOURCE.end.x]
	var sy := [SOURCE.position.y, SOURCE.position.y + margin.y, SOURCE.end.y - margin.w, SOURCE.end.y]
	var dx := [0.0, roundf(margin.x * ratio), size.x - roundf(margin.z * ratio), size.x]
	# Use the solid frame as the top edge, with the corner leaf projecting above it.
	var top_padding := roundf(FRAME_TOP_PADDING * ratio) if align_top else 0.0
	var dy := [-top_padding, roundf(margin.y * ratio) - top_padding, size.y - roundf(margin.w * ratio), size.y]
	for y in 3:
		for x in 3:
			if x == 1 and y == 1:
				continue
			var source := Rect2(sx[x], sy[y], sx[x + 1] - sx[x], sy[y + 1] - sy[y])
			var target := Rect2(dx[x], dy[y], dx[x + 1] - dx[x], dy[y + 1] - dy[y])
			canvas.draw_texture_rect_region(FRAME, target, source)
	# The writing surface passes under the right corner, clear of the leaf.
	var paper_right := size.x - INSET
	var leaf_left := size.x - TITLE_RIGHT_INSET
	var leaf_bottom: float = dy[1]
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(INSET, HEADER_TOP + 3), Vector2(INSET + 3, HEADER_TOP),
		Vector2(leaf_left, HEADER_TOP), Vector2(leaf_left, leaf_bottom - 2),
		Vector2(leaf_left + 4, leaf_bottom + 1), Vector2(paper_right, leaf_bottom + 1),
		Vector2(paper_right, HEADER_BOTTOM), Vector2(INSET, HEADER_BOTTOM),
	]), HEADER_PAPER)
	canvas.draw_rect(Rect2(INSET, HEADER_BOTTOM - 1, paper_right - INSET, 1), EDGE)


static func style_scrollbar(scroll: ScrollContainer, chapter := 0) -> void:
	var paints := colors(chapter)
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var thumb := STONE.face(paints.edge if state == "grabber" else paints.accent, paints.muted)
		thumb.set_content_margin_all(2)
		bar.add_theme_stylebox_override(state, thumb)
