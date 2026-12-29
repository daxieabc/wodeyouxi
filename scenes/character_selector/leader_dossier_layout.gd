extends RefCounted
## Native controls over the leader illustration, authored at 1280 x 720.

const STYLE = preload("res://scenes/character_selector/leader_dossier_style.gd")
const PIXELS = preload("res://scenes/ui/pixel_style.gd")
const TYPOGRAPHY = preload("res://scenes/ui/pixel_typography.gd")
const ACTIVE_SKILL = preload("res://custom_nodes/leader_active_skill.gd")
const MORALE = preload("res://scenes/ui/morale_display.gd")
const INK := STYLE.INK
const TEXT := STYLE.BODY
const MUTED := STYLE.MUTED
const RULE := STYLE.RULE
const LIGHT := STYLE.LIGHT
const WARM_INK := STYLE.WARM_INK
const CONTENT_LEFT := 738.0
const CONTENT_WIDTH := 490.0
const CONTENT_TOP := 24.0
const CONTENT_BOTTOM := 679.0
const COLUMN_GAP := 10.0
const PORTRAIT_WIDTH := 115.0
const PORTRAIT_HEIGHT := 104.0
const PORTRAIT_INSET := 10.0
const FOOTER_GAP := 22.0
const ACTION_HEIGHT := 44.0
const PASSIVE_TEXT_TOP := 30.0
const SKILL_TEXT_TOP := 44.0
const SKILL_CARD_MIN_HEIGHT := 103.0
const RULES_TOP := 87.0
const STORY_WIDTH := 608.0
const STORY_INSET := 36.0
const STORY_RIGHT_INSET := 14.0
const STORY_FEATHER := Vector2(76, 46)

const LEADERS := {
	"warrior": {
		"accent": Color("854e3c"), "tone": Color("ece5d8"), "symbol": 0,
		"portrait_top": 14, "wash": Color("d4dfdcce"), "dark": false,
		"story_wash": Color("e8dac2c8"),
	},
	"ranger": {
		"accent": Color("c1d3ac"), "symbol": 1,
		"portrait_top": 0, "wash": Color("28342997"), "dark": true,
		"story_wash": Color("34382bca"),
	},
	"wizard": {
		"accent": Color("b7d6e8"), "symbol": 2,
		"portrait_top": 12, "wash": Color("1b304bbf"), "dark": true,
		"story_wash": Color("182d49c7"),
	},
	"priest": {
		"accent": Color("e8d3aa"), "symbol": 3,
		"portrait_top": 0, "wash": Color("42382d9b"), "dark": true,
		"story_wash": Color("ead9bdc7"),
		"selection_portrait": preload("res://assets/leaders/portraits_v44/priest_diagonal_stripe.png"),
	},
}

static var _strong_font: FontVariation
static var _story_falloff: Texture2D
static var _bonus_number := RegEx.create_from_string("[+＋]?\\d+(?:\\.\\d+)?%?")

static func build(host: Control) -> void:
	build_scene_shade(host)
	build_story(host)
	var column := section(host, "LeaderDetails", CONTENT_BOTTOM - CONTENT_TOP)
	column.position = Vector2(CONTENT_LEFT, CONTENT_TOP)
	host.details_column = column
	build_identity(host, column)
	build_passive(host, column)
	build_active(host, column)
	build_difficulty(host, column)
	build_portraits(host, column)
	build_actions(host, column)
	host._update_difficulty_labels()

static func build_identity(host: Control, column: Control) -> void:
	var identity := section(column, "IdentitySection", 43.0)
	host.selection_label = label(identity, "LeaderName", "", Rect2(0, 0, 146, 37), STYLE.TITLE_SIZE)
	color_bar(identity, "IdentityRule", Rect2(80, 7, 1, 24), RULE)
	host.profession_label = label(identity, "Profession", "", Rect2(94, 5, 188, 28), STYLE.BODY_SIZE, INK, true)
	panel(identity, "GoldStamp", Rect2(302, 3, 188, 40), STYLE.LINEN.lerp(STYLE.PAPER, 0.52), Color("c7c5b3"))
	art(identity, "CoinIcon", symbol(5), Rect2(312, 11, 24, 24))
	label(identity, "StartGoldCaption", "起始金币", Rect2(338, 10, 105, 26), STYLE.BODY_SIZE, WARM_INK)
	host.gold_label = label(identity, "LeaderGold", "", Rect2(447, 4, 32, 37), STYLE.TITLE_SIZE, WARM_INK)
	host.gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

static func build_portraits(host: Control, column: Control) -> void:
	var portraits := section(column, "PortraitSection", PORTRAIT_INSET + PORTRAIT_HEIGHT)
	portraits.position.y = column.size.y - ACTION_HEIGHT - FOOTER_GAP - portraits.size.y
	color_bar(portraits, "PortraitRule", Rect2(0, 0, CONTENT_WIDTH, 1), RULE)
	var group := ButtonGroup.new()
	for index in host.CHARACTERS.size():
		host._build_card(portraits, index, group)
	for index in host.cards.size():
		var card: Button = host.cards[index]
		if index > 0:
			card.focus_neighbor_left = card.get_path_to(host.cards[index - 1])
		if index < host.cards.size() - 1:
			card.focus_neighbor_right = card.get_path_to(host.cards[index + 1])

static func build_actions(host: Control, column: Control) -> void:
	var actions := section(column, "ActionSection", ACTION_HEIGHT)
	actions.position.y = column.size.y - actions.size.y
	var button_width := (CONTENT_WIDTH - COLUMN_GAP) / 2.0
	host.back_button = action(actions, "BackButton", "返回主菜单",
		Rect2(0, 0, button_width, ACTION_HEIGHT), host._back)
	host.start_button = action(actions, "StartButton", "组建动物招募池",
		Rect2(button_width + COLUMN_GAP, 0, button_width, ACTION_HEIGHT),
		host._on_start_button_pressed)
	host.back_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.start_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.start_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT

static func section(parent: Control, node_name: String, height: float) -> Control:
	var group := Control.new()
	group.name = node_name
	group.size = Vector2(CONTENT_WIDTH, height)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(group)
	return group

static func build_story(host: Control) -> void:
	var story := Control.new()
	story.name = "LeaderStoryPanel"
	story.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story.position = Vector2(32, 615)
	story.size = Vector2(STORY_WIDTH, 64)
	host.add_child(story)
	host.story_panel = story
	var shade := art(story, "StoryShade", story_falloff_texture(), Rect2(-STORY_FEATHER, story.size + STORY_FEATHER * 2.0))
	shade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	color_bar(story, "StoryMarginLine", Rect2(16, 3, 3, 11), RULE)
	var width := STORY_WIDTH - STORY_INSET - STORY_RIGHT_INSET
	var face := FontVariation.new()
	face.base_font = load(TYPOGRAPHY.PROPORTIONAL_FONT_PATH)
	face.spacing_glyph = 1
	host.description_label = label(story, "LeaderStory", "", Rect2(STORY_INSET, 0, width, 56), STYLE.BODY_SIZE, TEXT, false, true)
	host.description_label.add_theme_font_override("font", face)
	host.description_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	host.description_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host.description_label.add_theme_constant_override("line_spacing", 5)
	host.unlock_label = label(story, "HeroUnlockRequirement", "", Rect2(STORY_INSET, 64, width, 20), 16, WARM_INK, false, true)
	host.unlock_label.add_theme_font_override("font", PIXELS.font())
	host.unlock_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host.unlock_label.hide()

static func story_falloff_texture() -> Texture2D:
	if _story_falloff:
		return _story_falloff

	const WIDTH := 128
	const HEIGHT := 64
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	for y in HEIGHT:
		var v := float(y) / (HEIGHT - 1)
		var vertical := smoothstep(0.0, 0.24, v) * (1.0 - smoothstep(0.82, 1.0, v))
		for x in WIDTH:
			var u := float(x) / (WIDTH - 1)
			var horizontal := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.88, 1.0, u))
			image.set_pixel(x, y, Color(Color.WHITE, horizontal * vertical))
	_story_falloff = ImageTexture.create_from_image(image)
	return _story_falloff

static func fit_story(host: Control) -> void:
	var body: Label = host.description_label
	var unlock: Label = host.unlock_label
	var description := GameLocale.text(host.current_character.backstory)
	if GameLocale.uses_wide_layout():
		description = description.replace(". ", ".\n")
	else:
		var sentence_end := description.find("。") + 1
		var last_comma := description.rfind("，") + 1
		if sentence_end > 0 and sentence_end < description.length():
			if last_comma > sentence_end:
				description = description.insert(last_comma, "\n")
			description = description.insert(sentence_end, "\n")
	body.text = description
	body.size.y = wrapped_height(body)
	host.story_panel.get_node("StoryMarginLine").size.y = body.size.y - 5.0
	var bottom := body.position.y + body.size.y
	if unlock.visible:
		unlock.position.y = bottom + 8.0
		unlock.size.y = wrapped_height(unlock)
		bottom = unlock.position.y + unlock.size.y
	host.story_panel.size.y = bottom + 8.0
	host.story_panel.position.y = host.details_column.get_rect().end.y - host.story_panel.size.y
	var shade := host.story_panel.get_node("StoryShade") as TextureRect
	# Keep the wash just behind the actual lines, including long translations.
	var right := body.position.x + text_width(body)
	if unlock.visible:
		right = maxf(right, unlock.position.x + text_width(unlock))
	shade.size.x = ceilf(right - shade.position.x + STORY_FEATHER.x)
	shade.size.y = host.story_panel.size.y + STORY_FEATHER.y * 2.0

static func text_width(node: Label) -> float:
	var font := node.get_theme_font("font")
	var width := 0.0
	for line in node.text.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, node.get_theme_font_size("font_size")).x)
	return minf(width, node.size.x)

static func wrapped_height(node: Label) -> float:
	var line_count := node.get_line_count()
	var height := maxi(0, line_count - 1) * node.get_theme_constant("line_spacing")
	for line in line_count:
		height += node.get_line_height(line)
	return height

static func build_scene_shade(host: Control) -> void:
	var shade := Control.new()
	shade.name = "SceneShade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.26, 0.55, 0.82, 1.0])
	gradient.colors = PackedColorArray([
		Color(Color.WHITE, 0.0), Color(Color.WHITE, 0.14), Color(Color.WHITE, 0.56),
		Color(Color.WHITE, 0.91), Color.WHITE,
	])
	var mask := GradientTexture2D.new()
	mask.gradient = gradient
	mask.width = 384
	mask.height = 1
	mask.fill_to = Vector2.RIGHT

	# Keep the falloff aligned with the centered UI even on wider viewports.
	var fade := art(shade, "Falloff", mask, Rect2())
	fade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fade.set_anchor(SIDE_LEFT, 0.5, true)
	fade.set_anchor(SIDE_RIGHT, 0.5, true)
	fade.set_anchor(SIDE_BOTTOM, 1.0, true)
	fade.offset_left = -118
	fade.offset_right = 142
	var edge := color_bar(shade, "RightShade", Rect2(), Color.WHITE)
	edge.set_anchor(SIDE_LEFT, 0.5, true)
	edge.set_anchor(SIDE_RIGHT, 1.0, true)
	edge.set_anchor(SIDE_BOTTOM, 1.0, true)
	edge.offset_left = fade.offset_right

static func build_passive(host: Control, column: Control) -> void:
	var passive := section(column, "PassiveSection", PASSIVE_TEXT_TOP)
	host.passive_icon = art(passive, "PassiveIcon", PIXELS.icon("paw", Color.WHITE), Rect2(0, 2, 22, 22))
	label(passive, "PassiveTitle", "被动加成", Rect2(26, 0, 164, 26))
	color_bar(passive, "PassiveRule", Rect2(202, 13, 288, 1), RULE)
	host.passive_left = passive_text(passive, "PassiveLeft", Rect2(1, PASSIVE_TEXT_TOP, 232, 76))
	host.passive_right = passive_text(passive, "PassiveRight", Rect2(239, PASSIVE_TEXT_TOP, 251, 76))

static func build_active(host: Control, column: Control) -> void:
	var skill_panel := panel(column, "LeaderSkillPanel", Rect2(0, 0, CONTENT_WIDTH, SKILL_CARD_MIN_HEIGHT), STYLE.TILE, STYLE.SAGE)
	host.skill_panel = skill_panel
	host.leader_accent = color_bar(skill_panel, "SkillAccent", Rect2(5, 8, 2, 32), STYLE.FOREST)
	host.skill_emblem = panel(skill_panel, "SkillEmblem", Rect2(12, 8, 32, 32), STYLE.FOREST, STYLE.FOREST_SHADE)
	host.skill_icon = art(skill_panel, "SkillIcon", symbol(0), Rect2(16, 12, 24, 24))
	host.skill_icon.modulate = LIGHT
	host.active_skill_label = label(skill_panel, "ActiveSkillSummary", "", Rect2(52, 4, 198, 38), STYLE.TITLE_SIZE)
	var once := label(skill_panel, "SkillFrequency", "自动 · 每场一次", Rect2(251, 10, 231, 26), STYLE.BODY_SIZE, MUTED)
	once.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	host.active_skill_detail = label(skill_panel, "LeaderSkillDetail", "", Rect2(13, SKILL_TEXT_TOP, 464, 76), STYLE.BODY_SIZE, TEXT, false, true)
	host.active_skill_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host.active_skill_detail.add_theme_constant_override("line_spacing", 3)

static func build_difficulty(host: Control, column: Control) -> void:
	var difficulty := section(column, "DifficultySection", RULES_TOP)
	color_bar(difficulty, "DifficultyRule", Rect2(0, 0, CONTENT_WIDTH, 1), RULE)
	host.difficulty_title = label(difficulty, "DifficultyTitle", "远征难度", Rect2(0, 4, 236, 37), STYLE.TITLE_SIZE)
	var morale := MORALE.attach(difficulty, Rect2(248, 9, 242, 27), false)
	morale.caption = "起始士气"
	morale.text_font = STYLE.font()
	morale.text_size = STYLE.BODY_SIZE
	morale.queue_redraw()
	host.difficulty_slider = preload("res://scenes/character_selector/difficulty_slider.gd").new()
	host.difficulty_slider.name = "DifficultySlider"
	host.difficulty_slider.position = Vector2(0, 44)
	host.difficulty_slider.size = Vector2(CONTENT_WIDTH, 34)
	difficulty.add_child(host.difficulty_slider)
	host.difficulty_slider.configure(host.PROGRESS.get_unlocked_level())
	host.difficulty_slider.value_changed.connect(host._select_difficulty)
	host.difficulty_rules_label = label(difficulty, "DifficultyRules", "", Rect2(0, RULES_TOP, CONTENT_WIDTH, 0), STYLE.BODY_SIZE, TEXT, false, true)
	host.difficulty_rules_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

static func fit_rules(host: Control) -> void:
	# Measure unlocked descriptions once per language/profile. Center shorter
	# entries in that space so the slider stays under the pointer on selection.
	var node: Label = host.difficulty_rules_label
	var reserved_lines := 1
	for tier in range(host.difficulty_slider.max_unlocked + 1):
		node.text = host._difficulty_rule_text(tier)
		reserved_lines = maxi(reserved_lines, node.get_line_count())
	node.text = host._difficulty_rule_text(host.difficulty_level)
	var spacing := 1 if reserved_lines >= 4 else 3
	node.add_theme_constant_override("line_spacing", spacing)
	node.size.y = node.get_line_height(0) * reserved_lines + spacing * (reserved_lines - 1)

static func fit_sections(host: Control) -> void:
	var column: Control = host.details_column
	var identity := column.get_node("IdentitySection") as Control
	var passive := column.get_node("PassiveSection") as Control
	var skill: Panel = host.skill_panel
	var difficulty := column.get_node("DifficultySection") as Control
	var portraits := column.get_node("PortraitSection") as Control
	var passive_height := maxf(host.passive_left.get_content_height(), host.passive_right.get_content_height())
	host.passive_left.size.y = passive_height
	host.passive_right.size.y = passive_height
	passive.size.y = PASSIVE_TEXT_TOP + passive_height
	difficulty.size.y = RULES_TOP + host.difficulty_rules_label.size.y
	# Refit from the preferred pixel grid after every language/leader change.
	# Long translations can consume the gap above the portrait row.
	var detail: Label = host.active_skill_detail
	var available := portraits.position.y - identity.size.y - passive.size.y - difficulty.size.y
	detail.add_theme_font_override("font", STYLE.font())
	detail.add_theme_font_size_override("font_size", STYLE.BODY_SIZE)
	if SKILL_TEXT_TOP + wrapped_height(detail) + 10.0 > available - 24.0:
		detail.add_theme_font_override("font", PIXELS.FONT)
		detail.add_theme_font_size_override("font_size", PIXELS.FONT_GRID)
	detail.size.y = wrapped_height(detail)
	skill.size.y = maxf(SKILL_CARD_MIN_HEIGHT, SKILL_TEXT_TOP + detail.size.y + 10.0)

	# Keep the identity and skills close, and share the remaining space around difficulty.
	var section_height := identity.size.y + passive.size.y + skill.size.y + difficulty.size.y
	var remaining := maxf(0.0, portraits.position.y - section_height)
	var top_inset := roundf(clampf((remaining - 40.0) / 3.0, 0.0, 42.0))
	var skill_gap := minf(22.0, roundf((remaining - top_inset) * 0.22))
	var outer_space := remaining - top_inset - skill_gap
	var identity_gap := minf(20.0, outer_space / 4.0)
	var section_gap := (outer_space - identity_gap) / 2.0
	identity.position.y = top_inset
	passive.position.y = roundf(identity.position.y + identity.size.y + identity_gap)
	skill.position.y = roundf(passive.position.y + passive.size.y + skill_gap)
	difficulty.position.y = roundf(skill.position.y + skill.size.y + section_gap)

static func apply_leader(host: Control, character: CharacterStats) -> void:
	var appearance: Dictionary = LEADERS[character.hero_id]
	var accent: Color = appearance.accent
	var palette := STYLE.scene_palette(appearance.wash, appearance.dark)
	apply_scene_colors(host, appearance, palette)
	var tone: Color = palette.tile.lerp(accent, 0.10) if appearance.dark else appearance.tone
	var emblem: Color = palette.tile.lerp(accent, 0.23) if appearance.dark else accent
	host.selection_label.text = character.character_name
	var name_font: Font = host.selection_label.get_theme_font("font")
	var pixels: int = host.selection_label.get_theme_font_size("font_size")
	var name_width := name_font.get_string_size(GameLocale.text(character.character_name), HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var divider_x: float = host.selection_label.position.x + ceilf(name_width) + 14
	host.details_column.get_node("IdentitySection/IdentityRule").position.x = divider_x
	host.profession_label.position.x = divider_x + 14
	host.profession_label.text = character.profession
	host.profession_label.add_theme_color_override("font_color", accent)
	host.gold_label.text = str(character.init_gold)

	host.skill_panel.add_theme_stylebox_override("panel", STYLE.paper(tone, tone.lerp(palette.edge, 0.52)))
	host.leader_accent.color = accent.lerp(tone, 0.30)
	host.skill_emblem.add_theme_stylebox_override("panel", STYLE.paper(emblem, emblem.lerp(palette.edge, 0.45)))
	host.skill_icon.texture = symbol(appearance.symbol)
	var skill := ACTIVE_SKILL.definition(character.hero_id)
	host.active_skill_label.text = skill.name
	# Re-measure on each selection so a long localized skill name cannot
	# collide with the activation rule or shrink the next leader's heading.
	var heading_width := STYLE.font().get_string_size(GameLocale.text(skill.name),
		HORIZONTAL_ALIGNMENT_LEFT, -1, STYLE.TITLE_SIZE).x
	host.active_skill_label.add_theme_font_size_override("font_size",
		STYLE.BODY_SIZE if heading_width > host.active_skill_label.size.x else STYLE.TITLE_SIZE)
	host.active_skill_label.add_theme_color_override("font_color", accent)
	host.active_skill_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var detail := GameLocale.text(skill.description)
	if character.hero_id == "wizard":
		detail = detail.replace("（", "\n").replace("），", "，")
	host.active_skill_detail.text = detail + "\n" + ACTIVE_SKILL.LINKS.detail(character.hero_id)

	host.passive_icon.modulate = accent
	var passives := GameLocale.text(character.passive_description)
	var first_bonus := passives.get_slice("\n", 0)
	var first_width := STYLE.font().get_string_size(first_bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, STYLE.BODY_SIZE).x
	var column_width := clampf(ceilf(first_width) + 12.0, 180.0, 232.0)
	host.passive_left.size.x = column_width
	host.passive_right.position.x = host.passive_left.position.x + column_width + 6.0
	host.passive_right.size.x = CONTENT_WIDTH - column_width - 7.0
	fill_passive(host.passive_left, first_bonus, accent)
	fill_passive(host.passive_right, passives.get_slice("\n", 1), accent)
	fit_sections(host)

static func apply_scene_colors(host: Control, appearance: Dictionary, palette: Dictionary) -> void:
	var accent: Color = appearance.accent
	host.get_node("SceneShade").modulate = appearance.wash
	var column: Control = host.details_column
	for title: Label in [host.selection_label, host.difficulty_title, column.get_node("PassiveSection/PassiveTitle")]:
		title.add_theme_color_override("font_color", palette.ink)
	host.skill_panel.get_node("SkillFrequency").add_theme_color_override("font_color", palette.muted)
	host.active_skill_detail.add_theme_color_override("font_color", palette.body)
	host.difficulty_rules_label.add_theme_color_override("font_color", palette.body)
	host.gold_label.add_theme_color_override("font_color", palette.warm)
	column.get_node("IdentitySection/StartGoldCaption").add_theme_color_override("font_color", palette.warm)
	for path: String in ["IdentitySection/IdentityRule", "PassiveSection/PassiveRule",
			"DifficultySection/DifficultyRule", "PortraitSection/PortraitRule"]:
		column.get_node(path).color = palette.rule
	var story_wash: Color = appearance.story_wash
	var story_is_light := story_wash.get_luminance() > 0.5
	if story_is_light:
		story_wash.a *= 0.97
	host.story_panel.get_node("StoryShade").self_modulate = story_wash
	host.story_panel.get_node("StoryMarginLine").color = Color(accent, 0.64)
	host.description_label.add_theme_color_override("font_color", Color("2b392e") if story_is_light else Color("ebece3"))
	host.unlock_label.add_theme_color_override("font_color", WARM_INK if story_is_light else palette.warm)
	column.get_node("IdentitySection/GoldStamp").add_theme_stylebox_override("panel", STYLE.paper(palette.paper, palette.edge))
	host.passive_left.add_theme_color_override("default_color", palette.body)
	host.passive_right.add_theme_color_override("default_color", palette.body)
	var morale := column.get_node("DifficultySection/MoraleDisplay")
	morale.caption_color = palette.warm
	morale.empty_fill = palette.locked if appearance.dark else MORALE.EMPTY
	morale.empty_edge = palette.tile.lightened(0.18) if appearance.dark else MORALE.PAPER_EDGE
	morale.queue_redraw()

	style_action(host.back_button, palette)
	style_action(host.start_button, palette)
	host.back_button.icon = PIXELS.icon("back", palette.ink)
	host.start_button.icon = PIXELS.icon("journey_arrow", palette.ink)
	host.difficulty_slider.palette = palette
	host.difficulty_slider.queue_redraw()

	var tile: Color = palette.tile
	var selected_fill := tile.lerp(accent, 0.18)
	var selected_edge := tile.lerp(accent, 0.68)
	var focus := focus_outline(palette.focus)
	for card: Button in host.cards:
		card.get_node("Caption").add_theme_color_override("font_color", palette.ink)
		card.add_theme_stylebox_override("normal", STYLE.paper(tile, palette.edge))
		card.add_theme_stylebox_override("hover", STYLE.paper(tile.lightened(0.11), palette.edge))
		card.add_theme_stylebox_override("pressed", STYLE.paper(selected_fill, selected_edge))
		card.add_theme_stylebox_override("hover_pressed", STYLE.paper(selected_fill.lightened(0.09), selected_edge))
		card.add_theme_stylebox_override("focus", focus)

static func portrait_card(parent: Control, node_name: String, character: CharacterStats, index: int, group: ButtonGroup) -> Button:
	var card := preload("res://scenes/ui/reading_button.gd").new()
	card.name = node_name
	card.position = Vector2(index * (PORTRAIT_WIDTH + COLUMN_GAP), PORTRAIT_INSET)
	card.size = Vector2(PORTRAIT_WIDTH, PORTRAIT_HEIGHT)
	card.toggle_mode = true
	card.button_group = group
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_font = STYLE.font()
	card.tooltip_font_size = STYLE.BODY_SIZE
	var appearance: Dictionary = LEADERS[character.hero_id]
	parent.add_child(card)

	var crop := AtlasTexture.new()
	crop.atlas = appearance.get("selection_portrait", character.portrait)
	crop.region = Rect2(0, float(appearance.portrait_top), crop.atlas.get_width(),
		roundf(crop.atlas.get_width() * 69.0 / 107.0))
	crop.filter_clip = true
	art(card, "Portrait", crop, Rect2(4, 4, 107, 69)).material = preload("res://assets/shaders/expedition_icon.tres")
	var caption := label(card, "Caption", "", Rect2(2, 73, 111, 27))
	caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	panel(card, "SelectedBadge", Rect2(89, 6, 19, 18), STYLE.OCHRE, Color("a48065"))
	var check := art(card, "Checkmark", symbol(4), Rect2(86, 3, 24, 24))
	check.modulate = WARM_INK
	panel(card, "LockPlate", Rect2(7, 6, 19, 18), STYLE.LOCKED_INK, STYLE.FOREST_SHADE)
	art(card, "LockedBadge", PIXELS.icon("lock", LIGHT, 1), Rect2(11, 9, 11, 11))
	return card

static func update_card(card: Button, character: CharacterStats, selected: bool, unlocked: bool) -> void:
	card.set_pressed_no_signal(selected)
	card.get_node("SelectedBadge").visible = selected
	card.get_node("Checkmark").visible = selected
	card.get_node("LockPlate").visible = not unlocked
	card.get_node("LockedBadge").visible = not unlocked
	card.get_node("Portrait").modulate = Color.WHITE if unlocked else Color("9ea9a0")
	var caption := card.get_node("Caption") as Label
	caption.text = GameLocale.text(character.character_name)

static func label(parent: Node, node_name: String, text: String, bounds: Rect2, font_size := STYLE.BODY_SIZE,
		color := INK, strong := false, wrapped := false) -> Label:
	var node := Label.new()
	node.name = node_name
	node.clip_text = true
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrapped else TextServer.AUTOWRAP_OFF
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", strong_font() if strong else STYLE.font())
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.text = text
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node

static func action(parent: Node, node_name: String, text: String, bounds: Rect2, callback: Callable) -> Button:
	var node := Button.new()
	node.name = node_name
	node.clip_text = true
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.text = text
	node.position = bounds.position
	node.size = bounds.size
	style_action(node)
	node.set_meta("pixel_ui", true)
	node.pressed.connect(callback)
	parent.add_child(node)
	return node

static func style_action(node: Button, palette: Dictionary = STYLE.DAY) -> void:
	var fill: Color = palette.tile
	var shade: Color = palette.edge
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_override("font", STYLE.font())
	node.add_theme_font_size_override("font_size", STYLE.BODY_SIZE)
	node.add_theme_constant_override("h_separation", 7)
	node.add_theme_stylebox_override("normal", STYLE.paper(fill, shade))
	node.add_theme_stylebox_override("hover", STYLE.paper(fill.lightened(0.10), shade))
	node.add_theme_stylebox_override("pressed", STYLE.paper(fill.darkened(0.12), shade))
	node.add_theme_stylebox_override("disabled", STYLE.paper(palette.locked, palette.locked_edge))
	node.add_theme_stylebox_override("focus", focus_outline(palette.focus))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		node.add_theme_color_override(state, palette.ink)
	node.add_theme_color_override("font_disabled_color", palette.locked_ink)

static func focus_outline(tint: Color) -> StyleBoxFlat:
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.set_border_width_all(2)
	focus.border_color = tint
	focus.set_expand_margin_all(2)
	focus.anti_aliasing = false
	return focus

static func panel(parent: Node, node_name: String, bounds: Rect2, fill: Color, edge: Color) -> Panel:
	var node := Panel.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", STYLE.paper(fill, edge))
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node

static func art(parent: Node, node_name: String, texture: Texture2D, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.texture = texture
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node

static func color_bar(parent: Node, node_name: String, bounds: Rect2, tint: Color) -> ColorRect:
	var node := ColorRect.new()
	node.name = node_name
	node.color = tint
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node

static func symbol(index: int) -> AtlasTexture:
	return PIXELS.atlas("res://assets/ui/leader_dossier/selection_symbols.png", Rect2(index * 24, 0, 24, 24))

static func strong_font() -> Font:
	if not _strong_font:
		_strong_font = STYLE.font().duplicate() as FontVariation
		_strong_font.variation_embolden = 0.35
	return _strong_font

static func passive_text(parent: Control, node_name: String, bounds: Rect2) -> RichTextLabel:
	var node := RichTextLabel.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	node.scroll_active = false
	for role: String in ["normal", "bold", "italics", "bold_italics", "mono"]:
		node.add_theme_font_override(role + "_font", strong_font() if role.begins_with("bold") else STYLE.font())
		node.add_theme_font_size_override(role + "_font_size", STYLE.BODY_SIZE)
	node.add_theme_color_override("default_color", TEXT)
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node

static func fill_passive(node: RichTextLabel, text: String, accent: Color) -> void:
	node.clear()
	var numbers := _bonus_number.search_all(text)
	if numbers.is_empty():
		node.add_text(text)
		return
	var amount: RegExMatch = numbers.back()
	node.add_text(text.substr(0, amount.get_start()))
	node.push_color(accent)
	node.push_font(strong_font())
	node.add_text(amount.get_string())
	node.pop()
	node.pop()
	node.add_text(text.substr(amount.get_end()))
