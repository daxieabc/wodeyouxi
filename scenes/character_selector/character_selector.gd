extends Control

const DOSSIER = preload("res://scenes/character_selector/leader_dossier_layout.gd")
const ROSTER_SCENE = preload("res://scenes/roster_selector/roster_selector.tscn")
const FULL_ART_PATHS := {
	"warrior": "res://assets/leaders/gouache_v1/warrior_scene.png",
	"ranger": "res://assets/leaders/fullbody_v46/ranger.png",
	"wizard": "res://assets/leaders/gouache_v1/wizard_scene.png",
	"priest": "res://assets/leaders/fullbody_v46/priest.png",
}
const WARRIOR = preload("res://data/character/warrior.tres")
const RANGER = preload("res://data/character/ranger.tres")
const WIZARD = preload("res://data/character/wizard.tres")
const PRIEST = preload("res://data/character/priest.tres")
const CHARACTERS = [WARRIOR, RANGER, WIZARD, PRIEST]
const DIFFICULTY = preload("res://custom_nodes/difficulty_rules.gd")
const PROGRESS = preload("res://custom_nodes/difficulty_progress.gd")
const UI_MOTION = preload("res://scenes/ui/ui_motion.gd")
const HERO_PROGRESS = preload("res://custom_nodes/hero_progression.gd")
const SCENE_MOTION = preload("res://scenes/character_selector/leader_painting.gdshader")
const SCENE_STILL = preload("res://scenes/expedition_room/storybook_still.tres")
const PAINTING_LOOP_SECONDS := 8.0
const WARMUP := preload("res://scenes/ui/transition_assets.gd")

var current_character: CharacterStats
var cards: Array[Button] = []
var details_column: Control
var selection_label: Label
var story_panel: Control
var description_label: Label
var gold_label: Label
var leader_accent: ColorRect
var skill_panel: Panel
var skill_emblem: Panel
var skill_icon: TextureRect
var passive_icon: TextureRect
var passive_left: RichTextLabel
var passive_right: RichTextLabel
var background: TextureRect
var previous_background: TextureRect
var background_tween: Tween
var scene_textures: Dictionary = {}
var _scene_materials: Dictionary = {}
var _painting_time := 0.0
var start_button: Button
var back_button: Button
var _starting := false
var difficulty_level := 0
var difficulty_slider
var difficulty_title: Label
var difficulty_rules_label: Label
var profession_label: Label
var unlock_label: Label
var active_skill_label: Label
var active_skill_detail: Label


func _ready() -> void:
	theme = DOSSIER.STYLE.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_interface()
	preload("res://scenes/ui/screen_layout.gd").center_fixed_children(self)
	set_current_character(WARRIOR)
	UI_MOTION.stagger(cards)
	GameSettings.settings_changed.connect(_on_settings_changed)
	visibility_changed.connect(_refresh_background_playback)
	_refresh_background_playback()
	GameLocale.language_changed.connect(_on_language_changed)
	Events.profile_changed.connect(_on_profile_changed)

func _on_language_changed(_language: String) -> void:
	_update_difficulty_labels()
	if _starting:
		DOSSIER.fit_story(self)
	else:
		set_current_character(current_character)

func _on_profile_changed() -> void:
	difficulty_slider.configure(PROGRESS.get_unlocked_level())
	difficulty_level = difficulty_slider.value
	_update_difficulty_labels()
	set_current_character(current_character)


static func prepare_art() -> void:
	for path: String in FULL_ART_PATHS.values():
		WARMUP.request(path)


func _build_interface() -> void:
	prepare_art()
	WARMUP.request(preload("res://scenes/blessing_picker/blessing_picker.gd").GUIDES[0].background)
	for character: CharacterStats in CHARACTERS:
		var painting := ShaderMaterial.new()
		painting.shader = SCENE_MOTION
		painting.set_shader_parameter(&"leader", CHARACTERS.find(character))
		_scene_materials[character.hero_id] = painting
	background = _background_layer("Background")
	previous_background = _background_layer("PreviousBackground")
	previous_background.hide()
	DOSSIER.build(self)


func _build_card(parent: Control, index: int, group: ButtonGroup) -> void:
	var character: CharacterStats = CHARACTERS[index]
	var node_name: String = ["WarriorCard", "RangerCard", "WizardCard", "PriestCard"][index]
	var card := DOSSIER.portrait_card(parent, node_name, character, index, group)
	card.pressed.connect(set_current_character.bind(character))
	cards.append(card)


func _background_layer(node_name: String) -> TextureRect:
	var layer := TextureRect.new()
	layer.name = node_name
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer


func _show_leader_scene(character: CharacterStats) -> void:
	if not scene_textures.has(character.hero_id):
		scene_textures[character.hero_id] = WARMUP.take(FULL_ART_PATHS[character.hero_id])
	var next_texture: Texture2D = scene_textures[character.hero_id]
	if background.texture == next_texture:
		return
	if background_tween and background_tween.is_valid():
		background_tween.kill()
	previous_background.texture = background.texture
	previous_background.material = background.material
	background.texture = next_texture
	background.material = SCENE_STILL if GameSettings.values.reduce_motion else _scene_materials[character.hero_id]
	_draw_painting_phase()
	previous_background.modulate.a = 1.0
	if previous_background.texture == null or GameSettings.values.get("reduce_motion", false):
		previous_background.hide()
		return
	previous_background.show()
	background_tween = create_tween().set_ignore_time_scale(true)
	background_tween.tween_property(previous_background, "modulate:a", 0.0, 0.18)
	background_tween.tween_callback(previous_background.hide)
	_refresh_background_playback()


func _on_settings_changed() -> void:
	if GameSettings.values.reduce_motion:
		if background_tween and background_tween.is_valid(): background_tween.kill()
		previous_background.hide()
		previous_background.material = null
		background.material = SCENE_STILL
	else:
		background.material = _scene_materials[current_character.hero_id]
		_draw_painting_phase()
	_refresh_background_playback()


func _refresh_background_playback() -> void:
	var playing := is_visible_in_tree() and not _starting and not bool(GameSettings.values.reduce_motion)
	set_process(playing)
	if background_tween and background_tween.is_valid():
		if playing:
			background_tween.play()
		else:
			background_tween.pause()


func _process(delta: float) -> void:
	_painting_time = fmod(_painting_time + delta, PAINTING_LOOP_SECONDS)
	_draw_painting_phase()


func _draw_painting_phase() -> void:
	if GameSettings.values.reduce_motion:
		return
	var phase := _painting_time / PAINTING_LOOP_SECONDS
	if background.material:
		background.material.set_shader_parameter(&"cycle", phase)
	if previous_background.visible and previous_background.material:
		previous_background.material.set_shader_parameter(&"cycle", phase)


func _select_difficulty(level: int) -> void:
	if _starting:
		return
	difficulty_level = clampi(level, 0, difficulty_slider.max_unlocked)
	difficulty_slider.set_value_no_signal(difficulty_level)
	difficulty_rules_label.text = _difficulty_rule_text(difficulty_level)


func _update_difficulty_labels() -> void:
	DOSSIER.fit_rules(self)
	if current_character:
		DOSSIER.fit_sections(self)

func _difficulty_rule_text(tier: int) -> String:
	if tier == 0:
		var basic := GameLocale.text("基础远征 · 无额外限制")
		var unlocked: int = difficulty_slider.max_unlocked
		if unlocked < DIFFICULTY.MAX_LEVEL:
			basic += "\n" + GameLocale.text("通关 N%d 后解锁 N%d" % [unlocked, unlocked + 1])
		return basic
	return GameLocale.text(DIFFICULTY.RESTRICTIONS[tier - 1]) + "\n" + GameLocale.text(DIFFICULTY.pressure_description(tier))


func set_current_character(character: CharacterStats) -> void:
	if _starting or character not in CHARACTERS:
		return
	var changed := current_character != null and current_character != character
	current_character = character
	for index in cards.size():
		var entry: CharacterStats = CHARACTERS[index]
		var card := cards[index]
		var selected := entry == character
		var unlocked := HERO_PROGRESS.is_hero_unlocked(entry.hero_id)
		DOSSIER.update_card(card, entry, selected, unlocked)
		var caption := GameLocale.text(entry.profession) + "\n" + GameLocale.text(entry.passive_description)
		card.tooltip_text = "" if selected else caption
		if not selected and not unlocked:
			card.tooltip_text = GameLocale.text(HERO_PROGRESS.hero_unlock_requirement(entry.hero_id)) + "\n\n" + caption
		if selected and changed:
			UI_MOTION.emphasize(card)
	DOSSIER.apply_leader(self, character)
	_update_start_state()
	_show_leader_scene(character)

func _update_start_state() -> void:
	var available := HERO_PROGRESS.is_hero_unlocked(current_character.hero_id)
	unlock_label.text = "" if available else HERO_PROGRESS.hero_unlock_requirement(current_character.hero_id)
	unlock_label.visible = not available
	DOSSIER.fit_story(self)
	start_button.disabled = _starting or not available
	start_button.text = "领队尚未解锁" if not available else "组建动物招募池"


func _on_start_button_pressed() -> void:
	if _starting or not current_character or not HERO_PROGRESS.is_hero_unlocked(current_character.hero_id):
		return
	_starting = true
	_refresh_background_playback()
	start_button.disabled = true
	back_button.disabled = true
	_set_dossier_focus(false)
	var roster := ROSTER_SCENE.instantiate()
	roster.character = current_character
	roster.difficulty_level = difficulty_level
	roster.closed.connect(_on_roster_closed)
	add_child(roster)
	if not roster.start_button.disabled:
		roster.start_button.grab_focus(true)

func _on_roster_closed(character: CharacterStats) -> void:
	_starting = false
	_refresh_background_playback()
	back_button.disabled = false
	_set_dossier_focus(true)
	set_current_character(character)
	if not start_button.disabled:
		start_button.grab_focus()

func _set_dossier_focus(enabled: bool) -> void:
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for card in cards:
		card.focus_mode = mode
	difficulty_slider.set_interactive(enabled)


func _back() -> void:
	if not _starting:
		get_tree().change_scene_to_file("res://scenes/main/main.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()
