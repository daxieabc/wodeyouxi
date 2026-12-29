extends Node
## Display-only localization. Never changes animal IDs, saved names or run state.

signal language_changed(language: String)

const LANGUAGES := ["zh_CN", "en", "zh_TW", "ru", "es", "pt_BR", "de"]
const LANGUAGE_NAMES := {
	"zh_CN": "简体中文", "en": "English", "zh_TW": "繁體中文",
	"ru": "Русский", "es": "Español (España)", "pt_BR": "Português (Brasil)", "de": "Deutsch",
}
const TRANSLATION := preload("res://custom_nodes/game_translation.gd")
const CATALOG_PATHS := [
	"res://data/localization/animal_utility_pairs_en.json",
	"res://data/localization/camp_flat_training_en.json",
	"res://data/localization/animal_feedback_en.json",
	"res://data/localization/recruit_hud_en.json",
	"res://data/localization/leader_automatic_en.json",
	"res://data/localization/combat_reference_en.json",
	"res://data/localization/unit_details_mouse_en.json",
	"res://data/localization/population_blessing_en.json",
	"res://data/localization/battle_second_chance_en.json",
	"res://data/localization/settings_en.json",
	"res://data/localization/ui_en.json",
	"res://data/localization/content_en.json",
	"res://data/localization/v17_economy_en.json",
	"res://data/localization/v17_traits_en.json",
	"res://data/localization/v17_enemies_en.json",
	"res://data/localization/v17_relics_en.json",
	"res://data/localization/v17_relic_ui_en.json",
	"res://data/localization/v17_integration_en.json",
	"res://data/localization/v18_economy_en.json",
	"res://data/localization/v25_saves_en.json",
	"res://data/localization/v26_review_en.json",
	"res://data/localization/v27_inspector_en.json",
	"res://data/localization/v29_concise_ui_en.json",
	"res://data/localization/v30_profiles_en.json",
	"res://data/localization/v31_collection_en.json",
	"res://data/localization/v32_camp_en.json",
	"res://data/localization/v33_ui_en.json",
	"res://data/localization/v34_map_en.json",
	"res://data/localization/v34_leader_en.json",
	"res://data/localization/v34_blessing_en.json",
	"res://data/localization/blessing_recruit_expansion_en.json",
	"res://data/localization/blessing_management_en.json",
	"res://data/localization/v35_map_history_en.json",
	"res://data/localization/v35_relic_en.json",
	"res://data/localization/v35_synergy_en.json",
	"res://data/localization/v36_priest_combat_en.json",
	"res://data/localization/v36_priest_ui_en.json",
	"res://data/localization/v36_profiles_en.json",
	"res://data/localization/v37_console_commands_en.json",
	"res://data/localization/v37_console_ui_en.json",
	"res://data/localization/v38_enemies_en.json",
	"res://data/localization/v39_first_battle_guide_en.json",
	"res://data/localization/v39_formation_en.json",
	"res://data/localization/v39_battle_feedback_en.json",
	"res://data/localization/v39_campaign_en.json",
	"res://data/localization/v40_enemy_difficulty_en.json",
	"res://data/localization/v41_enemy_discovery_en.json",
	"res://data/localization/v40_camp_training_en.json",
	"res://data/localization/v41_camp_training_en.json",
	"res://data/localization/v43_repeat_training_en.json",
	"res://data/localization/v47_leaders_en.json",
	"res://data/localization/v48_roster_en.json",
	"res://data/localization/v49_profiles_en.json",
	"res://data/localization/v51_battle_review_en.json",
	"res://data/localization/v52_roster_en.json",
	"res://data/localization/v59_onboarding_en.json",
	"res://data/localization/v59_compact_ui_en.json",
	"res://data/localization/v59_relic_growth_en.json",
	"res://data/localization/v59_leader_skills_en.json",
	"res://data/localization/v60_leader_charges_en.json",
	"res://data/localization/v60_rewards_en.json",
	"res://data/localization/v60_camp_en.json",
	"res://data/localization/v61_shop_en.json",
	"res://data/localization/v62_skill_blocks_en.json",
	"res://data/localization/v63_specialty_en.json",
	"res://data/localization/v63_skill_card_en.json",
	"res://data/localization/v64_command_hud_en.json",
	"res://data/localization/v66_skill_latch_en.json",
	"res://data/localization/v68_camp_command_en.json",
	"res://data/localization/v68_animal_roles_en.json",
	"res://data/localization/v69_ostrich_crab_en.json",
	"res://data/localization/v69_field_guide_en.json",
	"res://data/localization/roster_c2_en.json",
	"res://data/localization/equipment_blessing_ui_en.json",
	"res://data/localization/equipment_unification_acquisition_en.json",
	"res://data/localization/equipment_unification_core_en.json",
	"res://data/localization/journey_guide_en.json",
	"res://data/localization/morale_ui_en.json",
	"res://data/localization/morale_services_en.json",
	"res://data/localization/equipment_crafting_en.json",
	"res://data/localization/tutorial_course_en.json",
	"res://data/localization/v70_roster_65_en.json",
	"res://data/localization/evolution_en.json",
	"res://data/localization/expedition_events_en.json",
	"res://data/localization/expedition_choices_en.json",
	"res://data/localization/additional_en.json",
	"res://data/localization/missing_data_en.json",
	"res://data/localization/battle_labels_en.json",
	"res://data/localization/tiers_en.json",
	"res://data/localization/builds_en.json",
	"res://data/localization/decisions_en.json",
	"res://data/localization/five_fixes_en.json",
	"res://data/localization/battle_review_timing_en.json",
	"res://data/localization/run_recap_en.json",
	"res://data/localization/rally_en.json",
	"res://data/localization/concise_ui_en.json",
]
# Native menus need neither the English catalogs nor their compiled regexes.
# Build the fallback dictionary and the translated resource independently.
var _english_entries: Dictionary = {}
var english: Translation:
	get:
		if english == null:
			english = TRANSLATION.new()
			english.configure(_fallback_entries(), "en")
			for invalid: String in english.invalid_templates:
				catalog_errors.append("Placeholder mismatch: " + invalid)
		return english
var catalog_errors: Array[String] = []
var _language := "zh_CN"
var _active: Translation

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_language("zh_CN")

func _exit_tree() -> void:
	# TranslationServer outlives script singletons during shutdown. Unregister the
	# virtual resource before GDScript teardown so it cannot call a freed script.
	if _active:
		TranslationServer.remove_translation(_active)

func load_catalogs() -> void:
	catalog_errors.clear()
	_english_entries.clear()
	english = null
	_activate(_language)

func _fallback_entries() -> Dictionary:
	if _english_entries.is_empty():
		for path: String in CATALOG_PATHS:
			_english_entries.merge(_read_catalog(path), true)
	return _english_entries

func _read_catalog(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		catalog_errors.append("Missing catalog: " + path)
		return {}
	var json := load(path) as JSON
	if json == null or not json.data is Dictionary:
		catalog_errors.append("Invalid catalog: " + path)
		return {}
	var valid := {}
	for source: String in json.data:
		if json.data[source] is String and not String(json.data[source]).is_empty():
			valid[source] = json.data[source]
		else:
			catalog_errors.append("Invalid translation in %s: %s" % [path, source])
	return valid

func _activate(code: String) -> void:
	# Keep only the current resource registered. In particular, regional
	# fallback must never apply a Traditional translation in Simplified mode.
	if _active:
		TranslationServer.remove_translation(_active)
	_active = null
	if code == "zh_CN":
		return
	if code == "en":
		_active = english
	else:
		var catalog := _read_catalog("res://data/localization/%s.json" % code)
		var characters := {}
		if code == "zh_TW":
			characters = _read_catalog("res://data/localization/zh_TW_chars.json")
		else:
			# Newly added strings remain readable until the next translation pass.
			catalog.merge(_fallback_entries(), false)
		_active = TRANSLATION.new()
		_active.configure(catalog, code, characters)
		for invalid: String in _active.invalid_templates:
			catalog_errors.append("Placeholder mismatch (%s): %s" % [code, invalid])
	if _active:
		TranslationServer.add_translation(_active)

func set_language(language: String) -> void:
	var valid := language if language in LANGUAGES else "zh_CN"
	var changed := valid != _language
	_language = valid
	if changed:
		_activate(valid)
	TranslationServer.set_locale(valid)
	if is_inside_tree():
		get_window().title = text(ProjectSettings.get_setting("application/config/name"))
	if changed:
		language_changed.emit(valid)

func get_language() -> String:
	return _language

func language_name(code: String) -> String:
	return LANGUAGE_NAMES.get(code, code)

func uses_wide_layout() -> bool:
	return _language not in ["zh_CN", "zh_TW"]

func is_english() -> bool:
	return _language == "en"

func text(source: String) -> String:
	return _active.translate_text(source) if _active else source

func format(source: String, values: Variant) -> String:
	# Format first so both native controls and explicit consumers follow one path.
	return text(source % values)
